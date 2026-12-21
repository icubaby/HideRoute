#!/usr/bin/env bash

list_accounts() {
    local count=0
    local running_ids
    running_ids=" $(get_running_node_ids) "

    echo -e "  ${C4}╭────────────────┬────────┬──────────┬──────────────────────┬──────────╮${NC}"
    printf "  ${C4}│${NC} ${BOLD}${C1}%-14s${NC} ${C4}│${NC} ${BOLD}${C1}%-6s${NC} ${C4}│${NC} ${BOLD}${C1}%-8s${NC} ${C4}│${NC} ${BOLD}${C1}%-20s${NC} ${C4}│${NC} ${BOLD}${C1}%-8s${NC} ${C4}│${NC}\n" \
        "ACCOUNT" "TIER" "MAX CONN" "ACTIVE LOCATIONS" "TOKEN"
    echo -e "  ${C4}├────────────────┼────────┼──────────┼──────────────────────┼──────────┤${NC}"

    for acc_dir in "${HIDEROUTE_ACCOUNTS_DIR}"/*; do
        [[ ! -d "${acc_dir}" ]] && continue
        local acc_name
        acc_name=$(basename "${acc_dir}")
        local meta="${acc_dir}/meta.env"
        local token_file="${acc_dir}/accessToken.txt"
        local tier="free"
        local max_conn=1
        [[ -f "${meta}" ]] && source "${meta}"

        local tok_txt="MISSING" tok_col="${BRED}"
        if [[ -s "${token_file}" ]]; then
            tok_txt="VALID"
            tok_col="${BGREEN}"
        fi
        local tier_col="${C1}"
        [[ "${tier}" == "paid" ]] && tier_col="${AMBER}"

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

        printf "  ${C4}│${NC} ${C6}%-14s${NC} ${C4}│${NC} ${tier_col}%-6s${NC} ${C4}│${NC} ${C6}%-8s${NC} ${C4}│${NC} ${C6}%-20s${NC} ${C4}│${NC} ${tok_col}%-8s${NC} ${C4}│${NC}\n" \
            "${acc_name:0:14}" "${tier:0:6}" "${max_conn}" "${active_list:0:20}" "${tok_txt}"
        ((count++))
    done

    if (( count == 0 )); then
        printf "  ${C4}│${NC} ${GRAY}%-68s${NC} ${C4}│${NC}\n" "No accounts configured yet. Select [1] Login / Add Account."
    fi
    echo -e "  ${C4}╰────────────────┴────────┴──────────┴──────────────────────┴──────────╯${NC}"
}

login_account() {
    print_banner
    print_section_header "Login to Hide.me Account"

    echo -e "  ${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
    echo -e "  ${C4}│${NC}  ${C1}Free Tier :${NC}  ${C6}1 active location per account (add multiple free accs)${NC} ${C4}│${NC}"
    echo -e "  ${C4}│${NC}  ${C1}Paid Tier :${NC}  ${C6}Up to 10 simultaneous locations on a single account${NC}    ${C4}│${NC}"
    echo -e "  ${C4}╰──────────────────────────────────────────────────────────────────────╯${NC}"
    echo ""

    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Profile Name (e.g. free1, main):${NC} ")" acc_name || exit 0
    acc_name="${acc_name//[^a-zA-Z0-9_-]/}"
    if [[ -z "${acc_name}" ]]; then
        log_err "Invalid profile name."
        return 1
    fi

    read -rp "$(echo -e "  ${C1}>${NC} ${C6}Account Tier [free/paid] (default: free):${NC} ")" tier || exit 0
    tier="${tier:-free}"
    tier="${tier,,}"
    local max_conn=1
    local auth_host="free-nl.hideservers.net"
    if [[ "${tier}" == "paid" || "${tier}" == "pro" ]]; then
        tier="paid"
        max_conn=10
        auth_host="nl.hideservers.net"
    else
        tier="free"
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

    echo ""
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
            rm -f /tmp/hr_login.log
            echo ""
            echo -e "  ${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
            printf "  ${C4}│${NC}  ${BGREEN}[OK]${NC} ${C6}%-62s${NC} ${C4}│${NC}\n" "Account '${acc_name}' (${tier}, max ${max_conn} slots) authenticated."
            echo -e "  ${C4}╰──────────────────────────────────────────────────────────────────────╯${NC}"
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
    print_banner
    print_section_header "Remove Account"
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
    print_banner
    print_section_header "Assign Account to Location"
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
        echo -e "  ${C4}╭──────────────────────────────────────────────────────────────────────╮${NC}"
        printf "  ${C4}│${NC}   ${BGREEN}%-4s${NC} ${C6}%-26s${NC} ${GRAY}%-34s${NC} ${C4}│${NC}\n" "[1]" "Login / Add New Account" "Authenticate a Free or Pro account"
        printf "  ${C4}│${NC}   ${BRED}%-4s${NC} ${C6}%-26s${NC} ${GRAY}%-34s${NC} ${C4}│${NC}\n" "[2]" "Remove Account" "Delete saved token & profile"
        printf "  ${C4}│${NC}   ${AMBER}%-4s${NC} ${C6}%-26s${NC} ${GRAY}%-34s${NC} ${C4}│${NC}\n" "[3]" "Assign Account to Node" "Bind an account to a location ID"
        printf "  ${C4}│${NC}   ${GRAY}%-4s %-61s${NC} ${C4}│${NC}\n" "[0]" "Back to Main Menu"
        echo -e "  ${C4}╰──────────────────────────────────────────────────────────────────────╯${NC}"
        echo ""
        read -rp "$(echo -e "  ${C1}>${NC} ${C6}Select [0-3]:${NC} ")" choice || exit 0
        case "${choice}" in
            1) login_account; pause_prompt ;;
            2) delete_account; pause_prompt ;;
            3) assign_account_to_location; pause_prompt ;;
            0|q|Q|"") return 0 ;;
            *) log_warn "Invalid option."; sleep 1 ;;
        esac
    done
}
