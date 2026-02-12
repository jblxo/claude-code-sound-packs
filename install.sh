#!/usr/bin/env bash
# Download and convert sounds for a pack, then install to ~/.claude/hooks/sounds/

set -euo pipefail
source "$(dirname "$0")/lib/common.sh"

usage() {
    echo -e "${BOLD}Usage:${NC} ./install.sh <pack-name|all> [--harness claude,opencode] [--scope global|project]"
    echo ""
    echo "Downloads sound files and converts them to WAV format."
    echo "Installs sounds to ~/.claude/hooks/sounds/<pack-name>/"
    echo ""
    echo "Options:"
    echo "  --harness <csv>   Target harnesses (default: ${DEFAULT_HARNESSES})"
    echo "  --scope <scope>   Config scope for non-Claude harnesses (default: ${DEFAULT_SCOPE})"
    echo "  -h, --help        Show this help message"
    echo ""
    echo "Available packs:"
    list_packs
}

install_pack() {
    local pack_name="$1"
    local pack_dir="${PACKS_DIR}/${pack_name}"
    local sources_file="${pack_dir}/sources.json"
    local sounds_dir="${pack_dir}/sounds"
    local raw_dir="${pack_dir}/raw"
    local install_dir="${SOUNDS_INSTALL_DIR}/${pack_name}"

    validate_pack "$pack_name"

    if [[ ! -f "$sources_file" ]]; then
        error "Pack '${pack_name}' is missing sources.json"
        return 1
    fi

    local display_name
    display_name=$(jq -r '.displayName' "${pack_dir}/pack.json")
    echo ""
    echo -e "${BOLD}Installing: ${CYAN}${display_name}${NC}"
    echo -e "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    # Create directories
    mkdir -p "$sounds_dir" "$raw_dir" "$install_dir"

    local format
    format=$(jq -r '.format' "$sources_file")
    local file_count
    file_count=$(jq '.files | length' "$sources_file")

    info "Installing ${file_count} sounds..."

    local success_count=0
    local fail_count=0

    while IFS= read -r entry; do
        local url target event
        url=$(echo "$entry" | jq -r '.url')
        target=$(echo "$entry" | jq -r '.target')
        event=$(echo "$entry" | jq -r '.event')

        local wav_path="${pack_dir}/${target}"
        local dest_path="${install_dir}/$(basename "$target")"

        # Use pre-existing WAV from repo if available
        if [[ -f "$wav_path" ]]; then
            echo -ne "  ${event}: "
            cp "$wav_path" "$dest_path"
            echo -e "${GREEN}copied from repo${NC}"
            success_count=$((success_count + 1))
        else
            # Download and convert
            local raw_filename
            raw_filename=$(basename "$url")
            local raw_path="${raw_dir}/${raw_filename}"

            echo -ne "  ${event}: downloading... "
            if curl -sL --fail -o "$raw_path" "$url" 2>/dev/null; then
                echo -ne "converting... "
                mkdir -p "$(dirname "$wav_path")"
                if ffmpeg -y -i "$raw_path" -acodec pcm_s16le -ac 1 -ar 22050 "$wav_path" 2>/dev/null; then
                    cp "$wav_path" "$dest_path"
                    echo -e "${GREEN}done${NC}"
                    success_count=$((success_count + 1))
                else
                    echo -e "${RED}convert failed${NC}"
                    fail_count=$((fail_count + 1))
                fi
            else
                echo -e "${RED}download failed${NC}"
                fail_count=$((fail_count + 1))
            fi
        fi
    done < <(jq -c '.files[]' "$sources_file")

    echo ""
    if [[ $fail_count -eq 0 ]]; then
        success "All ${success_count} sounds installed to ${install_dir}"
    else
        warn "${success_count} succeeded, ${fail_count} failed"
    fi
}

# --- Main ---
pack_arg=""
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
            if [[ -n "$pack_arg" ]]; then
                error "Unexpected argument: $1"
                usage
                exit 1
            fi
            pack_arg="$1"
            shift
            ;;
    esac
done

if [[ -z "$pack_arg" ]]; then
    usage
    exit 1
fi

check_deps jq ffmpeg curl
info "Harnesses: ${harnesses} | Scope: ${scope}"

if [[ "$pack_arg" == "all" ]]; then
    for dir in "${PACKS_DIR}"/*/; do
        if [[ -f "${dir}pack.json" ]]; then
            install_pack "$(basename "$dir")"
        fi
    done
else
    install_pack "$pack_arg"
fi

echo ""
success "Installation complete! Run ./activate.sh <pack-name> to enable a pack."
