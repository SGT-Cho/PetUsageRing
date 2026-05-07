# Usage

Languages: English | [한국어](usage.ko.md)

## Start `/pet`

Open Codex App, sign in, and run:

```text
/pet
```

The rings appear only while the Codex pet overlay is open.

## Install

Double-click:

```text
Install.command
```

or run:

```sh
./bin/macos/install.sh
```

The installer copies the project to:

```text
~/Library/Application Support/CodexPetLimitRingsMac
```

It builds the Swift helper, registers a LaunchAgent for login startup, and
starts the helper.

During interactive installation, the installer asks whether to star
[SGT-Cho/PetUsageRing](https://github.com/SGT-Cho/PetUsageRing) with the
currently authenticated GitHub CLI account. The account name is shown before
the API call is made.

## Menu Bar

After installation, use the menu bar item to:

- show or hide rings
- refresh usage now
- open the Dashboard
- open logs
- quit the helper

## Dashboard

Open:

```text
Settings.command
```

or choose `Dashboard` from the menu bar item.

You can customize:

- primary and weekly ring colors
- warning and caution colors
- opacity
- readout background and text color
- text size and line height
- pet-ring spacing
- whether rings are always visible or shown only on hover
- hover range and fade timing

Settings are written to:

```text
~/Library/Application Support/CodexPetLimitRingsMac/settings.json
```

The running helper reloads this file automatically.

## Commands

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
./bin/macos/install.sh --no-startup --no-start
./bin/macos/install.sh --no-live-usage
./bin/macos/install.sh --no-start-codex
./bin/macos/install.sh --no-star-prompt
```

Remove installed files:

```sh
./bin/macos/uninstall.sh --remove-files
```

## Troubleshooting

If rings do not appear:

- confirm Codex App is signed in
- confirm `/pet` is open
- run `./bin/macos/status.sh`
- run `./bin/macos/diagnose.sh`
- check `logs/rings.log`

If a custom pet looks incorrectly sized, run `diagnose.sh` and check whether
Codex publishes a normal `mascot` rectangle for that pet.
