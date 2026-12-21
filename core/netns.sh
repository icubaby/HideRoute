#!/usr/bin/env bash

set -u

CORE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${CORE_DIR}/.." && pwd)"
source "${CORE_DIR}/common.sh"
source "${ROOT_DIR}/modules/locations.sh"

init_dirs

ACTION="${1:-}"
LOC_ID="${2:-}"

if [[ -z "${ACTION}" || -z "${LOC_ID}" ]]; then
    exit 1
fi

NS_NAME="hr_${LOC_ID}"
VETH_HOST="vhr${LOC_ID}h"
VETH_NS="vhr${LOC_ID}n"
SUBNET_OCTET=$(( (LOC_ID % 250) + 1 ))
IP_HOST="10.200.${SUBNET_OCTET}.1"
IP_NS="10.200.${SUBNET_OCTET}.2"
LOG_FILE="${HIDEROUTE_LOG_DIR}/loc_${LOC_ID}.log"
PID_DIR="${HIDEROUTE_STATE_DIR}/pids_${LOC_ID}"
PORT_FILE="${HIDEROUTE_STATE_DIR}/loc_${LOC_ID}.port"
CTRL_SOCK="/run/hideroute_${LOC_ID}.sock"

ensure_host_nat() {
    sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || true
    sysctl -w net.ipv4.conf.all.route_localnet=1 >/dev/null 2>&1 || true
    iptables -t nat -D POSTROUTING -s 10.200.0.0/16 -j MASQUERADE 2>/dev/null || true
    iptables -t nat -D POSTROUTING -s 10.200.0.0/16 ! -d 10.200.0.0/16 -j MASQUERADE 2>/dev/null || true
    iptables -t nat -I POSTROUTING 1 -s 10.200.0.0/16 ! -d 10.200.0.0/16 -j MASQUERADE

    iptables -D FORWARD -s 10.200.0.0/16 -j ACCEPT 2>/dev/null || true
    iptables -D FORWARD -d 10.200.0.0/16 -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || true
    iptables -D FORWARD -d 10.200.0.0/16 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || true
    iptables -I FORWARD 1 -s 10.200.0.0/16 -j ACCEPT
    iptables -I FORWARD 1 -d 10.200.0.0/16 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
}

setup_local_port_dnat() {
    local port="$1"
    sysctl -w "net.ipv4.conf.${VETH_HOST}.route_localnet=1" >/dev/null 2>&1 || true
    iptables -t nat -D OUTPUT -d 127.0.0.1/32 -p tcp --dport "${port}" -j DNAT --to-destination "${IP_NS}:${port}" 2>/dev/null || true
    iptables -t nat -D POSTROUTING -s 127.0.0.1/32 -d "${IP_NS}/32" -p tcp --dport "${port}" -j SNAT --to-source "${IP_HOST}" 2>/dev/null || true
    iptables -t nat -I OUTPUT 1 -d 127.0.0.1/32 -p tcp --dport "${port}" -j DNAT --to-destination "${IP_NS}:${port}"
    iptables -t nat -I POSTROUTING 1 -s 127.0.0.1/32 -d "${IP_NS}/32" -p tcp --dport "${port}" -j SNAT --to-source "${IP_HOST}"
    echo "${port}" > "${PORT_FILE}"
}

cleanup_local_port_dnat() {
    if [[ -f "${PORT_FILE}" ]]; then
        local old_port
        old_port=$(cat "${PORT_FILE}" 2>/dev/null || true)
        if [[ -n "${old_port}" ]]; then
            iptables -t nat -D OUTPUT -d 127.0.0.1/32 -p tcp --dport "${old_port}" -j DNAT --to-destination "${IP_NS}:${old_port}" 2>/dev/null || true
            iptables -t nat -D POSTROUTING -s 127.0.0.1/32 -d "${IP_NS}/32" -p tcp --dport "${old_port}" -j SNAT --to-source "${IP_HOST}" 2>/dev/null || true
        fi
        rm -f "${PORT_FILE}"
    fi
}

