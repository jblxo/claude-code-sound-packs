#!/usr/bin/env bash
# End-to-end smoke checks for Claude + OpenCode harness support.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

TMP_HOME="$(mktemp -d)"
TMP_BIN="$(mktemp -d)"

cleanup() {
    rm -rf "$TMP_HOME" "$TMP_BIN"
}
trap cleanup EXIT

cat > "${TMP_BIN}/afplay" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "${TMP_BIN}/afplay"

export HOME="$TMP_HOME"
export PATH="${TMP_BIN}:$PATH"

fail() {
    echo "[FAIL] $*" >&2
    exit 1
}

assert_eq() {
    local actual="$1"
    local expected="$2"
    local message="$3"
    if [[ "$actual" != "$expected" ]]; then
        fail "${message} (expected='${expected}', actual='${actual}')"
    fi
}

assert_file_exists() {
    local path="$1"
    [[ -f "$path" ]] || fail "Expected file to exist: $path"
}

assert_file_missing() {
    local path="$1"
    [[ ! -f "$path" ]] || fail "Expected file to be missing: $path"
}

assert_file_contains() {
    local path="$1"
    local needle="$2"
    grep -Fq "$needle" "$path" || fail "Expected '${needle}' in $path"
}

assert_no_backup_files() {
    local dir="$1"
    if [[ ! -d "$dir" ]]; then
        return
    fi
    local count
    count=$(find "$dir" -type f -name "*.bak.claude-code-sound-packs.*" | wc -l | tr -d ' ')
    if [[ "$count" != "0" ]]; then
        fail "Expected no backup files in $dir, found $count"
    fi
}

run() {
    "$@" >/dev/null
}

cd "$ROOT_DIR"

# Install two packs and activate per-harness independently.
run ./install.sh warcraft-peasant --harness claude,opencode --scope global
run ./install.sh mario --harness claude,opencode --scope global

# Guardrail: removed subagent mode flag should fail as unknown option.
set +e
./activate.sh warcraft-peasant --harness opencode --opencode-subagents experimental >/dev/null 2>&1
INVALID_MODE_EXIT=$?
set -e
if [[ "$INVALID_MODE_EXIT" -eq 0 ]]; then
    fail "--opencode-subagents should be rejected as an unknown option"
fi

run ./activate.sh warcraft-peasant --harness claude --scope global
run ./activate.sh mario --harness opencode --scope global

CLAUDE_MANIFEST="${HOME}/.claude/hooks/sounds/.active-pack.json"
OPENCODE_MANIFEST="${HOME}/.config/opencode/plugins/.claude-code-sound-packs.manifest.json"
OPENCODE_CONFIG="${HOME}/.config/opencode/opencode.jsonc"
OPENCODE_PLUGIN="${HOME}/.config/opencode/plugins/claude-code-sound-packs.ts"
OPENCODE_LEGACY_MANIFEST="${HOME}/.config/opencode/plugin/.claude-code-sound-packs.manifest.json"
OPENCODE_LEGACY_PLUGIN="${HOME}/.config/opencode/plugin/claude-code-sound-packs.ts"

assert_file_exists "$CLAUDE_MANIFEST"
assert_file_exists "$OPENCODE_MANIFEST"
assert_file_exists "$OPENCODE_PLUGIN"
assert_file_missing "$OPENCODE_CONFIG"
assert_file_missing "$OPENCODE_LEGACY_MANIFEST"
assert_file_missing "$OPENCODE_LEGACY_PLUGIN"
assert_no_backup_files "${HOME}/.config/opencode"

CLAUDE_PACK="$(jq -r '.pack' "$CLAUDE_MANIFEST")"
OPENCODE_PACK="$(jq -r '.pack' "$OPENCODE_MANIFEST")"
assert_eq "$CLAUDE_PACK" "warcraft-peasant" "Claude harness active pack mismatch"
assert_eq "$OPENCODE_PACK" "mario" "OpenCode harness active pack mismatch"

