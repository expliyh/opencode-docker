# opencode-docker

[![Build OpenCode Docker image](https://github.com/expliyh/opencode-docker/actions/workflows/docker.yml/badge.svg)](https://github.com/expliyh/opencode-docker/actions/workflows/docker.yml)
[![License: AGPL-3.0](https://img.shields.io/badge/license-AGPL--3.0-blue.svg)](LICENSE)

自动跟踪 [OpenCode](https://github.com/anomalyco/opencode) 上游稳定版，基于官方 Debian 13（trixie）slim 构建，内置 Node.js LTS、Python 3.15.3、OpenJDK 25 和常用开发工具，支持 `linux/amd64` 与 `linux/arm64`。镜像默认以无头服务器方式运行。

```text
ghcr.io/expliyh/opencode-docker
```

> 非官方社区项目，与 OpenCode / Anomaly 没有关联。本仓库使用 AGPL-3.0-only，OpenCode 本身为 MIT 许可。

## 快速开始

### 无头服务器（默认）

不带参数启动时默认执行 `opencode serve --hostname 0.0.0.0 --port 4096`，并暴露 `4096` 端口：

```bash
docker run -d --name opencode \
  --restart unless-stopped \
  -p 127.0.0.1:4096:4096 \
  -e OPENCODE_PASSWORD="replace-with-a-long-random-password" \
  -e ANTHROPIC_API_KEY \
  -v opencode-data:/root/.local/share/opencode \
  -v opencode-config:/root/.config/opencode \
  -v opencode-state:/root/.local/state/opencode \
  -v opencode-tunnel:/root/.local/share/opentunnel \
  -v opencode-cache:/root/.cache/opencode \
  -v opencode-gh:/root/.config/gh \
  -v opencode-git:/root/.config/git \
  -v opencode-ssh:/root/.ssh \
  -v "$PWD:/workspace" \
  ghcr.io/expliyh/opencode-docker:latest
```

检查服务是否就绪：

```bash
curl -u opencode:replace-with-a-long-random-password http://127.0.0.1:4096/api/info
```

- 镜像默认工作目录为 `/workspace`，默认用户为 `root`。
- `OPENCODE_PASSWORD` 用于固定密码；不设置时每次启动都会生成新密码并输出到日志。
- 模型 API Key 可通过 `-e` 或 `--env-file .env` 传入。
- 数据卷 `opencode-data` 保存会话，`opencode-config` 保存配置与远程访问设置，`opencode-state` 保存服务状态，`opencode-tunnel` 保存 OpenTunnel 身份（保持远程配对地址不变），`opencode-cache` 缓存插件与辅助二进制，`opencode-gh` 保存 GitHub CLI 登录，`opencode-git` 保存 Git 全局配置和 credential-store 凭据，`opencode-ssh` 保存 `/root/.ssh` 下的密钥、`config` 与 `known_hosts`；删除容器后仍保留。
- 容器内全局 `npm`/`pip` 安装不会持久化，建议使用项目内环境或写入镜像依赖。
- 远程配对推荐执行 `docker exec -it opencode opencode-pair`：它会生成二维码 PNG 到 `/workspace/opencode-pair.png` 并打印配对链接（可传入自定义输出路径，避免网页终端方块字符乱码）。也可直接执行 `opencode pair --remote --yes`。在 `.env` 设置 `OPENCODE_PAIR_QR=1` 后，启动时会自动生成一次该 PNG（可用 `OPENCODE_PAIR_QR_PATH` 修改路径），之后不会自动刷新，链接约 5 分钟内有效，过期后手动执行 `opencode-pair` 重新生成；启用后会开启 OpenTunnel 远程访问。从 v2.5.x 升级到 v2.6+ 后旧 Cookie 配对失效，需要重新配对一次；容器重启后若远程隧道未恢复，可执行 `docker exec opencode opencode service start`。
- 手动传入 `serve` 参数会替换默认参数，例如 `serve --hostname 0.0.0.0 --port 8080`。

### Docker Compose

```bash
cp .env.example .env
mkdir -p workspace
# 编辑 .env，设置 OPENCODE_PASSWORD 和模型 API Key
docker compose up -d
```

`compose.yaml` 默认只绑定 `127.0.0.1:4096`，需要对外提供服务时请在前面加反向代理。停止服务使用 `docker compose down`。

### 交互式 TUI

在镜像名后追加 `tui` 并带上 `-it`：

```bash
docker run -it --rm \
  -v "$PWD:/workspace" \
  -v opencode-data:/root/.local/share/opencode \
  -v opencode-config:/root/.config/opencode \
  -v opencode-state:/root/.local/state/opencode \
  -v opencode-tunnel:/root/.local/share/opentunnel \
  -v opencode-cache:/root/.cache/opencode \
  -v opencode-gh:/root/.config/gh \
  -v opencode-git:/root/.config/git \
  -v opencode-ssh:/root/.ssh \
  -e ANTHROPIC_API_KEY \
  ghcr.io/expliyh/opencode-docker:latest tui
```

## 镜像信息

| 项目 | 内容 |
| --- | --- |
| 基础系统 | 官方 `debian:13-slim`（trixie，glibc） |
| OpenCode | 上游最新稳定版（当前 `2.6.3`），上游官方二进制 |
| Node.js | 当前最新 LTS（当前 `26.15.1`）与 npm `11.21.3` |
| Python | `3.15.3` 与 pip `26.3.1`，含 ssl、sqlite3、lzma、zstd、ctypes、venv 等标准库模块 |
| JDK | OpenJDK 25 LTS headless（当前 `25.0.5.1`），提供 `java`、`javac`、`jar`、`jshell` |
| 常用工具 | `bash`、`git`、`gh`、`curl`、`openssh-client`、`ripgrep`、`jq`、`less`、`qrencode`、`tini`、`xz-utils` |
| 入口与端口 | 无参数时启动 `opencode serve`；追加 `tui` 启动交互界面；暴露 `4096/tcp` |
| 镜像标签 | `latest`、`2`、`2.6`、`2.6.3`、`sha-<短提交>` |

自动任务只构建稳定版，因此会更新 `latest`、主版本和次版本标签。手动指定预发布版本（如 `2.6.0-rc.1`）时，只推送精确版本标签和 `sha-<短提交>` 标签。

## 自动构建

工作流位于 [`.github/workflows/docker.yml`](.github/workflows/docker.yml)：

- 每 6 小时检查一次 npm 上 `@opencode/cli` 的最新稳定版，并校验对应的 GitHub Release 及必需资产。
- 版本标签已存在时自动跳过；推送到 `main`、手动触发 `force` 或上游发布新版本时重新构建。
- 先构建 amd64 镜像并运行冒烟测试，通过后构建 amd64 + arm64 镜像，推送 GHCR 并附带 provenance 与 SBOM。
- 在 Actions 页面选择 `Build OpenCode Docker image` → `Run workflow` 可手动触发，支持 `version` 和 `force` 参数。
- Fork 后镜像名自动变为 `ghcr.io/<owner>/<repo>`；首次发布后请确认 GHCR 包可见性为 Public，必要时在仓库 Actions 设置中允许 `Read and write permissions`。

## 本地构建与维护

```bash
bash scripts/build.sh          # 使用最新稳定版 OpenCode
bash scripts/build.sh 2.6.3    # 指定 OpenCode 版本
```

`scripts/build.sh` 会读取 [`deps.toml`](deps.toml)，校验上游 Release 后构建 `linux/amd64` 镜像并运行冒烟测试；本地需要 Python 3.11+ 解析 TOML。

可调版本和安装包统一放在 [`deps.toml`](deps.toml)：

- `[base].debian`：Debian 基础镜像版本
- `[node].version`：`lts` 或具体 Node.js 版本
- `[python].version` / `[python].build`：Python 版本与对应的 [python-build-standalone](https://github.com/astral-sh/python-build-standalone/releases) release
- `[packages].base` / `[packages].jdk`：apt 安装的工具与 JDK 包列表

修改 `deps.toml` 并提交到 `main` 后，工作流会自动重建并更新 `latest` 等标签。

## 许可证

- 本仓库的构建脚本、工作流和文档：**AGPL-3.0-only**，见 [LICENSE](LICENSE)。
- OpenCode 及其二进制：MIT License，版权归 Anomaly 及贡献者所有，见 [anomalyco/opencode](https://github.com/anomalyco/opencode)。
- 镜像中的 Debian 软件包、Node.js、Python 与 OpenJDK 遵循各自的许可证。
