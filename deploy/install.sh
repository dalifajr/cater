#!/usr/bin/env bash
# ==============================================================================
# KP-SPAMS Tirta Tama — Universal VPS Installer (Ubuntu 24.04 ARM64 & x86_64)
# Menggabungkan gaya TUI vpnxray-main + sticky progress bar website_installer.sh
# Mendukung Domain Website + Copy-Paste Cloudflare Origin Cert & Let's Encrypt
# ==============================================================================
set -Eeuo pipefail

REPO_URL="${REPO_URL:-https://github.com/dalifajr/cater-kpspams.git}"
REPO_BRANCH="${REPO_BRANCH:-main}"
INSTALL_DIR="${INSTALL_DIR:-/var/www/cater-kpspams}"
WEB_DIR="${INSTALL_DIR}/web"
NGINX_SITE="/etc/nginx/sites-available/cater-kpspams"
NGINX_LINK="/etc/nginx/sites-enabled/cater-kpspams"
CF_SSL_DIR="/etc/ssl/cater-kpspams"
CF_ORIGIN_CERT="${CF_SSL_DIR}/origin.crt"
CF_ORIGIN_KEY="${CF_SSL_DIR}/origin.key"

TMP_CF_CRT=""
TMP_CF_KEY=""

# ── Terminal Sticky Progress Bar (adaptasi ops/website_installer.sh) ──
PROGRESS_ENABLED=0
TOTAL_STEPS=14
CURRENT_STEP=0
LAST_PROGRESS_TEXT="Menyiapkan instalasi..."

cleanup_temp_certs() {
    [[ -n "${TMP_CF_CRT}" && -f "${TMP_CF_CRT}" ]] && rm -f "${TMP_CF_CRT}" || true
    [[ -n "${TMP_CF_KEY}" && -f "${TMP_CF_KEY}" ]] && rm -f "${TMP_CF_KEY}" || true
}

restore_terminal() {
    cleanup_temp_certs
    if [[ "${PROGRESS_ENABLED}" == "1" ]]; then
        printf "\033[r"
        local lines
        lines=$(tput lines 2>/dev/null || echo 24)
        printf "\033[%d;1H\033[K" "$lines"
        printf "\033[?25h"
        PROGRESS_ENABLED=0
    fi
}

handle_winch() {
    if [[ "${PROGRESS_ENABLED}" == "1" ]]; then
        local lines
        lines=$(tput lines 2>/dev/null || echo 24)
        local scroll_lines=$((lines - 2))
        [[ $scroll_lines -lt 5 ]] && scroll_lines=5
        printf "\033[1;%dr" "$scroll_lines"
        update_progress "${LAST_PROGRESS_TEXT}"
    fi
}

init_progress() {
    if [[ ! -t 1 ]]; then return; fi
    PROGRESS_ENABLED=1
    CURRENT_STEP=0
    trap 'restore_terminal; exit 1' INT TERM
    trap 'restore_terminal' EXIT
    trap 'handle_winch' WINCH
    printf "\033[?25l"
    handle_winch
    printf "\033[2J\033[1;1H"
}

