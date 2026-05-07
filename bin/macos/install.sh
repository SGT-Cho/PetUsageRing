#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
SOURCE_ROOT=${SCRIPT_DIR:h:h}
INSTALL_DIR="$HOME/Library/Application Support/CodexPetLimitRingsMac"
CODEX_HOME="$HOME/.codex"
STAR_REPO="SGT-Cho/PetUsageRing"
STAR_URL="https://github.com/$STAR_REPO"
NO_STARTUP=0
NO_START=0
NO_LIVE_USAGE=0
NO_START_CODEX=0
NO_STAR_PROMPT=0
FORCE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-dir)
      INSTALL_DIR="$2"
      shift 2
      ;;
    --codex-home)
      CODEX_HOME="$2"
      shift 2
      ;;
    --no-startup)
      NO_STARTUP=1
      shift
      ;;
    --no-start)
      NO_START=1
      shift
      ;;
    --no-live-usage)
      NO_LIVE_USAGE=1
      shift
      ;;
    --no-start-codex)
      NO_START_CODEX=1
      shift
      ;;
    --no-star-prompt)
      NO_STAR_PROMPT=1
      shift
      ;;
    --force)
      FORCE=1
      shift
      ;;
    -h|--help)
      echo "Usage: install.sh [--install-dir PATH] [--no-startup] [--no-start] [--no-live-usage] [--no-star-prompt]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

prompt_for_star() {
  if [[ "$NO_STAR_PROMPT" -eq 1 || ! -t 0 ]]; then
    return
  fi

  if ! command -v gh >/dev/null 2>&1; then
    echo "GitHub star prompt skipped: gh CLI is not installed."
    echo "Repository: $STAR_URL"
    return
  fi

  local gh_user
  gh_user=$(gh api user --jq .login 2>/dev/null || true)
  if [[ -z "$gh_user" ]]; then
    echo "GitHub star prompt skipped: gh CLI is not authenticated."
    echo "Run 'gh auth login' or star manually: $STAR_URL"
    return
  fi

  local reply
  echo
  read "reply?Star $STAR_REPO using GitHub account '$gh_user'? [y/N] "
  case "${reply:l}" in
    y|yes)
      if gh api -X PUT "user/starred/$STAR_REPO" >/dev/null 2>&1; then
        echo "Starred $STAR_REPO as $gh_user."
      else
        echo "Could not star $STAR_REPO with gh. Star manually: $STAR_URL"
      fi
      ;;
    *)
      echo "Skipped GitHub star."
      ;;
  esac
}

SOURCE_ROOT=${SOURCE_ROOT:A}
INSTALL_DIR=${INSTALL_DIR:A}
CODEX_HOME=${CODEX_HOME:A}
MARKER="$INSTALL_DIR/.codex-pet-limit-rings-mac.install.json"
VERSION=$(tr -d '\r\n' < "$SOURCE_ROOT/VERSION" 2>/dev/null || echo "0.1.0-mac.1")

if [[ "$SOURCE_ROOT" != "$INSTALL_DIR" ]]; then
  mkdir -p "$INSTALL_DIR"
  for item in \
    Install.command Start.command Stop.command Status.command Settings.command Uninstall.command \
    bin src settings docs settings.defaults.json README.md README.ko.md LICENSE NOTICE.md CHANGELOG.md SECURITY.md VERSION; do
    if [[ -e "$SOURCE_ROOT/$item" ]]; then
      /usr/bin/ditto "$SOURCE_ROOT/$item" "$INSTALL_DIR/$item"
    fi
  done
else
  echo "Source and install directory are the same; skipping file copy."
fi

python3 - "$MARKER" "$SOURCE_ROOT" "$INSTALL_DIR" "$VERSION" <<'PY'
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

marker = Path(sys.argv[1])
source = Path(sys.argv[2])
target = Path(sys.argv[3])
version = sys.argv[4]
payload = {
    "name": "codex-pet-limit-rings-Mac",
    "markerVersion": 1,
    "version": version,
    "installedAt": datetime.now(timezone.utc).isoformat(),
    "installDir": str(target),
    "sourceRoot": str(source),
}
marker.parent.mkdir(parents=True, exist_ok=True)
marker.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
PY

CODEX_PET_PROJECT_ROOT="$INSTALL_DIR" "$INSTALL_DIR/bin/macos/build.sh"

"$INSTALL_DIR/bin/macos/stop.sh" --install-dir "$INSTALL_DIR" >/dev/null 2>&1 || true

if [[ "$NO_STARTUP" -eq 0 ]]; then
  PLIST="$HOME/Library/LaunchAgents/com.codex-pet-limit-rings.mac.plist"
  mkdir -p "${PLIST:h}"
  START_ARGS=""
  if [[ "$NO_LIVE_USAGE" -eq 1 ]]; then START_ARGS="$START_ARGS --no-live-usage"; fi
  python3 - "$PLIST" "$INSTALL_DIR" "$CODEX_HOME" "$START_ARGS" <<'PY'
import plistlib
import shlex
import sys
from pathlib import Path

plist_path = Path(sys.argv[1])
install_dir = sys.argv[2]
codex_home = sys.argv[3]
extra_args = shlex.split(sys.argv[4])
program = [
    str(Path(install_dir) / "bin" / "CodexPetLimitRingsMac.app" / "Contents" / "MacOS" / "CodexPetLimitRingsMac"),
    "--project-root",
    install_dir,
    "--codex-home",
    codex_home,
    "--settings-path",
    str(Path(install_dir) / "settings.json"),
    "--log-directory",
    str(Path(install_dir) / "logs"),
    "--pid-file",
    str(Path(install_dir) / ".codex-pet-limit-rings-mac.pid"),
]
program.extend(extra_args)
payload = {
    "Label": "com.codex-pet-limit-rings.mac",
    "ProgramArguments": program,
    "RunAtLoad": True,
    "KeepAlive": False,
    "StandardOutPath": str(Path(install_dir) / "logs" / "launchagent.out.log"),
    "StandardErrorPath": str(Path(install_dir) / "logs" / "launchagent.err.log"),
}
plist_path.write_bytes(plistlib.dumps(payload))
PY
  /bin/launchctl bootout "gui/$(id -u)" "$PLIST" >/dev/null 2>&1 || true
  /bin/launchctl bootstrap "gui/$(id -u)" "$PLIST" >/dev/null 2>&1 || true
  echo "LaunchAgent: $PLIST"
fi

if [[ "$NO_START" -eq 0 ]]; then
  if [[ "$NO_STARTUP" -eq 0 ]]; then
    for _ in {1..30}; do
      if [[ -s "$INSTALL_DIR/.codex-pet-limit-rings-mac.pid" ]]; then
        break
      fi
      sleep 0.1
    done
    PID=$(tr -dc '0-9' < "$INSTALL_DIR/.codex-pet-limit-rings-mac.pid" 2>/dev/null || true)
    echo "Started Codex Pet Limit Rings for macOS."
    echo "PID: ${PID:-pending}"
    echo "Project: $INSTALL_DIR"
  else
    START_ARGS=(--install-dir "$INSTALL_DIR" --codex-home "$CODEX_HOME")
    if [[ "$NO_LIVE_USAGE" -eq 1 ]]; then START_ARGS+=(--no-live-usage); fi
    if [[ "$NO_START_CODEX" -eq 1 ]]; then START_ARGS+=(--no-start-codex); fi
    "$INSTALL_DIR/bin/macos/start.sh" "${START_ARGS[@]}"
  fi
fi

echo "Installed Codex Pet Limit Rings for macOS."
echo "Install directory: $INSTALL_DIR"
prompt_for_star
