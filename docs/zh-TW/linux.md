# Linux 與開發板使用指南

[← 返回總覽](./README.md) · [文檔導覽](../README.md) | [English](../../linux/README.md) | [简体中文](../zh-CN/linux.md) | **繁體中文**

面向 **Ubuntu**（如 Raspberry Pi Ubuntu Server / Desktop）與 **Debian**（如 DragonBoard 410c Debian）的零 Git 新機初始化與單板電腦（SBC）維運工具，支援低記憶體防護、`apt` + GitHub Release 預編譯執行檔雙通道安裝及非破壞性系統最佳化。

---

## 1. 快速開始（零 Git 一鍵啟動）

### 1.1 互動式裝機精靈（推薦）

```sh
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh
```

> 若精簡映像檔未預裝 `curl`，可改用 `wget -qO- https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh`。
> 引導腳本會自動下載並驗證 `SHA256SUMS`，安裝至 `~/.local/share/genesis` 並建立 `~/.local/bin/genesis` 指令，隨後重新綁定 `/dev/tty` 進入互動式精靈。

### 1.2 無頭開發板 / `cloud-init` 全自動初始化

適合 Raspberry Pi 或 DragonBoard 410c 燒錄映像檔後首次開機全自動執行：

```sh
curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

`cloud-init`（`user-data`）設定範例：

```yaml
runcmd:
  - curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes
```

### 1.3 鏡像站與 GitHub 代理加速

```sh
# 切換 APT 鏡像站（支援 tuna / ustc / aliyun），並自動將原設定檔備份為 *.genesis.bak
GENESIS_GH_PROXY=https://ghfast.top \
  curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | \
  sh -s -- apply --profile base,sbc --mirror tuna --personalize all --yes
```

### 1.4 `.deb` 套件批次部署

自 [GitHub Releases](https://github.com/AGIBuild/genesis/releases) 下載 `genesis_<version>_all.deb`，適合區域網路或批次佈建：

```sh
sudo apt install -y ./genesis_<version>_all.deb
genesis setup
```

### 1.5 安裝腳本環境變數

| 變數名稱 | 預設值 | 說明 |
| :--- | :--- | :--- |
| `GENESIS_VERSION` | `latest` | 指定安裝的 Release 標籤（例如 `v1.0.0`） |
| `GENESIS_GH_PROXY` | *（空）* | GitHub Release 下載加速代理網址前綴 |
| `GENESIS_INSTALL_DIR` | `~/.local/share/genesis` | 執行階段腳本與軟體清單的安裝目錄 |
| `GENESIS_BIN_DIR` | `~/.local/bin` | `genesis` 可執行入口腳本所在目錄 |
| `GENESIS_SKIP_RUN` | `0` | 設為 `1` 時僅完成安裝，不立即啟動精靈 |

---

## 2. 硬體分組與選型建議

| 分組 | 定位與核心工具 | Raspberry Pi (Ubuntu) | DragonBoard 410c (1 GB RAM / 8 GB eMMC) |
| :--- | :--- | :--- | :--- |
| `base` | 必裝核心 CLI（`git`、`curl`、`tmux`、`vim`、`rg`、`fd`、`bat`、`fzf`、`jq`、`rsync`、`htop`、`ncdu`） | 強烈推薦 | 強烈推薦 |
| `sbc` | 板卡硬體與網路維運（`picocom`、`usbutils`、`i2c-tools`、`gpiod`、`openssh-server`、`avahi-daemon`、`iperf3`、`zram-tools`） | 強烈推薦 | 強烈推薦（尤其 `zram-tools` 防 OOM） |
| `dev` | 現代開發工具（`mise`、`uv`、`gh`、`chezmoi`、`python3-venv`、`build-essential`） | 推薦 | 按需單選（`build-essential` 約佔 200 MB） |
| `runtime` | 容器與重型執行階段（`docker`、`docker-compose`、`nodejs`、`dotnet-sdk`） | 推薦（>= 2 GB RAM） | 慎選（互動精靈會自動提示低記憶體警告） |
| `shell` | 終端機體驗增強（`zsh`、`starship`、`oh-my-zsh`） | 按需選擇 | 推薦輕量單一執行檔 `starship` |

---

## 3. 命令列參數參考

透過 `install.sh` 或 `.deb` 安裝後可直接呼叫 `genesis`（於本機儲存庫執行則使用 `./linux/bootstrap.sh`）：

```sh
# 啟動互動式精靈
genesis setup

# 唯讀預覽缺失軟體與個人化設定狀態
genesis plan --profile base,sbc,dev --personalize all

