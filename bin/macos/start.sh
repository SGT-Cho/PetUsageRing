#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
DEFAULT_ROOT=${SCRIPT_DIR:h:h}
INSTALL_DIR=""
CODEX_HOME="$HOME/.codex"
SETTINGS_PATH=""
NO_LIVE_USAGE=0
NO_STATUS_ITEM=0
NO_START_CODEX=0
USAGE_POLL_SECONDS=""
PET_POLL_MS=""
FRAME_POLL_MS=""
IDLE_FRAME_POLL_MS=""
COORDINATE_MODE=""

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
    --settings-path)
      SETTINGS_PATH="$2"
      shift 2
      ;;
    --no-live-usage)
      NO_LIVE_USAGE=1
      shift
      ;;
    --no-status-item)
      NO_STATUS_ITEM=1
      shift
      ;;
    --no-start-codex)
      NO_START_CODEX=1
      shift
      ;;
    --usage-poll-seconds)
      USAGE_POLL_SECONDS="$2"
      shift 2
      ;;
    --pet-poll-ms)
      PET_POLL_MS="$2"
      shift 2
      ;;
    --frame-poll-ms)
      FRAME_POLL_MS="$2"
      shift 2
      ;;
    --idle-frame-poll-ms)
      IDLE_FRAME_POLL_MS="$2"
      shift 2
      ;;
    --coordinate-mode)
      COORDINATE_MODE="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: start.sh [--install-dir PATH] [--no-live-usage] [--no-start-codex]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

PROJECT_ROOT=${INSTALL_DIR:-$DEFAULT_ROOT}
PROJECT_ROOT=${PROJECT_ROOT:A}
CODEX_HOME=${CODEX_HOME:A}
if [[ -z "$SETTINGS_PATH" ]]; then
  SETTINGS_PATH="$PROJECT_ROOT/settings.json"
fi
SETTINGS_PATH=${SETTINGS_PATH:A}
LOG_DIR="$PROJECT_ROOT/logs"
PID_FILE="$PROJECT_ROOT/.codex-pet-limit-rings-mac.pid"
BINARY="$PROJECT_ROOT/bin/CodexPetLimitRingsMac"
APP_BUNDLE="$PROJECT_ROOT/bin/CodexPetLimitRingsMac.app"

if [[ ! -x "$BINARY" || "$PROJECT_ROOT/src/CodexPetLimitRingsMac.swift" -nt "$BINARY" ]]; then
  CODEX_PET_PROJECT_ROOT="$PROJECT_ROOT" "$PROJECT_ROOT/bin/macos/build.sh"
fi

mkdir -p "$LOG_DIR"
"$PROJECT_ROOT/bin/macos/stop.sh" --install-dir "$PROJECT_ROOT" >/dev/null 2>&1 || true

if [[ "$NO_START_CODEX" -eq 0 ]]; then
  /usr/bin/open -ga "Codex" >/dev/null 2>&1 || true
fi

ARGS=(
  --project-root "$PROJECT_ROOT"
  --codex-home "$CODEX_HOME"
  --settings-path "$SETTINGS_PATH"
  --log-directory "$LOG_DIR"
  --pid-file "$PID_FILE"
)
if [[ "$NO_LIVE_USAGE" -eq 1 ]]; then ARGS+=(--no-live-usage); fi
if [[ "$NO_STATUS_ITEM" -eq 1 ]]; then ARGS+=(--no-status-item); fi
if [[ -n "$USAGE_POLL_SECONDS" ]]; then ARGS+=(--usage-poll-seconds "$USAGE_POLL_SECONDS"); fi
if [[ -n "$PET_POLL_MS" ]]; then ARGS+=(--pet-poll-ms "$PET_POLL_MS"); fi
if [[ -n "$FRAME_POLL_MS" ]]; then ARGS+=(--frame-poll-ms "$FRAME_POLL_MS"); fi
if [[ -n "$IDLE_FRAME_POLL_MS" ]]; then ARGS+=(--idle-frame-poll-ms "$IDLE_FRAME_POLL_MS"); fi
if [[ -n "$COORDINATE_MODE" ]]; then ARGS+=(--coordinate-mode "$COORDINATE_MODE"); fi

rm -f "$PID_FILE"
if [[ -d "$APP_BUNDLE" ]]; then
  /usr/bin/open -n "$APP_BUNDLE" --args "${ARGS[@]}" >> "$LOG_DIR/launcher.log" 2>&1
else
  /usr/bin/nohup "$BINARY" "${ARGS[@]}" >> "$LOG_DIR/launcher.log" 2>&1 &
  PID=$!
  disown "$PID" 2>/dev/null || true
  echo "$PID" > "$PID_FILE"
fi

for _ in {1..30}; do
  if [[ -s "$PID_FILE" ]]; then
    break
  fi
  sleep 0.1
done
PID=$(tr -dc '0-9' < "$PID_FILE" 2>/dev/null || true)
echo "Started Codex Pet Limit Rings for macOS."
echo "PID: ${PID:-pending}"
echo "Project: $PROJECT_ROOT"
