#!/usr/bin/env bash
# OpenCode harness helpers for local plugin generation and lifecycle.

set -euo pipefail

OPENCODE_PLUGIN_BASENAME="claude-code-sound-packs.ts"
OPENCODE_MANIFEST_BASENAME=".claude-code-sound-packs.manifest.json"

opencode_scope_base_dir() {
    local scope="$1"
    validate_scope "$scope"

    if [[ "$scope" == "global" ]]; then
        echo "${HOME}/.config/opencode"
    else
        echo "${PWD}/.opencode"
    fi
}

opencode_plugin_file() {
    local scope="$1"
    local base
    base=$(opencode_scope_base_dir "$scope")
    echo "${base}/plugins/${OPENCODE_PLUGIN_BASENAME}"
}

opencode_manifest_file() {
    local scope="$1"
    local base
    base=$(opencode_scope_base_dir "$scope")
    echo "${base}/plugins/${OPENCODE_MANIFEST_BASENAME}"
}

opencode_legacy_plugin_file() {
    local scope="$1"
    local base
    base=$(opencode_scope_base_dir "$scope")
    echo "${base}/plugin/${OPENCODE_PLUGIN_BASENAME}"
}

opencode_legacy_manifest_file() {
    local scope="$1"
    local base
    base=$(opencode_scope_base_dir "$scope")
    echo "${base}/plugin/${OPENCODE_MANIFEST_BASENAME}"
}

opencode_ensure_scope_dirs() {
    local scope="$1"
    local base
    base=$(opencode_scope_base_dir "$scope")
    mkdir -p "${base}/plugins"
}

opencode_backup_file() {
    local file="$1"
    if [[ ! -f "$file" ]]; then
        echo ""
        return 0
    fi
    local backup="${file}.bak.claude-code-sound-packs.$(date +%s)"
    cp "$file" "$backup"
    echo "$backup"
}

opencode_restore_file_from_backup() {
    local file="$1"
    local existed="$2"
    local backup="$3"

    if [[ "$existed" == "1" ]]; then
        if [[ -n "$backup" && -f "$backup" ]]; then
            cp "$backup" "$file"
        fi
    else
        rm -f "$file"
    fi
}

opencode_cleanup_backups_for_target() {
    local target="$1"
    local target_dir target_name
    target_dir=$(dirname "$target")
    target_name=$(basename "$target")

    [[ -d "$target_dir" ]] || return 0

    find "$target_dir" -maxdepth 1 -type f -name "${target_name}.bak.claude-code-sound-packs.*" -exec rm -f {} + 2>/dev/null || true
}

opencode_cleanup_backups() {
    local scope="$1"
    local base
    base=$(opencode_scope_base_dir "$scope")

    opencode_cleanup_backups_for_target "$(opencode_plugin_file "$scope")"
    opencode_cleanup_backups_for_target "$(opencode_manifest_file "$scope")"
    opencode_cleanup_backups_for_target "$(opencode_legacy_plugin_file "$scope")"
    opencode_cleanup_backups_for_target "$(opencode_legacy_manifest_file "$scope")"

    # Clean up backup files created by older versions that mutated config.
    opencode_cleanup_backups_for_target "${base}/opencode.jsonc"
    opencode_cleanup_backups_for_target "${base}/opencode.json"
    opencode_cleanup_backups_for_target "${base}/config.json"
}

