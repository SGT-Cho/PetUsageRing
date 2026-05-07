# PetUsageRing for Codex `/pet` on macOS

PetUsageRing draws translucent usage-limit rings around the Codex App `/pet`
avatar on macOS.

Languages: English | [한국어](README.ko.md)

During interactive installation, the installer can optionally star
[SGT-Cho/PetUsageRing](https://github.com/SGT-Cho/PetUsageRing) with your
current GitHub CLI account after asking for confirmation.

This is a native macOS companion inspired by the Windows project
[himomohi/Codexy-pet-usages-ring](https://github.com/himomohi/Codexy-pet-usages-ring).

## Features

- Shows an outer 5h usage ring and an inner weekly usage ring around `/pet`.
- Reads Codex App pet bounds from `~/.codex/.codex-global-state.json`.
- Automatically sizes rings from the current `mascot` bounds, including custom
  pets that publish normal Codex `/pet` bounds.
- Reads live usage from the local Codex access token, with local SQLite log
  fallback.
- Uses a transparent, click-through AppKit overlay.
- Provides a menu bar item with show, refresh, settings, logs, and quit actions.
- Includes install, start, stop, status, settings, diagnose, and uninstall
  commands for macOS.
- Uses the same `settings.json` schema as the Windows implementation.

## Requirements

- macOS 13 or newer.
- Codex App installed and signed in.
- Xcode or Command Line Tools with `swiftc`.
- The Codex `/pet` overlay must be open for rings to appear.

## Quick Start

Run:

```sh
./Install.command
```

or:

```sh
./bin/macos/install.sh
```

The installer copies the project to:

```text
~/Library/Application Support/CodexPetLimitRingsMac
```

It compiles the Swift helper, adds a LaunchAgent for login startup, and starts
the helper.

See [Usage](docs/usage.md) for daily commands and settings.

## Commands

Double-click launchers:

```text
Install.command
Start.command
Stop.command
Status.command
Settings.command
Uninstall.command
```

Shell commands:

```sh
./bin/macos/start.sh
./bin/macos/stop.sh
./bin/macos/status.sh
./bin/macos/settings.sh
./bin/macos/diagnose.sh
./bin/macos/uninstall.sh
```

Useful install options:

```sh
./bin/macos/install.sh --no-start-codex
./bin/macos/install.sh --no-startup --no-start
./bin/macos/install.sh --no-live-usage
./bin/macos/install.sh --no-star-prompt
```

Remove installed files too:

```sh
./bin/macos/uninstall.sh --remove-files
```

`--remove-files` requires the install marker in the target directory to avoid
removing the wrong folder.

## Customize

Open:

```sh
./Settings.command
```

or:

```sh
./bin/macos/settings.sh
```

The settings UI saves to:

```text
~/Library/Application Support/CodexPetLimitRingsMac/settings.json
```

Running rings reload that file automatically.

The menu bar `Dashboard` item opens the same local dashboard, including color,
opacity, readout background, text, spacing, ring visibility, and fade controls.

## Privacy

The app reads these local Codex files:

- `~/.codex/.codex-global-state.json`
- `~/.codex/auth.json`
- `~/.codex/logs_2.sqlite` or `~/.codex/logs_1.sqlite`

Live usage uses the local Codex access token only for:

```text
https://chatgpt.com/backend-api/wham/usage
```

Disable live network usage with `--no-live-usage`.

The settings page runs a temporary `127.0.0.1` server with a random session
token and writes only the local `settings.json` file.

## Notes

- This is not an official OpenAI or Codex feature.
- The live usage endpoint is not a documented third-party API and may change.
- Rings appear only while `/pet` is open.
- On macOS, the transparent overlay is click-through and visually surrounds the
  pet. AppKit does not expose the same z-order controls as the Windows Win32
  implementation, so the ring window uses transparent center pixels instead of
  forcing itself behind the Codex window.

## Credits

- Inspired by [himomohi/Codexy-pet-usages-ring](https://github.com/himomohi/Codexy-pet-usages-ring).
- Also references the Codex pet usage ring idea from
  [petergpt/codex-pet-limit-rings](https://github.com/petergpt/codex-pet-limit-rings).