update_progress() {
    local text="$1"
    LAST_PROGRESS_TEXT="${text}"
    if [[ "${PROGRESS_ENABLED}" != "1" ]]; then return; fi
    local lines cols prog_line percent prefix bar_len filled empty bar=""
    lines=$(tput lines 2>/dev/null || echo 24)
    cols=$(tput cols 2>/dev/null || echo 80)
    prog_line=$((lines - 1))
    percent=$((CURRENT_STEP * 100 / TOTAL_STEPS))
    [[ $percent -gt 100 ]] && percent=100
    prefix="Progress: [${percent}%] "
    bar_len=$((cols - ${#prefix} - ${#text} - 4))
    [[ $bar_len -lt 10 ]] && bar_len=10
    filled=$((percent * bar_len / 100))
    empty=$((bar_len - filled))
    for ((i = 0; i < filled; i++)); do bar+="#"; done
    for ((i = 0; i < empty; i++)); do bar+="-"; done
    printf "\0337\033[%d;1H\033[K\033[44;97m %s[%s] %s \033[0m\0338" "$prog_line" "$prefix" "$bar" "$text"
}

log_step() {
    CURRENT_STEP=$((CURRENT_STEP + 1))
    echo -e "\n\033[1;36m[${CURRENT_STEP}/${TOTAL_STEPS}]\033[0m \033[1;32m$*\033[0m"
    update_progress "$*"
}

normalize_domain() {
    local raw="${1:-}"
    raw="$(printf '%s' "${raw}" | tr -d '\r\n ' | sed -E 's|^https?://||I; s|/.*$||; s|:$||')"
    printf '%s' "${raw}"
}

read_pem_paste() {
    local label="$1"
    local out_file="$2"
    local end_marker="$3"
    local tty_dev="${4:-/dev/tty}"

    : > "${out_file}"
    echo ""
    echo -e "\033[1;36m=== ${label} ===\033[0m"
    echo -e "Tempel (paste) seluruh blok PEM dari Cloudflare (mulai \033[1;33m-----BEGIN ...\033[0m sampai \033[1;33m${end_marker}\033[0m)."
    echo -e "Input akan \033[1;32motomatis selesai\033[0m begitu baris \033[1;33m${end_marker}\033[0m terbaca (ketik \033[1;31mBATAL\033[0m untuk membatalkan):"

    local line clean started=0
    while IFS= read -r line; do
        clean="${line%$'\r'}"
        if [[ "${clean}" == "BATAL" || "${clean}" == "batal" ]]; then
            rm -f "${out_file}"
            return 2
        fi
        if [[ "${started}" == "0" ]]; then
            if [[ "${clean}" == *"-----BEGIN "* ]]; then
                started=1
                printf '%s\n' "${clean}" >> "${out_file}"
            fi
            continue
        fi
        printf '%s\n' "${clean}" >> "${out_file}"
        if [[ "${clean}" == *"${end_marker}"* || ("${clean}" == *"-----END "*"PRIVATE KEY-----"* && "${end_marker}" == *"PRIVATE KEY-----"*) ]]; then
            break
        fi
    done < "${tty_dev}"

    [[ -s "${out_file}" ]]
}

validate_pem_pair() {
    local crt_file="$1"
    local key_file="$2"

    if ! openssl x509 -in "${crt_file}" -noout >/dev/null 2>&1; then
        echo -e "\033[1;31m[ERROR]\033[0m Format Origin Certificate tidak valid (gagal diverifikasi OpenSSL)." >&2
        return 1
    fi
    if ! openssl pkey -in "${key_file}" -noout >/dev/null 2>&1; then
        echo -e "\033[1;31m[ERROR]\033[0m Format Private Key tidak valid (gagal diverifikasi OpenSSL)." >&2
        return 1
    fi

    local cert_pub key_pub
    cert_pub="$(openssl x509 -in "${crt_file}" -pubkey -noout 2>/dev/null | openssl sha256 2>/dev/null || true)"
    key_pub="$(openssl pkey -in "${key_file}" -pubout 2>/dev/null | openssl sha256 2>/dev/null || true)"
    if [[ -z "${cert_pub}" || "${cert_pub}" != "${key_pub}" ]]; then
        echo -e "\033[1;31m[ERROR]\033[0m Private Key TIDAK COCOK dengan Origin Certificate!" >&2
        return 1
    fi
    return 0
}

trap 'cleanup_temp_certs' EXIT

if [[ "${EUID}" -ne 0 ]]; then
    echo "ERROR: Jalankan installer ini sebagai root (sudo bash install.sh)." >&2
    exit 1
fi

# ── Deteksi Arsitektur CPU (ARM64 & x86_64) ──
RAW_ARCH="$(uname -m)"
case "${RAW_ARCH}" in
    aarch64|arm64) ARCH_LABEL="arm64 (aarch64)" ;;
    x86_64|amd64)  ARCH_LABEL="x86_64 (amd64)" ;;
    *)
        echo "ERROR: Arsitektur tidak didukung (${RAW_ARCH}). Hanya mendukung ARM64 dan x86_64." >&2
        exit 1
        ;;
