# Claude Code Sound Packs

Add sound effects to your [Claude Code](https://docs.anthropic.com/en/docs/claude-code) sessions using hooks. Every action triggers a themed voice line.

Inspired by [Delba's post](https://x.com/delba_oliveira/status/2020515023412744477) showing Warcraft Peon sounds for Claude Code.

## Quick Start

```bash
git clone https://github.com/moonshot-partners/claude-code-sound-packs.git
cd claude-code-sound-packs

# Install a pack (copies sounds to ~/.claude/hooks/sounds/)
./install.sh warcraft-peasant

# Preview all sounds
./preview.sh warcraft-peasant

# Activate it
./activate.sh warcraft-peasant

# Start a new Claude Code session and hear the sounds!
```

> Sound files (WAV) are included in the repo so you don't need to download anything. The `install.sh` script re-downloads from source and converts, but you can also just copy the `packs/<name>/sounds/` directory to `~/.claude/hooks/sounds/<name>/` manually.

## OpenCode

OpenCode support is available via a generated local plugin.
No `opencode.jsonc` plugin entry is required.

### OpenCode Commands

```bash
# Install sounds (same as Claude; harness/scope args supported for workflow consistency)
./install.sh warcraft-peasant --harness opencode --scope project

# Activate OpenCode plugin integration
./activate.sh warcraft-peasant --harness opencode --scope project

# Deactivate OpenCode integration
./deactivate.sh --harness opencode --scope project
```

### OpenCode Paths

- Global scope plugin: `~/.config/opencode/plugins/claude-code-sound-packs.ts`
- Global scope manifest: `~/.config/opencode/plugins/.claude-code-sound-packs.manifest.json`
- Project scope plugin: `.opencode/plugins/claude-code-sound-packs.ts`
- Project scope manifest: `.opencode/plugins/.claude-code-sound-packs.manifest.json`

### OpenCode Event Mapping

OpenCode maps sounds to these events:
- `SessionStart`, `UserPromptSubmit`, `Notification`, `Stop`, `SubagentStart`, `SubagentStop`, `TaskCompleted`, `SessionEnd`

Debug plugin event decisions:

```bash
CCSP_OPENCODE_DEBUG=1 opencode
```

## Available Packs

| Pack | Description |
|------|-------------|
| `warcraft-peasant` | Warcraft III Human Peasant - "Ready to work!", "Yes, milord?", "Job's done!" |
| `warcraft-peon` | Warcraft III Orc Peon - "Zug zug", "Work work", "Something need doing?" |
| `cnc-generals-gla` | C&C Generals GLA Worker - "Okay, okay! I will work!", "AK-47s for everyone!" |
| `cnc-generals-usa` | C&C Generals USA - "Made in the US of A!", "I've got a present for ya!" |
| `cnc-generals-china` | C&C Generals China - "Let loose the juice!" |
| `mario` | Super Mario - "Here we go!", "Okey-dokey!", "Yahoo!" |
| `metal-gear-solid` | Metal Gear Solid - "Kept you waiting, huh?", "Alert!", "Mission complete" |
| `zelda` | The Legend of Zelda - "Secret found!", "Hey! Listen!", "Quest complete!" |

## Hook Events

Each pack maps sounds to 8 Claude Code hook events:

| Event | When it fires | Example sound |
|-------|---------------|---------------|
| `SessionStart` | Session begins | "Ready to work!" |
| `UserPromptSubmit` | You send a prompt | "Yes, milord?" |
| `Notification` | Claude sends a notification | "What?" |
| `Stop` | Claude finishes responding | "Job's done!" |
| `SubagentStart` | Subagent spawned | "Off I go then!" |
| `SubagentStop` | Subagent finishes | "Something need doing?" |
| `TaskCompleted` | Task marked complete | "All done!" |
| `SessionEnd` | Session terminates | "I'll be back to work!" |

## Commands

### `./install.sh <pack-name|all>`

Downloads sound files and converts them to WAV format. Installs to `~/.claude/hooks/sounds/<pack-name>/`.

**Requirements:** `jq`, `ffmpeg`, `curl`

```bash
# Install one pack
./install.sh warcraft-peasant

# Install all packs
./install.sh all
```

### `./preview.sh <pack-name>`

Play all sounds in a pack to hear them before activating.

```bash
./preview.sh warcraft-peon
```

### `./activate.sh <pack-name>`

Merges sound hooks into `~/.claude/settings.json`. Automatically deactivates any previously active pack.

- Preserves all non-sound hooks (e.g., `PermissionRequest`)
- Preserves all other settings (statusLine, plugins, MCP servers, etc.)
- Frequent events use `async: true` so sounds don't block Claude

```bash
./activate.sh warcraft-peasant
```

### `./deactivate.sh`

Removes sound hooks from `~/.claude/settings.json`. Only removes events managed by the active pack.

```bash
./deactivate.sh
```

## Dependencies

| Tool | Install | Purpose |
|------|---------|---------|
| `jq` | `brew install jq` | JSON processing |
| `ffmpeg` | `brew install ffmpeg` | Audio conversion |
| `afplay` | Built into macOS | Audio playback |

> Note: Currently macOS only due to `afplay`. PRs welcome for Linux (`aplay`/`paplay`) support!

## How It Works

Claude Code [hooks](https://docs.anthropic.com/en/docs/claude-code/hooks) let you run shell commands on specific events. This project:

1. Downloads sound clips from public sources (wowhead CDN, myinstants, etc.)
2. Converts them to WAV format via ffmpeg
3. Creates hook entries in `~/.claude/settings.json` that play sounds via `afplay`
4. Tracks which events are managed via a manifest file so deactivation is clean

Your `settings.json` hooks will look like:
```json
{
  "hooks": {
    "SessionStart": [
      {
        "hooks": [{ "type": "command", "command": "afplay ~/.claude/hooks/sounds/warcraft-peasant/session-start.wav" }]
      }
    ]
  }
}
```

## Creating Your Own Pack

1. Create a new directory under `packs/`:
   ```
   packs/my-pack/
   ├── pack.json      # Metadata + hook-to-sound mappings
   └── sources.json   # Download URLs for sound files
   ```

2. Define `pack.json`:
   ```json
   {
     "name": "my-pack",
     "displayName": "My Custom Pack",
     "description": "My custom sound effects",
     "sounds": {
       "SessionStart": { "file": "sounds/session-start.wav", "label": "Hello!" },
       "Stop": { "file": "sounds/stop.wav", "label": "Done!" }
     }
   }
   ```

3. Define `sources.json`:
   ```json
   {
     "format": "mp3",
     "files": [
       { "url": "https://example.com/hello.mp3", "target": "sounds/session-start.wav", "event": "SessionStart" },
       { "url": "https://example.com/done.mp3", "target": "sounds/stop.wav", "event": "Stop" }
     ]
   }
   ```

4. Run `./install.sh my-pack` and `./activate.sh my-pack`

You don't need to map all 8 events - unmapped events simply won't play sounds.

## Contributing

PRs welcome! Especially for:

- **New sound packs** - Movie quotes, game characters, memes, etc.
- **Better C&C Generals sources** - The USA and China packs need faction-specific voice clips
- **Linux support** - Replace `afplay` with `aplay` or `paplay`
- **Windows support** - Replace `afplay` with PowerShell audio playback

## License

MIT - See [LICENSE](LICENSE) for details.

Sound files are sourced from public fan sites and are property of their respective copyright holders. This project provides tooling only; sound files are downloaded at install time and not distributed with the repository.
