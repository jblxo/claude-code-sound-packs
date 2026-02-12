#!/usr/bin/env bash
# Activate a sound pack for Claude and/or OpenCode harnesses.

set -euo pipefail
source "$(dirname "$0")/lib/common.sh"
source "$(dirname "$0")/lib/opencode.sh"

# Events that should use async: true (frequent events that shouldn't block)
ASYNC_EVENTS=("UserPromptSubmit" "Notification" "SubagentStart" "SubagentStop" "TaskCompleted")

usage() {
    echo -e "${BOLD}Usage:${NC} ./activate.sh <pack-name> [--harness claude,opencode] [--scope global|project]"
    echo ""
    echo "Activates a sound pack for one or more harnesses."
    echo "Defaults: harness=${DEFAULT_HARNESSES}, scope=${DEFAULT_SCOPE}"
    echo ""
    echo "Options:"
    echo "  --harness <csv>   Target harnesses (default: ${DEFAULT_HARNESSES})"
    echo "  --scope <scope>   Config scope for OpenCode (default: ${DEFAULT_SCOPE})"
    echo "  -h, --help        Show this help message"
    echo ""
    echo "Available packs:"
    list_packs
    echo ""
    local active
    active=$(get_active_pack)
    if [[ -n "$active" ]]; then
        echo -e "Claude active: ${CYAN}${active}${NC}"
    else
        echo -e "Claude active: ${YELLOW}none${NC}"
    fi
}

is_async_event() {
    local event="$1"
    for ae in "${ASYNC_EVENTS[@]}"; do
        if [[ "$ae" == "$event" ]]; then
            return 0
        fi
    done
    return 1
}

activate_claude_pack() {
    local pack_name="$1"
    local pack_json="$2"
    local install_dir="$3"
    local display_name="$4"

    ensure_settings

    # Deactivate current pack if one is active
    local current_pack
    current_pack=$(get_active_pack)
    if [[ -n "$current_pack" ]]; then
        info "Deactivating current Claude pack: ${current_pack}"
        if [[ -f "$ACTIVE_MANIFEST" ]]; then
            local managed_events
            managed_events=$(jq -r '.events[]' "$ACTIVE_MANIFEST" 2>/dev/null || true)
            if [[ -n "$managed_events" ]]; then
                local local_settings
                local_settings=$(cat "$CLAUDE_SETTINGS")
                while IFS= read -r evt; do
                    local_settings=$(echo "$local_settings" | jq "del(.hooks.\"${evt}\")")
                done <<< "$managed_events"
                echo "$local_settings" | jq '.' > "$CLAUDE_SETTINGS"
            fi
        fi
    fi

    echo ""
    echo -e "${BOLD}Activating Claude: ${CYAN}${display_name}${NC}"
    echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    local settings
    settings=$(cat "$CLAUDE_SETTINGS")
    local managed_events=()

    local event file_entry wav_basename wav_path async_flag hook_entry label
    for event in "${SOUND_EVENTS[@]}"; do
        file_entry=$(jq -r ".sounds.${event}.file // empty" "$pack_json")
        [[ -z "$file_entry" ]] && continue

        wav_basename=$(basename "$file_entry")
        wav_path="${install_dir}/${wav_basename}"

        if [[ ! -f "$wav_path" ]]; then
            warn "Missing sound file for ${event}: ${wav_path}"
            continue
        fi

        async_flag="false"
        if is_async_event "$event"; then
            async_flag="true"
        fi

        if [[ "$async_flag" == "true" ]]; then
            hook_entry=$(jq -n \
                --arg cmd "afplay ${wav_path}" \
                '[{"hooks": [{"type": "command", "command": $cmd}], "async": true}]')
        else
            hook_entry=$(jq -n \
                --arg cmd "afplay ${wav_path}" \
                '[{"hooks": [{"type": "command", "command": $cmd}]}]')
        fi

        settings=$(echo "$settings" | jq --argjson hook "$hook_entry" --arg event "$event" '
            .hooks //= {} | .hooks[$event] = $hook
        ')

        managed_events+=("$event")
        label=$(jq -r ".sounds.${event}.label // \"\"" "$pack_json")
        echo -e "  ${GREEN}+${NC} ${event}: \"${label}\"$(if [[ $async_flag == "true" ]]; then echo -e " ${YELLOW}(async)${NC}"; fi)"
    done

    echo "$settings" | jq '.' > "$CLAUDE_SETTINGS"

    mkdir -p "$(dirname "$ACTIVE_MANIFEST")"
    jq -n \
        --arg pack "$pack_name" \
        --arg display "$display_name" \
        --argjson events "$(printf '%s\n' "${managed_events[@]}" | jq -R . | jq -s .)" \
        '{pack: $pack, displayName: $display, events: $events, activatedAt: (now | todate)}' \
        > "$ACTIVE_MANIFEST"

    echo ""
    success "Claude pack '${display_name}' activated!"
    echo -e "  Settings updated: ${CYAN}${CLAUDE_SETTINGS}${NC}"
    echo -e "  Manifest written: ${CYAN}${ACTIVE_MANIFEST}${NC}"
}

# --- Main ---
pack_name=""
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
            if [[ -n "$pack_name" ]]; then
                error "Unexpected argument: $1"
                usage
                exit 1
            fi
            pack_name="$1"
            shift
            ;;
    esac
done

if [[ -z "$pack_name" ]]; then
    usage
    exit 1
fi

validate_pack "$pack_name"

pack_dir="${PACKS_DIR}/${pack_name}"
pack_json="${pack_dir}/pack.json"
install_dir="${SOUNDS_INSTALL_DIR}/${pack_name}"
display_name=$(jq -r '.displayName' "$pack_json")

# Verify sounds are installed
if [[ ! -d "$install_dir" ]] || [[ -z "$(ls -A "$install_dir" 2>/dev/null)" ]]; then
    error "Sounds for '${pack_name}' are not installed."
    echo "Run: ./install.sh ${pack_name} --harness ${harnesses} --scope ${scope}"
    exit 1
fi

deps=(jq)
if harness_selected "$harnesses" "claude" || harness_selected "$harnesses" "opencode"; then
    deps+=(afplay)
fi
check_deps "${deps[@]}"

info "Harnesses: ${harnesses} | Scope: ${scope}"

if harness_selected "$harnesses" "opencode"; then
    echo ""
    echo -e "${BOLD}Activating OpenCode: ${CYAN}${display_name}${NC}"
    echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    opencode_activate_pack "$pack_name" "$display_name" "$install_dir" "$pack_json" "$scope"
fi

if harness_selected "$harnesses" "claude"; then
    activate_claude_pack "$pack_name" "$pack_json" "$install_dir" "$display_name"
fi

echo ""
success "Activation complete."
echo -e "Run ${CYAN}./deactivate.sh --harness ${harnesses} --scope ${scope}${NC} to deactivate."