esac

OS_NAME="$(awk -F= '/^PRETTY_NAME=/{gsub(/"/,"",$2);print $2}' /etc/os-release 2>/dev/null || echo 'Ubuntu/Debian')"

clear || true
echo -e "\033[38;5;39m+============================================================+\033[0m"
echo -e "\033[38;5;39m|\033[0m \033[1;97m  KP-SPAMS TIRTA TAMA — UNIVERSAL VPS INSTALLER            \033[38;5;39m|\033[0m"
echo -e "\033[38;5;39m+============================================================+\033[0m"
echo -e "  OS Target    : \033[1;37m${OS_NAME}\033[0m"
echo -e "  Arsitektur   : \033[1;32m${ARCH_LABEL}\033[0m"
echo -e "  Repository   : \033[1;36m${REPO_URL}\033[0m"
echo -e "  Install Dir  : \033[1;37m${INSTALL_DIR}\033[0m"
echo -e "\033[38;5;39m+============================================================+\033[0m"
echo ""

SERVER_IP="$(curl -fsS --max-time 4 https://ipinfo.io/ip 2>/dev/null || hostname -I | awk '{print $1}')"

INPUT_DOMAIN=""
SSL_MODE="${SSL_MODE:-}"
INPUT_EMAIL=""
INPUT_MIDTRANS_SERVER=""
INPUT_MIDTRANS_CLIENT=""

# Gunakan /dev/tty agar prompt tetap interaktif walaupun dijalankan lewat `curl ... | sudo bash`
HAS_TTY=0
if [[ -z "${NONINTERACTIVE:-}" && -r /dev/tty && -w /dev/tty ]]; then
    HAS_TTY=1
fi

