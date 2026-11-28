# Linux 与开发板使用指南

[← 返回总览](./README.md) · [文档导航](../README.md) | [English](../../linux/README.md) | **简体中文** | [繁體中文](../zh-TW/linux.md)

面向 **Ubuntu**（如 Raspberry Pi Ubuntu Server / Desktop）与 **Debian**（如 DragonBoard 410c Debian）的零 Git 新机初始化与开发板运维工具，支持低内存保护、`apt` + GitHub Release 预编译二进制双通道安装及无破坏性系统调优。

---

## 1. 快速开始（零 Git 一键启动）

### 1.1 交互式装机向导（推荐）

```sh
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh
```

> 若精简镜像未预装 `curl`，可使用 `wget -qO- https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh`。
> 引导脚本会自动下载并校验 `SHA256SUMS`，安装至 `~/.local/share/genesis` 并生成 `~/.local/bin/genesis` 命令，随后重新绑定 `/dev/tty` 进入交互式向导。

### 1.2 无头开发板 / `cloud-init` 全自动初始化

适合树莓派或 DragonBoard 410c 烧录镜像后首次上电全自动执行：

```sh
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

`cloud-init`（`user-data`）配置示例：

```yaml
runcmd:
  - curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

### 1.3 国内网络加速（APT 镜像源 + GitHub 代理）

```sh
# 切换清华 APT 源（支持 tuna / ustc / aliyun），自动将原配置文件备份为 *.genesis.bak
GENESIS_GH_PROXY=https://ghfast.top \
  curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | \
  sh -s -- apply --profile base,sbc --mirror tuna --personalize all --yes
```

### 1.4 `.deb` 安装包批量部署

