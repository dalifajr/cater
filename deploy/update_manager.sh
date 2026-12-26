#!/usr/bin/env bash
# ==============================================================================
# KP-SPAMS Tirta Tama — Safe Update & Rollback Manager
# Diadaptasi dari ops/update_manager.sh (preserve .env, autostash, backup, healthcheck)
# ==============================================================================
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
WEB_DIR="${PROJECT_DIR}/web"
BACKUP_STATE_DIR="${PROJECT_DIR}/deploy/backups"
LAST_COMMIT_FILE="${BACKUP_STATE_DIR}/.last_commit"
BACKUP_SCRIPT="${SCRIPT_DIR}/backup_manager.sh"

[[ -r "${SCRIPT_DIR}/_theme.sh" ]] && source "${SCRIPT_DIR}/_theme.sh"

export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0="safe.directory"
export GIT_CONFIG_VALUE_0="${PROJECT_DIR}"

mkdir -p "${BACKUP_STATE_DIR}"

MAINT_ENABLED=0
on_error() {
    local exit_code="$?"
    msg_err "Update gagal pada baris ${BASH_LINENO[0]}: ${BASH_COMMAND}"
    if [[ "${MAINT_ENABLED}" == "1" && -f "${WEB_DIR}/artisan" ]]; then
        (cd "${WEB_DIR}" && php artisan up >/dev/null 2>&1 || true)
    fi
    msg_warn "Jika diperlukan, jalankan 'app rollback' untuk kembali ke commit sebelumnya."
    exit "${exit_code}"
}
trap on_error ERR

detect_php_fpm_service() {
    local svc
    for svc in php8.4-fpm php8.3-fpm php8.2-fpm php-fpm; do
        if systemctl list-unit-files "${svc}.service" --no-legend 2>/dev/null | grep -q "${svc}"; then
            echo "${svc}"
            return
        fi
    done
    echo ""
}

default_branch() {
    local b
    b="$(git -C "${PROJECT_DIR}" symbolic-ref --quiet --short HEAD 2>/dev/null || echo 'main')"
    printf '%s' "${b}"
}

preserve_env() {
    local ts="$1"
    local pdir="${BACKUP_STATE_DIR}/preserve_${ts}"
    mkdir -p "${pdir}"
    if [[ -f "${WEB_DIR}/.env" ]]; then
        cp -a "${WEB_DIR}/.env" "${pdir}/web.env"
    fi
    printf '%s' "${pdir}"
}

restore_env() {
    local pdir="$1"
    if [[ -n "${pdir}" && -f "${pdir}/web.env" && ! -f "${WEB_DIR}/.env" ]]; then
        cp -a "${pdir}/web.env" "${WEB_DIR}/.env"
    fi
}

fix_permissions() {
    if [[ ! -d "${WEB_DIR}" ]]; then return; fi
    mkdir -p "${WEB_DIR}/storage/framework/views" \
             "${WEB_DIR}/storage/framework/cache" \
             "${WEB_DIR}/storage/framework/sessions" \
             "${WEB_DIR}/storage/logs" \
             "${WEB_DIR}/storage/app/public/meter-photos" \
             "${WEB_DIR}/bootstrap/cache"
    touch "${WEB_DIR}/storage/logs/laravel.log"
    if id -u www-data >/dev/null 2>&1; then
        chown -R www-data:www-data "${WEB_DIR}/storage" "${WEB_DIR}/bootstrap/cache"
    fi
    chmod -R 775 "${WEB_DIR}/storage" "${WEB_DIR}/bootstrap/cache"
    chmod 664 "${WEB_DIR}/storage/logs/laravel.log" || true
}

