#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-only
"""Validate deps.toml and emit dependency settings for CI or shell scripts."""

from __future__ import annotations

import argparse
import os
import re
import shlex
import sys
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:  # Python < 3.11
    raise SystemExit("error: Python 3.11+ is required to parse deps.toml")

ROOT = Path(__file__).resolve().parent.parent
DEPS_FILE = ROOT / "deps.toml"
PACKAGE_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9+.:~=-]*$")


def fail(message: str) -> "NoReturn":
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def require_string(value: object, name: str) -> str:
    if not isinstance(value, str) or not value.strip():
        fail(f"deps.toml: {name} must be a non-empty string")
    return value.strip()


def require_packages(value: object, name: str) -> list[str]:
    if not isinstance(value, list) or not value:
        fail(f"deps.toml: {name} must be a non-empty array of package names")
    packages: list[str] = []
    for item in value:
        package = require_string(item, f"{name} entry")
        if not PACKAGE_RE.fullmatch(package):
            fail(f"deps.toml: invalid package {package!r} in {name}")
        packages.append(package)
    return packages


def load() -> dict[str, str]:
    if not DEPS_FILE.is_file():
        fail(f"{DEPS_FILE} not found")
    try:
        with DEPS_FILE.open("rb") as handle:
            data = tomllib.load(handle)
    except tomllib.TOMLDecodeError as exc:
        fail(f"deps.toml: {exc}")

    try:
        debian = require_string(data["base"]["debian"], "base.debian")
        node = require_string(data["node"]["version"], "node.version")
        python_version = require_string(data["python"]["version"], "python.version")
        python_build = require_string(data["python"]["build"], "python.build")
        base_packages = require_packages(data["packages"]["base"], "packages.base")
        jdk_packages = require_packages(data["packages"]["jdk"], "packages.jdk")
    except (KeyError, TypeError) as exc:
        fail(f"deps.toml: missing required table/key ({exc})")

    if not re.fullmatch(r"[0-9]+", debian):
        fail(f"deps.toml: base.debian must be a numeric major version, got {debian!r}")
    if not re.fullmatch(r"(lts|[0-9]+(\.[0-9]+){0,2})", node):
        fail(f"deps.toml: node.version must be 'lts' or a version such as 26.15.0, got {node!r}")
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", python_version):
        fail(f"deps.toml: python.version must be X.Y.Z, got {python_version!r}")
    if not re.fullmatch(r"[0-9]{8}", python_build):
        fail(f"deps.toml: python.build must be an 8-digit release tag, got {python_build!r}")

    return {
        "DEBIAN_VERSION": debian,
        "NODE_VERSION": node,
        "PYTHON_VERSION": python_version,
        "PYTHON_BUILD": python_build,
        "BASE_PACKAGES": " ".join(base_packages),
        "JDK_PACKAGES": " ".join(jdk_packages),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--shell",
        action="store_true",
        help="print shell assignments (eval-safe) instead of GitHub Actions outputs",
    )
    args = parser.parse_args()
    values = load()

    if args.shell:
        for key, value in values.items():
            print(f"{key}={shlex.quote(value)}")
        return

    outputs = {
        "debian_version": values["DEBIAN_VERSION"],
        "node_version": values["NODE_VERSION"],
        "python_version": values["PYTHON_VERSION"],
        "python_build": values["PYTHON_BUILD"],
        "base_packages": values["BASE_PACKAGES"],
        "jdk_packages": values["JDK_PACKAGES"],
    }
    github_output = os.environ.get("GITHUB_OUTPUT")
    if github_output:
        with open(github_output, "a", encoding="utf-8") as handle:
            for key, value in outputs.items():
                handle.write(f"{key}={value}\n")
    else:
        for key, value in outputs.items():
            print(f"{key}={value}")


if __name__ == "__main__":
    main()