# Manifest/plugin should not include removed mode/version metadata.
HAS_SUBAGENT_MODE="$(jq 'has("subagentMode")' "$OPENCODE_MANIFEST")"
HAS_MAPPING_VERSION="$(jq 'has("mappingVersion")' "$OPENCODE_MANIFEST")"
assert_eq "$HAS_SUBAGENT_MODE" "false" "OpenCode manifest should not include subagentMode"
assert_eq "$HAS_MAPPING_VERSION" "false" "OpenCode manifest should not include mappingVersion"
if grep -Fq 'SUBAGENT_MODE' "$OPENCODE_PLUGIN"; then
    fail "OpenCode plugin should not include SUBAGENT_MODE toggles"
fi

# Idempotency: activating OpenCode again should remain stable and keep config untouched.
run ./activate.sh mario --harness opencode --scope global
assert_file_exists "$OPENCODE_MANIFEST"
assert_file_exists "$OPENCODE_PLUGIN"
assert_file_missing "$OPENCODE_CONFIG"
assert_no_backup_files "${HOME}/.config/opencode"

# Migration cleanup: old singular plugin path should be removed on activation.
mkdir -p "$(dirname "$OPENCODE_LEGACY_PLUGIN")"
cat > "$OPENCODE_LEGACY_PLUGIN" <<'EOF'
legacy plugin
EOF
cat > "$OPENCODE_LEGACY_MANIFEST" <<'EOF'
{"pack":"legacy"}
EOF
run ./activate.sh mario --harness opencode --scope global
assert_file_missing "$OPENCODE_LEGACY_MANIFEST"
assert_file_missing "$OPENCODE_LEGACY_PLUGIN"

# Stale backups should also be removed on activation.
cat > "${OPENCODE_PLUGIN}.bak.claude-code-sound-packs.1111111111" <<'EOF'
stale plugin backup
EOF
cat > "${OPENCODE_MANIFEST}.bak.claude-code-sound-packs.1111111111" <<'EOF'
stale manifest backup
EOF
cat > "${OPENCODE_CONFIG}.bak.claude-code-sound-packs.1111111111" <<'EOF'
stale config backup
EOF
run ./activate.sh mario --harness opencode --scope global
assert_no_backup_files "${HOME}/.config/opencode"

# Subagent logic should always be present.
assert_file_contains "$OPENCODE_PLUGIN" "subagent-start:"
assert_file_contains "$OPENCODE_PLUGIN" "subagent-stop:"
assert_file_contains "$OPENCODE_PLUGIN" "user-prompt.skip.child"
assert_file_contains "$OPENCODE_PLUGIN" "session-end.skip.unknown"

# Deactivating OpenCode must not affect Claude active state.
run ./deactivate.sh --harness opencode --scope global
assert_file_missing "$OPENCODE_MANIFEST"
assert_file_missing "$OPENCODE_PLUGIN"
CLAUDE_PACK_AFTER="$(jq -r '.pack' "$CLAUDE_MANIFEST")"
assert_eq "$CLAUDE_PACK_AFTER" "warcraft-peasant" "Claude active state should not change after OpenCode deactivation"
assert_no_backup_files "${HOME}/.config/opencode"

# Mixed activation should ignore invalid OpenCode config because config is no longer mutated.
mkdir -p "$(dirname "$OPENCODE_CONFIG")"
cat > "$OPENCODE_CONFIG" <<'EOF'
{
  "plugin": [
    "broken",
}
EOF

run ./activate.sh warcraft-peasant --harness claude,opencode --scope global
assert_file_exists "$OPENCODE_MANIFEST"
assert_file_exists "$OPENCODE_PLUGIN"
CLAUDE_PACK_ACTIVE="$(jq -r '.pack' "$CLAUDE_MANIFEST")"
assert_eq "$CLAUDE_PACK_ACTIVE" "warcraft-peasant" "Claude state should remain active after mixed activation"

# Mixed deactivation should also ignore invalid OpenCode config.
run ./deactivate.sh --harness claude,opencode --scope global
assert_file_missing "$CLAUDE_MANIFEST"
assert_file_missing "$OPENCODE_MANIFEST"
assert_file_missing "$OPENCODE_PLUGIN"
assert_no_backup_files "${HOME}/.config/opencode"

echo "[OK] Smoke checks passed."
