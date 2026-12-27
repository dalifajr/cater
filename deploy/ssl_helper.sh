#!/usr/bin/env bash
# ==============================================================================
# KP-SPAMS Tirta Tama — Domain, Nginx, & SSL Helper (Cloudflare Origin + Certbot)
# Mendukung copy-paste PEM Origin Certificate & Private Key Cloudflare (Full Strict)
# ==============================================================================

CF_SSL_DIR="/etc/ssl/cater-kpspams"
CF_ORIGIN_CERT="${CF_SSL_DIR}/origin.crt"
CF_ORIGIN_KEY="${CF_SSL_DIR}/origin.key"
NGINX_SITE_PATH="${NGINX_SITE:-/etc/nginx/sites-available/cater-kpspams}"
NGINX_LINK_PATH="${NGINX_LINK:-/etc/nginx/sites-enabled/cater-kpspams}"

normalize_domain() {
    local raw="${1:-}"
    raw="$(printf '%s' "${raw}" | tr -d '\r\n ' | sed -E 's|^https?://||I; s|/.*$||; s|:$||')"
    printf '%s' "${raw}"
}

is_valid_domain_or_ip() {
    local d="$1"
    [[ -n "${d}" && "${d}" =~ ^[A-Za-z0-9._:-]+$ && "${d}" != *".."* ]]
}

# Baca input multi-baris PEM dari TTY (otomatis selesai saat baris -----END ...----- terdeteksi)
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
        echo "[ERROR] Format Origin Certificate tidak valid (gagal diverifikasi OpenSSL)." >&2
        return 1
    fi
    if ! openssl pkey -in "${key_file}" -noout >/dev/null 2>&1; then
        echo "[ERROR] Format Private Key tidak valid (gagal diverifikasi OpenSSL)." >&2
        return 1
    fi

    local cert_pub key_pub
    cert_pub="$(openssl x509 -in "${crt_file}" -pubkey -noout 2>/dev/null | openssl sha256 2>/dev/null || true)"
    key_pub="$(openssl pkey -in "${key_file}" -pubout 2>/dev/null | openssl sha256 2>/dev/null || true)"

    if [[ -z "${cert_pub}" || "${cert_pub}" != "${key_pub}" ]]; then
        echo "[ERROR] Private Key TIDAK COCOK dengan Origin Certificate! Pastikan keduanya berasal dari pasangan yang sama." >&2
        return 1
    fi
    return 0
}

prompt_cloudflare_origin_pem() {
    local out_crt="$1"
    local out_key="$2"
    local tty_dev="${3:-/dev/tty}"

    while true; do
        local rc=0
        read_pem_paste "PASTE CLOUDFLARE ORIGIN CERTIFICATE (.pem/.crt)" "${out_crt}" "-----END CERTIFICATE-----" "${tty_dev}" || rc=$?
        if [[ "${rc}" -eq 2 ]]; then
            return 2
        elif [[ "${rc}" -ne 0 ]]; then
            echo -e "\033[1;31m[ERROR]\033[0m Origin Certificate kosong. Silakan coba tempel ulang."
            continue
        fi

        rc=0
        read_pem_paste "PASTE CLOUDFLARE PRIVATE KEY (.key)" "${out_key}" "PRIVATE KEY-----" "${tty_dev}" || rc=$?
        if [[ "${rc}" -eq 2 ]]; then
            return 2
        elif [[ "${rc}" -ne 0 ]]; then
            echo -e "\033[1;31m[ERROR]\033[0m Private Key kosong. Silakan coba tempel ulang."
            continue
        fi

        if validate_pem_pair "${out_crt}" "${out_key}"; then
            local exp_date
            exp_date="$(openssl x509 -in "${out_crt}" -enddate -noout 2>/dev/null | cut -d= -f2- || echo '-')"
            echo -e "\033[1;32m[OK]\033[0m Sertifikat Cloudflare Origin & Private Key COCOK dan VALID (berlaku s.d. ${exp_date})."
            return 0
        fi

        echo ""
        local retry=""
        read -rp "Coba tempel ulang sertifikat Cloudflare? (Y/n): " retry < "${tty_dev}"
        if [[ "${retry,,}" == "n" ]]; then
            return 1
        fi
    done
}

install_cloudflare_origin_files() {
    local src_crt="$1"
    local src_key="$2"
    mkdir -p "${CF_SSL_DIR}"
    install -m 644 -o root -g root "${src_crt}" "${CF_ORIGIN_CERT}"
    install -m 600 -o root -g root "${src_key}" "${CF_ORIGIN_KEY}"
}