if [[ "${HAS_TTY}" == "1" ]]; then
    echo -e "\033[1;36m:: KONFIGURASI DOMAIN & SSL WEBPANEL\033[0m"
    while true; do
        read -rp "Masukkan Domain Website (contoh: tirtatama.domain.id, Enter untuk IP ${SERVER_IP}): " RAW_DOMAIN < /dev/tty
        INPUT_DOMAIN="$(normalize_domain "${RAW_DOMAIN}")"
        if [[ -z "${INPUT_DOMAIN}" ]]; then
            echo -e "  \033[1;33m[INFO]\033[0m Domain dikosongkan -> sementara memakai IP ${SERVER_IP} (HTTP)."
            SSL_MODE="http"
            break
        elif [[ "${INPUT_DOMAIN}" =~ ^[A-Za-z0-9.-]+$ && "${INPUT_DOMAIN}" != *".."* ]]; then
            echo -e "  \033[1;32m[OK]\033[0m Domain target: \033[1;37m${INPUT_DOMAIN}\033[0m"
            break
        else
            echo -e "  \033[1;31m[ERROR]\033[0m Format domain tidak valid. Masukkan domain bersih tanpa spasi."
        fi
    done

    if [[ -n "${INPUT_DOMAIN}" ]]; then
        echo ""
        echo -e "\033[1;36mPilih Metode SSL HTTPS untuk ${INPUT_DOMAIN}:\033[0m"
        echo -e "  \033[1;32m[1]\033[0m Cloudflare Origin Certificate (Copy-Paste Cert & Private Key) — \033[1;33mCloudflare Full (Strict)\033[0m"
        echo -e "  \033[1;36m[2]\033[0m Let's Encrypt Otomatis (Certbot Nginx) — DNS-Only tanpa Proxy Cloudflare"
        echo -e "  \033[1;37m[3]\033[0m HTTP dulu tanpa SSL (bisa pasang SSL kapan saja lewat 'app fixcert')"
        read -rp "Pilihan SSL [1/2/3] (default 1): " SSL_CHOICE < /dev/tty
        SSL_CHOICE="${SSL_CHOICE:-1}"

        case "${SSL_CHOICE}" in
            1)
                SSL_MODE="cloudflare_origin"
                TMP_CF_CRT="$(mktemp /tmp/cater_cf_origin_crt.XXXXXX)"
                TMP_CF_KEY="$(mktemp /tmp/cater_cf_origin_key.XXXXXX)"
                chmod 600 "${TMP_CF_CRT}" "${TMP_CF_KEY}"

                while true; do
                    rc=0
                    read_pem_paste "PASTE CLOUDFLARE ORIGIN CERTIFICATE (.pem/.crt)" "${TMP_CF_CRT}" "-----END CERTIFICATE-----" "/dev/tty" || rc=$?
                    if [[ "${rc}" -eq 2 ]]; then
                        echo -e "\033[1;33m[INFO]\033[0m Paste Cloudflare Origin dibatalkan -> lanjut mode HTTP dulu."
                        SSL_MODE="http"
                        break
                    elif [[ "${rc}" -ne 0 ]]; then
                        echo -e "\033[1;31m[ERROR]\033[0m Origin Certificate kosong. Silakan coba lagi."
                        continue
                    fi

                    rc=0
                    read_pem_paste "PASTE CLOUDFLARE PRIVATE KEY (.key)" "${TMP_CF_KEY}" "PRIVATE KEY-----" "/dev/tty" || rc=$?
                    if [[ "${rc}" -eq 2 ]]; then
                        echo -e "\033[1;33m[INFO]\033[0m Paste Cloudflare Origin dibatalkan -> lanjut mode HTTP dulu."
                        SSL_MODE="http"
                        break
                    elif [[ "${rc}" -ne 0 ]]; then
                        echo -e "\033[1;31m[ERROR]\033[0m Private Key kosong. Silakan coba lagi."
                        continue
                    fi

                    if validate_pem_pair "${TMP_CF_CRT}" "${TMP_CF_KEY}"; then
                        exp_date="$(openssl x509 -in "${TMP_CF_CRT}" -enddate -noout 2>/dev/null | cut -d= -f2- || echo '-')"
                        echo -e "\033[1;32m[OK]\033[0m Cloudflare Origin Certificate & Private Key COCOK & VALID (berlaku s.d. ${exp_date})."
                        break
                    fi

                    read -rp "Coba tempel ulang sertifikat Cloudflare? (Y/n): " retry_cf < /dev/tty
                    if [[ "${retry_cf,,}" == "n" ]]; then
                        SSL_MODE="http"
                        break
                    fi
                done
                ;;
            2)
                SSL_MODE="letsencrypt"
                read -rp "Email untuk SSL Let's Encrypt: " INPUT_EMAIL < /dev/tty
                if [[ -z "${INPUT_EMAIL}" ]]; then
                    echo -e "  \033[1;33m[WARN]\033[0m Email kosong -> sementara memakai HTTP, jalankan 'app fixcert' nanti."
                    SSL_MODE="http"
                fi
                ;;
            *)
                SSL_MODE="http"
                ;;
        esac
    fi

    echo ""
    echo -e "\033[1;36m:: KONFIGURASI PAYMENT GATEWAY (OPSIONAL)\033[0m"
    read -rp "Midtrans Sandbox Server Key (Enter untuk lewati): " INPUT_MIDTRANS_SERVER < /dev/tty
    read -rp "Midtrans Sandbox Client Key (Enter untuk lewati): " INPUT_MIDTRANS_CLIENT < /dev/tty
