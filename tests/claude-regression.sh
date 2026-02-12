#!/usr/bin/env bash
# Claude harness regression checks.
# Runs in isolated HOME so it never mutates your real ~/.claude.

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

assert_true() {
    local condition="$1"
    local message="$2"
    if [[ "$condition" != "true" ]]; then
        fail "$message"
    fi
}

run() {
    "$@" >/dev/null
}

cd "$ROOT_DIR"

PACK="warcraft-peasant"

# Seed settings with non-sound values/hooks that must survive activate/deactivate.
mkdir -p "$HOME/.claude"
cat > "$HOME/.claude/settings.json" <<'EOF'
{
  "statusLine": {
    "type": "command",
    "command": "echo custom-status"
  },
  "hooks": {
    "PermissionRequest": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "echo keep-me"
          }
        ]
      }
    ]
  }
}
EOF

run ./install.sh "$PACK" --harness claude
run ./activate.sh "$PACK" --harness claude

SETTINGS="$HOME/.claude/settings.json"
MANIFEST="$HOME/.claude/hooks/sounds/.active-pack.json"

[[ -f "$MANIFEST" ]] || fail "Expected Claude active manifest to be created"

# Verify existing non-sound config survives.
STATUS_CMD="$(jq -r '.statusLine.command // empty' "$SETTINGS")"
assert_eq "$STATUS_CMD" "echo custom-status" "statusLine command should be preserved"

PERM_HOOK_CMD="$(jq -r '.hooks.PermissionRequest[0].hooks[0].command // empty' "$SETTINGS")"
assert_eq "$PERM_HOOK_CMD" "echo keep-me" "PermissionRequest hook should be preserved"

# Verify all sound events are present.
for evt in SessionStart UserPromptSubmit Notification Stop SubagentStart SubagentStop TaskCompleted SessionEnd; do
    exists="$(jq --arg e "$evt" '(.hooks[$e] | type) == "array"' "$SETTINGS")"
    assert_true "$exists" "Expected sound hook for event '$evt'"
done

# Verify async flags on frequent events.
for evt in UserPromptSubmit Notification SubagentStart SubagentStop TaskCompleted; do
    is_async="$(jq --arg e "$evt" '.hooks[$e][0].async == true' "$SETTINGS")"
    assert_true "$is_async" "Expected async=true for event '$evt'"
done

# Verify non-async events do not force async.
for evt in SessionStart Stop SessionEnd; do
    has_async="$(jq --arg e "$evt" '(.hooks[$e][0] | has("async"))' "$SETTINGS")"
    assert_eq "$has_async" "false" "Expected no explicit async flag for event '$evt'"
done

run ./deactivate.sh --harness claude

# Verify managed hooks removed and pre-existing settings preserved.
for evt in SessionStart UserPromptSubmit Notification Stop SubagentStart SubagentStop TaskCompleted SessionEnd; do
    missing="$(jq --arg e "$evt" '(.hooks[$e] == null)' "$SETTINGS")"
    assert_true "$missing" "Expected event '$evt' to be removed on deactivate"
done

STATUS_CMD_AFTER="$(jq -r '.statusLine.command // empty' "$SETTINGS")"
assert_eq "$STATUS_CMD_AFTER" "echo custom-status" "statusLine should remain after deactivate"

PERM_HOOK_CMD_AFTER="$(jq -r '.hooks.PermissionRequest[0].hooks[0].command // empty' "$SETTINGS")"
assert_eq "$PERM_HOOK_CMD_AFTER" "echo keep-me" "PermissionRequest hook should remain after deactivate"

[[ ! -f "$MANIFEST" ]] || fail "Expected Claude active manifest to be removed"

# Idempotency: second deactivate should still succeed.
run ./deactivate.sh --harness claude

echo "[OK] Claude regression checks passed."