opencode_build_sound_map_json() {
    local pack_json="$1"
    local install_dir="$2"

    local session_start="" user_prompt_submit="" notification="" stop="" subagent_start="" subagent_stop="" task_completed="" session_end=""

    local file_entry wav_basename wav_path

    file_entry=$(jq -r '.sounds.SessionStart.file // empty' "$pack_json")
    if [[ -n "$file_entry" ]]; then
        wav_basename=$(basename "$file_entry")
        wav_path="${install_dir}/${wav_basename}"
        [[ -f "$wav_path" ]] && session_start="$wav_path"
    fi

    file_entry=$(jq -r '.sounds.UserPromptSubmit.file // empty' "$pack_json")
    if [[ -n "$file_entry" ]]; then
        wav_basename=$(basename "$file_entry")
        wav_path="${install_dir}/${wav_basename}"
        [[ -f "$wav_path" ]] && user_prompt_submit="$wav_path"
    fi

    file_entry=$(jq -r '.sounds.Notification.file // empty' "$pack_json")
    if [[ -n "$file_entry" ]]; then
        wav_basename=$(basename "$file_entry")
        wav_path="${install_dir}/${wav_basename}"
        [[ -f "$wav_path" ]] && notification="$wav_path"
    fi

    file_entry=$(jq -r '.sounds.Stop.file // empty' "$pack_json")
    if [[ -n "$file_entry" ]]; then
        wav_basename=$(basename "$file_entry")
        wav_path="${install_dir}/${wav_basename}"
        [[ -f "$wav_path" ]] && stop="$wav_path"
    fi

    file_entry=$(jq -r '.sounds.SubagentStart.file // empty' "$pack_json")
    if [[ -n "$file_entry" ]]; then
        wav_basename=$(basename "$file_entry")
        wav_path="${install_dir}/${wav_basename}"
        [[ -f "$wav_path" ]] && subagent_start="$wav_path"
    fi

    file_entry=$(jq -r '.sounds.SubagentStop.file // empty' "$pack_json")
    if [[ -n "$file_entry" ]]; then
        wav_basename=$(basename "$file_entry")
        wav_path="${install_dir}/${wav_basename}"
        [[ -f "$wav_path" ]] && subagent_stop="$wav_path"
    fi

    file_entry=$(jq -r '.sounds.TaskCompleted.file // empty' "$pack_json")
    if [[ -n "$file_entry" ]]; then
        wav_basename=$(basename "$file_entry")
        wav_path="${install_dir}/${wav_basename}"
        [[ -f "$wav_path" ]] && task_completed="$wav_path"
    fi

    file_entry=$(jq -r '.sounds.SessionEnd.file // empty' "$pack_json")
    if [[ -n "$file_entry" ]]; then
        wav_basename=$(basename "$file_entry")
        wav_path="${install_dir}/${wav_basename}"
        [[ -f "$wav_path" ]] && session_end="$wav_path"
    fi

    jq -n \
        --arg SessionStart "$session_start" \
        --arg UserPromptSubmit "$user_prompt_submit" \
        --arg Notification "$notification" \
        --arg Stop "$stop" \
        --arg SubagentStart "$subagent_start" \
        --arg SubagentStop "$subagent_stop" \
        --arg TaskCompleted "$task_completed" \
        --arg SessionEnd "$session_end" \
        '{
            SessionStart: (if $SessionStart == "" then null else $SessionStart end),
            UserPromptSubmit: (if $UserPromptSubmit == "" then null else $UserPromptSubmit end),
            Notification: (if $Notification == "" then null else $Notification end),
            Stop: (if $Stop == "" then null else $Stop end),
            SubagentStart: (if $SubagentStart == "" then null else $SubagentStart end),
            SubagentStop: (if $SubagentStop == "" then null else $SubagentStop end),
            TaskCompleted: (if $TaskCompleted == "" then null else $TaskCompleted end),
            SessionEnd: (if $SessionEnd == "" then null else $SessionEnd end)
        } | with_entries(select(.value != null))'
}

