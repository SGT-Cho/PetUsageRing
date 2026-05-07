#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
INSTALL_DIR="$HOME/Library/Application Support/CodexPetLimitRingsMac"
REMOVE_FILES=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-dir)
      INSTALL_DIR="$2"
      shift 2
      ;;
    --remove-files)
      REMOVE_FILES=1
      shift
      ;;
    -h|--help)
      echo "Usage: uninstall.sh [--install-dir PATH] [--remove-files]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

INSTALL_DIR=${INSTALL_DIR:A}
PLIST="$HOME/Library/LaunchAgents/com.codex-pet-limit-rings.mac.plist"
MARKER="$INSTALL_DIR/.codex-pet-limit-rings-mac.install.json"

if [[ -x "$INSTALL_DIR/bin/macos/stop.sh" ]]; then
  "$INSTALL_DIR/bin/macos/stop.sh" --install-dir "$INSTALL_DIR" || true
fi

if [[ -f "$PLIST" ]]; then
  /bin/launchctl bootout "gui/$(id -u)" "$PLIST" >/dev/null 2>&1 || true
  rm -f "$PLIST"
  echo "Removed LaunchAgent: $PLIST"
fi

if [[ "$REMOVE_FILES" -eq 1 ]]; then
  if [[ ! -f "$MARKER" ]]; then
    echo "Refusing to remove files without install marker: $MARKER" >&2
    exit 1
  fi
  rm -rf "$INSTALL_DIR"
  echo "Removed install directory: $INSTALL_DIR"
else
  echo "Uninstalled startup integration. Use --remove-files to remove installed files."
fi
