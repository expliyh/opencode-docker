#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Resolve the OpenCode version to build and validate its upstream release assets.
#
# Inputs (environment):
#   REQUESTED_VERSION  Optional version to build (with or without a leading "v").
#                      When empty, the latest stable version from npm is used.
#   UPSTREAM_REPO      GitHub repository that publishes OpenCode releases.
#   GH_TOKEN           Optional token used for GitHub API requests (avoids rate limits).
#
# Outputs: version, release_tag, major, major_minor, prerelease. Written to
# $GITHUB_OUTPUT when set, otherwise printed as key=value lines.
set -euo pipefail

UPSTREAM_REPO="${UPSTREAM_REPO:-anomalyco/opencode}"
NPM_METADATA_URL="https://registry.npmjs.org/@opencode%2fcli"
REQUIRED_ASSETS=(
  "SHA256SUMS"
  "opencode-linux-x64-baseline-musl.tar.gz"
  "opencode-linux-arm64-musl.tar.gz"
)

fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

emit() {
  if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    printf '%s=%s\n' "$1" "$2" >> "$GITHUB_OUTPUT"
  else
    printf '%s=%s\n' "$1" "$2"
  fi
}

requested="${REQUESTED_VERSION:-}"
requested="${requested#v}"

if [[ -n "$requested" ]]; then
  version="$requested"
else
  version="$(
    curl -fsSL --retry 3 --retry-all-errors "$NPM_METADATA_URL" |
      python3 -c 'import json, sys; print(json.load(sys.stdin).get("dist-tags", {}).get("latest", ""))'
  )" || fail "could not read the latest @opencode/cli version from npm"
  [[ -n "$version" ]] || fail "npm did not return a latest version for @opencode/cli"
fi

semver_re='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z][0-9A-Za-z.-]*)?$'
[[ "$version" =~ $semver_re ]] || fail "invalid OpenCode version '$version' (expected SemVer such as 2.5.1)"

prerelease=false
if [[ "$version" == *-* ]]; then
  prerelease=true
fi
release_tag="v${version}"

curl_args=(
  -fsSL
  --retry 3
  --retry-all-errors
  -H "Accept: application/vnd.github+json"
  -H "X-GitHub-Api-Version: 2022-11-28"
)
if [[ -n "${GH_TOKEN:-}" ]]; then
  curl_args+=(-H "Authorization: Bearer ${GH_TOKEN}")
fi

release_json="$(
  curl "${curl_args[@]}" \
    "https://api.github.com/repos/${UPSTREAM_REPO}/releases/tags/${release_tag}"
)" || fail "GitHub release ${UPSTREAM_REPO}@${release_tag} was not found or could not be read"

RELEASE_JSON="$release_json" python3 - "$release_tag" "${REQUIRED_ASSETS[@]}" <<'PY'
import json
import os
import sys

release_tag = sys.argv[1]
required = set(sys.argv[2:])
release = json.loads(os.environ["RELEASE_JSON"])

if release.get("tag_name") != release_tag:
    raise SystemExit(
        f"error: release tag mismatch: expected {release_tag!r}, got {release.get('tag_name')!r}"
    )
if release.get("draft"):
    raise SystemExit(f"error: release {release_tag} is a draft")

available = {asset.get("name") for asset in release.get("assets", [])}
missing = sorted(required - available)
if missing:
    raise SystemExit(
        f"error: release {release_tag} is missing required assets: {', '.join(missing)}"
    )
PY

core="${version%%-*}"
IFS='.' read -r major minor _patch <<< "$core"

emit version "$version"
emit release_tag "$release_tag"
emit major "$major"
emit major_minor "${major}.${minor}"
emit prerelease "$prerelease"