opencode_generate_plugin_file() {
    local plugin_file="$1"
    local pack_name="$2"
    local sound_map_json="$3"

    mkdir -p "$(dirname "$plugin_file")"

    cat > "$plugin_file" <<EOF
// Generated by claude-code-sound-packs. Do not edit manually.
// Pack: ${pack_name}
export const ClaudeCodeSoundPacksPlugin = async () => {
  const SOUND_FILES = ${sound_map_json}
  const DEBUG_ENABLED =
    typeof process !== "undefined" &&
    process &&
    process.env &&
    process.env.CCSP_OPENCODE_DEBUG === "1"
  const lastPlayed = new Map()
  const completedTodos = new Map()
  const seenUserMessages = new Set()
  const busySessions = new Set()
  const childSessions = new Set()
  const rootSessions = new Set()
  let suppressUserPromptUntil = 0

  function now() {
    return Date.now()
  }

  function debug(message, details = null) {
    if (!DEBUG_ENABLED) return
    try {
      const suffix = details ? " " + JSON.stringify(details) : ""
      console.error("[ccsp] " + message + suffix)
    } catch (_) {
      // Never break plugin execution due to debug serialization issues.
    }
  }

  function asSessionID(value, fallback = "global") {
    const sid = String(value || "")
    return sid || fallback
  }

  function shouldDebounce(key, ms) {
    const current = now()
    const previous = lastPlayed.get(key) || 0
    if (current - previous < ms) return true
    lastPlayed.set(key, current)
    return false
  }

  function play(file, debounceKey, debounceMs = 250) {
    if (!file) return
    if (debounceKey && shouldDebounce(debounceKey, debounceMs)) return
    try {
      Bun.spawn(["afplay", file], {
        stdin: "ignore",
        stdout: "ignore",
        stderr: "ignore",
        detached: process.platform !== "win32",
      })
    } catch (_) {
      // Silent failure to avoid blocking OpenCode execution
    }
  }

  function handleTodoUpdated(event) {
    const props = event.properties || {}
    const sessionID = props.sessionID || "global"
    const todos = Array.isArray(props.todos) ? props.todos : []

    const seen = completedTodos.get(sessionID) || new Set()
    let hasNewCompletion = false

    for (const todo of todos) {
      const id = String(todo.id || "")
      const status = String(todo.status || "")
      if (!id) continue

      if (status === "completed") {
        if (!seen.has(id)) hasNewCompletion = true
        seen.add(id)
      } else if (seen.has(id)) {
        seen.delete(id)
      }
    }

    completedTodos.set(sessionID, seen)
    if (hasNewCompletion) {
      play(SOUND_FILES.TaskCompleted, "task-completed:" + sessionID, 250)
    }
  }

  function maybeHandleSubagentStart(type, props) {
    const info = props.info || {}
    const sid = asSessionID(info.id || info.sessionID || props.sessionID, "")
    const parentID = info.parentID || props.parentID
    if (!sid || !parentID) {
      debug("subagent.start.skip", { type, sid, hasParentID: Boolean(parentID) })
      return false
    }

    const alreadyKnown = childSessions.has(sid)
    childSessions.add(sid)
    rootSessions.delete(sid)
    if (!alreadyKnown) {
      play(SOUND_FILES.SubagentStart, "subagent-start:" + sid, 250)
    }

    debug("subagent.start", { type, sid, parentID: String(parentID), triggered: !alreadyKnown })
    return true
  }

  function maybeHandleSubagentStop(type, props) {
    const info = props.info || {}
    const sid = asSessionID(info.id || info.sessionID || props.sessionID, "")
    const parentID = info.parentID || props.parentID
    const knownChild = sid ? childSessions.has(sid) : false
    const inferredChild = Boolean(sid && parentID)
    const shouldTrigger = knownChild || inferredChild

    if (sid && knownChild) {
      childSessions.delete(sid)
    }
    if (sid) {
      rootSessions.delete(sid)
    }

    if (shouldTrigger) {
      play(SOUND_FILES.SubagentStop, "subagent-stop:" + asSessionID(sid), 250)
    }

    debug("subagent.stop", {
      type,
      sid,
      hasParentID: Boolean(parentID),
      knownChild,
      triggered: shouldTrigger,
    })

    return shouldTrigger
  }

  return {
    event: async ({ event }) => {
      const type = event?.type
      const props = event?.properties || {}
      debug("event", { type })

      if (type === "session.created") {
        if (maybeHandleSubagentStart(type, props)) {
          return
        }

        const sid = asSessionID(props.info?.id || props.sessionID, "global")
        rootSessions.add(sid)
        suppressUserPromptUntil = now() + 1500
        play(SOUND_FILES.SessionStart, "session-start:" + sid, 250)
        return
      }

      if (type === "session.updated") {
        maybeHandleSubagentStart(type, props)
        return
      }

      if (type === "message.updated") {
        if (props.info?.role === "user") {
          if (now() < suppressUserPromptUntil) return
          const messageID = props.info?.id
          const sid = props.info?.sessionID || "global"
          const hasParentID = Boolean(props.info?.parentID || props.parentID)
          const isChildContext = childSessions.has(sid) || hasParentID
          if (isChildContext) {
            debug("user-prompt.skip.child", { sid, hasParentID })
            return
          }
          if (messageID) {
            if (seenUserMessages.has(messageID)) return
            seenUserMessages.add(messageID)
          }
          play(SOUND_FILES.UserPromptSubmit, "user-prompt:" + (messageID || sid), 500)
        }
        return
      }

      if (type === "session.error") {
        play(SOUND_FILES.Notification, "notification", 900)
        return
      }

      if (type === "tui.toast.show") {
        play(SOUND_FILES.Notification, "notification", 900)
        return
      }

      if (type === "session.status") {
        const sid = props.sessionID || "global"
        if (props.status?.type === "busy") {
          busySessions.add(sid)
          return
        }

        if (props.status?.type === "idle") {
          const shouldPlay = busySessions.has(sid)
          busySessions.delete(sid)
          if (shouldPlay) {
            play(SOUND_FILES.Stop, "stop:" + sid, 1200)
          }
        }
        return
      }

      if (type === "session.idle") {
        const sid = props.sessionID || "global"
        busySessions.delete(sid)
        play(SOUND_FILES.Stop, "stop:" + sid, 1200)
        return
      }

      if (type === "todo.updated") {
        handleTodoUpdated(event)
        return
      }

      if (type === "session.deleted") {
        if (maybeHandleSubagentStop(type, props)) {
          return
        }

        const sid = asSessionID(props.info?.id || props.info?.sessionID || props.sessionID, "global")
        const hasParentID = Boolean(props.info?.parentID || props.parentID)
        const isKnownRoot = rootSessions.has(sid)
        if (hasParentID) {
          debug("session-end.skip.child-parent", { sid })
          return
        }
        if (rootSessions.size > 0 && !isKnownRoot) {
          debug("session-end.skip.unknown", { sid, knownRoots: Array.from(rootSessions) })
          return
        }
        rootSessions.delete(sid)
        play(SOUND_FILES.SessionEnd, "session-end:" + sid, 250)
      }
    },
  }
}

export default ClaudeCodeSoundPacksPlugin
EOF
}

