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

print_start_results_table() {
    local -n rows_ref=$1
    local connected_cnt="$2"

    echo ""
    echo -e "  ${C4}╭────┬───────────┬──────────────────┬─────────────────┬─────────────────┬────────────────╮${NC}"
    printf "  ${C4}│${NC} ${BOLD}${C1}%-2s${NC} ${C4}│${NC} ${BOLD}${C1}%-9s${NC} ${C4}│${NC} ${BOLD}${C1}%-16s${NC} ${C4}│${NC} ${BOLD}${C1}%-15s${NC} ${C4}│${NC} ${BOLD}${C1}%-15s${NC} ${C4}│${NC} ${BOLD}${C1}%-14s${NC} ${C4}│${NC}\n" \
        "ID" "CODE" "LOCATION" "ENDPOINT" "EXIT IP" "PANEL SYNC"
    echo -e "  ${C4}├────┼───────────┼──────────────────┼─────────────────┼─────────────────┼────────────────┤${NC}"

    local row
    for row in "${rows_ref[@]}"; do
        local r_id r_code r_name r_port r_ip r_sync r_state
        IFS='|' read -r r_id r_code r_name r_port r_ip r_sync r_state <<< "${row}"
        local ip_col="${BGREEN}" sync_col="${TEAL}"
        case "${r_state}" in
            boot)    ip_col="${YELLOW}" ;;
            already) ip_col="${AMBER}" ;;
            fail)    ip_col="${BRED}" ;;
        esac
        [[ "${r_sync}" == "Standalone" || "${r_sync}" == "-" ]] && sync_col="${GRAY}"
        printf "  ${C4}│${NC} ${C6}%-2s${NC} ${C4}│${NC} ${C1}%-9s${NC} ${C4}│${NC} ${C6}%-16s${NC} ${C4}│${NC} ${C6}%-15s${NC} ${C4}│${NC} ${ip_col}%-15s${NC} ${C4}│${NC} ${sync_col}%-14s${NC} ${C4}│${NC}\n" \
            "${r_id:0:2}" "${r_code:0:9}" "${r_name:0:16}" "127.0.0.1:${r_port}" "${r_ip:0:15}" "${r_sync:0:14}"
    done

    local wd_text="OFF" wd_col="${BRED}"
    if systemctl is-active --quiet hideroute-watchdog.timer 2>/dev/null; then
        wd_text="ON"
        wd_col="${BGREEN}"
    fi
    local conn_str="${connected_cnt} node(s)"
    echo -e "  ${C4}├────┴───────────┴──────────────────┴─────────────────┴─────────────────┴────────────────┤${NC}"
    printf "  ${C4}│${NC}  ${C1}Connected:${NC} ${BGREEN}%-12s${NC} ${C4}│${NC}  ${C1}Outbound Tag:${NC} ${C6}%-17s${NC} ${C4}│${NC}  ${C1}Watchdog:${NC} ${wd_col}%-3s${NC}           ${C4}│${NC}\n" \
        "${conn_str}" "HideRoute-<CODE>" "${wd_text}"
    echo -e "  ${C4}╰────────────────────────────────────────────────────────────────────────────────────────╯${NC}"
}

print_stop_results_table() {
    local -n srows_ref=$1
    local stopped_cnt="$2"

    echo ""
    echo -e "  ${C4}╭────┬───────────┬──────────────────┬─────────────────┬─────────────────┬────────────────╮${NC}"
    printf "  ${C4}│${NC} ${BOLD}${C1}%-2s${NC} ${C4}│${NC} ${BOLD}${C1}%-9s${NC} ${C4}│${NC} ${BOLD}${C1}%-16s${NC} ${C4}│${NC} ${BOLD}${C1}%-15s${NC} ${C4}│${NC} ${BOLD}${C1}%-15s${NC} ${C4}│${NC} ${BOLD}${C1}%-14s${NC} ${C4}│${NC}\n" \
        "ID" "CODE" "LOCATION" "ENDPOINT" "STATE" "PANEL SYNC"
    echo -e "  ${C4}├────┼───────────┼──────────────────┼─────────────────┼─────────────────┼────────────────┤${NC}"

    local row
    for row in "${srows_ref[@]}"; do
        local r_id r_code r_name r_port r_state r_sync
        IFS='|' read -r r_id r_code r_name r_port r_state r_sync <<< "${row}"
        local sync_col="${TEAL}"
        [[ "${r_sync}" == "Standalone" || "${r_sync}" == "-" ]] && sync_col="${GRAY}"
        printf "  ${C4}│${NC} ${C6}%-2s${NC} ${C4}│${NC} ${C1}%-9s${NC} ${C4}│${NC} ${C6}%-16s${NC} ${C4}│${NC} ${GRAY}%-15s${NC} ${C4}│${NC} ${BRED}%-15s${NC} ${C4}│${NC} ${sync_col}%-14s${NC} ${C4}│${NC}\n" \
            "${r_id:0:2}" "${r_code:0:9}" "${r_name:0:16}" "127.0.0.1:${r_port}" "${r_state:0:15}" "${r_sync:0:14}"
    done

    local stop_str="${stopped_cnt} node(s) stopped"
    echo -e "  ${C4}├────┴───────────┴──────────────────┴─────────────────┴─────────────────┴────────────────┤${NC}"
    printf "  ${C4}│${NC}  ${C1}Summary:${NC} ${C6}%-76s${NC} ${C4}│${NC}\n" "${stop_str}"
    echo -e "  ${C4}╰────────────────────────────────────────────────────────────────────────────────────────╯${NC}"
}

