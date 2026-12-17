#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Smoke test an OpenCode image that is already available to the local Docker daemon.
#
# Usage: scripts/smoke-test.sh IMAGE VERSION
set -euo pipefail

image="${1:?usage: smoke-test.sh IMAGE VERSION}"
version="${2:?usage: smoke-test.sh IMAGE VERSION}"
version="${version#v}"
expected="opencode v${version}"

echo "Testing image: ${image}"

actual="$(docker run --rm "$image" --version | tr -d '\r' | tail -n 1)"
if [[ "$actual" != "$expected" ]]; then
  printf 'error: version mismatch: expected %q, got %q\n' "$expected" "$actual" >&2
  exit 1
fi
echo "  version: ${actual}"

docker run --rm --entrypoint sh "$image" -ec '
  for cmd in bash git curl jq rg node npm python3 gh; do
    command -v "$cmd" >/dev/null 2>&1 || { echo "missing tool: $cmd" >&2; exit 1; }
  done
  git --version
  node --version
  python3 --version
  rg --version | head -n 1
  gh --version | head -n 1
'

docker run --rm "$image" --help >/dev/null

echo "Smoke test passed for ${image} (${expected})"
