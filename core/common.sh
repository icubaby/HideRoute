#!/usr/bin/env bash

export HIDEROUTE_VERSION="1.0.1"
export HIDEROUTE_DIR="${HIDEROUTE_DIR:-/opt/hideroute}"
export HIDEROUTE_CONF_DIR="/etc/hideroute"
export HIDEROUTE_ACCOUNTS_DIR="${HIDEROUTE_CONF_DIR}/accounts"
export HIDEROUTE_STATE_DIR="/var/lib/hideroute"
export HIDEROUTE_LOG_DIR="/var/log/hideroute"
export HIDEROUTE_BIN_DIR="/opt/hide.me"
export HIDEROUTE_CONFIG="${HIDEROUTE_CONF_DIR}/config.env"
export HIDEROUTE_LOCATIONS_DB="${HIDEROUTE_CONF_DIR}/locations.db"

export DEFAULT_PORT_START=41101
export DEFAULT_DNS="1.1.1.1"
export DEFAULT_MTU="1380"
export PORT_MIN=40000
export PORT_MAX=60000

RED='\033[38;5;167m'
BRED='\033[1;38;5;203m'
DRED='\033[1;38;5;160m'
GREEN='\033[38;5;108m'
BGREEN='\033[1;38;5;114m'
TEAL='\033[1;38;5;115m'
YELLOW='\033[1;38;5;221m'
AMBER='\033[1;38;5;215m'
WHITE='\033[1;37m'
GRAY='\033[0;90m'
C1='\033[38;5;180m'
C2='\033[38;5;137m'
C3='\033[38;5;138m'
C4='\033[38;5;95m'
C5='\033[38;5;181m'
C6='\033[38;5;223m'
BOLD='\033[1m'
NC='\033[0m'

require_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        echo -e "  ${BRED}[ERROR]${NC} Please run HideRoute as root (${C1}sudo hm${NC})."
        exit 1
    fi
}

init_dirs() {
    mkdir -p "${HIDEROUTE_CONF_DIR}" "${HIDEROUTE_ACCOUNTS_DIR}" \
             "${HIDEROUTE_STATE_DIR}" "${HIDEROUTE_LOG_DIR}"
    chmod 700 "${HIDEROUTE_ACCOUNTS_DIR}"

    if [[ ! -f "${HIDEROUTE_CONFIG}" ]]; then
        cat > "${HIDEROUTE_CONFIG}" <<EOF
DNS_SERVER="${DEFAULT_DNS}"
WG_MTU="${DEFAULT_MTU}"
WATCHDOG_INTERVAL="60"
EOF
        chmod 600 "${HIDEROUTE_CONFIG}"
    fi
    source "${HIDEROUTE_CONFIG}"
}

print_banner() {
    clear
    echo ""
    echo -e "  ${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
    printf "  ${C4}│${NC}  ${BOLD}${C6}%-17s${NC}  ${C4}│${NC}  ${C1}%-33s${NC}  ${C4}│${NC}  ${C2}%-7s${NC} ${C4}│${NC}\n" \
        "H I D E R O U T E" "Multi-Location SOCKS5 Gateway" "v${HIDEROUTE_VERSION}"
    echo -e "  ${C4}╰──────────────────────────────────────────────────────────────────────╯${NC}"
}

print_section_header() {
    local title="$1"
    echo -e "\n  ${C4}╭─${NC} ${BOLD}${C6}${title}${NC}"
    echo -e "  ${C4}╰──────────────────────────────────────────────────────────────────────${NC}\n"
}

pause_prompt() {
    echo ""
    [[ -t 0 ]] || exit 0
    read -rp "$(echo -e "  ${GRAY}Press ${C6}[Enter]${GRAY} to return to menu...${NC}")" _ || exit 0
}

log_info()  { echo -e "  ${C1}[INFO]${NC} ${C6}$*${NC}"; }
log_ok()    { echo -e "  ${BGREEN}[OK]${NC}   ${C6}$*${NC}"; }
log_warn()  { echo -e "  ${YELLOW}[WARN]${NC} ${C6}$*${NC}"; }
log_err()   { echo -e "  ${BRED}[ERR]${NC}  ${RED}$*${NC}"; }

get_running_node_ids() {
    systemctl list-units --type=service --state=running 'hideroute@*.service' --no-legend 2>/dev/null \
        | grep -oE '@[0-9]+' | tr -d '@' | tr '\n' ' '
}

get_total_hideroute_usage() {
    local all_pids
    all_pids=$(cat "${HIDEROUTE_STATE_DIR}"/pids_*/*.pid 2>/dev/null | tr '\n' ',' | sed 's/,$//')
    if [[ -z "${all_pids}" ]]; then
        echo "0.0% / 0.0M"
        return 0
    fi
    local res
    res=$(ps -p "${all_pids}" -o %cpu=,rss= 2>/dev/null | awk '{c+=$1; r+=$2} END {if (NR>0) printf "%.1f%% / %.1fM", c, r/1024; else print "0.0% / 0.0M"}')
    echo "${res:-0.0% / 0.0M}"
}

validate_port() {
    local port="$1"
    if ! [[ "${port}" =~ ^[0-9]+$ ]]; then
        log_err "Port must be a numeric value."
        return 1
    fi
    if (( port < PORT_MIN || port > PORT_MAX )); then
        log_err "Port must be between ${PORT_MIN} and ${PORT_MAX}."
        return 1
    fi
    if ss -tuln 2>/dev/null | grep -q ":${port} "; then
        log_err "Port ${port} is already in use on this server."
        return 1
    fi
    if [[ -f "${HIDEROUTE_LOCATIONS_DB}" ]] && awk -F'|' -v p="${port}" '$6 == p {found=1} END {exit !found}' "${HIDEROUTE_LOCATIONS_DB}"; then
        log_err "Port ${port} is already assigned to another HideRoute location."
        return 1
    fi
    return 0
}

format_bytes() {
    local bytes="${1:-0}"
    if (( bytes >= 1073741824 )); then
        awk -v b="${bytes}" 'BEGIN {printf "%.2f GB", b/1073741824}'
    elif (( bytes >= 1048576 )); then
        awk -v b="${bytes}" 'BEGIN {printf "%.1f MB", b/1048576}'
    elif (( bytes >= 1024 )); then
        awk -v b="${bytes}" 'BEGIN {printf "%.1f KB", b/1024}'
    else
        echo "${bytes} B"
    fi
}

parse_id_list() {
    local input="$1"
    local normalized="${input//./,}"
    local result=()
    IFS=',' read -ra tokens <<< "${normalized}"
    for token in "${tokens[@]}"; do
        token="${token// /}"
        if [[ "${token}" =~ ^([0-9]+)-([0-9]+)$ ]]; then
            local start="${BASH_REMATCH[1]}"
            local end="${BASH_REMATCH[2]}"
            for ((i=start; i<=end; i++)); do
                result+=("${i}")
            done
        elif [[ "${token}" =~ ^[0-9]+$ ]]; then
            result+=("${token}")
        fi
    done
    echo "${result[@]}"
}
