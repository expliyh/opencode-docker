#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Build a linux/amd64 image locally using versions and packages from deps.toml,
# then run the smoke tests.
#
# Usage: scripts/build.sh [OPENCODE_VERSION]
# When OPENCODE_VERSION is omitted, the latest stable upstream version is used.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Load validated settings from deps.toml.
deps="$(python3 "${repo_root}/scripts/load-deps.py" --shell)"
eval "${deps}"

if [[ -n "${1:-}" ]]; then
  resolved="$(REQUESTED_VERSION="$1" bash "${repo_root}/scripts/resolve-version.sh")"
else
  resolved="$(bash "${repo_root}/scripts/resolve-version.sh")"
fi
opencode_version="$(printf '%s\n' "${resolved}" | sed -n 's/^version=//p')"

[[ -n "${opencode_version}" ]] || { echo "error: could not resolve OpenCode version" >&2; exit 1; }

image="opencode-docker:${opencode_version}"
revision="$(git -C "${repo_root}" rev-parse --short HEAD 2>/dev/null || echo local)"

echo "Building ${image} with:"
echo "  Debian=${DEBIAN_VERSION} Node=${NODE_VERSION} Python=${PYTHON_VERSION}+${PYTHON_BUILD}"
echo "  OpenCode=${opencode_version}"

docker buildx build \
  --platform linux/amd64 \
  --build-arg "DEBIAN_VERSION=${DEBIAN_VERSION}" \
  --build-arg "NODE_VERSION=${NODE_VERSION}" \
  --build-arg "PYTHON_VERSION=${PYTHON_VERSION}" \
  --build-arg "PYTHON_BUILD=${PYTHON_BUILD}" \
  --build-arg "BASE_PACKAGES=${BASE_PACKAGES}" \
  --build-arg "JDK_PACKAGES=${JDK_PACKAGES}" \
  --build-arg "OPENCODE_VERSION=${opencode_version}" \
  --build-arg "REVISION=${revision}" \
  -t "${image}" \
  --load "${repo_root}"

bash "${repo_root}/scripts/smoke-test.sh" "${image}" "${opencode_version}"