opencode_activate_pack() {
    local pack_name="$1"
    local display_name="$2"
    local install_dir="$3"
    local pack_json="$4"
    local scope="$5"

    local plugin_file manifest_file sound_map_json
    local legacy_plugin_file legacy_manifest_file
    plugin_file=$(opencode_plugin_file "$scope")
    manifest_file=$(opencode_manifest_file "$scope")
    legacy_plugin_file=$(opencode_legacy_plugin_file "$scope")
    legacy_manifest_file=$(opencode_legacy_manifest_file "$scope")

    opencode_ensure_scope_dirs "$scope"

    local plugin_existed=0 manifest_existed=0
    [[ -f "$plugin_file" ]] && plugin_existed=1
    [[ -f "$manifest_file" ]] && manifest_existed=1

    local plugin_backup manifest_backup
    plugin_backup=$(opencode_backup_file "$plugin_file")
    manifest_backup=$(opencode_backup_file "$manifest_file")

    rollback_opencode_activate() {
        opencode_restore_file_from_backup "$plugin_file" "$plugin_existed" "$plugin_backup"
        opencode_restore_file_from_backup "$manifest_file" "$manifest_existed" "$manifest_backup"
    }

    sound_map_json=$(opencode_build_sound_map_json "$pack_json" "$install_dir") || {
        rollback_opencode_activate
        error "Failed to build OpenCode sound map for pack '${pack_name}'"
        return 1
    }

    opencode_generate_plugin_file "$plugin_file" "$pack_name" "$sound_map_json" || {
        rollback_opencode_activate
        error "Failed to generate OpenCode plugin file"
        return 1
    }

    local managed_events
    managed_events=$(echo "$sound_map_json" | jq -c 'keys')

    jq -n \
        --arg pack "$pack_name" \
        --arg display "$display_name" \
        --arg scope "$scope" \
        --arg pluginFile "$plugin_file" \
        --argjson events "$managed_events" \
        '{
            pack: $pack,
            displayName: $display,
            scope: $scope,
            pluginFile: $pluginFile,
            events: $events,
            activatedAt: (now | todate)
        }' > "$manifest_file" || {
        rollback_opencode_activate
        error "Failed to write OpenCode manifest"
        return 1
    }

    info "OpenCode plugin written: ${plugin_file}"
    info "OpenCode manifest written: ${manifest_file}"

    if [[ -f "$legacy_plugin_file" && "$legacy_plugin_file" != "$plugin_file" ]]; then
        rm -f "$legacy_plugin_file" || true
    fi
    if [[ -f "$legacy_manifest_file" && "$legacy_manifest_file" != "$manifest_file" ]]; then
        rm -f "$legacy_manifest_file" || true
    fi

    opencode_cleanup_backups "$scope"

    success "OpenCode pack '${display_name}' activated (${scope} scope)."
    return 0
}

