#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
PROJECT_ROOT=${SCRIPT_DIR:h:h}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-dir)
      PROJECT_ROOT="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: stop.sh [--install-dir PATH]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

PROJECT_ROOT=${PROJECT_ROOT:A}
PID_FILE="$PROJECT_ROOT/.codex-pet-limit-rings-mac.pid"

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

PIDS=()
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

if [[ ${#UNIQUE_PIDS[@]} -eq 0 ]]; then
  rm -f "$PID_FILE"
  echo "Not running."
  exit 0
fi

for PID in "${UNIQUE_PIDS[@]}"; do
  KILL_ERROR=$(kill -0 "$PID" 2>&1 >/dev/null || true)
  if [[ -z "$KILL_ERROR" || "$KILL_ERROR" == *"Operation not permitted"* || "$KILL_ERROR" == *"operation not permitted"* ]]; then
    kill "$PID" >/dev/null 2>&1 || true
  fi
done

for PID in "${UNIQUE_PIDS[@]}"; do
  for _ in {1..30}; do
    if ! kill -0 "$PID" >/dev/null 2>&1; then
      break
    fi
    sleep 0.1
  done
done

rm -f "$PID_FILE"
echo "Stopped Codex Pet Limit Rings for macOS: ${UNIQUE_PIDS[*]}"
