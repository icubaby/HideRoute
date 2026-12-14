#!/usr/bin/env bash

run_watchdog_check() {
    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        if systemctl is-active --quiet "hideroute@${id}.service" 2>/dev/null; then
            local ip
            ip=$(curl -s --max-time 6 --socks5-hostname "127.0.0.1:${port}" https://api.ipify.org 2>/dev/null || true)
            if [[ -z "${ip}" ]]; then
                sleep 2
                ip=$(curl -s --max-time 6 --socks5-hostname "127.0.0.1:${port}" https://icanhazip.com 2>/dev/null || true)
                if [[ -z "${ip}" ]]; then
                    echo "[$(date)] AUTO-RECONNECT: Node #${id} (${code}) on :${port} dropped. Reconnecting to ${code}..." >> "${HIDEROUTE_LOG_DIR}/watchdog.log"
                    systemctl restart "hideroute@${id}.service"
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
