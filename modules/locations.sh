#!/usr/bin/env bash

init_locations_db() {
    if [[ -f "${HIDEROUTE_LOCATIONS_DB}" ]]; then
        return 0
    fi

    cat > "${HIDEROUTE_LOCATIONS_DB}" <<'EOF'
1|NL-FREE|Netherlands (Free)|free|free-nl.hideservers.net|41101|0|auto
2|DE-FREE|Germany (Free)|free|free-de.hideservers.net|41102|0|auto
3|US-E-FREE|USA East (Free)|free|free-us-east.hideservers.net|41103|0|auto
4|US-W-FREE|USA West (Free)|free|free-us-west.hideservers.net|41104|0|auto
5|UK-FREE|United Kingdom (Free)|free|free-uk.hideservers.net|41105|0|auto
6|FR-FREE|France (Free)|free|free-fr.hideservers.net|41106|0|auto
7|FI-FREE|Finland (Free)|free|free-fi.hideservers.net|41107|0|auto
8|CH-FREE|Switzerland (Free)|free|free-ch.hideservers.net|41108|0|auto
9|NL|Netherlands (Pro)|paid|nl.hideservers.net|41109|0|auto
10|DE|Germany (Pro)|paid|de.hideservers.net|41110|0|auto
11|UK|United Kingdom (Pro)|paid|uk.hideservers.net|41111|0|auto
12|US-E|USA East (Pro)|paid|us-east.hideservers.net|41112|0|auto
13|US-W|USA West (Pro)|paid|us-west.hideservers.net|41113|0|auto
14|CA|Canada (Pro)|paid|ca.hideservers.net|41114|0|auto
15|FR|France (Pro)|paid|fr.hideservers.net|41115|0|auto
16|SE|Sweden (Pro)|paid|se.hideservers.net|41116|0|auto
17|CH|Switzerland (Pro)|paid|ch.hideservers.net|41117|0|auto
18|TR|Turkey (Pro)|paid|tr.hideservers.net|41118|0|auto
19|JP|Japan (Pro)|paid|jp.hideservers.net|41119|0|auto
20|SG|Singapore (Pro)|paid|sg.hideservers.net|41120|0|auto
EOF
}

get_location_by_id() {
    local id="$1"
    awk -F'|' -v id="${id}" '$1 == id {print; exit}' "${HIDEROUTE_LOCATIONS_DB}"
}

get_location_field() {
    local id="$1"
    local field="$2"
    awk -F'|' -v id="${id}" -v f="${field}" '$1 == id {print $f; exit}' "${HIDEROUTE_LOCATIONS_DB}"
}

update_location_field() {
    local id="$1"
    local field="$2"
    local new_val="$3"
    local tmp="${HIDEROUTE_LOCATIONS_DB}.tmp"
    awk -F'|' -v OFS='|' -v id="${id}" -v f="${field}" -v v="${new_val}" \
        '{if ($1 == id) $f = v; print}' "${HIDEROUTE_LOCATIONS_DB}" > "${tmp}"
    mv "${tmp}" "${HIDEROUTE_LOCATIONS_DB}"
}

list_locations_compact() {
    local running_ids
    running_ids=" $(get_running_node_ids) "

    echo -e "  ${C4}╭────┬───────────┬───────────────────────┬──────┬───────┬──────────┬───────╮${NC}"
    printf "  ${C4}│${NC} ${BOLD}${C1}%-2s${NC} ${C4}│${NC} ${BOLD}${C1}%-9s${NC} ${C4}│${NC} ${BOLD}${C1}%-21s${NC} ${C4}│${NC} ${BOLD}${C1}%-4s${NC} ${C4}│${NC} ${BOLD}${C1}%-5s${NC} ${C4}│${NC} ${BOLD}${C1}%-8s${NC} ${C4}│${NC} ${BOLD}${C1}%-5s${NC} ${C4}│${NC}\n" \
        "ID" "CODE" "LOCATION" "TIER" "PORT" "ACCOUNT" "STATE"
    echo -e "  ${C4}├────┼───────────┼───────────────────────┼──────┼───────┼──────────┼───────┤${NC}"

    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        local state_txt="OFF" state_col="${GRAY}"
        if [[ "${running_ids}" == *" ${id} "* ]]; then
            state_txt="ON"
            state_col="${BGREEN}"
        fi
        local tier_col="${C1}"
        [[ "${tier}" == "paid" ]] && tier_col="${AMBER}"
        printf "  ${C4}│${NC} ${C6}%-2s${NC} ${C4}│${NC} ${C1}%-9s${NC} ${C4}│${NC} ${C6}%-21s${NC} ${C4}│${NC} ${tier_col}%-4s${NC} ${C4}│${NC} ${C6}%-5s${NC} ${C4}│${NC} ${GRAY}%-8s${NC} ${C4}│${NC} ${state_col}%-5s${NC} ${C4}│${NC}\n" \
            "${id:0:2}" "${code:0:9}" "${name:0:21}" "${tier:0:4}" "${port:0:5}" "${acc:0:8}" "${state_txt}"
    done < "${HIDEROUTE_LOCATIONS_DB}"

    echo -e "  ${C4}╰────┴───────────┴───────────────────────┴──────┴───────┴──────────┴───────╯${NC}"
}
