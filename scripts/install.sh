#!/usr/bin/env bash

set -euo pipefail

RED='\033[38;5;167m'
BGREEN='\033[1;38;5;114m'
C1='\033[38;5;180m'
C4='\033[38;5;95m'
YELLOW='\033[1;38;5;221m'
WHITE='\033[1;37m'
NC='\033[0m'

INSTALL_DIR="/opt/hideroute"
HIDEME_DIR="/opt/hide.me"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [[ "${EUID}" -ne 0 ]]; then
    echo -e "${RED}[ERROR]${NC} Run installer as root: sudo bash scripts/install.sh"
    exit 1
fi

echo -e "${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
echo -e "${C4}│${NC}              ${WHITE}Installing HideRoute (hm) v2.0.0${NC}                        ${C4}│${NC}"
echo -e "${C4}╰──────────────────────────────────────────────────────────────────────╯${NC}"

echo -e "${C1}[1/4]${NC} Checking lightweight dependencies..."
MISSING_PKGS=()
command -v curl >/dev/null 2>&1 || MISSING_PKGS+=(curl)
command -v tar >/dev/null 2>&1 || MISSING_PKGS+=(tar)
command -v ip >/dev/null 2>&1 || MISSING_PKGS+=(iproute2)
command -v iptables >/dev/null 2>&1 || MISSING_PKGS+=(iptables)
command -v ping >/dev/null 2>&1 || MISSING_PKGS+=(iputils-ping)
command -v microsocks >/dev/null 2>&1 || MISSING_PKGS+=(microsocks)

if [[ -f /etc/x-ui/x-ui.db || -f /var/lib/marzban/xray_config.json || -f /var/lib/pasarguard/xray_config.json || -f /var/lib/marzneshin/xray_config.json ]]; then
    command -v jq >/dev/null 2>&1 || MISSING_PKGS+=(jq)
fi
if [[ -f /etc/x-ui/x-ui.db ]]; then
    command -v sqlite3 >/dev/null 2>&1 || MISSING_PKGS+=(sqlite3)
fi

if (( ${#MISSING_PKGS[@]} > 0 )); then
    export DEBIAN_FRONTEND=noninteractive
    nice -n 19 ionice -c3 apt-get update -qq >/dev/null 2>&1 || true
    nice -n 19 ionice -c3 apt-get install -y -qq --no-install-recommends "${MISSING_PKGS[@]}" >/dev/null
fi

if ! command -v microsocks >/dev/null 2>&1; then
    echo -e "${YELLOW}[INFO]${NC} Building microsocks..."
    export DEBIAN_FRONTEND=noninteractive
    nice -n 19 ionice -c3 apt-get install -y -qq --no-install-recommends gcc make libc6-dev git >/dev/null
    tmp_ms=$(mktemp -d)
    git clone --depth 1 https://github.com/rofl0r/microsocks.git "${tmp_ms}" >/dev/null 2>&1
    make -C "${tmp_ms}" >/dev/null 2>&1
    install -m 755 "${tmp_ms}/microsocks" /usr/local/bin/microsocks
    rm -rf "${tmp_ms}"
fi

echo -e "${C1}[2/4]${NC} Installing official hide.me Linux CLI..."
ARCH="$(uname -m)"
case "${ARCH}" in
    x86_64)  HM_ARCH="amd64" ;;
    aarch64) HM_ARCH="arm64" ;;
    armv7l)  HM_ARCH="arm" ;;
    i386|i686) HM_ARCH="386" ;;
    *)
        echo -e "${RED}[ERROR]${NC} Unsupported architecture: ${ARCH}"
        exit 1
        ;;
esac

mkdir -p "${HIDEME_DIR}"
LATEST_URL=$(curl -fsSL https://api.github.com/repos/eventure/hide.client.linux/releases/latest 2>/dev/null \
    | grep -oE "https://[^\"]+hide\.me-linux-${HM_ARCH}-[^\"]+\.tar\.gz" | head -n 1 || true)

if [[ -z "${LATEST_URL}" ]]; then
    LATEST_URL="https://github.com/eventure/hide.client.linux/releases/download/v0.9.14/hide.me-linux-${HM_ARCH}-0.9.14.tar.gz"
fi

curl -fsSL "${LATEST_URL}" -o /tmp/hideme.tar.gz
tar -xzf /tmp/hideme.tar.gz -C "${HIDEME_DIR}"
chmod +x "${HIDEME_DIR}/hide.me"
rm -f /tmp/hideme.tar.gz

echo -e "${C1}[3/4]${NC} Deploying HideRoute modules to ${INSTALL_DIR}..."
mkdir -p "${INSTALL_DIR}/bin" "${INSTALL_DIR}/core" "${INSTALL_DIR}/modules"
cp -f "${PROJECT_ROOT}/bin/hm" "${INSTALL_DIR}/bin/hm"
cp -f "${PROJECT_ROOT}/core/"*.sh "${INSTALL_DIR}/core/"
cp -f "${PROJECT_ROOT}/modules/"*.sh "${INSTALL_DIR}/modules/"
chmod +x "${INSTALL_DIR}/bin/hm" "${INSTALL_DIR}/core/"*.sh "${INSTALL_DIR}/modules/"*.sh

echo -e "${C1}[4/4]${NC} Registering global 'hm' command & auto-reconnect..."
ln -sf "${INSTALL_DIR}/bin/hm" /usr/local/bin/hm

export HIDEROUTE_DIR="${INSTALL_DIR}"
source "${INSTALL_DIR}/core/common.sh"
source "${INSTALL_DIR}/modules/locations.sh"
source "${INSTALL_DIR}/modules/panel_sync.sh"
source "${INSTALL_DIR}/modules/watchdog.sh"
source "${INSTALL_DIR}/core/service.sh"
init_dirs
init_locations_db
install_systemd_template
ensure_watchdog_running

echo ""
echo -e "${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
printf "${C4}│${NC}  ${BGREEN}%-66s${NC}  ${C4}│${NC}\n" "HideRoute v2.0.0 installed successfully!"
printf "${C4}│${NC}  ${C1}CLI Panel :${NC}  ${WHITE}%-54s${NC} ${C4}│${NC}\n" "Run 'hm' anytime to launch the interactive panel"
echo -e "${C4}╰──────────────────────────────────────────────────────────────────────╯${NC}"