else
    INPUT_DOMAIN="$(normalize_domain "${APP_DOMAIN:-}")"
    INPUT_EMAIL="${SSL_EMAIL:-}"
    INPUT_MIDTRANS_SERVER="${MIDTRANS_SERVER_KEY:-}"
    INPUT_MIDTRANS_CLIENT="${MIDTRANS_CLIENT_KEY:-}"
    if [[ -n "${CF_ORIGIN_CERT_FILE:-}" && -n "${CF_ORIGIN_KEY_FILE:-}" && -f "${CF_ORIGIN_CERT_FILE}" && -f "${CF_ORIGIN_KEY_FILE}" ]]; then
        SSL_MODE="cloudflare_origin"
        TMP_CF_CRT="$(mktemp /tmp/cater_cf_origin_crt.XXXXXX)"
        TMP_CF_KEY="$(mktemp /tmp/cater_cf_origin_key.XXXXXX)"
        chmod 600 "${TMP_CF_CRT}" "${TMP_CF_KEY}"
        tr -d '\r' < "${CF_ORIGIN_CERT_FILE}" > "${TMP_CF_CRT}"
        tr -d '\r' < "${CF_ORIGIN_KEY_FILE}" > "${TMP_CF_KEY}"
        validate_pem_pair "${TMP_CF_CRT}" "${TMP_CF_KEY}"
    elif [[ -n "${INPUT_DOMAIN}" && -n "${INPUT_EMAIL}" ]]; then
        SSL_MODE="letsencrypt"
    else
        SSL_MODE="http"
    fi
fi

APP_DOMAIN="${INPUT_DOMAIN:-${SERVER_IP}}"
APP_SCHEME="http"
if [[ "${SSL_MODE}" == "cloudflare_origin" || "${SSL_MODE}" == "letsencrypt" ]]; then
    APP_SCHEME="https"
fi

init_progress

# 1. Update apt & paket dasar
log_step "Memperbarui repositori APT & menginstal paket dasar (${ARCH_LABEL})..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq software-properties-common ca-certificates curl gnupg lsb-release git unzip jq acl ufw openssl

# 2. Timezone WIB
log_step "Menyetel zona waktu server ke Asia/Jakarta (WIB)..."
timedatectl set-timezone Asia/Jakarta 2>/dev/null || ln -sf /usr/share/zoneinfo/Asia/Jakarta /etc/localtime

# 3. Install PHP 8.3/8.4-FPM & ekstensi wajib
log_step "Menginstal PHP-FPM & seluruh ekstensi Laravel/DomPDF/PhpSpreadsheet..."
LC_ALL=C.UTF-8 add-apt-repository -y ppa:ondrej/php >/dev/null 2>&1 || true
apt-get update -qq

PHP_VER=""
for v in 8.3 8.4 8.2; do
    if apt-cache show "php${v}-fpm" >/dev/null 2>&1; then
        PHP_VER="${v}"
        break
    fi
done

if [[ -n "${PHP_VER}" ]]; then
    apt-get install -y -qq \
        "php${PHP_VER}-fpm" "php${PHP_VER}-cli" "php${PHP_VER}-common" \
        "php${PHP_VER}-mysql" "php${PHP_VER}-sqlite3" "php${PHP_VER}-xml" \
        "php${PHP_VER}-mbstring" "php${PHP_VER}-curl" "php${PHP_VER}-zip" \
        "php${PHP_VER}-gd" "php${PHP_VER}-bcmath" "php${PHP_VER}-intl"
    PHP_FPM_SVC="php${PHP_VER}-fpm"
    PHP_FPM_SOCK="/run/php/php${PHP_VER}-fpm.sock"
else
    apt-get install -y -qq \
        php-fpm php-cli php-mysql php-sqlite3 php-xml php-mbstring \
        php-curl php-zip php-gd php-bcmath php-intl
    PHP_VER="$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')"
    PHP_FPM_SVC="php${PHP_VER}-fpm"
    PHP_FPM_SOCK="/run/php/php${PHP_VER}-fpm.sock"
