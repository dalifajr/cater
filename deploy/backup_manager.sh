#!/usr/bin/env bash
# ==============================================================================
# KP-SPAMS Tirta Tama — Backup & Restore Manager (MySQL + Foto Meter)
# Mendukung Ubuntu 24.04 ARM64 (aarch64) & x86_64 (amd64)
# ==============================================================================
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
WEB_DIR="${PROJECT_DIR}/web"
WEB_ENV="${WEB_DIR}/.env"
BACKUP_ROOT="${BACKUP_ROOT:-/var/backups/cater-kpspams}"
KEEP_DEFAULT="${BACKUP_KEEP_COUNT:-14}"

[[ -r "${SCRIPT_DIR}/_theme.sh" ]] && source "${SCRIPT_DIR}/_theme.sh"

mkdir -p "${BACKUP_ROOT}"

read_web_env() {
    local key="$1"
    if [[ ! -f "${WEB_ENV}" ]]; then return; fi
    local val
    val="$(grep -E "^${key}=" "${WEB_ENV}" | head -n1 | cut -d'=' -f2- || true)"
    val="${val#\"}"
    val="${val%\"}"
    val="${val#\'}"
    val="${val%\'}"
    printf '%s' "${val}"
}

do_backup() {
    local include_photos="${1:-0}"
    local ts
    ts="$(date +'%Y%m%d_%H%M%S')"
    local db_conn db_host db_port db_name db_user db_pass
    db_conn="$(read_web_env DB_CONNECTION)"
    db_host="$(read_web_env DB_HOST)"
    db_port="$(read_web_env DB_PORT)"
    db_name="$(read_web_env DB_DATABASE)"
    db_user="$(read_web_env DB_USERNAME)"
    db_pass="$(read_web_env DB_PASSWORD)"

    [[ -z "${db_conn}" ]] && db_conn="mysql"
    [[ -z "${db_host}" ]] && db_host="127.0.0.1"
    [[ -z "${db_port}" ]] && db_port="3306"

    if [[ "${db_conn}" == "mysql" && -n "${db_name}" ]]; then
        local out_sql="${BACKUP_ROOT}/db_${db_name}_${ts}.sql.gz"
        msg_info "Membuat backup MySQL (${db_name}) -> ${out_sql}"
        MYSQL_PWD="${db_pass}" mysqldump \
            --host="${db_host}" \
            --port="${db_port}" \
            --user="${db_user}" \
            --single-transaction \
            --no-tablespaces \
            --quick \
            --routines \
            --triggers \
            "${db_name}" | gzip -9 > "${out_sql}"
        chmod 600 "${out_sql}"
        msg_ok "Backup MySQL selesai: $(du -h "${out_sql}" | awk '{print $1}')"
    elif [[ "${db_conn}" == "sqlite" ]]; then
        local sqlite_path="${WEB_DIR}/database/database.sqlite"
        if [[ -f "${sqlite_path}" ]]; then
            local out_sq="${BACKUP_ROOT}/sqlite_${ts}.sqlite.gz"
            gzip -c "${sqlite_path}" > "${out_sq}"
            chmod 600 "${out_sq}"
            msg_ok "Backup SQLite selesai: ${out_sq}"
        fi
    else
        msg_warn "Konfigurasi DB belum ditemukan di ${WEB_ENV}; backup DB dilewati."
    fi

    if [[ "${include_photos}" == "1" ]]; then
        local photo_dir="${WEB_DIR}/storage/app/public/meter-photos"
        if [[ -d "${photo_dir}" && -n "$(ls -A "${photo_dir}" 2>/dev/null)" ]]; then
            local out_tar="${BACKUP_ROOT}/photos_${ts}.tar.gz"
            msg_info "Mengarsipkan foto meter -> ${out_tar}"
            tar -czf "${out_tar}" -C "${WEB_DIR}/storage/app/public" meter-photos
            chmod 600 "${out_tar}"
            msg_ok "Backup foto meter selesai: $(du -h "${out_tar}" | awk '{print $1}')"
        else
            msg_info "Belum ada foto meter untuk dibackup."
        fi
    fi

    do_prune "${KEEP_DEFAULT}" >/dev/null 2>&1 || true
}

