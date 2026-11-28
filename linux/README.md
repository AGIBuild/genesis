# Linux 使用说明（树莓派 Ubuntu / DragonBoard 410c Debian）

面向 **Ubuntu**（如 Raspberry Pi Ubuntu Server / Desktop）与 **Debian**（如 DragonBoard 410c Debian）的新机初始化与开发板运维工具，支持 **零 Git 一键启动**、低内存防护、APT + GitHub Release 预编译二进制双通道安装及无破坏性配置。

## 一键启动（新机器无需预装 Git）

### 1. 交互式装机向导（推荐）

```sh
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh
```

> 若极简系统未安装 `curl`，可使用 `wget -qO- https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh`。
> 引导脚本会自动下载并校验 Release 精简归档，安装到 `~/.local/share/genesis` 并创建 `~/.local/bin/genesis`，随后自动恢复 `/dev/tty` 交互控制权进入装机向导。

### 2. 无头板卡 / `cloud-init` 全自动初始化

适合树莓派或 DragonBoard 410c 烧录后首次开机全自动执行：

```sh
# 树莓派 / DragonBoard 410c 基础 CLI + 开发板运维 + 全套个性化配置
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

`cloud-init` (`user-data`) 示例：

```yaml
runcmd:
  - curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

### 3. 国内网络加速（APT 镜像源 + GitHub 代理）

```sh
# 切换清华 APT 源（同时支持 ustc / aliyun），自动备份原 sources 文件为 *.genesis.bak
GENESIS_GH_PROXY=https://ghfast.top \
  curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | \
  sh -s -- apply --profile base,sbc --mirror tuna --personalize all --yes
```

### 4. 通过 `.deb` 安装（批量部署场景）

从 [GitHub Releases](https://github.com/AGIBuild/genesis/releases) 下载 `genesis_<version>_all.deb`：

```sh
sudo apt install -y ./genesis_<version>_all.deb
genesis setup
```

## 硬件分组与选型建议

| 分组 | 定位 | 树莓派 Ubuntu | DragonBoard 410c (1GB RAM / 8GB eMMC) |
| :--- | :--- | :--- | :--- |
| `base` | 必装核心 CLI（`git`、`curl`、`tmux`、`vim`、`rg`、`fd`、`bat`、`fzf`、`jq`、`rsync`、`htop`、`ncdu`） | 强烈推荐 | 强烈推荐 |
| `sbc` | 开发板硬件与网络运维（`picocom`、`usbutils`、`i2c-tools`、`gpiod`、`openssh-server`、`avahi-daemon`、`iperf3`、`zram-tools`） | 强烈推荐 | 强烈推荐（尤其 `zram-tools`） |
| `dev` | 现代开发工具（`mise`、`uv`、`gh`、`chezmoi`、`python3-venv`、`build-essential`） | 推荐 | 按需单选（`build-essential` 约 200MB） |
| `runtime` | 容器与重型运行时（`docker`、`docker-compose`、`nodejs`、`dotnet-sdk`） | 推荐（>=2GB RAM） | 慎选（交互向导会自动提示低内存警告） |
| `shell` | 终端体验增强（`zsh`、`starship`、`oh-my-zsh`） | 按需 | 推荐轻量 `starship` |

## 常用命令（安装后可直接使用 `genesis`）

```sh
# 交互式向导
genesis setup

# 只读预览缺失软件与配置项
genesis plan --profile base,sbc,dev --personalize all

# 按分组或指定 ID 安装
genesis apply --profile base,sbc --personalize cli_shims,git_aliases,git_workflow,bash_history,bash_fzf_aliases,tmux_config,zram_swap --yes
genesis apply --only git,tmux,ripgrep,fzf,ncdu --packages-only --yes

# 装机验收检查
genesis check --profile base,sbc --personalize cli_shims,git_aliases,git_workflow
```

## 非破坏性个性化配置项

所有配置均写入 `~/.config/genesis/` 或以不覆盖原则创建，已有个人配置一律原样保留：

- `cli_shims`：自动创建 `~/.local/bin/bat -> batcat` 与 `~/.local/bin/fd -> fdfind` 软链，并挂载 `~/.local/bin` 到 `PATH`
- `gitignore_global` / `git_aliases` / `git_workflow`：与 macOS/Windows 保持一致的 Git 规范
- `bash_history` / `bash_fzf_aliases`：50k 去重历史、空格开头隐私保护、`Ctrl+R`/`Ctrl+T` 模糊搜索高亮预览
- `tmux_config`：鼠标滚轮、256 色与 20k 历史（不覆盖已有 `~/.tmux.conf`）
- `zram_swap`：写入 `/etc/default/zramswap`（`ALGO=lz4`、`PERCENT=50`）并启用 `zramswap.service`
- `avahi_mdns`：开机自启 `avahi-daemon` 与 `ssh`，支持 `<hostname>.local` 局域网直连
- `mise_shell` / `starship_prompt`：Bash/Zsh 自动激活

## 自定义软件清单

编辑 [catalog/software.list](./catalog/software.list)，每行 8 列（竖线分隔）：

```text
id | 显示名称 | 分组 | 自动安装源 | 已安装检测规则 | 官方安装包 | 官方主页 | 一句话用途说明
```

支持的自动安装源：
- `apt:<package>`：通过 `apt-get install -y --no-install-recommends` 安装
- `gh-release:<owner>/<repo>:<bin>`：自动匹配当前架构（`arm64`/`amd64`/`armhf`）的 GitHub Release 预编译包，解压安装到 `~/.local/bin/<bin>`
- `git:<https_url>`：浅克隆官方仓库