fi

# 4. Install Composer
log_step "Menginstal Composer..."
if ! command -v composer >/dev/null 2>&1; then
    curl -fsSL https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer
fi

# 5. Install Node.js 22 LTS (Multi-Arch ARM64 & x86_64 otomatis via NodeSource)
log_step "Menginstal Node.js 22 LTS (${ARCH_LABEL})..."
if ! command -v node >/dev/null 2>&1 || [[ "$(node -v | sed 's/v//' | cut -d. -f1)" -lt 20 ]]; then
    curl -fsSL https://deb.nodesource.com/setup_22.x | bash - >/dev/null 2>&1
    apt-get install -y -qq nodejs
fi

# 6. Install Nginx, MySQL 8.0, Certbot, Supervisor
log_step "Menginstal Nginx, MySQL 8.0 Server, Certbot, & Supervisor..."
apt-get install -y -qq nginx mysql-server certbot python3-certbot-nginx supervisor
systemctl enable --now mysql nginx "${PHP_FPM_SVC}" supervisor

# 7. Setup Database MySQL
log_step "Menyiapkan database MySQL (tirta_tama) & kredensial aman..."
DB_NAME="tirta_tama"
DB_USER="tirtatama_app"
DB_PASS="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 24)"

mysql -u root <<SQL
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'127.0.0.1' IDENTIFIED BY '${DB_PASS}';
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
ALTER USER '${DB_USER}'@'127.0.0.1' IDENTIFIED BY '${DB_PASS}';
ALTER USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'127.0.0.1';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
SQL

# 8. Clone / Update Repository Monorepo
log_step "Mengunduh source code dari ${REPO_URL}..."
mkdir -p "$(dirname "${INSTALL_DIR}")"
if [[ -d "${INSTALL_DIR}/.git" ]]; then
    git config --global --add safe.directory "${INSTALL_DIR}" || true
    git -C "${INSTALL_DIR}" fetch origin "${REPO_BRANCH}"
    git -C "${INSTALL_DIR}" checkout "${REPO_BRANCH}"
    git -C "${INSTALL_DIR}" pull --ff-only origin "${REPO_BRANCH}"
else
    rm -rf "${INSTALL_DIR}"
    git clone -b "${REPO_BRANCH}" "${REPO_URL}" "${INSTALL_DIR}"
    git config --global --add safe.directory "${INSTALL_DIR}" || true
fi

# 9. Konfigurasi web/.env
log_step "Menyiapkan konfigurasi produksi web/.env..."
cd "${WEB_DIR}"
if [[ ! -f .env ]]; then
    cp .env.example .env
fi

set_env() {
    local k="$1" v="$2"
    local esc="${v//|/\\|}"
    esc="${esc//&/\\&}"
    if grep -q "^${k}=" .env; then
        sed -i "s|^${k}=.*|${k}=${esc}|" .env
    else
        printf '%s=%s\n' "${k}" "${v}" >> .env
    fi
}

set_env APP_NAME '"KP-SPAMS Tirta Tama"'
set_env APP_ENV production
set_env APP_DEBUG false
set_env APP_TIMEZONE Asia/Jakarta
set_env APP_LOCALE id
set_env APP_URL "${APP_SCHEME}://${APP_DOMAIN}"
set_env DB_CONNECTION mysql
set_env DB_HOST 127.0.0.1
set_env DB_PORT 3306
set_env DB_DATABASE "${DB_NAME}"
set_env DB_USERNAME "${DB_USER}"
set_env DB_PASSWORD "${DB_PASS}"
if [[ -n "${INPUT_MIDTRANS_SERVER}" ]]; then
    set_env MIDTRANS_SERVER_KEY "${INPUT_MIDTRANS_SERVER}"
