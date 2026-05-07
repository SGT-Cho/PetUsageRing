#!/bin/zsh
set -euo pipefail
DIR=${0:A:h}
"$DIR/bin/macos/install.sh" "$@"
echo
echo "Done. You can close this window."
