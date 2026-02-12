#!/usr/bin/env bash
# Shared helpers for claude-code-sound-packs

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Paths
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKS_DIR="${REPO_DIR}/packs"
CLAUDE_DIR="${HOME}/.claude"
CLAUDE_SETTINGS="${CLAUDE_DIR}/settings.json"
SOUNDS_INSTALL_DIR="${CLAUDE_DIR}/hooks/sounds"
ACTIVE_MANIFEST="${SOUNDS_INSTALL_DIR}/.active-pack.json"

# Harness and scope configuration
DEFAULT_HARNESSES="claude"
DEFAULT_SCOPE="global"
SUPPORTED_HARNESSES=("claude" "opencode")
SUPPORTED_SCOPES=("global" "project")

# Hook events managed by sound packs
SOUND_EVENTS=("SessionStart" "UserPromptSubmit" "Notification" "Stop" "SubagentStart" "SubagentStop" "TaskCompleted" "SessionEnd")

trim_spaces() {
    local value="$1"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

is_supported_harness() {
    local harness="$1"
    for item in "${SUPPORTED_HARNESSES[@]}"; do
        if [[ "$item" == "$harness" ]]; then
            return 0
        fi
    done
    return 1
}

normalize_harnesses() {
    local csv="$1"
    local normalized=()
    local raw

    IFS=',' read -r -a raw <<< "$csv"
    for value in "${raw[@]}"; do
        value=$(trim_spaces "$value")
        value=$(echo "$value" | tr '[:upper:]' '[:lower:]')
        [[ -z "$value" ]] && continue

        if ! is_supported_harness "$value"; then
            error "Unsupported harness: '$value'. Supported: ${SUPPORTED_HARNESSES[*]}"
            exit 1
        fi

        local seen=0
        for existing in "${normalized[@]}"; do
            if [[ "$existing" == "$value" ]]; then
                seen=1
                break
            fi
        done
        [[ $seen -eq 1 ]] && continue

        normalized+=("$value")
    done

    if [[ ${#normalized[@]} -eq 0 ]]; then
        error "No valid harnesses specified. Supported: ${SUPPORTED_HARNESSES[*]}"
        exit 1
    fi

    local joined
    IFS=',' joined="${normalized[*]}"
    echo "$joined"
}

harness_selected() {
    local csv="$1"
    local target="$2"
    local item

    IFS=',' read -r -a item <<< "$csv"
    for value in "${item[@]}"; do
        if [[ "$value" == "$target" ]]; then
            return 0
        fi
    done
    return 1
}

validate_scope() {
    local scope="$1"
    for item in "${SUPPORTED_SCOPES[@]}"; do
        if [[ "$item" == "$scope" ]]; then
            return 0
        fi
    done
    error "Unsupported scope: '$scope'. Supported: ${SUPPORTED_SCOPES[*]}"
    exit 1
}

info() {
    echo -e "${BLUE}[INFO]${NC} $*"
}

success() {
    echo -e "${GREEN}[OK]${NC} $*"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $*"
}

error() {
    echo -e "${RED}[ERROR]${NC} $*" >&2
}

# List available packs
list_packs() {
    local packs=()
    for dir in "${PACKS_DIR}"/*/; do
        if [[ -f "${dir}pack.json" ]]; then
            local name
            name=$(basename "$dir")
            local display
            display=$(jq -r '.displayName' "${dir}pack.json")
            packs+=("${name}")
            echo -e "  ${CYAN}${name}${NC} - ${display}"
        fi
    done
    if [[ ${#packs[@]} -eq 0 ]]; then
        echo -e "  ${YELLOW}No packs found${NC}"
    fi
}

# Validate pack exists
validate_pack() {
    local pack_name="$1"
    local pack_dir="${PACKS_DIR}/${pack_name}"

    if [[ ! -d "$pack_dir" ]]; then
        error "Pack '${pack_name}' not found."
        echo ""
        echo "Available packs:"
        list_packs
        exit 1
    fi

    if [[ ! -f "${pack_dir}/pack.json" ]]; then
        error "Pack '${pack_name}' is missing pack.json"
        exit 1
    fi
}

# Check required dependencies
check_deps() {
    local missing=()
    for dep in "$@"; do
        if ! command -v "$dep" &>/dev/null; then
            missing+=("$dep")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        error "Missing required dependencies: ${missing[*]}"
        echo ""
        echo "Install with:"
        for dep in "${missing[@]}"; do
            case "$dep" in
                jq) echo "  brew install jq" ;;
                ffmpeg) echo "  brew install ffmpeg" ;;
                afplay) echo "  (afplay is built into macOS)" ;;
                *) echo "  Install $dep" ;;
            esac
        done
        exit 1
    fi
}

# Get active pack name (or empty string)
get_active_pack() {
    if [[ -f "$ACTIVE_MANIFEST" ]]; then
        jq -r '.pack // empty' "$ACTIVE_MANIFEST" 2>/dev/null || echo ""
    else
        echo ""
    fi
}

# Ensure settings.json exists with valid structure
ensure_settings() {
    mkdir -p "$CLAUDE_DIR"
    if [[ ! -f "$CLAUDE_SETTINGS" ]]; then
        echo '{}' > "$CLAUDE_SETTINGS"
    fi
    # Validate it's valid JSON
    if ! jq empty "$CLAUDE_SETTINGS" 2>/dev/null; then
        error "~/.claude/settings.json is not valid JSON. Please fix it manually."
        exit 1
    fi
}