fi
if [[ -n "${INPUT_MIDTRANS_CLIENT}" ]]; then
    set_env MIDTRANS_CLIENT_KEY "${INPUT_MIDTRANS_CLIENT}"
fi
set_env MIDTRANS_IS_PRODUCTION false

# 10. Install PHP & Frontend Dependencies + Build
log_step "Menginstal dependensi PHP (Composer) & membangun asset frontend (Vite)..."
COMPOSER_ALLOW_SUPERUSER=1 composer install --no-dev --optimize-autoloader --no-interaction --prefer-dist
if [[ -f package.json ]]; then
    if [[ -f package-lock.json ]]; then
        npm ci --no-audit --no-fund
    else
        npm install --no-audit --no-fund
    fi
    npm run build
fi

# 11. Generate key, migrasi, seed awal idempoten, storage link, permissions
log_step "Menjalankan php artisan key:generate, migrate, seed awal, & optimasi cache..."
if ! grep -q '^APP_KEY=base64:' .env; then
    php artisan key:generate --force
fi
php artisan migrate --force
php artisan db:seed --force || true
php artisan storage:link || true
php artisan optimize:clear
php artisan config:cache
php artisan route:cache
php artisan view:cache

mkdir -p storage/app/public/meter-photos public/downloads storage/logs
touch storage/logs/laravel.log
chown -R www-data:www-data "${WEB_DIR}/storage" "${WEB_DIR}/bootstrap/cache" "${WEB_DIR}/public/downloads"
chmod -R 775 "${WEB_DIR}/storage" "${WEB_DIR}/bootstrap/cache"

# 12 & 13. Konfigurasi Nginx + SSL (Cloudflare Origin / Let's Encrypt / HTTP)
source "${INSTALL_DIR}/deploy/ssl_helper.sh"

log_step "Mengonfigurasi Nginx virtual host (${APP_DOMAIN})..."
if [[ "${SSL_MODE}" == "cloudflare_origin" && -s "${TMP_CF_CRT}" && -s "${TMP_CF_KEY}" ]]; then
    install_cloudflare_origin_files "${TMP_CF_CRT}" "${TMP_CF_KEY}"
    write_nginx_vhost "${APP_DOMAIN}" "${WEB_DIR}" "${PHP_FPM_SOCK}" "cloudflare_origin" "${CF_ORIGIN_CERT}" "${CF_ORIGIN_KEY}"
else
    write_nginx_vhost "${APP_DOMAIN}" "${WEB_DIR}" "${PHP_FPM_SOCK}" "http"
fi

log_step "Memverifikasi sertifikat SSL HTTPS (${SSL_MODE})..."
if [[ "${SSL_MODE}" == "cloudflare_origin" ]]; then
    echo "  [OK] Cloudflare Origin Certificate terpasang di ${CF_ORIGIN_CERT} (set Cloudflare SSL/TLS -> Full Strict)."
elif [[ "${SSL_MODE}" == "letsencrypt" && -n "${INPUT_DOMAIN}" && -n "${INPUT_EMAIL}" ]]; then
    if ! certbot --nginx -d "${INPUT_DOMAIN}" --non-interactive --agree-tos -m "${INPUT_EMAIL}" --redirect; then
        echo "[WARN] Certbot belum bisa menerbitkan SSL (pastikan DNS A record sudah mengarah ke ${SERVER_IP} & proxy Cloudflare dimatikan sementara). Jalankan 'app fixcert' nanti."
        set_env APP_URL "http://${APP_DOMAIN}"
        APP_SCHEME="http"
        php artisan config:cache >/dev/null 2>&1 || true
    fi
else
    echo "  [INFO] Mode HTTP aktif sementara. Jalankan 'app fixcert' kapan saja untuk memasang Cloudflare Origin / Let's Encrypt."
fi

# Buka port 80/443 pada UFW (jika aktif) dan iptables (penting untuk image OCI/Oracle Cloud)
if ufw status 2>/dev/null | grep -qi "Status: active"; then
    ufw allow 80/tcp >/dev/null 2>&1 || true
    ufw allow 443/tcp >/dev/null 2>&1 || true
