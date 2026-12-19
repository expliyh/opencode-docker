# syntax=docker/dockerfile:1
# check=skip=InvalidDefaultArgInFrom
# SPDX-License-Identifier: AGPL-3.0-only

# Community image for OpenCode (https://github.com/anomalyco/opencode).
# Use the official Debian 13 (trixie) slim image and install every dependency in
# this Dockerfile so the toolchain can be upgraded or extended independently.
#
# Versions and apt package lists come from deps.toml. Use scripts/build.sh for
# local builds; CI reads deps.toml with scripts/load-deps.py and passes these
# values as build arguments.
ARG DEBIAN_VERSION
FROM debian:${DEBIAN_VERSION}-slim

ARG NODE_VERSION
ARG PYTHON_VERSION
ARG PYTHON_BUILD
ARG BASE_PACKAGES
ARG JDK_PACKAGES
ARG OPENCODE_VERSION
ARG TARGETARCH
ARG IMAGE_SOURCE=https://github.com/expliyh/opencode-docker
ARG REVISION=unknown

LABEL org.opencontainers.image.title="opencode-docker" \
      org.opencontainers.image.description="Community multi-arch Docker image for OpenCode on Debian 13 with Node.js LTS, Python and JDK, built from official upstream releases" \
      org.opencontainers.image.version="${OPENCODE_VERSION}" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.source="${IMAGE_SOURCE}" \
      org.opencontainers.image.url="${IMAGE_SOURCE}" \
      org.opencontainers.image.documentation="${IMAGE_SOURCE}#readme" \
      org.opencontainers.image.licenses="AGPL-3.0-only"

# Keep Bun from writing transpiler caches into the image and stop OpenCode from
# trying to replace its own binary inside a running container.
ENV BUN_RUNTIME_TRANSPILER_CACHE_PATH=0 \
    OPENCODE_DISABLE_AUTOUPDATE=true \
    GIT_CONFIG_GLOBAL=/root/.config/git/config \
    HOME=/root

