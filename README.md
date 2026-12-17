# opencode-docker

[![Build OpenCode Docker image](https://github.com/expliyh/opencode-docker/actions/workflows/docker.yml/badge.svg)](https://github.com/expliyh/opencode-docker/actions/workflows/docker.yml)
[![License: AGPL-3.0](https://img.shields.io/badge/license-AGPL--3.0-blue.svg)](LICENSE)

自动跟踪 [OpenCode](https://github.com/anomalyco/opencode) 上游稳定版，基于官方 Debian 13（trixie）slim 镜像构建，并在其上安装最新 LTS Node.js、最新稳定版 Python、OpenJDK 25 LTS 与所需依赖，推送多架构（`linux/amd64`、`linux/arm64`）Docker 镜像。镜像默认以无头服务器（`opencode serve`）方式运行，发布在 GitHub Container Registry：

```text
ghcr.io/expliyh/opencode-docker
```

> [!NOTE]
> 这是社区维护的非官方镜像，与 OpenCode / Anomaly 没有关联。本仓库的构建脚本和配置使用 **AGPL-3.0-only**；OpenCode 本身是 MIT 许可，镜像中直接安装的是上游官方发布的、未经修改的二进制文件。

## 特性

- **默认无头服务器**：容器不带参数启动时自动执行 `opencode serve --hostname 0.0.0.0 --port 4096` 并声明暴露 `4096` 端口，适合直接部署为常驻服务。
- **自动跟踪新版本**：定时读取 npm 上 `@opencode/cli` 的 `latest` 版本，并校验对应的 GitHub Release 及必需资产。
- **官方 Debian 基础镜像**：最终镜像直接使用 `debian:13-slim`，不依赖第三方衍生基础镜像；所有工具都在本仓库的 `Dockerfile` 中显式安装，后续升级或增删依赖只需修改 `apt-get install` 列表或构建参数。
- **按软件分层**：系统工具、OpenJDK、Python、Node.js、OpenCode 和入口脚本分别位于独立的镜像层；升级某一项时只重新下载变化的那一层，其余层复用本地已有数据。
- **最新 LTS Node.js**：在 Debian 之上从 nodejs.org 官方发布包安装当前最新 LTS 版本的 Node.js 与 npm（当前为 Node.js 26.15.0 / npm 11.21.3），并用 `SHASUMS256.txt` 校验，不再使用 Debian 仓库自带的旧版 Node.js。
- **最新稳定版 Python**：安装 Astral `python-build-standalone` 提供的当前最新稳定版 CPython 3.15.3（由官方 python.org 源码构建），使用 release 的 `SHA256SUMS` 校验，自带 pip 26.3.1 以及 ssl、sqlite3、lzma、zstd、ctypes 等标准库扩展。
- **OpenJDK 25 LTS**：通过 Debian 官方仓库安装 `openjdk-25-jdk-headless`（当前 25.0.5.1），提供 `java`、`javac`、`jar` 等 Java 开发工具。
- **多架构**：一次构建同时发布 `linux/amd64` 和 `linux/arm64`；基于 Debian 13 的 glibc 环境，amd64 使用 `baseline` 二进制以兼容较老的 CPU，arm64 使用 `arm64` 二进制。
- **完整性校验**：Python 发行包使用 `SHA256SUMS` 校验，上游二进制使用 Release 中的 `SHA256SUMS` 校验通过才会打包。
- **开箱即用的工具**：除 OpenCode、Node.js LTS、Python 和 JDK 外，还包含 `git`、`gh`、`bash`、`curl`、`openssh-client`、`ripgrep`、`jq` 等常用开发工具。
- **发布前冒烟测试**：先构建 amd64 镜像并检查版本、工具、`--help` 以及默认无头服务器能否正常启动并响应请求，通过后才推送多架构镜像。
- **供应链信息**：发布时附带 BuildKit provenance（`mode=max`）和 SBOM，并校验远端 manifest 同时包含 amd64 和 arm64。
- **不重复构建**：定时任务发现当前版本镜像已存在时自动跳过；手动触发可用 `force` 强制重建。

## 快速开始

### 默认模式：无头服务器

镜像不带参数运行时默认执行：

```text
opencode serve --hostname 0.0.0.0 --port 4096
```

因此直接启动容器即可作为无头服务器使用，不需要在镜像名后追加 `serve` 参数：

```bash
docker run -d --name opencode \
  --restart unless-stopped \
  -p 127.0.0.1:4096:4096 \
  -e OPENCODE_PASSWORD="replace-with-a-long-random-password" \
  -e ANTHROPIC_API_KEY \
  -v opencode-data:/root/.local/share/opencode \
  -v opencode-config:/root/.config/opencode \
  -v "$PWD:/workspace" \
  ghcr.io/expliyh/opencode-docker:latest
```

检查服务是否就绪：

```bash
curl -u opencode:replace-with-a-long-random-password http://127.0.0.1:4096/api/info
```

> [!IMPORTANT]
> `OPENCODE_PASSWORD` 用于固定密码，不设置时每次启动都会生成新密码并打印在容器日志中。默认命令已经监听 `0.0.0.0`；如果手动传入 `serve` 参数，默认参数会被整体替换，此时需要自己写上 `--hostname 0.0.0.0`（例如 `serve --hostname 0.0.0.0 --port 8080`）。

也可以使用仓库里的 Compose 配置，它同样依赖镜像的默认命令：

```bash
cp .env.example .env
mkdir -p workspace
# 编辑 .env，设置 OPENCODE_PASSWORD 和模型 API Key
docker compose up -d
docker compose logs -f
```

`compose.yaml` 默认只绑定 `127.0.0.1:4096`，需要对外提供服务时请在前面加反向代理。停止服务使用 `docker compose down`，数据卷会保留。

### 交互式 TUI

需要终端界面时，在镜像名后追加 `tui` 参数即可去掉默认的 `serve` 参数并启动 `opencode`：

```bash
docker run -it --rm \
  -v "$PWD:/workspace" \
  -v opencode-data:/root/.local/share/opencode \
  -v opencode-config:/root/.config/opencode \
  -e ANTHROPIC_API_KEY \
  ghcr.io/expliyh/opencode-docker:latest tui
```

- 必须带 `-it`，否则无法启动交互界面。
- 镜像默认工作目录是 `/workspace`，上面把当前目录挂载了进去。
- 模型提供方的密钥可以通过 `-e` 传入，也可以使用 `--env-file .env`。不带 `-e` 值时会从当前 shell 读取同名环境变量。
- `opencode-data` 保存会话数据库，`opencode-config` 保存全局配置；删除容器后仍然保留。
- 在 Linux 上，镜像默认以 `root` 运行（与上游官方镜像一致），容器在挂载目录里新建的文件会属于 `root`。如介意属主，可在宿主机侧调整权限，或自行在 Dockerfile 中切换为非 root 用户。

### 查看版本与其他命令

```bash
# 查看版本
docker run --rm ghcr.io/expliyh/opencode-docker:latest --version
# opencode v2.5.1（以实际最新版本为准）

# 自定义服务器监听参数（会替换默认的 serve 参数）
docker run --rm -p 8080:8080 ghcr.io/expliyh/opencode-docker:latest \
  serve --hostname 0.0.0.0 --port 8080
```

## 镜像包含内容

| 类别 | 内容 |
| --- | --- |
| 基础系统 | 官方 `debian:13-slim`（trixie，glibc），由 `ARG DEBIAN_VERSION=13` 控制 |
| 主程序 | 上游官方发布的 OpenCode 二进制（`/usr/local/bin/opencode`） |
| Node.js 环境 | 从 nodejs.org 官方发布包安装的最新 LTS Node.js 与 npm（当前 Node.js 26.15.0 / npm 11.21.3） |
| Python 环境 | Astral `python-build-standalone` 提供的 Python 3.15.3 与 pip 26.3.1（安装于 `/opt/python`，链接到 `/usr/local/bin/python3`；含 ssl、sqlite3、lzma、zstd、ctypes、venv 等模块） |
| JDK 环境 | Debian 官方仓库的 `openjdk-25-jdk-headless`（OpenJDK 25 LTS，当前 25.0.5.1），提供 `java`、`javac`、`jar`、`jshell` 等 |
| 运行时依赖 | `libatomic1`、`libgcc-s1`、`libstdc++6`、`ripgrep`（Python 独立发行版自带其依赖库） |
| 开发工具 | `bash`、`git`、`gh`（GitHub CLI）、`curl`、`openssh-client`、`jq`、`less`、`ca-certificates`、`xz-utils` |
| 进程管理 | `tini`，作为 PID 1 回收僵尸进程并转发信号 |

镜像入口点为 `tini -- /usr/local/bin/docker-entrypoint.sh`，并声明了 `EXPOSE 4096`：

- 不带参数：执行 `opencode serve --hostname 0.0.0.0 --port 4096`。
- 第一个参数为 `tui`：移除该参数并执行 `opencode`，启动交互式 TUI。
- 其他参数：原样传给 `opencode`，例如 `--version`、`--help` 或自定义的 `serve --hostname 0.0.0.0 --port 8080`。

## 镜像分层

为了减少升级时的下载量，`Dockerfile` 按软件和更新频率把镜像拆成以下独立层（从底到顶）：

| 层 | 当前 amd64 压缩大小（约） | 内容 | 更新行为 |
| --- | --- | --- | --- |
| Debian 基础层 | 28.5 MB | 官方 `debian:13-slim` | 与其他 Debian 13 镜像共享；仅基础镜像更新时变化 |
| 系统与 CLI 工具层 | 52.8 MB | `bash`、`git`、`gh`、`curl`、`openssh-client`、`ripgrep`、`jq` 等及默认目录 | 仅该层变化时重新下载 |
| JDK 层 | 168.6 MB | `openjdk-25-jdk-headless` | JDK 升级只替换这一层 |
| Python 层 | 71.6 MB | `/opt/python` 下的 Python 3.15.3 与 pip | Python 升级只替换这一层 |
| Node.js 层 | 62.9 MB | `/usr/local` 下的 Node.js LTS 与 npm | Node.js 升级只替换这一层 |
| OpenCode 层 | 127.0 MB | `/usr/local/bin/opencode` | OpenCode 新版本发布只替换这一层（变化最频繁） |
| 入口脚本层 | < 0.01 MB | `docker-entrypoint.sh` | 通常不变 |

当前 amd64 全部层合计约 511 MB（压缩后），Docker 拉取镜像时只会下载 digest 发生变化的层，未变化的层会直接复用本地已有数据。例如 OpenCode 发布新版本时，只会重新下载约 127 MB 的 OpenCode 层，不会重新下载 JDK、Python、Node.js 或系统工具层。层大小会随软件版本变化，可通过 `docker history` 查看实际值。

可以运行下面的命令查看各层大小：

```bash
docker history ghcr.io/expliyh/opencode-docker:latest
```

## 镜像标签

| 标签 | 说明 |
| --- | --- |
| `latest` | 最新稳定版 |
| `2` | 最新 `2.x` 稳定版 |
| `2.6` | 最新 `2.6.x` 稳定版 |
| `2.6.0` | 精确版本号 |
| `sha-<短提交>` | 触发本次构建的本仓库提交 |

自动任务只构建稳定版，因此会更新 `latest`、主版本和次版本标签。手动指定预发布版本（如 `2.6.0-rc.1`）时，只推送精确版本标签和 `sha-<短提交>` 标签。

## 自动更新机制

工作流位于 [`.github/workflows/docker.yml`](.github/workflows/docker.yml)，触发方式：

1. **定时任务**：每天每 6 小时的第 23 分钟（UTC，`23 */6 * * *`）检查一次。
2. **推送到 `main`**：当 `Dockerfile`、入口脚本、工作流或 `scripts/` 变化时，重新构建并覆盖当前最新版本对应的标签，用于让基础镜像、默认启动行为和工具链更新生效。
3. **Pull Request**：只构建 amd64 测试镜像并跑冒烟测试，不推送任何镜像，也不使用写权限。
4. **手动触发**：在 Actions 页面选择 `Build OpenCode Docker image` → `Run workflow`。

每次运行的流程：

```text
resolve 版本并确认上游资产
        │
        ├─ 定时/手动且镜像已存在且未 force ──► 跳过构建（成功结束）
        │
        ▼
构建 linux/amd64 测试镜像 ──► 冒烟测试
        │
        ▼
QEMU + Buildx 构建 linux/amd64 + linux/arm64 ──► 推送 GHCR（provenance + SBOM）
        │
        ▼
校验远端 manifest 包含两个平台
```

手动触发参数：

- `version`：留空使用最新稳定版；也可以填 `2.5.1`、`v2.5.1` 或预发布版本号。
- `force`：即使该版本的镜像标签已经存在，也重新构建并覆盖标签。

### Fork 后使用

Fork 本仓库后无需修改工作流：镜像名会自动取 `ghcr.io/<你的 GitHub 用户名小写>/<仓库名>`。需要确认：

1. 仓库已启用 Actions。
2. 该仓库的 GHCR 包第一次发布后，如果希望任何人无需登录即可拉取，请在包设置中把可见性改为 **Public**（Package settings → Danger Zone → Change visibility）。
3. 如果推送时报权限错误，请在仓库 `Settings → Actions → General → Workflow permissions` 中允许 `Read and write permissions`。

## 本地构建

需要 Docker Buildx。构建参数 `OPENCODE_VERSION` 为必填项；`NODE_VERSION` 默认是 `lts`（每次构建时从 nodejs.org 解析当前最新 LTS，当前为 Node.js 26.15.0），也可以指定主版本（如 `24`、`26`）或精确版本；`PYTHON_VERSION` 默认是 `3.15.3`，`PYTHON_BUILD` 默认是 `20261215`（python-build-standalone 的 release tag），切换 Python 版本时需要同时更新这两个参数，使其指向包含对应架构资产的 release：

```bash
docker buildx build \
  --platform linux/amd64 \
  --build-arg OPENCODE_VERSION=2.5.1 \
  --build-arg NODE_VERSION=lts \
  -t opencode-docker:2.5.1 \
  --load .

bash scripts/smoke-test.sh opencode-docker:2.5.1 2.5.1
```

本地交叉构建多架构并直接推送到自己的仓库：

```bash
docker buildx build \
  --platform linux/amd64,linux/arm64 \
  --build-arg OPENCODE_VERSION=2.5.1 \
  -t ghcr.io/<owner>/opencode-docker:2.5.1 \
  --push .
```

单独测试版本解析脚本（不创建镜像）：

```bash
REQUESTED_VERSION=2.5.1 bash scripts/resolve-version.sh
# version=2.5.1
# release_tag=v2.5.1
# major=2
# major_minor=2.5
# prerelease=false
```

## 仓库结构

```text
.
├── .github/workflows/docker.yml   # 定时检查、测试、多架构构建与发布
├── Dockerfile                     # 官方 Debian 13，按基础工具/JDK/Python/Node.js/OpenCode 分层
├── docker-entrypoint.sh           # 默认启动无头服务器，支持 tui 快捷参数
├── compose.yaml                   # 使用默认无头模式的 Compose 示例
├── .env.example                   # Compose 环境变量示例
├── scripts/
│   ├── resolve-version.sh         # 解析版本并校验上游 Release 资产
│   ├── smoke-test.sh              # 本地/CI 镜像冒烟测试
│   └── verify-image.sh            # 校验远端多架构 manifest
├── LICENSE                        # AGPL-3.0-only
└── README.md
```

## 常见问题

- **如何进入交互式 TUI**：在镜像名后加 `tui` 并带 `-it`，例如 `docker run -it --rm ghcr.io/expliyh/opencode-docker:latest tui`。
- **拉取镜像返回 `unauthorized` 或 `denied`**：确认 GHCR 包已设为 Public；如果是私有包，先执行 `echo "$GH_TOKEN" | docker login ghcr.io -u <用户名> --password-stdin`。
- **上游改了二进制资产名导致构建失败**：`scripts/resolve-version.sh` 会提前检查 `SHA256SUMS`、`opencode-linux-x64-baseline.tar.gz`、`opencode-linux-arm64.tar.gz`，错误信息会列出缺失的资产，按上游新命名更新脚本和 `Dockerfile` 即可。
- **需要额外工具**：在 `Dockerfile` 的 `apt-get install` 列表中追加 Debian 包名，提交后工作流会自动重建并覆盖 `latest`。
- **如何升级 Python / JDK**：升级 Python 时修改 `Dockerfile` 顶部的 `PYTHON_VERSION` 和 `PYTHON_BUILD`，使其对应 [python-build-standalone](https://github.com/astral-sh/python-build-standalone/releases) 中包含该 CPython 版本的新 release；升级 JDK 时把 `openjdk-25-jdk-headless` 替换为所需的 Debian 包。两者变更提交后都会自动触发重建。
- **GHCR 包名**：工作流使用 `ghcr.io/<owner>/<repo>`，即包名与本仓库同名；重命名仓库后包名也会随之变化。

## 许可证

- 本仓库的构建脚本、工作流和文档：**GNU Affero General Public License v3.0 only（AGPL-3.0-only）**，见 [LICENSE](LICENSE)。
- OpenCode 及其二进制：MIT License，版权归 Anomaly 及贡献者所有，见 [anomalyco/opencode](https://github.com/anomalyco/opencode)。
- 镜像中包含的 Debian 软件包、Node.js、Python 与 OpenJDK 遵循各自的许可证。