do_list() {
    thm_section "DAFTAR BACKUP (${BACKUP_ROOT})"
    if [[ -z "$(ls -A "${BACKUP_ROOT}" 2>/dev/null)" ]]; then
        msg_warn "Belum ada file backup."
        return
    fi
    ls -lh --time-style=long-iso "${BACKUP_ROOT}" | awk 'NR>1 {printf "  %-42s %8s  %s %s\n", $8, $5, $6, $7}'
}

do_restore() {
    local target="${1:-}"
    if [[ -z "${target}" ]]; then
        target="$(ls -1t "${BACKUP_ROOT}"/db_*.sql.gz 2>/dev/null | head -n1 || true)"
    elif [[ ! -f "${target}" && -f "${BACKUP_ROOT}/${target}" ]]; then
        target="${BACKUP_ROOT}/${target}"
    fi

    if [[ -z "${target}" || ! -f "${target}" ]]; then
        msg_err "File backup tidak ditemukan. Jalankan 'app list-backups' untuk melihat daftar."
        exit 1
    fi

    local db_host db_port db_name db_user db_pass
    db_host="$(read_web_env DB_HOST)"; [[ -z "${db_host}" ]] && db_host="127.0.0.1"
    db_port="$(read_web_env DB_PORT)"; [[ -z "${db_port}" ]] && db_port="3306"
    db_name="$(read_web_env DB_DATABASE)"
    db_user="$(read_web_env DB_USERNAME)"
    db_pass="$(read_web_env DB_PASSWORD)"

    if [[ -z "${db_name}" ]]; then
        msg_err "DB_DATABASE belum diatur di ${WEB_ENV}."
        exit 1
    fi

    msg_warn "Memulihkan database '${db_name}' dari: ${target}"
    if [[ -f "${WEB_DIR}/artisan" ]]; then
        (cd "${WEB_DIR}" && php artisan down --retry=15 2>/dev/null || true)
    fi

    gzip -dc "${target}" | MYSQL_PWD="${db_pass}" mysql \
        --host="${db_host}" \
        --port="${db_port}" \
        --user="${db_user}" \
        "${db_name}"

    if [[ -f "${WEB_DIR}/artisan" ]]; then
        (cd "${WEB_DIR}" && php artisan optimize:clear >/dev/null 2>&1 || true)
        (cd "${WEB_DIR}" && php artisan up >/dev/null 2>&1 || true)
    fi
    msg_ok "Restore database selesai!"
}

do_prune() {
    local keep="${1:-${KEEP_DEFAULT}}"
    if ! [[ "${keep}" =~ ^[0-9]+$ ]]; then
        msg_err "Jumlah keep harus berupa angka."
        exit 1
    fi
    local files
    files="$(ls -1t "${BACKUP_ROOT}"/db_*.sql.gz 2>/dev/null | tail -n +"$((keep + 1))" || true)"
    if [[ -n "${files}" ]]; then
        while IFS= read -r f; do
            rm -f "${f}"
        done <<< "${files}"
        msg_ok "Backup lama dibersihkan (menyimpan ${keep} backup DB terbaru)."
    else
        msg_info "Jumlah backup masih dalam batas (${keep})."
    fi
}

case "${1:-backup}" in
    backup)        do_backup "${2:-0}" ;;
    backup-full)   do_backup 1 ;;
    list)          do_list ;;
    restore)       do_restore "${2:-}" ;;
    prune)         do_prune "${2:-${KEEP_DEFAULT}}" ;;
    *)
        echo "Usage: backup_manager.sh {backup|backup-full|list|restore [file]|prune [keep]}"
        exit 1
        ;;
esac