rebuild_and_optimize() {
    local old_commit="${1:-}"
    local new_commit="${2:-}"
    local force_deps="${3:-0}"

    if [[ ! -f "${WEB_DIR}/artisan" ]]; then
        msg_warn "Project Laravel belum ada di ${WEB_DIR}."
        return
    fi

    cd "${WEB_DIR}"

    # 1. Composer install bila composer.lock berubah atau vendor belum ada
    local need_composer=0
    if [[ ! -d "${WEB_DIR}/vendor" || "${force_deps}" == "1" ]]; then
        need_composer=1
    elif [[ -n "${old_commit}" && -n "${new_commit}" ]]; then
        if git -C "${PROJECT_DIR}" diff --name-only "${old_commit}" "${new_commit}" | grep -qE '^web/composer\.(json|lock)$'; then
            need_composer=1
        fi
    fi

    if [[ "${need_composer}" == "1" ]] && command -v composer >/dev/null 2>&1; then
        msg_info "Menjalankan composer install (--no-dev --optimize-autoloader)..."
        COMPOSER_ALLOW_SUPERUSER=1 composer install --no-dev --optimize-autoloader --no-interaction --prefer-dist
    fi

    # 2. Vite asset build bila package.json/resources berubah atau public/build belum ada
    local need_npm=0
    if [[ -f "${WEB_DIR}/package.json" ]]; then
        if [[ ! -d "${WEB_DIR}/public/build" || "${force_deps}" == "1" ]]; then
            need_npm=1
        elif [[ -n "${old_commit}" && -n "${new_commit}" ]]; then
            if git -C "${PROJECT_DIR}" diff --name-only "${old_commit}" "${new_commit}" | grep -qE '^web/(package(-lock)?\.json|vite\.config\.js|resources/(css|js)/)'; then
                need_npm=1
            fi
        fi
    fi

    if [[ "${need_npm}" == "1" ]] && command -v npm >/dev/null 2>&1; then
        msg_info "Membangun asset frontend (npm ci && npm run build)..."
        if [[ -f "${WEB_DIR}/package-lock.json" ]]; then
            npm ci --no-audit --no-fund
        else
            npm install --no-audit --no-fund
        fi
        npm run build
    fi

    # 3. Migrasi DB, storage link, & cache refresh
    msg_info "Menjalankan migrasi database & optimasi cache Laravel..."
    php artisan migrate --force
    if [[ ! -L "${WEB_DIR}/public/storage" ]]; then
        php artisan storage:link || true
    fi
    php artisan optimize:clear
    php artisan config:cache
    php artisan route:cache
    php artisan view:cache

    fix_permissions

    # 4. Reload PHP-FPM & Nginx secara graceful
    local fpm_svc
    fpm_svc="$(detect_php_fpm_service)"
    if [[ -n "${fpm_svc}" ]]; then
        systemctl reload "${fpm_svc}" 2>/dev/null || systemctl restart "${fpm_svc}" 2>/dev/null || true
    fi
    if systemctl is-active --quiet nginx 2>/dev/null; then
        nginx -t >/dev/null 2>&1 && systemctl reload nginx 2>/dev/null || true
    fi
    if systemctl is-active --quiet cater-kpspams-queue 2>/dev/null; then
        systemctl restart cater-kpspams-queue 2>/dev/null || true
    fi
}

run_health_check() {
    local domain=""
    if [[ -f "${WEB_DIR}/.env" ]]; then
        domain="$(grep -E '^APP_URL=' "${WEB_DIR}/.env" | head -n1 | cut -d'=' -f2- | tr -d '"'\''\r ' | sed -E 's|^https?://||; s|/.*||')"
    fi
    local host_hdr=()
    [[ -n "${domain}" ]] && host_hdr=(-H "Host: ${domain}")

    if curl -fsSk --max-time 5 "${host_hdr[@]}" "https://127.0.0.1/api/v1/health" >/dev/null 2>&1; then
        msg_ok "Health check HTTPS lulus (https://${domain:-127.0.0.1}/api/v1/health -> HTTP 200 OK)"
    elif curl -fsSLk --max-time 5 "${host_hdr[@]}" "http://127.0.0.1/api/v1/health" >/dev/null 2>&1; then
        msg_ok "Health check HTTP lulus (http://${domain:-127.0.0.1}/api/v1/health -> HTTP 200 OK)"
    elif curl -fsSLk --max-time 5 "${host_hdr[@]}" "http://127.0.0.1/up" >/dev/null 2>&1; then
        msg_ok "Health check lulus (/up -> HTTP 200 OK)"
    else
        msg_warn "Health check lokal belum merespons (pastikan Nginx vhost sudah aktif)."
    fi
}

cmd_check() {
    local branch
    branch="$(default_branch)"
    git -C "${PROJECT_DIR}" fetch origin "${branch}" --quiet
    local local_sha remote_sha
    local_sha="$(git -C "${PROJECT_DIR}" rev-parse --short HEAD)"
    remote_sha="$(git -C "${PROJECT_DIR}" rev-parse --short "origin/${branch}")"

    thm_section "CEK UPDATE GITHUB (${branch})"
    thm_info_row "Commit Lokal" "${local_sha}"
    thm_info_row "Commit Remote" "${remote_sha}"
    if [[ "${local_sha}" == "${remote_sha}" ]]; then
        msg_ok "Aplikasi sudah berada di versi terbaru."
    else
        msg_warn "Tersedia pembaruan baru! Jalankan 'app update' untuk memperbarui."
        git -C "${PROJECT_DIR}" log --oneline "${local_sha}..origin/${branch}" | sed 's/^/   - /'
    fi
}