cleanup_netns() {
    cleanup_local_port_dnat

    if [[ -d "${PID_DIR}" ]]; then
        for pf in "${PID_DIR}"/*.pid; do
            [[ -f "${pf}" ]] || continue
            local pid
            pid=$(cat "${pf}" 2>/dev/null || true)
            if [[ -n "${pid}" ]] && kill -0 "${pid}" 2>/dev/null; then
                kill "${pid}" 2>/dev/null || true
                sleep 0.2
                kill -9 "${pid}" 2>/dev/null || true
            fi
        done
        rm -rf "${PID_DIR}"
    fi

    if ip netns list 2>/dev/null | grep -qw "${NS_NAME}"; then
        ip netns pids "${NS_NAME}" 2>/dev/null | xargs -r kill -9 2>/dev/null || true
        ip netns del "${NS_NAME}" 2>/dev/null || true
    fi
    ip link del "${VETH_HOST}" 2>/dev/null || true
    rm -rf "/etc/netns/${NS_NAME}" "${CTRL_SOCK}"
}

start_location_netns() {
    local loc_line
    loc_line=$(get_location_by_id "${LOC_ID}")
    if [[ -z "${loc_line}" ]]; then
        echo "[$(date)] ERROR: Location ID ${LOC_ID} not found." >> "${LOG_FILE}"
        exit 1
    fi

    IFS='|' read -r _ code name tier host port _ _ <<< "${loc_line}"

    local acc_file="${HIDEROUTE_STATE_DIR}/loc_${LOC_ID}.account"
    if [[ ! -f "${acc_file}" ]]; then
        echo "[$(date)] ERROR: No account assigned for location ${LOC_ID}." >> "${LOG_FILE}"
        exit 1
    fi
    local acc_name
    acc_name=$(cat "${acc_file}")
    local token_file="${HIDEROUTE_ACCOUNTS_DIR}/${acc_name}/accessToken.txt"
    local ca_file="${HIDEROUTE_BIN_DIR}/CA.pem"

    if [[ ! -s "${token_file}" ]]; then
        echo "[$(date)] ERROR: Token missing for account ${acc_name}." >> "${LOG_FILE}"
        exit 1
    fi

    cleanup_netns
    mkdir -p "${PID_DIR}" "/etc/netns/${NS_NAME}"
    echo "nameserver ${DNS_SERVER:-1.1.1.1}" > "/etc/netns/${NS_NAME}/resolv.conf"

    local pin_file="${HIDEROUTE_STATE_DIR}/loc_${LOC_ID}.server_ip"
    local pinned_ip=""
    if [[ -f "${pin_file}" ]]; then
        pinned_ip=$(tr -d '[:space:]' < "${pin_file}" 2>/dev/null || true)
        if [[ "${pinned_ip}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
            printf "127.0.0.1 localhost\n%s %s\n" "${pinned_ip}" "${host}" > "/etc/netns/${NS_NAME}/hosts"
        else
            pinned_ip=""
            rm -f "${pin_file}"
        fi
    fi

    ensure_host_nat

    ip netns add "${NS_NAME}"
    ip link add "${VETH_HOST}" type veth peer name "${VETH_NS}"
    ip link set "${VETH_NS}" netns "${NS_NAME}"

    ip addr add "${IP_HOST}/30" dev "${VETH_HOST}"
    ip link set "${VETH_HOST}" up

    ip netns exec "${NS_NAME}" sysctl -w net.ipv6.conf.all.disable_ipv6=0 >/dev/null 2>&1 || true
    ip netns exec "${NS_NAME}" ip link set lo up
    ip netns exec "${NS_NAME}" ip addr add "${IP_NS}/30" dev "${VETH_NS}"
    ip netns exec "${NS_NAME}" ip link set "${VETH_NS}" up
    ip netns exec "${NS_NAME}" ip route add default via "${IP_HOST}"

    echo "[$(date)] Starting HideRoute #${LOC_ID} (${code} -> ${host}) via '${acc_name}' on 127.0.0.1:${port}" >> "${LOG_FILE}"

    GOGC=50 GOMEMLIMIT=6MiB ip netns exec "${NS_NAME}" "${HIDEROUTE_BIN_DIR}/hide.me" \
        --ca "${ca_file}" \
        -t "${token_file}" \
        --dns "1.1.1.1:53,8.8.8.8:53" \
        -k=false \
        -s "10.200.0.0/16" \
        --caddr "${CTRL_SOCK}" \
        connect "${host}" >> "${LOG_FILE}" 2>&1 &
    local wg_pid=$!
    echo "${wg_pid}" > "${PID_DIR}/hideme.pid"

    local waited=0
    local wg_up=0
    local wg_iface=""
    while (( waited < 24 )); do
        if ! kill -0 "${wg_pid}" 2>/dev/null; then
            if [[ -n "${pinned_ip}" ]]; then
                rm -f "${pin_file}" "/etc/netns/${NS_NAME}/hosts"
                echo "[$(date)] WARN: Pinned IP ${pinned_ip} failed for #${LOC_ID}; cleared pin for clean retry." >> "${LOG_FILE}"
            fi
            echo "[$(date)] ERROR: hide.me process exited prematurely." >> "${LOG_FILE}"
            cleanup_netns
            exit 1
        fi
        wg_iface=$(ip netns exec "${NS_NAME}" ip -o link show 2>/dev/null | awk -F': ' '/vpn|wg[0-9]/{print $2}' | head -n 1 || true)
        if [[ -n "${wg_iface}" ]] && \
           ip netns exec "${NS_NAME}" ip -4 addr show dev "${wg_iface}" 2>/dev/null | grep -q 'inet ' && \
           ip netns exec "${NS_NAME}" ip route get 1.1.1.1 2>/dev/null | grep -qE "dev ${wg_iface}\b"; then
            wg_up=1
            break
        fi
        sleep 1
        ((waited++))
    done

    if (( wg_up == 0 )); then
        if [[ -n "${pinned_ip}" ]]; then
            rm -f "${pin_file}" "/etc/netns/${NS_NAME}/hosts"
            echo "[$(date)] WARN: Pinned IP ${pinned_ip} timed out for #${LOC_ID}; cleared pin." >> "${LOG_FILE}"
        fi
        echo "[$(date)] ERROR: VPN tunnel did not establish route in time; aborting to prevent host IP leak." >> "${LOG_FILE}"
        cleanup_netns
        exit 1
    fi

    if [[ -n "${wg_iface}" && -n "${WG_MTU:-}" ]]; then
        ip netns exec "${NS_NAME}" ip link set dev "${wg_iface}" mtu "${WG_MTU}" 2>/dev/null || true
    fi
    ip netns exec "${NS_NAME}" ip route replace "${IP_HOST}/32" dev "${VETH_NS}" 2>/dev/null || true

    ip netns exec "${NS_NAME}" microsocks -i "${IP_NS}" -p "${port}" >> "${LOG_FILE}" 2>&1 &
    echo $! > "${PID_DIR}/microsocks.pid"

    setup_local_port_dnat "${port}"

    echo "[$(date)] READY: 127.0.0.1:${port} -> ${code} (${host}) via ${wg_iface}" >> "${LOG_FILE}"

    wait "${wg_pid}"
}

case "${ACTION}" in
    start)
        trap cleanup_netns EXIT INT TERM
        start_location_netns
        ;;
    stop)
        cleanup_netns
        ;;
    *)
        exit 1
        ;;
esac
