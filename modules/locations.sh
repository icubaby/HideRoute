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

    printf "  ${BOLD}${C1}%-4s %-11s %-24s %-6s %-7s %-10s %-8s${NC}\n" \
        "ID" "CODE" "LOCATION" "TIER" "PORT" "ACCOUNT" "STATUS"
    echo -e "  ${C4}----------------------------------------------------------------------------${NC}"
    while IFS='|' read -r id code name tier host port bw acc; do
        [[ -z "${id}" ]] && continue
        local status_str="${GRAY}OFF${NC}"
        if [[ "${running_ids}" == *" ${id} "* ]]; then
            status_str="${BGREEN}ON${NC}"
        fi
        local tier_color="${C1}${tier}${NC}"
        [[ "${tier}" == "paid" ]] && tier_color="${C5}${tier}${NC}"
        printf "  ${C6}%-4s${NC} ${C1}%-11s${NC} %-24s %-17b ${C6}%-7s${NC} %-10s %-14b\n" \
            "${id}" "${code}" "${name}" "${tier_color}" "${port}" "${acc}" "${status_str}"
    done < "${HIDEROUTE_LOCATIONS_DB}"
}
