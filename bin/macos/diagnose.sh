#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
PROJECT_ROOT=${SCRIPT_DIR:h:h}
CODEX_HOME="$HOME/.codex"
COORDINATE_MODE=""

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
    --coordinate-mode)
      COORDINATE_MODE="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: diagnose.sh [--install-dir PATH] [--codex-home PATH]"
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
BINARY="$PROJECT_ROOT/bin/CodexPetLimitRingsMac"

if [[ ! -x "$BINARY" || "$PROJECT_ROOT/src/CodexPetLimitRingsMac.swift" -nt "$BINARY" ]]; then
  CODEX_PET_PROJECT_ROOT="$PROJECT_ROOT" "$PROJECT_ROOT/bin/macos/build.sh" >/dev/null
fi

ARGS=(
  --project-root "$PROJECT_ROOT"
  --codex-home "$CODEX_HOME"
  --settings-path "$PROJECT_ROOT/settings.json"
  --log-directory "$PROJECT_ROOT/logs"
  --diagnose
)
if [[ -n "$COORDINATE_MODE" ]]; then ARGS+=(--coordinate-mode "$COORDINATE_MODE"); fi

"$BINARY" "${ARGS[@]}"
