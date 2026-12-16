#!/usr/bin/env bash

list_accounts() {
    local count=0
    local running_ids
    running_ids=" $(get_running_node_ids) "

    printf "  ${BOLD}${C1}%-14s %-8s %-10s %-22s %-10s${NC}\n" \
        "ACCOUNT" "TIER" "MAX CONN" "ACTIVE LOCATIONS" "TOKEN"
    echo -e "  ${C4}--------------------------------------------------------------------${NC}"

    for acc_dir in "${HIDEROUTE_ACCOUNTS_DIR}"/*; do
        [[ ! -d "${acc_dir}" ]] && continue
        local acc_name
        acc_name=$(basename "${acc_dir}")
        local meta="${acc_dir}/meta.env"
        local token_file="${acc_dir}/accessToken.txt"
        local tier="free"
        local max_conn=1
        [[ -f "${meta}" ]] && source "${meta}"

        local token_status="${BRED}MISSING${NC}"
        [[ -s "${token_file}" ]] && token_status="${BGREEN}VALID${NC}"

        local active_list=""
        while IFS='|' read -r id code _ _ _ _ _ _; do
            [[ -z "${id}" ]] && continue
            if [[ -f "${HIDEROUTE_STATE_DIR}/loc_${id}.account" ]] && \
               [[ "$(cat "${HIDEROUTE_STATE_DIR}/loc_${id}.account" 2>/dev/null)" == "${acc_name}" ]] && \
               [[ "${running_ids}" == *" ${id} "* ]]; then
                active_list+="${code},"
            fi
        done < "${HIDEROUTE_LOCATIONS_DB}"
        active_list="${active_list%,}"
        [[ -z "${active_list}" ]] && active_list="-"

        printf "  ${C6}%-14s${NC} ${C1}%-8s${NC} %-10s ${C6}%-22s${NC} %-14b\n" \
            "${acc_name}" "${tier}" "${max_conn}" "${active_list}" "${token_status}"
        ((count++))
    done

    if (( count == 0 )); then
        echo -e "  ${C1}[INFO]${NC} ${C6}No accounts configured yet. Select [1] Login / Add Account.${NC}"
    fi
}

login_account() {
    print_section_header "Login to Hide.me Account"
    echo -e "  ${GRAY}Free tier allows 1 active location per account; Paid tier allows 10.${NC}\n"

    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Profile Name (e.g. free1, main):${NC} ")" acc_name || exit 0
    acc_name="${acc_name//[^a-zA-Z0-9_-]/}"
    if [[ -z "${acc_name}" ]]; then
        log_err "Invalid profile name."
        return 1
    fi

    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Account Tier [free/paid] (default: free):${NC} ")" tier || exit 0
    tier="${tier:-free}"
    local max_conn=1
    local auth_host="free-nl.hideservers.net"
    if [[ "${tier}" == "paid" ]]; then
        max_conn=10
        auth_host="nl.hideservers.net"
    fi

    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Hide.me Username:${NC} ")" hm_user || exit 0
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Hide.me Password:${NC} ")" hm_pass || exit 0

    if [[ -z "${hm_user}" || -z "${hm_pass}" ]]; then
        log_err "Username and password cannot be empty."
        return 1
    fi

    local acc_dir="${HIDEROUTE_ACCOUNTS_DIR}/${acc_name}"
    mkdir -p "${acc_dir}"
    chmod 700 "${acc_dir}"
    local token_file="${acc_dir}/accessToken.txt"
    local ca_file="${HIDEROUTE_BIN_DIR}/CA.pem"

    if [[ ! -x "${HIDEROUTE_BIN_DIR}/hide.me" ]]; then
        log_err "hide.me binary not found at ${HIDEROUTE_BIN_DIR}/hide.me."
        return 1
    fi

    log_info "Authenticating with ${auth_host}..."
    if "${HIDEROUTE_BIN_DIR}/hide.me" --ca "${ca_file}" -t "${token_file}" -u "${hm_user}" -P "${hm_pass}" token "${auth_host}" >/tmp/hr_login.log 2>&1; then
        if [[ -s "${token_file}" ]]; then
            chmod 600 "${token_file}"
            cat > "${acc_dir}/meta.env" <<EOF
tier="${tier}"
max_conn="${max_conn}"
username="${hm_user}"
created_at="$(date '+%Y-%m-%d %H:%M:%S')"
EOF
            chmod 600 "${acc_dir}/meta.env"
            log_ok "Account '${acc_name}' (${tier}) authenticated successfully."
            rm -f /tmp/hr_login.log
            return 0
        fi
    fi

    log_err "Authentication failed!"
    tail -n 10 /tmp/hr_login.log 2>/dev/null
    rm -f /tmp/hr_login.log
    rm -rf "${acc_dir}"
    return 1
}

delete_account() {
    echo ""
    list_accounts
    echo ""
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Account Profile Name to remove:${NC} ")" acc_name || exit 0
    local acc_dir="${HIDEROUTE_ACCOUNTS_DIR}/${acc_name}"
    if [[ -z "${acc_name}" || ! -d "${acc_dir}" ]]; then
        log_err "Account '${acc_name}' not found."
        return 1
    fi
    rm -rf "${acc_dir}"
    log_ok "Account '${acc_name}' removed."
}

assign_account_to_location() {
    echo ""
    list_accounts
    echo ""
    list_locations_compact
    echo ""
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Location ID:${NC} ")" loc_id || exit 0
    [[ -z "$(get_location_by_id "${loc_id}")" ]] && { log_err "Invalid location ID."; return 1; }
    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Account Name (or 'auto'):${NC} ")" acc_name || exit 0
    if [[ "${acc_name}" != "auto" && ! -d "${HIDEROUTE_ACCOUNTS_DIR}/${acc_name}" ]]; then
        log_err "Account '${acc_name}' does not exist."
        return 1
    fi
    update_location_field "${loc_id}" 8 "${acc_name}"
    log_ok "Location #${loc_id} assigned to '${acc_name}'."
}

select_account_for_location() {
    local loc_id="$1"
    local loc_tier
    loc_tier=$(get_location_field "${loc_id}" 4)
    local assigned
    assigned=$(get_location_field "${loc_id}" 8)
    local running_ids
    running_ids=" $(get_running_node_ids) "

    if [[ "${assigned}" != "auto" && -s "${HIDEROUTE_ACCOUNTS_DIR}/${assigned}/accessToken.txt" ]]; then
        echo "${assigned}"
        return 0
    fi

    for acc_dir in "${HIDEROUTE_ACCOUNTS_DIR}"/*; do
        [[ ! -d "${acc_dir}" ]] && continue
        [[ ! -s "${acc_dir}/accessToken.txt" ]] && continue
        local acc_name
        acc_name=$(basename "${acc_dir}")
        local tier="free"
        local max_conn=1
        [[ -f "${acc_dir}/meta.env" ]] && source "${acc_dir}/meta.env"

        if [[ "${loc_tier}" == "paid" && "${tier}" != "paid" ]]; then
            continue
        fi

        local used=0
        for state_f in "${HIDEROUTE_STATE_DIR}"/loc_*.account; do
            [[ ! -f "${state_f}" ]] && continue
            local other_id
            other_id=$(basename "${state_f}" | sed 's/loc_\([0-9]*\)\.account/\1/')
            [[ "${other_id}" == "${loc_id}" ]] && continue
            if [[ "$(cat "${state_f}" 2>/dev/null)" == "${acc_name}" ]] && \
               [[ "${running_ids}" == *" ${other_id} "* ]]; then
                ((used++))
            fi
        done

        if (( used < max_conn )); then
            echo "${acc_name}"
            return 0
        fi
    done

    return 1
}

accounts_menu() {
    while true; do
        [[ -t 0 ]] || exit 0
        print_banner
        print_section_header "Account & Login Manager"
        list_accounts
        echo ""
        echo -e "  ${BGREEN}[1]${NC} ${C6}Login / Add New Hide.me Account${NC}"
        echo -e "  ${BRED}[2]${NC} ${C6}Remove Account${NC}"
        echo -e "  ${AMBER}[3]${NC} ${C6}Assign Account to Specific Location${NC}"
        echo -e "  ${GRAY}[0] Back to Main Menu${NC}"
        echo ""
        read -rp "$(echo -e "  ${C1}>${NC} ${C6}Select option:${NC} ")" choice || exit 0
        case "${choice}" in
            1) login_account; pause_prompt ;;
            2) delete_account; pause_prompt ;;
            3) assign_account_to_location; pause_prompt ;;
            0) return 0 ;;
            *) log_warn "Invalid option."; sleep 1 ;;
        esac
    done
}