fi
if command -v iptables >/dev/null 2>&1 && iptables -L INPUT -n 2>/dev/null | grep -qE "REJECT|DROP"; then
    iptables -C INPUT -p tcp --dport 80 -j ACCEPT 2>/dev/null || iptables -I INPUT 1 -p tcp -m state --state NEW -m tcp --dport 80 -j ACCEPT || true
    iptables -C INPUT -p tcp --dport 443 -j ACCEPT 2>/dev/null || iptables -I INPUT 1 -p tcp -m state --state NEW -m tcp --dport 443 -j ACCEPT || true
    if command -v netfilter-persistent >/dev/null 2>&1; then
        netfilter-persistent save >/dev/null 2>&1 || true
    elif [[ -d /etc/iptables ]]; then
        iptables-save > /etc/iptables/rules.v4 2>/dev/null || true
    fi
fi

# 14. Pasang CLI global `app` & systemd daily backup timer
log_step "Memasang Panel VPS CLI (/usr/local/bin/app) & timer auto-backup harian..."
chmod +x "${INSTALL_DIR}/deploy/"*.sh "${INSTALL_DIR}/deploy/app"
ln -sf "${INSTALL_DIR}/deploy/app" /usr/local/bin/app

cat > /etc/systemd/system/cater-kpspams-backup.service <<UNIT
[Unit]
Description=KP-SPAMS Tirta Tama Daily Database Backup
After=mysql.service

[Service]
Type=oneshot
ExecStart=/bin/bash ${INSTALL_DIR}/deploy/backup_manager.sh backup
UNIT

cat > /etc/systemd/system/cater-kpspams-backup.timer <<TIMER
[Unit]
Description=Run KP-SPAMS Tirta Tama Daily Backup at 02:30 WIB

[Timer]
OnCalendar=*-*-* 02:30:00
Persistent=true

[Install]
WantedBy=timers.target
TIMER

systemctl daemon-reload
systemctl enable --now cater-kpspams-backup.timer
bash "${INSTALL_DIR}/deploy/backup_manager.sh" backup || true

restore_terminal

echo ""
echo -e "\033[38;5;39m+============================================================+\033[0m"
echo -e "\033[38;5;39m|\033[0m \033[1;32m  INSTALASI KP-SPAMS TIRTA TAMA SELESAI!                   \033[38;5;39m|\033[0m"
echo -e "\033[38;5;39m+============================================================+\033[0m"
echo -e "  Arsitektur    : ${ARCH_LABEL}"
echo -e "  Mode SSL      : ${SSL_MODE}"
echo -e "  URL Webpanel  : ${APP_SCHEME}://${APP_DOMAIN}"
echo -e "  Login Internal: ${APP_SCHEME}://${APP_DOMAIN}/login"
echo -e "  API Health    : ${APP_SCHEME}://${APP_DOMAIN}/api/v1/health"
echo -e "  Database      : ${DB_NAME} (user: ${DB_USER})"
echo -e "  Akun Awal     : admin1 / bendahara / pimpinan / cater1..3"
echo -e "  Pass Default  : TirtaTama2026! (ubah via 'app reset-admin')"
if [[ "${SSL_MODE}" == "cloudflare_origin" ]]; then
echo -e "  Cloudflare    : Pastikan SSL/TLS di Cloudflare = \033[1;32mFull (strict)\033[0m"
fi
echo -e "  Panel VPS CLI : ketik \033[1;96mapp\033[0m (menu interaktif)"
echo -e "  Update Cepat  : ketik \033[1;96mapp update\033[0m"
echo -e "  Atur Domain   : ketik \033[1;96mapp fixcert\033[0m (Cloudflare Origin / Certbot)"
echo -e "\033[38;5;39m+============================================================+\033[0m"
