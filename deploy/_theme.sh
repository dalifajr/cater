#!/usr/bin/env bash
# ==============================================================================
# KP-SPAMS Tirta Tama — VPS TUI Theme (Diadaptasi dari vpnxray-main/_theme.sh)
# ==============================================================================

THM_NC='\033[0m'
THM_BORDER='\033[38;5;39m'
THM_TITLE='\033[1;97m'
THM_ACCENT='\033[1;96m'
THM_KEY='\033[1;93m'
THM_VAL='\033[1;37m'
THM_OK='\033[1;32m'
THM_WARN='\033[1;33m'
THM_BAD='\033[1;31m'
THM_MUTED='\033[38;5;250m'
THM_BADGE='\033[1;36m'

THM_WIDTH=60

thm_repeat() {
    local ch="$1"
    local n="$2"
    local out=""
    local i
    for ((i = 0; i < n; i++)); do
        out+="$ch"
    done
    printf '%s' "$out"
}

thm_line() {
    local bar
    bar="$(thm_repeat '=' "$THM_WIDTH")"
    echo -e "${THM_BORDER}+${bar}+${THM_NC}"
}

thm_title() {
    local title="$1"
    local inner=$((THM_WIDTH - 2))
    thm_line
    printf "${THM_BORDER}|${THM_NC} ${THM_TITLE}%-${inner}s${THM_NC} ${THM_BORDER}|${THM_NC}\n" "$title"
    thm_line
}

thm_section() {
    local title="$1"
    local inner=$((THM_WIDTH - 2))
    thm_line
    printf "${THM_BORDER}|${THM_NC} ${THM_ACCENT}%-${inner}s${THM_NC} ${THM_BORDER}|${THM_NC}\n" ":: ${title}"
    thm_line
}

thm_welcome() {
    local user_name="${1:-$(whoami)}"
    local val_w=$((THM_WIDTH - 17))
    printf "${THM_BORDER}|${THM_NC} ${THM_MUTED}%-12s${THM_NC} : ${THM_VAL}%-${val_w}s${THM_NC} ${THM_BORDER}|${THM_NC}\n" "Session" "$user_name"
    printf "${THM_BORDER}|${THM_NC} ${THM_MUTED}%-12s${THM_NC} : ${THM_VAL}%-${val_w}s${THM_NC} ${THM_BORDER}|${THM_NC}\n" "Host Time" "$(date +'%Y-%m-%d %H:%M:%S %Z')"
}

thm_info_row() {
    local key="$1"
    local val="$2"
    local val_w=$((THM_WIDTH - 21))
    printf "${THM_BORDER}|${THM_NC} ${THM_KEY}%-16s${THM_NC} : ${THM_VAL}%-${val_w}.${val_w}s${THM_NC} ${THM_BORDER}|${THM_NC}\n" "$key" "$val"
}

thm_status_pair() {
    local k1="$1" v1="$2" k2="$3" v2="$4"
    local c1="$THM_BAD" c2="$THM_BAD"
    case "$v1" in ON|ACTIVE|RUNNING|VALID|OK|CF-ORIGIN|LETSENCRYPT) c1="$THM_OK" ;; WARN|PENDING) c1="$THM_WARN" ;; esac
    case "$v2" in ON|ACTIVE|RUNNING|VALID|OK|CF-ORIGIN|LETSENCRYPT) c2="$THM_OK" ;; WARN|PENDING) c2="$THM_WARN" ;; esac
    printf "${THM_BORDER}|${THM_NC} ${THM_KEY}%-13s${THM_NC}: ${c1}%-11s${THM_NC} ${THM_BORDER}|${THM_NC} ${THM_KEY}%-13s${THM_NC}: ${c2}%-11s${THM_NC} ${THM_BORDER}|${THM_NC}\n" \
        "$k1" "$v1" "$k2" "$v2"
}

thm_menu_item() {
    local num="$1"
    local label="$2"
    local cmd="${3:-}"
    if [[ -n "$cmd" ]]; then
        printf " ${THM_BADGE}[%02d]${THM_NC} ${THM_VAL}%-36s${THM_NC} ${THM_MUTED}(%s)${THM_NC}\n" "$num" "$label" "$cmd"
    else
        printf " ${THM_BADGE}[%02d]${THM_NC} ${THM_VAL}%-54s${THM_NC}\n" "$num" "$label"
    fi
}

thm_prompt() {
    local hint="$1"
    echo -ne "${THM_ACCENT}${hint}${THM_NC}"
}

thm_footer() {
    local inner=$((THM_WIDTH - 2))
    thm_line
    printf "${THM_BORDER}|${THM_NC} ${THM_MUTED}%-${inner}s${THM_NC} ${THM_BORDER}|${THM_NC}\n" "KP-SPAMS Tirta Tama — VPS Control Panel (ARM64 & x86_64)"
    printf "${THM_BORDER}|${THM_NC} ${THM_MUTED}%-${inner}s${THM_NC} ${THM_BORDER}|${THM_NC}\n" "Tip: ketik nomor menu atau langsung 'app update' di SSH."
    thm_line
}

msg_ok()   { echo -e " [${THM_OK}OK${THM_NC}] $*"; }
msg_info() { echo -e " [${THM_ACCENT}INFO${THM_NC}] $*"; }
msg_warn() { echo -e " [${THM_WARN}WARN${THM_NC}] $*"; }
msg_err()  { echo -e " [${THM_BAD}ERROR${THM_NC}] $*" >&2; }
