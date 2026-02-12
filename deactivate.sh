#!/usr/bin/env bash
# Deactivate sound packs for Claude and/or OpenCode harnesses.

set -euo pipefail
source "$(dirname "$0")/lib/common.sh"
source "$(dirname "$0")/lib/opencode.sh"

usage() {
    echo -e "${BOLD}Usage:${NC} ./deactivate.sh [--harness claude,opencode] [--scope global|project]"
    echo ""
    echo "Removes managed sound integration from selected harnesses."
    echo "Defaults: harness=${DEFAULT_HARNESSES}, scope=${DEFAULT_SCOPE}"
    echo ""
    echo "Options:"
    echo "  --harness <csv>   Target harnesses (default: ${DEFAULT_HARNESSES})"
    echo "  --scope <scope>   Config scope for OpenCode (default: ${DEFAULT_SCOPE})"
    echo "  -h, --help        Show this help message"
}

deactivate_claude_pack() {
    ensure_settings

    local current_pack
    current_pack=$(get_active_pack)
    if [[ -z "$current_pack" ]]; then
        info "No Claude sound pack is currently active."
        return 0
    fi

    local display_name
    display_name=$(jq -r '.displayName // .pack' "$ACTIVE_MANIFEST")

    echo ""
    echo -e "${BOLD}Deactivating Claude: ${CYAN}${display_name}${NC}"
    echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    local settings
    settings=$(cat "$CLAUDE_SETTINGS")

    local event
    while IFS= read -r event; do
        settings=$(echo "$settings" | jq "del(.hooks.\"${event}\")")
        echo -e "  ${RED}-${NC} ${event}"
    done < <(jq -r '.events[]' "$ACTIVE_MANIFEST")

    settings=$(echo "$settings" | jq 'if .hooks == {} then del(.hooks) else . end')
    echo "$settings" | jq '.' > "$CLAUDE_SETTINGS"

    rm -f "$ACTIVE_MANIFEST"

    echo ""
    success "Claude pack deactivated!"
    echo -e "  Settings updated: ${CYAN}${CLAUDE_SETTINGS}${NC}"
    echo -e "  Non-sound hooks preserved."
}

# --- Main ---
harnesses="${DEFAULT_HARNESSES}"
scope="${DEFAULT_SCOPE}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --harness)
            if [[ $# -lt 2 ]]; then
                error "--harness requires a value"
                exit 1
            fi
            harnesses=$(normalize_harnesses "$2")
            shift 2
            ;;
        --scope)
            if [[ $# -lt 2 ]]; then
                error "--scope requires a value"
                exit 1
            fi
            scope=$(echo "$2" | tr '[:upper:]' '[:lower:]')
            validate_scope "$scope"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --*)
            error "Unknown option: $1"
            usage
            exit 1
            ;;
        *)
            error "Unexpected argument: $1"
            usage
            exit 1
            ;;
    esac
done

check_deps jq

info "Harnesses: ${harnesses} | Scope: ${scope}"

if harness_selected "$harnesses" "opencode"; then
    echo ""
    echo -e "${BOLD}Deactivating OpenCode${NC}"
    echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    opencode_deactivate_pack "$scope"
fi

if harness_selected "$harnesses" "claude"; then
    deactivate_claude_pack
fi

echo ""
success "Deactivation complete."
