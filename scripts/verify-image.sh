#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Verify that a published image reference is an OCI index containing both
# linux/amd64 and linux/arm64 manifests.
#
# Usage: scripts/verify-image.sh IMAGE:TAG
set -euo pipefail

image="${1:?usage: verify-image.sh IMAGE:TAG}"
manifest="$(docker buildx imagetools inspect --raw "$image")"

MANIFEST="$manifest" python3 - "$image" <<'PY'
import json
import os
import sys

image = sys.argv[1]
document = json.loads(os.environ["MANIFEST"])
platforms = {
    (item.get("platform", {}).get("os"), item.get("platform", {}).get("architecture"))
    for item in document.get("manifests", [])
}
required = {("linux", "amd64"), ("linux", "arm64")}
missing = sorted(required - platforms)
if missing:
    missing_text = ", ".join(f"{os_name}/{arch}" for os_name, arch in missing)
    raise SystemExit(f"error: {image} is missing platforms: {missing_text}")

print(f"Verified {image}: linux/amd64, linux/arm64")
PY
