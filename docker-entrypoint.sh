#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
# Default to the headless server. Use `tui` to start OpenCode's interactive TUI.
set -eu

if [ "$#" -eq 0 ]; then
  set -- serve --hostname 0.0.0.0 --port 4096
elif [ "$1" = "tui" ]; then
  shift
fi

exec opencode "$@"
