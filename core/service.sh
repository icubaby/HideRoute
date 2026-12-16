#!/usr/bin/env bash

install_systemd_template() {
    cat > /etc/systemd/system/hideroute@.service <<EOF
[Unit]
Description=HideRoute Isolated SOCKS5 Node #%i
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=${HIDEROUTE_DIR}/core/netns.sh start %i
ExecStop=${HIDEROUTE_DIR}/core/netns.sh stop %i
Restart=always
RestartSec=6
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
}

start_location() {
    local id="$1"
    local loc_line
    loc_line=$(get_location_by_id "${id}")
    if [[ -z "${loc_line}" ]]; then
        log_err "Location ID #${id} does not exist."
        return 1
    fi
    IFS='|' read -r _ code name tier host port bw acc <<< "${loc_line}"

    if systemctl is-active --quiet "hideroute@${id}.service" 2>/dev/null; then
        log_warn "Location #${id} (${code}) is already running on 127.0.0.1:${port}."
        return 0
    fi

    local selected_acc
    if ! selected_acc=$(select_account_for_location "${id}"); then
        log_err "No available Hide.me account with free slots for #${id} (${code}, tier: ${tier})."
        log_info "Go to [1] Account Login to add an account."
        return 1
    fi

    echo "${selected_acc}" > "${HIDEROUTE_STATE_DIR}/loc_${id}.account"
    [[ ! -f /etc/systemd/system/hideroute@.service ]] && install_systemd_template
    ensure_watchdog_running

    systemctl enable "hideroute@${id}.service" >/dev/null 2>&1
    systemctl start "hideroute@${id}.service"

    log_info "Connecting #${id} (${name})..."
    local waited=0
    local exit_ip=""
    while (( waited < 12 )); do
        sleep 1
        ((waited++))
        if ! systemctl is-active --quiet "hideroute@${id}.service" 2>/dev/null; then
            log_err "Node #${id} (${code}) failed to start. Recent log:"
            tail -n 18 "${HIDEROUTE_LOG_DIR}/loc_${id}.log" 2>/dev/null || true
            return 1
        fi
        exit_ip=$(curl -s --max-time 2 --socks5-hostname "127.0.0.1:${port}" https://api.ipify.org 2>/dev/null || true)
        [[ -n "${exit_ip}" ]] && break
    done

    if [[ -n "${exit_ip}" ]]; then
        log_ok "Connected #${id} (${name})  |  socks5://127.0.0.1:${port}  |  IP: ${exit_ip}"
    else
        log_ok "Started #${id} (${name})  |  socks5://127.0.0.1:${port}  |  Tunnel initializing..."
    fi
}

stop_location() {
    local id="$1"
    local code
    code=$(get_location_field "${id}" 2)
    [[ -z "${code}" ]] && { log_err "Location ID #${id} not found."; return 1; }

    systemctl stop "hideroute@${id}.service" 2>/dev/null || true
    systemctl disable "hideroute@${id}.service" >/dev/null 2>&1 || true
    rm -f "${HIDEROUTE_STATE_DIR}/loc_${id}.account"
    log_ok "Stopped #${id} (${code})."
}

stop_all_locations() {
    local running_ids
    running_ids=$(get_running_node_ids)
    if [[ -z "${running_ids// /}" ]]; then
        log_warn "No active locations are running."
        return 0
    fi
    log_info "Stopping all active HideRoute locations..."
    for id in ${running_ids}; do
        stop_location "${id}"
    done
    log_ok "All locations stopped."
}

count_available_slots() {
    local req_tier="$1"
    local total_free_slots=0
    local running_ids
    running_ids=" $(get_running_node_ids) "

    for acc_dir in "${HIDEROUTE_ACCOUNTS_DIR}"/*; do
        [[ ! -d "${acc_dir}" ]] && continue
        [[ ! -s "${acc_dir}/accessToken.txt" ]] && continue
        local acc_name
        acc_name=$(basename "${acc_dir}")
        local tier="free"
        local max_conn=1
        [[ -f "${acc_dir}/meta.env" ]] && source "${acc_dir}/meta.env"

        if [[ "${req_tier}" == "paid" && "${tier}" != "paid" ]]; then
            continue
        fi
        if [[ "${req_tier}" == "free" && "${tier}" != "free" ]]; then
            continue
        fi

        local used=0
        for state_f in "${HIDEROUTE_STATE_DIR}"/loc_*.account; do
            [[ ! -f "${state_f}" ]] && continue
            local other_id
            other_id=$(basename "${state_f}" | sed 's/loc_\([0-9]*\)\.account/\1/')
            if [[ "$(cat "${state_f}" 2>/dev/null)" == "${acc_name}" ]] && \
               [[ "${running_ids}" == *" ${other_id} "* ]]; then
                ((used++))
            fi
        done

        if (( max_conn > used )); then
            total_free_slots=$((total_free_slots + max_conn - used))
        fi
    done

    echo "${total_free_slots}"
}

auto_best_connect() {
    print_banner
    print_section_header "Auto-Best Location Selector"

    local free_slots paid_slots total_slots
    free_slots=$(count_available_slots "free")
    paid_slots=$(count_available_slots "paid")
    total_slots=$((free_slots + paid_slots))

    if (( total_slots == 0 )); then
        log_err "No available account slots found."
        log_info "Add account(s) in [1] Account Login or stop an active location first."
        return 1
    fi

    echo -e "  ${C6}Available Account Slots:${NC} ${C1}${total_slots}${NC} ${GRAY}(Free: ${free_slots} | Paid: ${paid_slots})${NC}"
    log_info "Benchmarking Hide.me servers for lowest ping and 0% packet loss..."
    echo ""

    local running_ids
    running_ids=" $(get_running_node_ids) "

    local tmp_dir
    tmp_dir=$(mktemp -d)
    local results_file="${tmp_dir}/results.txt"
    touch "${results_file}"

    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        [[ "${running_ids}" == *" ${id} "* ]] && continue
        if [[ "${tier}" == "paid" && paid_slots -eq 0 ]]; then
            continue
        fi
        if [[ "${tier}" == "free" && free_slots -eq 0 && paid_slots -eq 0 ]]; then
            continue
        fi

        (
            local ping_out loss avg_ms
            ping_out=$(ping -c 4 -i 0.2 -W 2 "${host}" 2>/dev/null || true)
            loss=$(echo "${ping_out}" | grep -oE '[0-9]+% packet loss' | grep -oE '[0-9]+' | head -n 1 || echo "100")
            avg_ms=$(echo "${ping_out}" | awk -F'/' '/rtt|round-trip/{printf "%.1f", $5}' || echo "9999.0")
            [[ -z "${loss}" ]] && loss="100"
            [[ -z "${avg_ms}" ]] && avg_ms="9999.0"
            echo "${loss}|${avg_ms}|${id}|${code}|${name}|${tier}|${port}" > "${tmp_dir}/node_${id}.res"
        ) &
    done < "${HIDEROUTE_LOCATIONS_DB}"

    wait

    cat "${tmp_dir}"/node_*.res 2>/dev/null | sort -t'|' -k1,1n -k2,2n > "${results_file}" || true

    printf "  ${BOLD}${C1}%-4s %-11s %-22s %-8s %-10s %-10s${NC}\n" \
        "ID" "CODE" "LOCATION" "LOSS" "PING" "STATUS"
    echo -e "  ${C4}------------------------------------------------------------------------${NC}"

    local started=0
    while IFS='|' read -r loss avg_ms id code name tier port; do
        [[ -z "${id}" ]] && continue
        if (( started >= total_slots )); then
            break
        fi
        if (( loss >= 100 )); then
            continue
        fi

        local loss_color="${BGREEN}${loss}%${NC}"
        (( loss > 0 )) && loss_color="${YELLOW}${loss}%${NC}"

        printf "  ${C6}%-4s${NC} ${C1}%-11s${NC} %-22s %-17b ${C6}%-10s${NC} ${BGREEN}SELECTED${NC}\n" \
            "${id}" "${code}" "${name}" "${loss_color}" "${avg_ms}ms"

        if start_location "${id}" >/dev/null 2>&1; then
            ((started++))
        fi
    done < "${results_file}"

    rm -rf "${tmp_dir}"
    echo ""
    if (( started > 0 )); then
        log_ok "Connected ${started} best location(s) automatically."
    else
        log_err "Could not connect any location. Check server connectivity or account tokens."
    fi
}

show_dashboard() {
    print_banner
    print_section_header "Live Status Dashboard"

    local running_ids
    running_ids=" $(get_running_node_ids) "

    local tmp_ip_dir
    tmp_ip_dir=$(mktemp -d)
    while IFS='|' read -r id _ _ _ _ port _ _; do
        [[ -z "${id}" ]] && continue
        if [[ "${running_ids}" == *" ${id} "* ]]; then
            (
                local ip
                ip=$(curl -s --max-time 3 --socks5-hostname "127.0.0.1:${port}" https://api.ipify.org 2>/dev/null || true)
                echo "${ip}" > "${tmp_ip_dir}/ip_${id}"
            ) &
        fi
    done < "${HIDEROUTE_LOCATIONS_DB}"
    wait

    printf "  ${BOLD}${C1}%-3s %-10s %-6s %-7s %-12s %-9s %-17s %-15s${NC}\n" \
        "ID" "CODE" "STATE" "PORT" "CPU / RAM" "UPTIME" "DOWN / UP" "EXIT IP"
    echo -e "  ${C4}--------------------------------------------------------------------------------------${NC}"

    local active_count=0
    local total_count=0
    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        ((total_count++))

        if [[ "${running_ids}" == *" ${id} "* ]]; then
            ((active_count++))

            local pid_dir="${HIDEROUTE_STATE_DIR}/pids_${id}"
            local cpu_ram="0.0%/0M"
            if [[ -d "${pid_dir}" ]]; then
                local pids
                pids=$(cat "${pid_dir}"/*.pid 2>/dev/null | tr '\n' ',' | sed 's/,$//')
                if [[ -n "${pids}" ]]; then
                    cpu_ram=$(ps -p "${pids}" -o %cpu=,rss= 2>/dev/null | \
                        awk '{c+=$1; r+=$2} END {printf "%.1f%%/%.1fM", c, r/1024}')
                fi
            fi

            local active_ts
            active_ts=$(systemctl show -p ActiveEnterTimestampMonotonic --value "hideroute@${id}.service" 2>/dev/null || echo 0)
            local uptime_str="0s"
            if [[ -n "${active_ts}" && "${active_ts}" -gt 0 ]]; then
                local now_us
                now_us=$(awk '{printf "%.0f", $1*1000000}' /proc/uptime)
                local diff_s=$(( (now_us - active_ts) / 1000000 ))
                (( diff_s < 0 )) && diff_s=0
                if (( diff_s >= 3600 )); then
                    uptime_str="$((diff_s/3600))h$(((diff_s%3600)/60))m"
                elif (( diff_s >= 60 )); then
                    uptime_str="$((diff_s/60))m$((diff_s%60))s"
                else
                    uptime_str="${diff_s}s"
                fi
            fi

            local veth="vhr${id}h"
            local rx_b=0 tx_b=0
            [[ -r "/sys/class/net/${veth}/statistics/tx_bytes" ]] && rx_b=$(cat "/sys/class/net/${veth}/statistics/tx_bytes")
            [[ -r "/sys/class/net/${veth}/statistics/rx_bytes" ]] && tx_b=$(cat "/sys/class/net/${veth}/statistics/rx_bytes")
            local traffic_str="$(format_bytes "${rx_b}")/$(format_bytes "${tx_b}")"

            local exit_ip=""
            [[ -f "${tmp_ip_dir}/ip_${id}" ]] && exit_ip=$(cat "${tmp_ip_dir}/ip_${id}")
            if [[ -z "${exit_ip}" ]]; then
                exit_ip="${YELLOW}connecting...${NC}"
            else
                exit_ip="${C6}${exit_ip}${NC}"
            fi

            printf "  ${C6}%-3s${NC} ${C1}%-10s${NC} ${BGREEN}%-6s${NC} ${C6}%-7s${NC} %-12s %-9s %-17s %-20b\n" \
                "${id}" "${code}" "ON" "${port}" "${cpu_ram}" "${uptime_str}" "${traffic_str}" "${exit_ip}"
        else
            printf "  ${GRAY}%-3s %-10s %-6s %-7s %-12s %-9s %-17s %-15s${NC}\n" \
                "${id}" "${code}" "OFF" "${port}" "-" "-" "-" "-"
        fi
    done < "${HIDEROUTE_LOCATIONS_DB}"

    rm -rf "${tmp_ip_dir}"
    echo -e "  ${C4}--------------------------------------------------------------------------------------${NC}"
    echo -e "  ${C1}Active Nodes:${NC} ${C6}${active_count}/${total_count}${NC}   ${C4}|${NC}   ${C1}Auto-Reconnect:${NC} ${C6}ALWAYS ON${NC}"
}

start_locations_prompt() {
    print_banner
    print_section_header "Start Location(s)"
    list_locations_compact
    echo ""
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Enter Location ID(s)${NC} ${GRAY}(e.g. 1 or 1,2,5 or 1.4.8)${NC}: ")" input || exit 0
    [[ -z "${input}" ]] && return 0
    echo ""
    for id in $(parse_id_list "${input}"); do
        start_location "${id}"
    done
}

stop_locations_prompt() {
    print_banner
    print_section_header "Stop Active Location(s)"

    local running_ids
    running_ids=" $(get_running_node_ids) "
    local count=0

    printf "  ${BOLD}${C1}%-4s %-11s %-24s %-7s %-10s${NC}\n" \
        "ID" "CODE" "LOCATION" "PORT" "STATUS"
    echo -e "  ${C4}--------------------------------------------------------------${NC}"

    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        if [[ "${running_ids}" == *" ${id} "* ]]; then
            printf "  ${C6}%-4s${NC} ${C1}%-11s${NC} %-24s ${C6}%-7s${NC} ${BGREEN}%-10s${NC}\n" \
                "${id}" "${code}" "${name}" "${port}" "RUNNING"
            ((count++))
        fi
    done < "${HIDEROUTE_LOCATIONS_DB}"

    if (( count == 0 )); then
        echo -e "  ${GRAY}No active locations are currently running.${NC}"
        return 0
    fi

    echo ""
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Enter Location ID(s) or type ${C1}all${NC} ${C6}to stop all${NC}: ")" input || exit 0
    [[ -z "${input}" ]] && return 0
    echo ""
    if [[ "${input,,}" == "all" ]]; then
        stop_all_locations
        return 0
    fi
    for id in $(parse_id_list "${input}"); do
        stop_location "${id}"
    done
}

change_port_prompt() {
    print_banner
    print_section_header "Change Location SOCKS5 Port"
    list_locations_compact
    echo ""
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Location ID:${NC} ")" id || exit 0
    [[ -z "$(get_location_by_id "${id}")" ]] && { log_err "Invalid ID."; return 1; }
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}New Port [${PORT_MIN}-${PORT_MAX}]:${NC} ")" new_port || exit 0
    validate_port "${new_port}" || return 1

    update_location_field "${id}" 6 "${new_port}"
    if systemctl is-active --quiet "hideroute@${id}.service" 2>/dev/null; then
        systemctl restart "hideroute@${id}.service"
        log_ok "Port updated to 127.0.0.1:${new_port} and service restarted."
    else
        log_ok "Port updated to 127.0.0.1:${new_port}."
    fi
}
