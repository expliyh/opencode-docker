#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
# Default to the headless server. Use `tui` to start OpenCode's interactive TUI.
set -eu

if [ "$#" -eq 0 ]; then
  set -- serve --hostname 0.0.0.0 --port 4096
elif [ "$1" = "tui" ]; then
  shift
fi

# Optional remote-pairing QR generated once at startup (disabled by default).
# Pairing links are single-use and expire after about 5 minutes; re-run
# `opencode-pair` manually when a fresh code is needed.
if [ "${1:-}" = "serve" ]; then
  case "${OPENCODE_PAIR_QR:-0}" in
    1|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss]|[Oo][Nn])
      pair_output="${OPENCODE_PAIR_QR_PATH:-/workspace/opencode-pair.png}"
      (
        sleep 5
        if ! /usr/local/bin/opencode-pair "$pair_output"; then
          echo "opencode-pair: startup generation failed; run 'opencode-pair' manually to try again" >&2
        fi
      ) &
      ;;
  esac
fi

exec opencode "$@"