opencode_deactivate_pack() {
    local scope="$1"
    local manifest_file legacy_manifest_file
    manifest_file=$(opencode_manifest_file "$scope")
    legacy_manifest_file=$(opencode_legacy_manifest_file "$scope")

    if [[ ! -f "$manifest_file" && -f "$legacy_manifest_file" ]]; then
        manifest_file="$legacy_manifest_file"
    fi

    if [[ ! -f "$manifest_file" ]]; then
        opencode_cleanup_backups "$scope"
        info "No OpenCode sound pack is currently active for scope '${scope}'."
        return 0
    fi

    local pack_name display_name plugin_file
    local legacy_plugin_file
    pack_name=$(jq -r '.pack // empty' "$manifest_file")
    display_name=$(jq -r '.displayName // .pack // "unknown"' "$manifest_file")
    plugin_file=$(jq -r '.pluginFile // empty' "$manifest_file")
    legacy_plugin_file=$(opencode_legacy_plugin_file "$scope")

    if [[ -z "$plugin_file" ]]; then
        if [[ "$manifest_file" == "$legacy_manifest_file" ]]; then
            plugin_file="$legacy_plugin_file"
        else
            plugin_file=$(opencode_plugin_file "$scope")
        fi
    fi

    local plugin_existed=0 manifest_existed=0
    [[ -f "$plugin_file" ]] && plugin_existed=1
    [[ -f "$manifest_file" ]] && manifest_existed=1

    local plugin_backup manifest_backup
    plugin_backup=$(opencode_backup_file "$plugin_file")
    manifest_backup=$(opencode_backup_file "$manifest_file")

    rollback_opencode_deactivate() {
        opencode_restore_file_from_backup "$plugin_file" "$plugin_existed" "$plugin_backup"
        opencode_restore_file_from_backup "$manifest_file" "$manifest_existed" "$manifest_backup"
    }

    rm -f "$plugin_file" || {
        rollback_opencode_deactivate
        error "Failed to remove OpenCode plugin file"
        return 1
    }

    rm -f "$manifest_file" || {
        rollback_opencode_deactivate
        error "Failed to remove OpenCode manifest"
        return 1
    }

    if [[ -f "$legacy_plugin_file" && "$legacy_plugin_file" != "$plugin_file" ]]; then
        rm -f "$legacy_plugin_file" || true
    fi
    if [[ -f "$legacy_manifest_file" && "$legacy_manifest_file" != "$manifest_file" ]]; then
        rm -f "$legacy_manifest_file" || true
    fi

    opencode_cleanup_backups "$scope"

    success "OpenCode pack '${display_name}' deactivated (${scope} scope)."
    return 0
}