LAST_START_ROW=""

start_location() {
    local id="$1"
    local reload_flag="${2:-reload}"
    local quiet_ui="${3:-verbose}"
    LAST_START_ROW=""

    local loc_line
    loc_line=$(get_location_by_id "${id}")
    if [[ -z "${loc_line}" ]]; then
        [[ "${quiet_ui}" != "quiet" ]] && log_err "Location ID #${id} does not exist."
        return 1
    fi
    IFS='|' read -r _ code name tier host port bw acc <<< "${loc_line}"

    if systemctl is-active --quiet "hideroute@${id}.service" 2>/dev/null; then
        LAST_START_ROW="${id}|${code}|${name}|${port}|ALREADY ON|-|already"
        [[ "${quiet_ui}" != "quiet" ]] && log_warn "Location #${id} (${code}) is already running on 127.0.0.1:${port}."
        return 0
    fi

    local selected_acc
    if ! selected_acc=$(select_account_for_location "${id}"); then
        LAST_START_ROW="${id}|${code}|${name}|${port}|NO FREE SLOT|-|fail"
        if [[ "${quiet_ui}" != "quiet" ]]; then
            log_err "No available Hide.me account with free slots for #${id} (${code}, tier: ${tier})."
            log_info "Go to [1] Account Login to add an account."
        fi
        return 1
    fi

    echo "${selected_acc}" > "${HIDEROUTE_STATE_DIR}/loc_${id}.account"
    [[ ! -f /etc/systemd/system/hideroute@.service ]] && install_systemd_template
    ensure_watchdog_running

    systemctl --no-ask-password enable "hideroute@${id}.service" >/dev/null 2>&1
    systemctl --no-ask-password start "hideroute@${id}.service"

    printf "  ${C1}[..]${NC} ${C6}Connecting #%-2s (%s) on 127.0.0.1:%s...${NC}\r" "${id}" "${name}" "${port}"
    local host_ip
    host_ip=$(get_host_public_ip 2>/dev/null || true)
    local waited=0
    local exit_ip=""
    while (( waited < 22 )); do
        sleep 1
        ((waited++))
        if ! systemctl is-active --quiet "hideroute@${id}.service" 2>/dev/null; then
            printf "\r\033[K"
            LAST_START_ROW="${id}|${code}|${name}|${port}|FAILED|-|fail"
            log_err "Node #${id} (${code}) failed to start. Recent log:"
            tail -n 12 "${HIDEROUTE_LOG_DIR}/loc_${id}.log" 2>/dev/null || true
            return 1
        fi
        if ip netns exec "hr_${id}" ip route get 1.1.1.1 2>/dev/null | grep -qE 'dev (vpn|wg[0-9])'; then
            local cand_ip
            cand_ip=$(fetch_exit_ip "${port}" 2 || true)
            if [[ -n "${cand_ip}" && ( -z "${host_ip}" || "${cand_ip}" != "${host_ip}" ) ]]; then
                exit_ip="${cand_ip}"
                break
            fi
        fi
    done
    printf "\r\033[K"

    panel_sync_upsert "${code}" "${port}" "${reload_flag}" "quiet"
    local sync_cell="${LAST_PANEL_SYNC_LABEL}"
    [[ "${sync_cell}" != "Standalone" ]] && sync_cell="${sync_cell} (OK)"

    if [[ -n "${exit_ip}" ]]; then
        LAST_START_ROW="${id}|${code}|${name}|${port}|${exit_ip}|${sync_cell}|ok"
    else
        LAST_START_ROW="${id}|${code}|${name}|${port}|initializing...|${sync_cell}|boot"
    fi
}

LAST_STOP_ROW=""

