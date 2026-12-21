#!/usr/bin/env bash

uninstall_hideroute() {
    print_banner
    print_section_header "Uninstall HideRoute"
    echo -e "  ${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
    echo -e "  ${C4}│${NC}  ${BRED}WARNING: Complete HideRoute Removal${NC}                                 ${C4}│${NC}"
    echo -e "  ${C4}├──────────────────────────────────────────────────────────────────────┤${NC}"
    echo -e "  ${C4}│${NC}  ${C6}- Stops and disables all hideroute@* & watchdog services${NC}            ${C4}│${NC}"
    echo -e "  ${C4}│${NC}  ${C6}- Removes HideRoute-* outbounds from detected VPN panels${NC}            ${C4}│${NC}"
    echo -e "  ${C4}│${NC}  ${C6}- Cleans network namespaces, iptables rules, tokens & 'hm' command${NC}  ${C4}│${NC}"
    echo -e "  ${C4}╰──────────────────────────────────────────────────────────────────────╯${NC}"
    echo ""

    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Type ${WHITE}YES${C6} to confirm complete removal:${NC} ")" confirm || exit 0
    if [[ "${confirm,,}" != "yes" && "${confirm,,}" != "y" ]]; then
        log_info "Uninstall cancelled."
        return 0
    fi

    echo ""
    log_info "Stopping all HideRoute services..."
    systemctl --no-ask-password stop 'hideroute@*' hideroute-watchdog.timer 2>/dev/null || true
    systemctl --no-ask-password disable 'hideroute@*' hideroute-watchdog.timer 2>/dev/null || true
    panel_sync_remove_all "quiet"

    log_info "Cleaning up isolated network namespaces..."
    for ns in $(ip netns list 2>/dev/null | awk '/^hr_/{print $1}'); do
        ip netns pids "${ns}" 2>/dev/null | xargs -r kill -9 2>/dev/null || true
        ip netns del "${ns}" 2>/dev/null || true
    done
    for veth in $(ip -o link show 2>/dev/null | awk -F': ' '/^.*vhr[0-9]+h/{print $2}' | cut -d'@' -f1); do
        ip link del "${veth}" 2>/dev/null || true
    done

    log_info "Removing systemd unit files..."
    rm -f /etc/systemd/system/hideroute@.service \
          /etc/systemd/system/hideroute-watchdog.service \
          /etc/systemd/system/hideroute-watchdog.timer \
          /etc/systemd/system/multi-user.target.wants/hideroute@*.service \
          /etc/systemd/system/timers.target.wants/hideroute-watchdog.timer
    systemctl daemon-reload

    log_info "Cleaning up iptables NAT and FORWARD rules..."
    for pf in "${HIDEROUTE_STATE_DIR}"/loc_*.port; do
        [[ -f "${pf}" ]] || continue
        local lid
        lid=$(basename "${pf}" | sed 's/loc_\([0-9]*\)\.port/\1/')
        "${HIDEROUTE_DIR}/core/netns.sh" stop "${lid}" 2>/dev/null || true
    done
    iptables -t nat -D POSTROUTING -s 10.200.0.0/16 -j MASQUERADE 2>/dev/null || true
    iptables -t nat -D POSTROUTING -s 10.200.0.0/16 ! -d 10.200.0.0/16 -j MASQUERADE 2>/dev/null || true
    iptables -D FORWARD -s 10.200.0.0/16 -j ACCEPT 2>/dev/null || true
    iptables -D FORWARD -d 10.200.0.0/16 -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || true
    iptables -D FORWARD -d 10.200.0.0/16 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || true

    log_info "Removing installed binaries, configs, cache and logs..."
    rm -f /usr/local/bin/hm /run/hideroute_*.sock /tmp/hideme.tar.gz /tmp/hr_*
    rm -rf /etc/netns/hr_* "${HIDEROUTE_BIN_DIR}" "${HIDEROUTE_CONF_DIR}" \
           "${HIDEROUTE_STATE_DIR}" "${HIDEROUTE_LOG_DIR}" "${HIDEROUTE_DIR}"

    echo ""
    echo -e "  ${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
    echo -e "  ${C4}│${NC}  ${BGREEN}[OK]${NC} ${C6}HideRoute and all downloaded files have been cleanly removed.${NC}  ${C4}│${NC}"
    echo -e "  ${C4}╰──────────────────────────────────────────────────────────────────────╯${NC}"
    exit 0
}
