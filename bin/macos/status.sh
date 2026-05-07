#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
PROJECT_ROOT=${SCRIPT_DIR:h:h}
CODEX_HOME="$HOME/.codex"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-dir)
      PROJECT_ROOT="$2"
      shift 2
      ;;
    --codex-home)
      CODEX_HOME="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: status.sh [--install-dir PATH] [--codex-home PATH]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

PROJECT_ROOT=${PROJECT_ROOT:A}
CODEX_HOME=${CODEX_HOME:A}
PID_FILE="$PROJECT_ROOT/.codex-pet-limit-rings-mac.pid"
MARKER="$PROJECT_ROOT/.codex-pet-limit-rings-mac.install.json"
PLIST="$HOME/Library/LaunchAgents/com.codex-pet-limit-rings.mac.plist"
STATE="$CODEX_HOME/.codex-global-state.json"
PIDS=()
RUNNING=false

find_helper_pids() {
  local root="$1"
  /bin/ps -axo pid=,command= | while read -r pid command; do
    [[ -z "$pid" ]] && continue
    case "$command" in
      "$root/bin/CodexPetLimitRingsMac.app/Contents/MacOS/CodexPetLimitRingsMac"*|"$root/bin/CodexPetLimitRingsMac "*)
        echo "$pid"
        ;;
    esac
  done
}

if [[ -f "$PID_FILE" ]]; then
  PID=$(tr -dc '0-9' < "$PID_FILE" || true)
  [[ -n "$PID" ]] && PIDS+=("$PID")
fi
while read -r PID; do
  [[ -n "$PID" ]] && PIDS+=("$PID")
done < <(find_helper_pids "$PROJECT_ROOT")

UNIQUE_PIDS=()
for PID in "${PIDS[@]}"; do
  [[ " ${UNIQUE_PIDS[*]} " == *" $PID "* ]] || UNIQUE_PIDS+=("$PID")
done

if [[ ${#UNIQUE_PIDS[@]} -gt 0 ]]; then
  RUNNING=true
fi

echo "Installed: $([[ -d "$PROJECT_ROOT" ]] && echo true || echo false)"
echo "ProjectRoot: $PROJECT_ROOT"
echo "InstallMarker: $([[ -f "$MARKER" ]] && echo true || echo false)"
echo "Binary: $([[ -x "$PROJECT_ROOT/bin/CodexPetLimitRingsMac" ]] && echo true || echo false)"
echo "Running: $RUNNING"
echo "ProcessIds: $([[ ${#UNIQUE_PIDS[@]} -gt 0 ]] && echo "${UNIQUE_PIDS[*]}" || echo none)"
echo "PidFile: $([[ -f "$PID_FILE" ]] && echo "$PID_FILE" || echo none)"
echo "LaunchAgent: $([[ -f "$PLIST" ]] && echo "$PLIST" || echo none)"
echo "CodexHome: $CODEX_HOME"
echo "CodexStateFile: $([[ -f "$STATE" ]] && echo true || echo false)"

if [[ -f "$STATE" ]] && command -v python3 >/dev/null 2>&1; then
  python3 - "$STATE" <<'PY'
import json
import sys
from pathlib import Path

try:
    state = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
except Exception:
    state = {}

persisted = state.get("electron-persisted-atom-state") or {}
print(f"PetOverlayOpen: {state.get('electron-avatar-overlay-open')}")
print(f"SelectedAvatar: {persisted.get('selected-avatar-id')}")
PY
fi