stop_location() {
    local id="$1"
    local reload_flag="${2:-reload}"
    local quiet_ui="${3:-verbose}"
    LAST_STOP_ROW=""

    local loc_line
    loc_line=$(get_location_by_id "${id}")
    if [[ -z "${loc_line}" ]]; then
        [[ "${quiet_ui}" != "quiet" ]] && log_err "Location ID #${id} not found."
        return 1
    fi
    IFS='|' read -r _ code name tier host port bw acc <<< "${loc_line}"

    systemctl --no-ask-password stop "hideroute@${id}.service" 2>/dev/null || true
    systemctl --no-ask-password disable "hideroute@${id}.service" >/dev/null 2>&1 || true
    rm -f "${HIDEROUTE_STATE_DIR}/loc_${id}.account" "${HIDEROUTE_STATE_DIR}/loc_${id}.server_ip"
    panel_sync_remove "${code}" "${reload_flag}" "quiet"
    local sync_cell="${LAST_PANEL_SYNC_LABEL}"
    [[ "${sync_cell}" != "Standalone" ]] && sync_cell="${sync_cell} (Del)"
    LAST_STOP_ROW="${id}|${code}|${name}|${port}|STOPPED|${sync_cell}"
}

stop_all_locations() {
    local running_ids
    running_ids=$(get_running_node_ids)
    if [[ -z "${running_ids// /}" ]]; then
        log_warn "No active locations are running."
        return 0
    fi
    local stop_rows=()
    local count=0
    local id loc_line code name tier host port bw acc
    for id in ${running_ids}; do
        loc_line=$(get_location_by_id "${id}")
        systemctl --no-ask-password stop "hideroute@${id}.service" 2>/dev/null || true
        systemctl --no-ask-password disable "hideroute@${id}.service" >/dev/null 2>&1 || true
        rm -f "${HIDEROUTE_STATE_DIR}/loc_${id}.account" "${HIDEROUTE_STATE_DIR}/loc_${id}.server_ip"
        if [[ -n "${loc_line}" ]]; then
            IFS='|' read -r _ code name tier host port bw acc <<< "${loc_line}"
            stop_rows+=("${id}|${code}|${name}|${port}|STOPPED|")
            ((count++))
        fi
    done
    panel_sync_remove_all "quiet"
    local sync_cell="${LAST_PANEL_SYNC_LABEL}"
    [[ "${sync_cell}" != "Standalone" ]] && sync_cell="${sync_cell} (Del)"
    local final_rows=()
    local r
    for r in "${stop_rows[@]}"; do
        final_rows+=("${r}${sync_cell}")
    done
    print_stop_results_table final_rows "${count}"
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

    echo -e "  ${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
    printf "  ${C4}│${NC}  ${C1}Available Slots :${NC}  ${BGREEN}%-4s${NC}  ${GRAY}(Free: %-2s | Paid: %-2s)${NC}                      ${C4}│${NC}\n" \
        "${total_slots}" "${free_slots}" "${paid_slots}"
    echo -e "  ${C4}│${NC}  ${C1}Selection Mode  :${NC}  ${GRAY}Parallel ping benchmark • Lowest ping & 0% loss${NC}  ${C4}│${NC}"
    echo -e "  ${C4}╰──────────────────────────────────────────────────────────────────────╯${NC}"
    echo ""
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

    echo -e "  ${C4}╭────┬───────────┬──────────────────────┬────────┬──────────┬──────────╮${NC}"
    printf "  ${C4}│${NC} ${BOLD}${C1}%-2s${NC} ${C4}│${NC} ${BOLD}${C1}%-9s${NC} ${C4}│${NC} ${BOLD}${C1}%-20s${NC} ${C4}│${NC} ${BOLD}${C1}%-6s${NC} ${C4}│${NC} ${BOLD}${C1}%-8s${NC} ${C4}│${NC} ${BOLD}${C1}%-8s${NC} ${C4}│${NC}\n" \
        "ID" "CODE" "LOCATION" "LOSS" "PING" "PICK"
    echo -e "  ${C4}├────┼───────────┼──────────────────────┼────────┼──────────┼──────────┤${NC}"

    local started=0
    local start_rows=()
    local picked_ids=()
    while IFS='|' read -r loss avg_ms id code name tier port; do
        [[ -z "${id}" ]] && continue
        (( ${#picked_ids[@]} >= total_slots )) && break
        (( loss >= 100 )) && continue

        local loss_col="${BGREEN}"
        (( loss > 0 )) && loss_col="${YELLOW}"

        printf "  ${C4}│${NC} ${C6}%-2s${NC} ${C4}│${NC} ${C1}%-9s${NC} ${C4}│${NC} ${C6}%-20s${NC} ${C4}│${NC} ${loss_col}%-6s${NC} ${C4}│${NC} ${TEAL}%-8s${NC} ${C4}│${NC} ${BGREEN}%-8s${NC} ${C4}│${NC}\n" \
            "${id:0:2}" "${code:0:9}" "${name:0:20}" "${loss}%" "${avg_ms}ms" "SELECTED"
        picked_ids+=("${id}")
    done < "${results_file}"

    echo -e "  ${C4}╰────┴───────────┴──────────────────────┴────────┴──────────┴──────────╯${NC}"
    rm -rf "${tmp_dir}"

    if (( ${#picked_ids[@]} == 0 )); then
        echo ""
        log_err "Could not find reachable locations. Check server connectivity."
        return 1
    fi

    echo ""
    local pid_item
    for pid_item in "${picked_ids[@]}"; do
        if start_location "${pid_item}" "no-reload" "quiet"; then
            ((started++))
            [[ -n "${LAST_START_ROW}" ]] && start_rows+=("${LAST_START_ROW}")
        elif [[ -n "${LAST_START_ROW}" ]]; then
            start_rows+=("${LAST_START_ROW}")
        fi
    done

    (( started > 0 )) && panel_sync_reload_all

    if (( ${#start_rows[@]} > 0 )); then
        print_start_results_table start_rows "${started}"
    else
        log_err "Could not connect any location. Check account tokens."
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
                ip=$(fetch_exit_ip "${port}" 3 || true)
                echo "${ip}" > "${tmp_ip_dir}/ip_${id}"
            ) &
        fi
    done < "${HIDEROUTE_LOCATIONS_DB}"
    wait

    echo -e "  ${C4}╭────┬───────────┬───────┬───────┬──────────────┬─────────┬───────────────────┬─────────────────╮${NC}"
    printf "  ${C4}│${NC} ${BOLD}${C1}%-2s${NC} ${C4}│${NC} ${BOLD}${C1}%-9s${NC} ${C4}│${NC} ${BOLD}${C1}%-5s${NC} ${C4}│${NC} ${BOLD}${C1}%-5s${NC} ${C4}│${NC} ${BOLD}${C1}%-12s${NC} ${C4}│${NC} ${BOLD}${C1}%-7s${NC} ${C4}│${NC} ${BOLD}${C1}%-17s${NC} ${C4}│${NC} ${BOLD}${C1}%-15s${NC} ${C4}│${NC}\n" \
        "ID" "CODE" "STATE" "PORT" "CPU / RAM" "UPTIME" "DOWN / UP" "EXIT IP"
    echo -e "  ${C4}├────┼───────────┼───────┼───────┼──────────────┼─────────┼───────────────────┼─────────────────┤${NC}"

    local active_count=0
    local total_count=0
    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        ((total_count++))

        if [[ "${running_ids}" == *" ${id} "* ]]; then
            ((active_count++))

            local pid_dir="${HIDEROUTE_STATE_DIR}/pids_${id}"
            local cpu_ram="0.0% / 0.0M"
            if [[ -d "${pid_dir}" ]]; then
                local pids
                pids=$(cat "${pid_dir}"/*.pid 2>/dev/null | tr '\n' ',' | sed 's/,$//')
                if [[ -n "${pids}" ]]; then
                    cpu_ram=$(ps -p "${pids}" -o %cpu=,rss= 2>/dev/null | \
                        awk '{c+=$1; r+=$2} END {if (NR>0) printf "%.1f%% / %.1fM", c, r/1024; else print "0.0% / 0.0M"}')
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

            local exit_ip="" ip_color="${C6}" ip_text=""
            [[ -f "${tmp_ip_dir}/ip_${id}" ]] && exit_ip=$(cat "${tmp_ip_dir}/ip_${id}")
            if [[ -z "${exit_ip}" ]]; then
                ip_color="${YELLOW}"
                ip_text="connecting..."
            else
                ip_text="${exit_ip}"
            fi

            printf "  ${C4}│${NC} ${C6}%-2s${NC} ${C4}│${NC} ${C1}%-9s${NC} ${C4}│${NC} ${BGREEN}%-5s${NC} ${C4}│${NC} ${C6}%-5s${NC} ${C4}│${NC} ${TEAL}%-12s${NC} ${C4}│${NC} ${C6}%-7s${NC} ${C4}│${NC} ${C6}%-17s${NC} ${C4}│${NC} ${ip_color}%-15s${NC} ${C4}│${NC}\n" \
                "${id:0:2}" "${code:0:9}" "ON" "${port:0:5}" "${cpu_ram:0:12}" "${uptime_str:0:7}" "${traffic_str:0:17}" "${ip_text:0:15}"
        else
            printf "  ${C4}│${NC} ${GRAY}%-2s${NC} ${C4}│${NC} ${GRAY}%-9s${NC} ${C4}│${NC} ${GRAY}%-5s${NC} ${C4}│${NC} ${GRAY}%-5s${NC} ${C4}│${NC} ${GRAY}%-12s${NC} ${C4}│${NC} ${GRAY}%-7s${NC} ${C4}│${NC} ${GRAY}%-17s${NC} ${C4}│${NC} ${GRAY}%-15s${NC} ${C4}│${NC}\n" \
                "${id:0:2}" "${code:0:9}" "OFF" "${port:0:5}" "-" "-" "-" "-"
        fi
    done < "${HIDEROUTE_LOCATIONS_DB}"

    rm -rf "${tmp_ip_dir}"
    local wd_text="OFF" wd_color="${BRED}"
    if systemctl is-active --quiet hideroute-watchdog.timer 2>/dev/null; then
        wd_text="ON"
        wd_color="${BGREEN}"
    fi
    local panels_str
    panels_str=$(detect_installed_panels)
    [[ -z "${panels_str}" ]] && panels_str="Standalone"
    local nodes_summary="${active_count}/${total_count}"

    echo -e "  ${C4}├────┴───────────┴───────┴───────┴──────────────┴─────────┴───────────────────┴─────────────────┤${NC}"
    printf "  ${C4}│${NC}  ${C1}Active Nodes:${NC} ${C6}%-10s${NC} ${C4}│${NC}  ${C1}Watchdog:${NC} ${wd_color}%-5s${NC} ${C4}│${NC}  ${C1}Panel Sync:${NC} ${TEAL}%-33s${NC} ${C4}│${NC}\n" \
        "${nodes_summary}" "${wd_text}" "${panels_str:0:33}"
    echo -e "  ${C4}╰───────────────────────────────────────────────────────────────────────────────────────────────╯${NC}"
}

start_locations_prompt() {
    print_banner
    print_section_header "Start Location(s)"
    list_locations_compact
    echo ""
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Enter Location ID(s)${NC} ${GRAY}(e.g. 1 or 1,2,5 or 1-3)${NC}: ")" input || exit 0
    [[ -z "${input}" ]] && return 0
    echo ""
    local ids
    ids=($(parse_id_list "${input}"))
    if (( ${#ids[@]} == 0 )); then
        log_warn "No valid Location IDs entered."
        return 0
    fi
    local started=0
    local start_rows=()
    local id
    for id in "${ids[@]}"; do
        if start_location "${id}" "no-reload" "quiet"; then
            [[ -n "${LAST_START_ROW}" ]] && start_rows+=("${LAST_START_ROW}")
            [[ "${LAST_START_ROW}" != *"|already" ]] && ((started++))
        elif [[ -n "${LAST_START_ROW}" ]]; then
            start_rows+=("${LAST_START_ROW}")
        fi
    done
    (( started > 0 )) && panel_sync_reload_all
    (( ${#start_rows[@]} > 0 )) && print_start_results_table start_rows "${started}"
}

stop_locations_prompt() {
    print_banner
    print_section_header "Stop Active Location(s)"

    local running_ids
    running_ids=" $(get_running_node_ids) "
    if [[ -z "${running_ids// /}" ]]; then
        log_warn "No active locations are currently running."
        return 0
    fi

    echo -e "  ${C4}╭─────┬───────────┬─────────────────────┬───────────────────┬──────────────╮${NC}"
    printf "  ${C4}│${NC} ${BOLD}${C1}%-3s${NC} ${C4}│${NC} ${BOLD}${C1}%-9s${NC} ${C4}│${NC} ${BOLD}${C1}%-19s${NC} ${C4}│${NC} ${BOLD}${C1}%-17s${NC} ${C4}│${NC} ${BOLD}${C1}%-12s${NC} ${C4}│${NC}\n" \
        "ID" "CODE" "LOCATION" "ENDPOINT" "STATUS"
    echo -e "  ${C4}├─────┼───────────┼─────────────────────┼───────────────────┼──────────────┤${NC}"

    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        if [[ "${running_ids}" == *" ${id} "* ]]; then
            printf "  ${C4}│${NC} ${C6}%-3s${NC} ${C4}│${NC} ${C1}%-9s${NC} ${C4}│${NC} ${C6}%-19s${NC} ${C4}│${NC} ${C6}%-17s${NC} ${C4}│${NC} ${BGREEN}%-12s${NC} ${C4}│${NC}\n" \
                "${id:0:3}" "${code:0:9}" "${name:0:19}" "127.0.0.1:${port}" "RUNNING"
        fi
    done < "${HIDEROUTE_LOCATIONS_DB}"
    echo -e "  ${C4}╰─────┴───────────┴─────────────────────┴───────────────────┴──────────────╯${NC}"

    echo ""
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Enter Location ID(s) or type ${C1}all${NC} ${C6}to stop all${NC}: ")" input || exit 0
    [[ -z "${input}" ]] && return 0
    echo ""
    if [[ "${input,,}" == "all" ]]; then
        stop_all_locations
        return 0
    fi
    local ids
    ids=($(parse_id_list "${input}"))
    if (( ${#ids[@]} == 0 )); then
        log_warn "No valid Location IDs entered."
        return 0
    fi
    local stopped=0
    local stop_rows=()
    local id
    for id in "${ids[@]}"; do
        if stop_location "${id}" "no-reload" "quiet"; then
            ((stopped++))
            [[ -n "${LAST_STOP_ROW}" ]] && stop_rows+=("${LAST_STOP_ROW}")
        fi
    done
    (( stopped > 0 )) && panel_sync_reload_all
    (( ${#stop_rows[@]} > 0 )) && print_stop_results_table stop_rows "${stopped}"
}

change_port_prompt() {
    print_banner
    print_section_header "Change Location SOCKS5 Port"
    list_locations_compact
    echo ""
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Location ID:${NC} ")" id || exit 0
    local loc_line
    loc_line=$(get_location_by_id "${id}")
    [[ -z "${loc_line}" ]] && { log_err "Invalid ID."; return 1; }
    IFS='|' read -r _ code name tier host old_port bw acc <<< "${loc_line}"

    read -rp "$(echo -e "  ${C1}>${NC} ${C6}New Port [${PORT_MIN}-${PORT_MAX}]:${NC} ")" new_port || exit 0
    validate_port "${new_port}" || return 1

    update_location_field "${id}" 6 "${new_port}"
    local status_msg="Saved (node stopped)"
    if systemctl is-active --quiet "hideroute@${id}.service" 2>/dev/null; then
        systemctl --no-ask-password restart "hideroute@${id}.service"
        panel_sync_upsert "${code}" "${new_port}" "reload" "quiet"
        if [[ "${LAST_PANEL_SYNC_LABEL}" != "Standalone" ]]; then
            status_msg="Restarted | ${LAST_PANEL_SYNC_LABEL} OK"
        else
            status_msg="Service restarted"
        fi
    fi

    local card_title="Port Updated  |  ${name} (${code})"
    echo ""
    echo -e "  ${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
    printf "  ${C4}│${NC}  ${BOLD}${C6}%-66s${NC}  ${C4}│${NC}\n" "${card_title:0:66}"
    echo -e "  ${C4}├──────────────┬────────────────────────┬──────────────────────────────┤${NC}"
    printf "  ${C4}│${NC}  ${BOLD}${C1}%-11s${NC} ${C4}│${NC}  ${BOLD}${C1}%-21s${NC} ${C4}│${NC}  ${BOLD}${C1}%-27s${NC} ${C4}│${NC}\n" \
        "OLD PORT" "NEW ENDPOINT" "STATUS"
    echo -e "  ${C4}├──────────────┼────────────────────────┼──────────────────────────────┤${NC}"
    printf "  ${C4}│${NC}  ${GRAY}%-11s${NC} ${C4}│${NC}  ${BGREEN}%-21s${NC} ${C4}│${NC}  ${TEAL}%-27s${NC} ${C4}│${NC}\n" \
        "${old_port}" "127.0.0.1:${new_port}" "${status_msg:0:27}"
    echo -e "  ${C4}╰──────────────┴────────────────────────┴──────────────────────────────╯${NC}"
}

rotate_location_ip() {
    local id="$1"
    local loc_line
    loc_line=$(get_location_by_id "${id}")
    if [[ -z "${loc_line}" ]]; then
        log_err "Location ID #${id} not found."
        return 1
    fi
    IFS='|' read -r _ code name tier host port bw acc <<< "${loc_line}"

    if ! systemctl is-active --quiet "hideroute@${id}.service" 2>/dev/null; then
        log_err "Location #${id} (${code}) is not running. Start it first."
        return 1
    fi

    log_info "Inspecting active server for #${id} (${name})..."
    local host_ip
    host_ip=$(get_host_public_ip 2>/dev/null || true)

    local orig_ip orig_ping orig_geo
    orig_ip=$(fetch_exit_ip "${port}" 4 || true)
    if [[ -n "${orig_ip}" && ( -z "${host_ip}" || "${orig_ip}" != "${host_ip}" ) ]]; then
        orig_ping=$(measure_ping_ms "${port}")
        orig_geo=$(fetch_geo_info "${orig_ip}" 25)
    else
        orig_ip="connecting..."
        orig_ping="-"
        orig_geo="-"
    fi

    local pin_file="${HIDEROUTE_STATE_DIR}/loc_${id}.server_ip"
    local orig_pin=""
    [[ -f "${pin_file}" ]] && orig_pin=$(tr -d '[:space:]' < "${pin_file}" 2>/dev/null || true)

    local active_ep=""
    if [[ -n "${orig_pin}" ]]; then
        active_ep="${orig_pin}"
    elif [[ -f "${HIDEROUTE_LOG_DIR}/loc_${id}.log" ]]; then
        active_ep=$(tail -n 40 "${HIDEROUTE_LOG_DIR}/loc_${id}.log" 2>/dev/null \
            | grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}:432' | tail -n 1 | cut -d':' -f1 || true)
    fi

    local pool=()
    local p_ip
    while IFS= read -r p_ip; do
        [[ -n "${p_ip}" ]] && pool+=("${p_ip}")
    done < <(resolve_host_pool "${host}")

    local seen_exit_ips=" ${orig_ip} "
    local seen_endpoints=" ${active_ep} "
    local pool_idx=0

    while true; do
        [[ -t 0 ]] || exit 0
        local target_pin=""
        local attempt=0
        local new_ip="" new_ping="-" new_geo="-"

        while (( attempt < 3 )); do
            ((attempt++))
            target_pin=""
            if (( ${#pool[@]} > 1 )); then
                local tries=0
                while (( tries < ${#pool[@]} )); do
                    local cand="${pool[$((pool_idx % ${#pool[@]}))]}"
                    ((pool_idx++))
                    ((tries++))
                    if [[ "${seen_endpoints}" != *" ${cand} "* ]]; then
                        target_pin="${cand}"
                        seen_endpoints+="${cand} "
                        break
                    fi
                done
            fi

            if [[ -n "${target_pin}" ]]; then
                echo "${target_pin}" > "${pin_file}"
                log_info "Reconnecting #${id} (${code}) via ${code} server ${target_pin} (${attempt}/3)..."
            else
                rm -f "${pin_file}"
                log_info "Reconnecting #${id} (${code}) to obtain a fresh ${code} IP (${attempt}/3)..."
            fi

            systemctl --no-ask-password stop "hideroute@${id}.service" 2>/dev/null || true
            sleep 2
            systemctl --no-ask-password start "hideroute@${id}.service"

            local waited=0
            new_ip=""
            while (( waited < 22 )); do
                sleep 1
                ((waited++))
                systemctl is-active --quiet "hideroute@${id}.service" 2>/dev/null || break
                if ip netns exec "hr_${id}" ip route get 1.1.1.1 2>/dev/null | grep -qE 'dev (vpn|wg[0-9])'; then
                    local cand_exit
                    cand_exit=$(fetch_exit_ip "${port}" 2 || true)
                    if [[ -n "${cand_exit}" && ( -z "${host_ip}" || "${cand_exit}" != "${host_ip}" ) ]]; then
                        new_ip="${cand_exit}"
                        break
                    fi
                fi
            done

            if [[ -n "${new_ip}" && "${seen_exit_ips}" != *" ${new_ip} "* ]]; then
                seen_exit_ips+="${new_ip} "
                new_ping=$(measure_ping_ms "${port}")
                new_geo=$(fetch_geo_info "${new_ip}" 25)
                break
            elif [[ -n "${new_ip}" ]]; then
                new_ping=$(measure_ping_ms "${port}")
                new_geo=$(fetch_geo_info "${new_ip}" 25)
            fi
        done

        if [[ -z "${new_ip}" ]]; then
            log_warn "Could not reach a fresh server right now."
            echo ""
            read -rp "$(echo -e "  ${C1}>${NC} ${C6}Try again? [y/N]:${NC} ")" retry_ans || exit 0
            if [[ "${retry_ans,,}" == "y" || "${retry_ans,,}" == "yes" ]]; then
                echo ""
                continue
            fi
            if [[ -n "${orig_pin}" ]]; then
                echo "${orig_pin}" > "${pin_file}"
            else
                rm -f "${pin_file}"
            fi
            systemctl --no-ask-password restart "hideroute@${id}.service"
            log_ok "Restored default connection for ${name} (${code})."
            return 0
        fi

        local title_line="${name} (${code})  |  Port ${port}"
        local new_ping_color="${TEAL}"
        local cur_num="${orig_ping%ms}"
        local new_num="${new_ping%ms}"
        if [[ "${cur_num}" =~ ^[0-9]+$ && "${new_num}" =~ ^[0-9]+$ ]]; then
            if (( new_num < cur_num )); then
                new_ping_color="${BGREEN}"
            elif (( new_num > cur_num + 50 )); then
                new_ping_color="${AMBER}"
            fi
        fi

        echo ""
        echo -e "  ${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
        printf "  ${C4}│${NC}  ${BOLD}${C6}%-66s${NC}  ${C4}│${NC}\n" "${title_line:0:66}"
        echo -e "  ${C4}├────────────┬──────────────────┬─────────┬────────────────────────────┤${NC}"
        printf "  ${C4}│${NC}  ${BOLD}${C1}%-9s${NC} ${C4}│${NC}  ${BOLD}${C1}%-15s${NC} ${C4}│${NC}  ${BOLD}${C1}%-6s${NC} ${C4}│${NC}  ${BOLD}${C1}%-25s${NC} ${C4}│${NC}\n" \
            "SERVER" "IP ADDRESS" "PING" "CITY / DATACENTER"
        echo -e "  ${C4}├────────────┼──────────────────┼─────────┼────────────────────────────┤${NC}"
        printf "  ${C4}│${NC}  ${GRAY}%-9s${NC} ${C4}│${NC}  ${C6}%-15s${NC} ${C4}│${NC}  ${GRAY}%-6s${NC} ${C4}│${NC}  ${GRAY}%-25s${NC} ${C4}│${NC}\n" \
            "PREVIOUS" "${orig_ip:0:15}" "${orig_ping:0:6}" "${orig_geo:0:25}"
        printf "  ${C4}│${NC}  ${BGREEN}%-9s${NC} ${C4}│${NC}  ${WHITE}%-15s${NC} ${C4}│${NC}  ${new_ping_color}%-6s${NC} ${C4}│${NC}  ${C6}%-25s${NC} ${C4}│${NC}\n" \
            "ACTIVE IP" "${new_ip:0:15}" "${new_ping:0:6}" "${new_geo:0:25}"
        echo -e "  ${C4}╰────────────┴──────────────────┴─────────┴────────────────────────────╯${NC}"
        if [[ "${new_ip}" == "${orig_ip}" ]]; then
            echo -e "  ${YELLOW}[NOTE]${NC} ${GRAY}Hide.me returned the same exit IP (pool size: ${#pool[@]}). Press [n] to retry.${NC}"
        fi
        echo ""

        read -rp "$(echo -e "  ${C1}>${NC} ${C6}Keep this IP?${NC}  ${BGREEN}[y]${NC} ${C6}Keep${NC}  ${C4}│${NC}  ${AMBER}[n]${NC} ${C6}Try Next IP${NC}: ")" ans || exit 0
        case "${ans,,}" in
            n|no)
                echo ""
                continue
                ;;
            *)
                echo ""
                echo -e "  ${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
                printf "  ${C4}│${NC}  ${BGREEN}%-66s${NC}  ${C4}│${NC}\n" "Active IP Saved  |  ${name} (${code})  |  Port ${port}"
                echo -e "  ${C4}├────────────┬──────────────────┬─────────┬────────────────────────────┤${NC}"
                printf "  ${C4}│${NC}  ${BGREEN}%-9s${NC} ${C4}│${NC}  ${WHITE}%-15s${NC} ${C4}│${NC}  ${TEAL}%-6s${NC} ${C4}│${NC}  ${C6}%-25s${NC} ${C4}│${NC}\n" \
                    "ACTIVE" "${new_ip:0:15}" "${new_ping:0:6}" "${new_geo:0:25}"
                echo -e "  ${C4}╰────────────┴──────────────────┴─────────┴────────────────────────────╯${NC}"
                return 0
                ;;
        esac
    done
}

rotate_ip_prompt() {
    print_banner
    print_section_header "Change IP (Rotate)"

    local running_ids
    running_ids=" $(get_running_node_ids) "
    if [[ -z "${running_ids// /}" ]]; then
        log_warn "No active locations are currently running."
        return 0
    fi

    local tmp_ip_dir
    tmp_ip_dir=$(mktemp -d)
    while IFS='|' read -r id _ _ _ _ port _ _; do
        [[ -z "${id}" ]] && continue
        if [[ "${running_ids}" == *" ${id} "* ]]; then
            (
                local ip
                ip=$(fetch_exit_ip "${port}" 3 || echo "connecting...")
                echo "${ip:-connecting...}" > "${tmp_ip_dir}/ip_${id}"
            ) &
        fi
    done < "${HIDEROUTE_LOCATIONS_DB}"
    wait

    echo -e "  ${C4}╭─────┬───────────┬──────────────────────┬─────────┬───────────────────────╮${NC}"
    printf "  ${C4}│${NC} ${BOLD}${C1}%-3s${NC} ${C4}│${NC} ${BOLD}${C1}%-9s${NC} ${C4}│${NC} ${BOLD}${C1}%-20s${NC} ${C4}│${NC} ${BOLD}${C1}%-7s${NC} ${C4}│${NC} ${BOLD}${C1}%-21s${NC} ${C4}│${NC}\n" \
        "ID" "CODE" "LOCATION" "PORT" "CURRENT IP"
    echo -e "  ${C4}├─────┼───────────┼──────────────────────┼─────────┼───────────────────────┤${NC}"

    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        if [[ "${running_ids}" == *" ${id} "* ]]; then
            local cur_ip="connecting..." ip_color="${C6}"
            [[ -f "${tmp_ip_dir}/ip_${id}" ]] && cur_ip=$(cat "${tmp_ip_dir}/ip_${id}")
            [[ "${cur_ip}" == "connecting..." ]] && ip_color="${YELLOW}"
            printf "  ${C4}│${NC} ${C6}%-3s${NC} ${C4}│${NC} ${C1}%-9s${NC} ${C4}│${NC} ${C6}%-20s${NC} ${C4}│${NC} ${C6}%-7s${NC} ${C4}│${NC} ${ip_color}%-21s${NC} ${C4}│${NC}\n" \
                "${id:0:3}" "${code:0:9}" "${name:0:20}" "${port:0:7}" "${cur_ip:0:21}"
        fi
    done < "${HIDEROUTE_LOCATIONS_DB}"
    rm -rf "${tmp_ip_dir}"
    echo -e "  ${C4}╰─────┴───────────┴──────────────────────┴─────────┴───────────────────────╯${NC}"

    echo ""
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Enter Location ID to change IP:${NC} ")" id || exit 0
    [[ -z "${id}" ]] && return 0
    echo ""
    rotate_location_ip "${id}"
}
