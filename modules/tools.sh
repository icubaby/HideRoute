#!/usr/bin/env bash

run_speed_and_ping_test() {
    print_banner
    print_section_header "Speed, Ping & Packet Loss Test"

    local running_ids
    running_ids=" $(get_running_node_ids) "

    printf "  ${BOLD}${C1}%-10s %-7s %-16s %-10s %-11s %-12s${NC}\n" \
        "CODE" "PORT" "EXIT IP" "LATENCY" "PKT LOSS" "DL SPEED"
    echo -e "  ${C4}------------------------------------------------------------------------${NC}"

    local tested=0
    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        [[ "${running_ids}" != *" ${id} "* ]] && continue
        ((tested++))

        local proxy="127.0.0.1:${port}"
        local ip
        ip=$(curl -s --max-time 5 --socks5-hostname "${proxy}" https://api.ipify.org 2>/dev/null || echo "FAIL")

        if [[ "${ip}" == "FAIL" || -z "${ip}" ]]; then
            printf "  ${C1}%-10s${NC} ${C6}%-7s${NC} ${BRED}%-16s${NC} %-10s %-11s %-12s\n" \
                "${code}" "${port}" "UNREACHABLE" "-" "100%" "-"
            continue
        fi

        local ok_cnt=0 total_ms=0 probe_i=0
        for probe_i in 1 2 3 4 5; do
            local p_time
            p_time=$(curl -o /dev/null -s -w '%{time_starttransfer}' --max-time 3 --socks5-hostname "${proxy}" https://cp.cloudflare.com/generate_204 2>/dev/null || echo "0")
            local p_ms
            p_ms=$(awk -v t="${p_time}" 'BEGIN {printf "%.0f", t*1000}')
            if (( p_ms > 0 )); then
                ((ok_cnt++))
                total_ms=$((total_ms + p_ms))
            fi
        done

        local loss=$(( ((5 - ok_cnt) * 100) / 5 ))
        local avg_ms="-"
        if (( ok_cnt > 0 )); then
            avg_ms="$((total_ms / ok_cnt))ms"
        fi

        local loss_color="${BGREEN}"
        (( loss > 0 && loss < 50 )) && loss_color="${YELLOW}"
        (( loss >= 50 )) && loss_color="${BRED}"

        local speed_bps
        speed_bps=$(curl -o /dev/null -s -w '%{speed_download}' --max-time 10 --socks5-hostname "${proxy}" "https://speed.cloudflare.com/__down?bytes=5000000" 2>/dev/null || echo "0")
        local speed_mbps
        speed_mbps=$(awk -v s="${speed_bps}" 'BEGIN {printf "%.1f Mbps", (s*8)/1000000}')

        printf "  ${C1}%-10s${NC} ${C6}%-7s${NC} ${C6}%-16s${NC} %-10s ${loss_color}%-11s${NC} ${TEAL}%-12s${NC}\n" \
            "${code}" "${port}" "${ip}" "${avg_ms}" "${loss}%" "${speed_mbps}"
    done < "${HIDEROUTE_LOCATIONS_DB}"

    if (( tested == 0 )); then
        log_warn "No active locations to test. Start at least one location first."
    fi
}

update_hideroute() {
    print_banner
    print_section_header "Update HideRoute"

    log_info "Current version: HideRoute v${HIDEROUTE_VERSION}"
    log_info "Downloading latest version from GitHub (icubaby/HideRoute)..."
    local tmp_dir
    tmp_dir=$(mktemp -d)

    if ! curl -fsSL "https://github.com/icubaby/HideRoute/archive/refs/heads/main.tar.gz" -o "${tmp_dir}/hr.tar.gz" 2>/dev/null; then
        log_err "Failed to download update from GitHub. Check server internet connection."
        rm -rf "${tmp_dir}"
        return 1
    fi

    if ! tar -xzf "${tmp_dir}/hr.tar.gz" -C "${tmp_dir}" 2>/dev/null; then
        log_err "Failed to extract update package."
        rm -rf "${tmp_dir}"
        return 1
    fi

    local src_dir="${tmp_dir}/HideRoute-main"
    if [[ ! -f "${src_dir}/bin/hm" ]]; then
        log_err "Invalid update archive structure."
        rm -rf "${tmp_dir}"
        return 1
    fi

    mkdir -p "${HIDEROUTE_DIR}/bin" "${HIDEROUTE_DIR}/core" "${HIDEROUTE_DIR}/modules"
    cp -f "${src_dir}/bin/hm" "${HIDEROUTE_DIR}/bin/hm"
    cp -f "${src_dir}/core/"*.sh "${HIDEROUTE_DIR}/core/"
    cp -f "${src_dir}/modules/"*.sh "${HIDEROUTE_DIR}/modules/"
    chmod +x "${HIDEROUTE_DIR}/bin/hm" "${HIDEROUTE_DIR}/core/"*.sh "${HIDEROUTE_DIR}/modules/"*.sh
    ln -sf "${HIDEROUTE_DIR}/bin/hm" /usr/local/bin/hm
    rm -rf "${tmp_dir}"

    source "${HIDEROUTE_DIR}/core/common.sh"
    log_ok "HideRoute v${HIDEROUTE_VERSION} updated successfully! All accounts and active nodes preserved."
    sleep 1
    [[ -t 0 ]] && exec /usr/local/bin/hm
    exit 0
}