write_nginx_vhost() {
    local domain="$1"
    local web_dir="$2"
    local php_fpm_sock="$3"
    local mode="${4:-http}" # http | cloudflare_origin | letsencrypt
    local cert_path="${5:-${CF_ORIGIN_CERT}}"
    local key_path="${6:-${CF_ORIGIN_KEY}}"

    if [[ -f "${NGINX_SITE_PATH}" ]]; then
        cp -a "${NGINX_SITE_PATH}" "${NGINX_SITE_PATH}.bak"
    fi

    if [[ "${mode}" == "cloudflare_origin" || "${mode}" == "custom_ssl" ]]; then
        cat > "${NGINX_SITE_PATH}" <<NGINX
server {
    listen 80;
    listen [::]:80;
    server_name ${domain};

    location ^~ /.well-known/acme-challenge/ {
        root ${web_dir}/public;
        allow all;
    }

    location / {
        return 301 https://\$host\$request_uri;
    }
}

server {
    listen 443 ssl http2;
    listen [::]:443 ssl http2;
    server_name ${domain};

    ssl_certificate     ${cert_path};
    ssl_certificate_key ${key_path};
    ssl_protocols       TLSv1.2 TLSv1.3;
    ssl_ciphers         HIGH:!aNULL:!MD5;
    ssl_prefer_server_ciphers off;
    ssl_session_cache   shared:SSL:10m;
    ssl_session_timeout 1d;

    root ${web_dir}/public;
    index index.php index.html;

    client_max_body_size 10M;
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;

    location ^~ /storage/ {
        add_header Access-Control-Allow-Origin "*" always;
        add_header Cross-Origin-Resource-Policy "cross-origin" always;
        try_files \$uri =404;
    }

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location ~ \.php\$ {
        include fastcgi_params;
        fastcgi_pass unix:${php_fpm_sock};
        fastcgi_param SCRIPT_FILENAME \$realpath_root\$fastcgi_script_name;
        fastcgi_param HTTP_AUTHORIZATION \$http_authorization;
        fastcgi_param HTTPS on;
        fastcgi_read_timeout 120;
    }

    location ~ /\.(?!well-known).* {
        deny all;
    }
}
NGINX
    else
        cat > "${NGINX_SITE_PATH}" <<NGINX
server {
    listen 80;
    listen [::]:80;
    server_name ${domain};

    root ${web_dir}/public;
    index index.php index.html;

    client_max_body_size 10M;
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;

    location ^~ /storage/ {
        add_header Access-Control-Allow-Origin "*" always;
        add_header Cross-Origin-Resource-Policy "cross-origin" always;
        try_files \$uri =404;
    }

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location ~ \.php\$ {
        include fastcgi_params;
        fastcgi_pass unix:${php_fpm_sock};
        fastcgi_param SCRIPT_FILENAME \$realpath_root\$fastcgi_script_name;
        fastcgi_param HTTP_AUTHORIZATION \$http_authorization;
        fastcgi_read_timeout 120;
    }

    location ~ /\.(?!well-known).* {
        deny all;
    }
}
NGINX
    fi

    rm -f /etc/nginx/sites-enabled/default
    ln -sf "${NGINX_SITE_PATH}" "${NGINX_LINK_PATH}"

    if ! nginx -t >/dev/null 2>&1; then
        if [[ -f "${NGINX_SITE_PATH}.bak" ]]; then
            mv "${NGINX_SITE_PATH}.bak" "${NGINX_SITE_PATH}"
        fi
        echo "[ERROR] Konfigurasi Nginx tidak valid (nginx -t gagal); rollback diterapkan." >&2
        return 1
    fi
    systemctl reload nginx 2>/dev/null || systemctl restart nginx 2>/dev/null || true
    return 0
}

detect_ssl_badge() {
    local domain="${1:-}"
    if [[ -f "${CF_ORIGIN_CERT}" ]] && grep -q "${CF_ORIGIN_CERT}" "${NGINX_SITE_PATH}" 2>/dev/null; then
        if openssl x509 -checkend 86400 -noout -in "${CF_ORIGIN_CERT}" >/dev/null 2>&1; then
            echo "CF-ORIGIN"
        else
            echo "EXPIRED"
        fi
        return
    fi

    if [[ -n "${domain}" && -f "/etc/letsencrypt/live/${domain}/fullchain.pem" ]]; then
        if openssl x509 -checkend 86400 -noout -in "/etc/letsencrypt/live/${domain}/fullchain.pem" >/dev/null 2>&1; then
            echo "LETSENCRYPT"
        else
            echo "EXPIRED"
        fi
        return
    fi

    echo "NONE"
}

detect_ssl_expiry() {
    local domain="${1:-}"
    if [[ -f "${CF_ORIGIN_CERT}" ]] && grep -q "${CF_ORIGIN_CERT}" "${NGINX_SITE_PATH}" 2>/dev/null; then
        openssl x509 -in "${CF_ORIGIN_CERT}" -enddate -noout 2>/dev/null | cut -d= -f2- || true
        return
    fi
    if [[ -n "${domain}" && -f "/etc/letsencrypt/live/${domain}/fullchain.pem" ]]; then
        openssl x509 -in "/etc/letsencrypt/live/${domain}/fullchain.pem" -enddate -noout 2>/dev/null | cut -d= -f2- || true
    fi
}
