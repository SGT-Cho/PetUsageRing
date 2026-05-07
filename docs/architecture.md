# Architecture

Codex Pet Limit Rings for macOS is a companion overlay. It runs next to Codex
App and does not modify Codex itself.

## Data Flow

1. `bin/macos/start.sh` compiles and starts `bin/CodexPetLimitRingsMac`.
2. Codex App writes avatar overlay state to:

   ```text
   ~/.codex/.codex-global-state.json
   ```

3. The helper polls `electron-avatar-overlay-bounds.mascot` and converts the
   pet rectangle to AppKit screen coordinates.
4. A transparent, click-through `NSPanel` is positioned around that rectangle.
5. The overlay draws two rings:

   - outer ring: 5h primary-window remaining usage
   - inner ring: weekly or secondary-window remaining usage

6. Hover readouts are shown in separate click-through `NSPanel` windows.
   Ring size is based on the larger current `mascot` dimension, so custom pets
   with normal Codex `/pet` bounds resize automatically.
7. Live usage is read from `https://chatgpt.com/backend-api/wham/usage` with the
   local Codex access token.
8. If live usage is unavailable, the helper parses the latest local SQLite
   `codex.rate_limits` event.
9. Runtime styling is read from `settings.json` every 2 seconds.

## Dashboard

The menu bar `Dashboard` item runs `bin/macos/settings.sh`, which starts a
temporary `127.0.0.1` Python standard-library HTTP server.

The dashboard serves `settings/index.html` and exposes:

- `GET /api/settings`
- `GET /api/defaults`
- `POST /api/settings`

All API routes require a random per-session token passed in the URL or
`X-Codex-Pet-Settings-Token` header.

## macOS Implementation

- Swift/AppKit draws the overlay and menu bar item.
- `NSPanel.ignoresMouseEvents` makes overlay and readout windows click-through.
- A LaunchAgent under `~/Library/LaunchAgents` provides login startup.
- Shell scripts provide install, start, stop, status, settings, diagnose, and
  uninstall entry points.
- The settings schema intentionally matches the Windows implementation.