cmd_update() {
    local force_deps=0
    [[ "${1:-}" == "--force" ]] && force_deps=1

    local branch ts old_commit new_commit pdir
    branch="$(default_branch)"
    ts="$(date +'%Y%m%d_%H%M%S')"
    old_commit="$(git -C "${PROJECT_DIR}" rev-parse HEAD)"

    thm_title "UPDATE KP-SPAMS TIRTA TAMA (GITHUB -> VPS)"
    msg_info "Branch aktif : ${branch}"
    msg_info "Commit awal  : ${old_commit:0:7}"

    # 1. Backup .env & DB sebelum update
    pdir="$(preserve_env "${ts}")"
    if [[ -x "${BACKUP_SCRIPT}" ]]; then
        bash "${BACKUP_SCRIPT}" backup || msg_warn "Backup pre-update dilewati."
    fi

    # 2. Simpan commit lama untuk rollback
    echo "${old_commit}" > "${LAST_COMMIT_FILE}"

    # 3. Stash perubahan lokal tidak sengaja jika ada
    if ! git -C "${PROJECT_DIR}" diff --quiet || ! git -C "${PROJECT_DIR}" diff --cached --quiet; then
        local patch_file="${BACKUP_STATE_DIR}/local_changes_${ts}.patch"
        git -C "${PROJECT_DIR}" diff > "${patch_file}" || true
        git -C "${PROJECT_DIR}" stash push -m "app-auto-update-${ts}" >/dev/null || true
        msg_warn "Perubahan lokal diamankan ke stash & ${patch_file}"
    fi

    # 4. Mode Maintenance
    if [[ -f "${WEB_DIR}/artisan" ]]; then
        (cd "${WEB_DIR}" && php artisan down --retry=15 --refresh=5 >/dev/null 2>&1 || true)
        MAINT_ENABLED=1
    fi

    # 5. Pull dari GitHub
    msg_info "Mengambil kode terbaru dari GitHub (origin/${branch})..."
    git -C "${PROJECT_DIR}" fetch origin "${branch}"
    git -C "${PROJECT_DIR}" pull --ff-only origin "${branch}"
    new_commit="$(git -C "${PROJECT_DIR}" rev-parse HEAD)"

    restore_env "${pdir}"

    # Pastikan skrip deploy tetap executable
    chmod +x "${PROJECT_DIR}/deploy/"*.sh "${PROJECT_DIR}/deploy/app" 2>/dev/null || true

    # 6. Rebuild & optimize Laravel
    rebuild_and_optimize "${old_commit}" "${new_commit}" "${force_deps}"

    # 7. Keluar dari Mode Maintenance
    if [[ -f "${WEB_DIR}/artisan" ]]; then
        (cd "${WEB_DIR}" && php artisan up >/dev/null 2>&1 || true)
        MAINT_ENABLED=0
    fi

    run_health_check
    thm_line
    msg_ok "Update selesai! Commit aktif: ${new_commit:0:7} ($(date +'%Y-%m-%d %H:%M:%S'))"
}

cmd_rollback() {
    if [[ ! -f "${LAST_COMMIT_FILE}" ]]; then
        msg_err "Tidak ada data commit sebelumnya untuk rollback."
        exit 1
    fi
    local target_sha
    target_sha="$(tr -d ' \t\r\n' < "${LAST_COMMIT_FILE}")"
    if [[ -z "${target_sha}" ]]; then
        msg_err "File .last_commit kosong."
        exit 1
    fi

    thm_title "ROLLBACK KP-SPAMS TIRTA TAMA"
    msg_warn "Mengembalikan kode ke commit: ${target_sha:0:7}"

    if [[ -f "${WEB_DIR}/artisan" ]]; then
        (cd "${WEB_DIR}" && php artisan down --retry=15 >/dev/null 2>&1 || true)
        MAINT_ENABLED=1
    fi

    git -C "${PROJECT_DIR}" reset --hard "${target_sha}"
    rebuild_and_optimize "" "${target_sha}" 1

    if [[ -f "${WEB_DIR}/artisan" ]]; then
        (cd "${WEB_DIR}" && php artisan up >/dev/null 2>&1 || true)
        MAINT_ENABLED=0
    fi

    run_health_check
    msg_ok "Rollback ke ${target_sha:0:7} berhasil!"
}

case "${1:-update}" in
    update)   cmd_update "${2:-}" ;;
    check)    cmd_check ;;
    rollback) cmd_rollback ;;
    *)
        echo "Usage: update_manager.sh {update [--force]|check|rollback}"
        exit 1
        ;;
esac
