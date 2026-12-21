#!/usr/bin/env bash

run_watchdog_check() {
    local host_ip
    host_ip=$(get_host_public_ip 2>/dev/null || true)
    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        if systemctl is-active --quiet "hideroute@${id}.service" 2>/dev/null; then
            if ! ip netns exec "hr_${id}" ip route get 1.1.1.1 2>/dev/null | grep -qE 'dev (vpn|wg[0-9])'; then
                echo "[$(date)] AUTO-RECONNECT: Node #${id} (${code}) tunnel route missing. Reconnecting to ${code}..." >> "${HIDEROUTE_LOG_DIR}/watchdog.log"
                systemctl --no-ask-password restart "hideroute@${id}.service"
                continue
            fi
            local ip
            ip=$(fetch_exit_ip "${port}" 6 || true)
            if [[ -z "${ip}" || ( -n "${host_ip}" && "${ip}" == "${host_ip}" ) ]]; then
                sleep 2
                ip=$(fetch_exit_ip "${port}" 6 || true)
                if [[ -z "${ip}" || ( -n "${host_ip}" && "${ip}" == "${host_ip}" ) ]]; then
                    echo "[$(date)] AUTO-RECONNECT: Node #${id} (${code}) on :${port} dropped. Reconnecting to ${code}..." >> "${HIDEROUTE_LOG_DIR}/watchdog.log"
                    systemctl --no-ask-password restart "hideroute@${id}.service"
                fi
            fi
        fi
    done < "${HIDEROUTE_LOCATIONS_DB}"
}

ensure_watchdog_running() {
    local interval="${WATCHDOG_INTERVAL:-60}"
    if systemctl is-active --quiet hideroute-watchdog.timer 2>/dev/null; then
        return 0
    fi

    cat > /etc/systemd/system/hideroute-watchdog.service <<EOF
[Unit]
Description=HideRoute Automatic Fixed-Location Reconnect

[Service]
Type=oneshot
ExecStart=${HIDEROUTE_DIR}/bin/hm --watchdog-run
EOF

    cat > /etc/systemd/system/hideroute-watchdog.timer <<EOF
[Unit]
Description=Run HideRoute Auto-Reconnect Check every ${interval}s

[Timer]
OnBootSec=45
OnUnitActiveSec=${interval}s
AccuracySec=5s

[Install]
WantedBy=timers.target
EOF

    systemctl daemon-reload
    systemctl enable --now hideroute-watchdog.timer >/dev/null 2>&1 || true
}