从 [GitHub Releases](https://github.com/AGIBuild/genesis/releases) 下载 `genesis_<version>_all.deb`，适合内网或批量装机：

```sh
sudo apt install -y ./genesis_<version>_all.deb
genesis setup
```

### 1.5 安装脚本环境变量

| 变量名 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `GENESIS_VERSION` | `latest` | 指定安装的 Release 标签（例如 `v1.0.0`） |
| `GENESIS_GH_PROXY` | *（空）* | GitHub Release 下载加速代理前缀 |
| `GENESIS_INSTALL_DIR` | `~/.local/share/genesis` | 运行时脚本与软件清单的安装目录 |
| `GENESIS_BIN_DIR` | `~/.local/bin` | `genesis` 可执行入口脚本所在目录 |
| `GENESIS_SKIP_RUN` | `0` | 设为 `1` 时仅完成安装，不立即启动向导 |

---

## 2. 硬件分组与选型建议

| 分组 | 定位与核心工具 | 树莓派 Ubuntu | DragonBoard 410c (1 GB RAM / 8 GB eMMC) |
| :--- | :--- | :--- | :--- |
| `base` | 必装核心 CLI（`git`、`curl`、`tmux`、`vim`、`rg`、`fd`、`bat`、`fzf`、`jq`、`rsync`、`htop`、`ncdu`） | 强烈推荐 | 强烈推荐 |
| `sbc` | 板卡硬件与网络运维（`picocom`、`usbutils`、`i2c-tools`、`gpiod`、`openssh-server`、`avahi-daemon`、`iperf3`、`zram-tools`） | 强烈推荐 | 强烈推荐（尤其 `zram-tools` 防 OOM） |
| `dev` | 现代开发工具（`mise`、`uv`、`gh`、`chezmoi`、`python3-venv`、`build-essential`） | 推荐 | 按需单选（`build-essential` 约占 200 MB） |
| `runtime` | 容器与重型运行时（`docker`、`docker-compose`、`nodejs`、`dotnet-sdk`） | 推荐（>= 2 GB RAM） | 慎选（交互向导会自动提示低内存警告） |
| `shell` | 终端体验增强（`zsh`、`starship`、`oh-my-zsh`） | 按需选择 | 推荐轻量单二进制 `starship` |

---

## 3. 命令行参数参考

通过 `install.sh` 或 `.deb` 安装后可直接调用 `genesis`（克隆仓库本地运行则使用 `./linux/bootstrap.sh`）：

```sh
# 启动交互式向导
genesis setup

# 只读预览缺失软件与个性化配置状态
genesis plan --profile base,sbc,dev --personalize all

# 按分组或指定 ID 执行安装与配置
genesis apply --profile base,sbc --personalize cli_shims,git_aliases,git_workflow,bash_history,bash_fzf_aliases,tmux_config,zram_swap --yes
genesis apply --only git,tmux,ripgrep,fzf,ncdu --packages-only --yes

# 装机验收检查
genesis check --profile base,sbc --personalize cli_shims,git_aliases,git_workflow
```

| 参数 | 说明 |
| :--- | :--- |
| `--profile <分组[,分组...]>` | 叠加软件分组（默认始终包含 `base`） |
| `--only <id,...>` | 仅处理指定的软件 ID |
| `--personalize <key,...\|all>` | 执行指定的非破坏性个性化配置项或 `all` |
| `--mirror <tuna\|ustc\|aliyun>` | 执行前切换 APT 国内镜像源（自动备份 `*.genesis.bak`） |
| `--app-source <auto\|apt\|official>` | 指定安装通道（默认 `auto`） |
| `--packages-only` | 仅处理软件包，跳过配置文件检查与写入 |
| `--yes` / `-y` / `--non-interactive` | 无头非交互模式，自动确认执行 |

---

## 4. 非破坏性个性化配置项

所有托管配置均写入 `~/.config/genesis/` 或遵循 `noclobber` 不覆盖原则创建，已有个人配置原样保留：

| 配置 Key | 所属分组 | 作用说明 |
| :--- | :--- | :--- |
| `gitconfig` | `dotfiles` | 缺失时创建 `~/.gitconfig` 基础模板（自动引入 `~/.gitconfig.local`） |
| `cli_shims` | `dotfiles` | 自动创建 `~/.local/bin/bat -> batcat`、`~/.local/bin/fd -> fdfind` 软链并加入 `PATH` |
| `gitignore_global` | `dotfiles` | 配置 `~/.gitignore_global`，全局忽略系统临时文件、IDE 缓存与本地 `.env` |
| `git_identity` | `git` | 交互式引导写入 `~/.gitconfig.local` 本机提交身份（`user.name` / `user.email`） |
| `git_aliases` | `git` | 通过 `include.path` 注入 Pro Git 经典别名（`co`/`br`/`ci`/`st`/`lg`/`undo` 等） |
| `git_workflow` | `git` | 配置默认 `main` 分支、`pull.rebase=true`、`rebase.autoStash=true` 与自动关联远程分支 |
| `bash_history` | `shell & terminal` | 启用 50,000 条去重历史记录，空格开头的敏感命令自动不落盘 |
| `bash_fzf_aliases` | `shell & terminal` | 打通 `Ctrl+R`/`Ctrl+T` 模糊检索（`fd` + `bat` 高亮预览）与 `ll`/`la`/`..`/`...` 别名 |
| `tmux_config` | `shell & terminal` | 缺失时创建 `~/.tmux.conf`（开启鼠标滚轮、256 色与 20k 历史缓冲） |
| `mise_shell` | `shell & terminal` | 在 Bash / Zsh 中自动激活 `mise` 多语言版本环境 |
| `starship_prompt` | `shell & terminal` | 在 Bash / Zsh 中启用轻量级 `starship` 终端提示符 |
| `zram_swap` | `sbc system` | 写入 `/etc/default/zramswap`（`ALGO=lz4`、`PERCENT=50`）并启用 `zramswap.service` |
| `avahi_mdns` | `sbc system` | 开机自启 `avahi-daemon` 与 `ssh`，支持 `<hostname>.local` 局域网零配置直连 |

---

## 5. 自定义软件清单

编辑 [linux/catalog/software.list](../../linux/catalog/software.list)（8 列竖线分隔，请勿写死具体版本号）：

```text
id | 显示名称 | 分组 | 自动安装源 | 已安装检测规则 | 官方安装包 | 官方主页 | 一句话用途说明
```

支持的自动安装源前缀：
- `apt:<package>`：通过 `apt-get install -y --no-install-recommends` 精简安装
- `gh-release:<owner>/<repo>:<bin>`：自动匹配当前架构（`arm64`/`amd64`/`armhf`）的 GitHub Release 预编译资产并安装至 `~/.local/bin/<bin>`
- `git:<https_url>`：浅克隆官方仓库

完整字段规范与架构说明请参考 [清单与架构参考](./customization.md)。
