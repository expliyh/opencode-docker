# syntax=docker/dockerfile:1
# SPDX-License-Identifier: AGPL-3.0-only

# Community image for OpenCode (https://github.com/anomalyco/opencode).
# The OpenCode version is injected at build time from an official upstream release.
# Use the official Node.js LTS image (currently Node 26 "Lithium") on Debian 13 (trixie).
# Override NODE_VERSION at build time to pin a specific Node.js major/minor/version.
ARG NODE_VERSION=lts
FROM node:${NODE_VERSION}-trixie-slim

ARG OPENCODE_VERSION
ARG TARGETARCH
ARG IMAGE_SOURCE=https://github.com/expliyh/opencode-docker
ARG REVISION=unknown

LABEL org.opencontainers.image.title="opencode-docker" \
      org.opencontainers.image.description="Community multi-arch Docker image for OpenCode on Debian 13 with Node.js LTS, built from official upstream releases" \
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
    HOME=/root

# Runtime libraries for the Bun-compiled OpenCode binary plus the tools a
# coding agent commonly needs inside the container.
# hadolint ignore=DL3008
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
      bash \
      ca-certificates \
      curl \
      gh \
      git \
      jq \
      less \
      libgcc-s1 \
      libstdc++6 \
      openssh-client \
      python3 \
      ripgrep \
      tini; \
    rm -rf /var/lib/apt/lists/*

# Download the official upstream release binary and verify it against the
# release's published SHA256SUMS before installing it.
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

# Default locations used by OpenCode. Users can mount volumes over these paths
# to persist sessions, configuration and caches.
RUN mkdir -p \
      /workspace \
      /root/.config/opencode \
      /root/.local/share/opencode \
      /root/.local/state/opencode \
      /root/.cache/opencode

WORKDIR /workspace

COPY --chmod=0755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

# Running the image without arguments starts the headless server:
#   opencode serve --hostname 0.0.0.0 --port 4096
# Append `tui` to start the interactive terminal UI instead.
EXPOSE 4096
ENTRYPOINT ["tini", "--", "/usr/local/bin/docker-entrypoint.sh"]