# 按分組或指定 ID 執行安裝與設定
genesis apply --profile base,sbc --personalize cli_shims,git_aliases,git_workflow,bash_history,bash_fzf_aliases,tmux_config,zram_swap --yes
genesis apply --only git,tmux,ripgrep,fzf,ncdu --packages-only --yes

# 裝機驗收檢查
genesis check --profile base,sbc --personalize cli_shims,git_aliases,git_workflow
```

| 參數 | 說明 |
| :--- | :--- |
| `--profile <分組[,分組...]>` | 疊加軟體分組（預設始終包含 `base`） |
| `--only <id,...>` | 僅處理指定的軟體 ID |
| `--personalize <key,...\|all>` | 執行指定的非破壞性個人化設定項或 `all` |
| `--mirror <tuna\|ustc\|aliyun>` | 執行前切換 APT 鏡像源（自動備份為 `*.genesis.bak`） |
| `--app-source <auto\|apt\|official>` | 指定安裝通道（預設 `auto`） |
| `--packages-only` | 僅處理軟體套件，略過設定檔檢查與寫入 |
| `--yes` / `-y` / `--non-interactive` | 無頭非互動模式，自動確認執行 |

---

## 4. 非破壞性個人化設定項

所有託管設定均寫入 `~/.config/genesis/` 或依循 `noclobber` 不覆寫原則建立，既有個人設定檔原樣保留：

| 設定 Key | 所屬分組 | 作用說明 |
| :--- | :--- | :--- |
| `gitconfig` | `dotfiles` | 缺失時建立 `~/.gitconfig` 基礎範本（自動引入 `~/.gitconfig.local`） |
| `cli_shims` | `dotfiles` | 自動建立 `~/.local/bin/bat -> batcat`、`~/.local/bin/fd -> fdfind` 軟連結並加入 `PATH` |
| `gitignore_global` | `dotfiles` | 設定 `~/.gitignore_global`，全域忽略系統暫存檔、IDE 快取與本機 `.env` |
| `git_identity` | `git` | 互動式引導寫入 `~/.gitconfig.local` 本機提交身分（`user.name` / `user.email`） |
| `git_aliases` | `git` | 透過 `include.path` 載入 Pro Git 經典別名（`co`/`br`/`ci`/`st`/`lg`/`undo` 等） |
| `git_workflow` | `git` | 設定預設 `main` 分支、`pull.rebase=true`、`rebase.autoStash=true` 與自動關聯遠端分支 |
| `bash_history` | `shell & terminal` | 啟用 50,000 筆去重歷史紀錄，空白字元開頭的敏感指令自動不寫入磁碟 |
| `bash_fzf_aliases` | `shell & terminal` | 整合 `Ctrl+R`/`Ctrl+T` 模糊搜尋（`fd` + `bat` 語法醒目預覽）與 `ll`/`la`/`..`/`...` 別名 |
| `tmux_config` | `shell & terminal` | 缺失時建立 `~/.tmux.conf`（啟用滑鼠滾輪、256 色與 20k 歷史緩衝） |
| `mise_shell` | `shell & terminal` | 在 Bash / Zsh 中自動啟用 `mise` 多語言版本環境 |
| `starship_prompt` | `shell & terminal` | 在 Bash / Zsh 中啟用輕量級 `starship` 終端機提示字元 |
| `zram_swap` | `sbc system` | 寫入 `/etc/default/zramswap`（`ALGO=lz4`、`PERCENT=50`）並啟用 `zramswap.service` |
| `avahi_mdns` | `sbc system` | 開機自動啟動 `avahi-daemon` 與 `ssh`，支援 `<hostname>.local` 區域網路零設定連線 |

---

## 5. 自訂軟體清單

編輯 [linux/catalog/software.list](../../linux/catalog/software.list)（8 欄直線分隔，請勿寫死特定版本號）：

```text
id | 顯示名稱 | 分組 | 自動安裝源 | 已安裝偵測規則 | 官方安裝包 | 官方首頁 | 一句話用途說明
```

支援的自動安裝源前綴：
- `apt:<package>`：透過 `apt-get install -y --no-install-recommends` 精簡安裝
- `gh-release:<owner>/<repo>:<bin>`：自動對應當前架構（`arm64`/`amd64`/`armhf`）的 GitHub Release 預編譯檔案並安裝至 `~/.local/bin/<bin>`
- `git:<https_url>`：淺層複製（Shallow Clone）官方儲存庫

完整欄位規範與架構說明請參考 [清單與架構參考](./customization.md)。
