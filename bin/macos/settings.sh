#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
PROJECT_ROOT=${SCRIPT_DIR:h:h}
SETTINGS_PATH=""
PORT=8797
TIMEOUT_MINUTES=20
NO_OPEN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-dir|--project-root)
      PROJECT_ROOT="$2"
      shift 2
      ;;
    --settings-path)
      SETTINGS_PATH="$2"
      shift 2
      ;;
    --port)
      PORT="$2"
      shift 2
      ;;
    --timeout-minutes)
      TIMEOUT_MINUTES="$2"
      shift 2
      ;;
    --no-open)
      NO_OPEN=1
      shift
      ;;
    -h|--help)
      echo "Usage: settings.sh [--install-dir PATH] [--settings-path PATH] [--no-open]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

PROJECT_ROOT=${PROJECT_ROOT:A}
if [[ -z "$SETTINGS_PATH" ]]; then
  SETTINGS_PATH="$PROJECT_ROOT/settings.json"
fi
SETTINGS_PATH=${SETTINGS_PATH:A}

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required for the local dashboard server." >&2
  exit 1
fi

ARGS=(
  "$PROJECT_ROOT/src/settings_server.py"
  --project-root "$PROJECT_ROOT"
  --settings-path "$SETTINGS_PATH"
  --port "$PORT"
  --timeout-minutes "$TIMEOUT_MINUTES"
)
if [[ "$NO_OPEN" -eq 1 ]]; then ARGS+=(--no-open); fi

exec python3 "${ARGS[@]}"
