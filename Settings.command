#!/bin/zsh
set -euo pipefail
DIR=${0:A:h}
"$DIR/bin/macos/settings.sh" "$@"
