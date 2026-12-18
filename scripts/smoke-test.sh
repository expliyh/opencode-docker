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
  for cmd in bash git curl jq rg node npm python python3 pip3 gh java javac jar qrencode opencode-pair; do
    command -v "$cmd" >/dev/null 2>&1 || { echo "missing tool: $cmd" >&2; exit 1; }
  done
  git --version
  node --version
  npm --version
  python3 --version
  pip3 --version
  java -version
  javac -version
  rg --version | head -n 1
  gh --version | head -n 1
  python3 -c "import ssl, sqlite3, ctypes, lzma, bz2, zlib, uuid, decimal, venv, compression.zstd, curses, readline; print(\"python stdlib modules OK\")"
'

docker run --rm "$image" --help >/dev/null

# The image must start the headless server by default when no command is given.
password="smoke-test-password"
container_id="$(docker run -d \
  -e OPENCODE_PASSWORD="$password" \
  -p 127.0.0.1::4096 \
  "$image")"
cleanup() {
  docker rm -f "$container_id" >/dev/null 2>&1 || true
}
trap cleanup EXIT

ready_url=""
for _ in $(seq 1 30); do
  if [[ "$(docker inspect -f '{{.State.Running}}' "$container_id" 2>/dev/null || echo false)" != "true" ]]; then
    break
  fi
  port="$(docker port "$container_id" 4096/tcp 2>/dev/null | head -n 1 | sed 's/.*://')" || true
  if [[ -n "$port" ]] && curl -fsS --max-time 2 \
    -u "opencode:${password}" \
    "http://127.0.0.1:${port}/api/info" >/dev/null 2>&1; then
    ready_url="http://127.0.0.1:${port}/api/info"
    break
  fi
  sleep 1
done

if [[ -z "$ready_url" ]]; then
  echo "error: default command did not start a reachable headless server" >&2
  docker logs "$container_id" >&2 || true
  exit 1
fi
echo "  default headless server: ${ready_url}"

echo "Smoke test passed for ${image} (${expected})"