# Layer: base runtime libraries, CLI tools and default directories.
# Kept separate from JDK, Python, Node.js and OpenCode so updating any of those
# only replaces its own layer instead of re-downloading this one.
# hadolint ignore=DL3008
RUN set -eux; \
    test -n "${BASE_PACKAGES}" || { echo "BASE_PACKAGES build-arg is required" >&2; exit 1; }; \
    apt-get update; \
    set -- ${BASE_PACKAGES}; \
    apt-get install -y --no-install-recommends "$@"; \
    rm -rf /var/lib/apt/lists/*; \
    mkdir -p \
      /workspace \
      /root/.config/git \
      /root/.config/opencode \
      /root/.local/share/opencode \
      /root/.local/state/opencode \
      /root/.cache/opencode \
      /root/.ssh; \
    chmod 0700 /root/.ssh; \
    ln -sfn /root/.config/git/credentials /root/.git-credentials

# Layer: OpenJDK. A JDK upgrade only replaces this layer, not the base tools,
# Python, Node.js or OpenCode layers below/above it.
# hadolint ignore=DL3008
RUN set -eux; \
    test -n "${JDK_PACKAGES}" || { echo "JDK_PACKAGES build-arg is required" >&2; exit 1; }; \
    apt-get update; \
    set -- ${JDK_PACKAGES}; \
    apt-get install -y --no-install-recommends "$@"; \
    rm -rf /var/lib/apt/lists/*

# Bash is installed above; use it with pipefail for the remaining build steps.
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Layer: CPython. Install Astral's python-build-standalone release (built from
# the official python.org source) into /opt/python and expose it on PATH.
# PYTHON_VERSION is the CPython version; PYTHON_BUILD is the python-build-standalone
# release tag that contains the matching prebuilt archive for both architectures.
# Both values come from deps.toml.
# hadolint ignore=DL3003
RUN set -eux; \
    printf '%s\n' "${PYTHON_VERSION}" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { \
      echo "Invalid PYTHON_VERSION: ${PYTHON_VERSION}" >&2; exit 1; \
    }; \
    printf '%s\n' "${PYTHON_BUILD}" | grep -Eq '^[0-9]{8}$' || { \
      echo "Invalid PYTHON_BUILD: ${PYTHON_BUILD}" >&2; exit 1; \
    }; \
    case "${TARGETARCH}" in \
      amd64) python_arch="x86_64" ;; \
      arm64) python_arch="aarch64" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    python_tag="cpython-${PYTHON_VERSION}+${PYTHON_BUILD}"; \
    asset="${python_tag}-${python_arch}-unknown-linux-gnu-install_only.tar.gz"; \
    asset_url="${asset//+/%2B}"; \
    pbs_base_url="https://github.com/astral-sh/python-build-standalone/releases/download/${PYTHON_BUILD}"; \
    tmp_dir="$(mktemp -d)"; \
    trap 'rm -rf "${tmp_dir}"' EXIT; \
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors \
      "${pbs_base_url}/${asset_url}" -o "${tmp_dir}/${asset}"; \
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors \
      "${pbs_base_url}/SHA256SUMS" -o "${tmp_dir}/SHA256SUMS"; \
    ( \
      cd "${tmp_dir}"; \
      awk -v asset="${asset}" '$2 == asset || $2 == "*" asset { print }' SHA256SUMS > "SHA256SUMS.${asset}"; \
      test -s "SHA256SUMS.${asset}"; \
      sha256sum -c "SHA256SUMS.${asset}"; \
    ); \
    mkdir -p /opt/python; \
    tar -xzf "${tmp_dir}/${asset}" -C /opt/python --strip-components=1 --no-same-owner; \
    rm -rf "${tmp_dir}"; \
    trap - EXIT; \
    ln -sf /opt/python/bin/python3 /usr/local/bin/python3; \
    ln -sf /opt/python/bin/python3 /usr/local/bin/python; \
    ln -sf /opt/python/bin/pip3 /usr/local/bin/pip3; \
    ln -sf /opt/python/bin/pip3 /usr/local/bin/pip; \
    python3 --version; \
    python --version; \
    pip3 --version

# Layer: Node.js LTS. Installed from nodejs.org in its own layer so upgrading
# Node.js does not re-download Python, JDK, base tools or OpenCode.
# NODE_VERSION=lts resolves the latest LTS line at build time; pin a major,
# major.minor, or exact version via --build-arg NODE_VERSION=26.15.0 if needed.
# hadolint ignore=DL3003
RUN set -eux; \
    case "${NODE_VERSION}" in \
      lts|v[0-9]*|[0-9]*) ;; \
      *) echo "Invalid NODE_VERSION: ${NODE_VERSION}" >&2; exit 1 ;; \
    esac; \
    requested="${NODE_VERSION#v}"; \
    printf '%s\n' "${requested}" | grep -Eq '^(lts|[0-9]+(\.[0-9]+){0,2})$' || { \
      echo "Invalid NODE_VERSION: ${NODE_VERSION}" >&2; exit 1; \
    }; \
    case "${TARGETARCH}" in \
      amd64) node_arch="x64" ;; \
      arm64) node_arch="arm64" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    tmp_dir="$(mktemp -d)"; \
    trap 'rm -rf "${tmp_dir}"' EXIT; \
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors \
      "https://nodejs.org/dist/index.json" -o "${tmp_dir}/index.json"; \
    node_version="$(jq -r --arg requested "${requested}" 'if $requested == "lts" then [.[] | select(.lts != false)][0].version elif ($requested | test("^[0-9]+\\.[0-9]+\\.[0-9]+$")) then [.[] | select(.version == "v" + $requested)][0].version else [.[] | select(.version | startswith("v" + $requested + "."))][0].version end // empty' "${tmp_dir}/index.json")"; \
    printf '%s\n' "${node_version}" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+$' || { \
      echo "Could not resolve Node.js version for NODE_VERSION=${NODE_VERSION}" >&2; exit 1; \
    }; \
    tarball="node-${node_version}-linux-${node_arch}.tar.xz"; \
    node_base_url="https://nodejs.org/dist/${node_version}"; \
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors \
      "${node_base_url}/${tarball}" -o "${tmp_dir}/${tarball}"; \
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors \
      "${node_base_url}/SHASUMS256.txt" -o "${tmp_dir}/SHASUMS256.txt"; \
    ( \
      cd "${tmp_dir}"; \
      awk -v tarball="${tarball}" '$2 == tarball { print }' SHASUMS256.txt > "SHASUMS256.${tarball}"; \
      test -s "SHASUMS256.${tarball}"; \
      sha256sum -c "SHASUMS256.${tarball}"; \
    ); \
    tar -xJf "${tmp_dir}/${tarball}" -C /usr/local --strip-components=1 --no-same-owner; \
    rm -rf "${tmp_dir}"; \
    trap - EXIT; \
    node --version; \
    npm --version

# Layer: OpenCode. Download the official upstream release binary and verify it
# against the release's published SHA256SUMS before installing it. This is the
# fastest-changing layer; an OpenCode upgrade only replaces this layer.
# hadolint ignore=DL3003
RUN set -eux; \
    test -n "${OPENCODE_VERSION}" || { echo "OPENCODE_VERSION build-arg is required" >&2; exit 1; }; \
    case "${TARGETARCH}" in \
      amd64) asset="opencode-linux-x64-baseline.tar.gz" ;; \
      arm64) asset="opencode-linux-arm64.tar.gz" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    base_url="https://github.com/anomalyco/opencode/releases/download/v${OPENCODE_VERSION}"; \
    tmp_dir="$(mktemp -d)"; \
    trap 'rm -rf "${tmp_dir}"' EXIT; \
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors \
      "${base_url}/${asset}" -o "${tmp_dir}/${asset}"; \
    curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors \
      "${base_url}/SHA256SUMS" -o "${tmp_dir}/SHA256SUMS"; \
    ( \
      cd "${tmp_dir}"; \
      awk -v asset="${asset}" '$2 == asset || $2 == "*" asset { print }' SHA256SUMS > "SHA256SUMS.${asset}"; \
      test -s "SHA256SUMS.${asset}"; \
      sha256sum -c "SHA256SUMS.${asset}"; \
    ); \
    tar -xzf "${tmp_dir}/${asset}" -C "${tmp_dir}"; \
    install -m 0755 "${tmp_dir}/opencode" /usr/local/bin/opencode; \
    rm -rf "${tmp_dir}"; \
    trap - EXIT; \
    opencode --version

WORKDIR /workspace

# Layer: container entrypoint and helper tools (tiny, changes rarely).
COPY --chmod=0755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
COPY --chmod=0755 opencode-pair /usr/local/bin/opencode-pair

# Running the image without arguments starts the headless server:
#   opencode serve --hostname 0.0.0.0 --port 4096
# Append `tui` to start the interactive terminal UI instead.
EXPOSE 4096
ENTRYPOINT ["tini", "--", "/usr/local/bin/docker-entrypoint.sh"]
