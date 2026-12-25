# Adapter layer: non-destructive tool configurations, shell enhancements, editor extensions, and macOS developer defaults.
# Every strategy writes to modular ~/.config/genesis/* files or additive settings — never overwriting user-owned configs.

P13N_ROOT_DIR=''

p13n_git_has_include() {
  local inc_path=$1
  [[ -f "$HOME/.gitconfig" ]] || return 1
  system_has_working_git || return 1
  git config --file "$HOME/.gitconfig" --get-all include.path 2>/dev/null | grep -Fxq "$inc_path"
}

p13n_git_ensure_include() {
  local inc_path=$1
  system_has_working_git || return 1
  if ! p13n_git_has_include "$inc_path"; then
    git config --file "$HOME/.gitconfig" --add include.path "$inc_path"
  fi
}

p13n_zsh_target() {
  if dotfiles_custom_zdotdir; then
    printf '%s/.zshrc\n' "$ZDOTDIR"
  else
    printf '%s/.zshrc\n' "$HOME"
  fi
}

p13n_has_zsh_loader() {
  local target
  target=$(p13n_zsh_target)
  [[ -f $target ]] && grep -Fq '.config/genesis/zsh.d' "$target"
}

p13n_ensure_zsh_loader() {
  local target
  target=$(p13n_zsh_target)
  mkdir -p -- "$HOME/.config/genesis/zsh.d"
  if [[ -f $target ]] && grep -Fq '.config/genesis/zsh.d' "$target"; then
    return 0
  fi
  cat >> "$target" <<'EOF'

# >>> GENESIS modular shell config >>>
if [[ -d "$HOME/.config/genesis/zsh.d" ]]; then
  for _genesis_mod in "$HOME/.config/genesis/zsh.d"/*.zsh(N); do
    source "$_genesis_mod"
  done
  unset _genesis_mod
fi
# <<< GENESIS modular shell config <<<
EOF
}

p13n_managed_file_matches() {
  local file=$1 content_fn=$2 tmp rc=1
  [[ -f $file ]] || return 1
  tmp=$(mktemp "${TMPDIR:-/tmp}/genesis-cmp.XXXXXXXX") || return 1
  "$content_fn" > "$tmp"
  if cmp -s "$file" "$tmp"; then rc=0; fi
  rm -f -- "$tmp"
  return "$rc"
}

p13n_managed_git_inc_state() {
  local file=$1 inc_spec=$2 content_fn=$3 note=$4
  system_has_working_git || { printf 'unavailable:git not available\n'; return 0; }
  if [[ ! -f $file ]] && ! p13n_git_has_include "$inc_spec"; then
    printf 'missing\n'
  elif p13n_managed_file_matches "$file" "$content_fn" && p13n_git_has_include "$inc_spec"; then
    printf 'configured:%s\n' "$note"
  else
    printf 'outdated:%s\n' "$note"
  fi
}

p13n_managed_zsh_mod_state() {
  local file=$1 content_fn=$2 note=$3
  if [[ ! -f $file ]]; then
    printf 'missing\n'
  elif p13n_managed_file_matches "$file" "$content_fn" && p13n_has_zsh_loader; then
    printf 'configured:%s\n' "$note"
  else
    printf 'outdated:%s\n' "$note"
  fi
}

# --- #1: Git Aliases (Pro Git Book + workflow extensions) ---
p13n_content_git_aliases() {
  cat <<'EOF'
# Managed by GENESIS — canonical Pro Git Book aliases (https://git-scm.com/book/ms/v2/Git-Basics-Git-Aliases) + extensions
[alias]
    co = checkout
    br = branch
    ci = commit
    st = status
    unstage = reset HEAD --
    last = log -1 HEAD
    visual = !gitk
    p = pull
    sw = switch
    cob = switch -c
    cm = commit -m
    ca = commit --amend --no-edit
    undo = reset --soft HEAD~1
    lg = log --graph --abbrev-commit --decorate --format=format:%C(auto)%h%d %s %C(dim)(%cr, %an) --all
EOF
}

p13n_state_git_aliases() {
  p13n_managed_git_inc_state \
    "$HOME/.config/genesis/git-aliases.inc" \
    '~/.config/genesis/git-aliases.inc' \
    p13n_content_git_aliases \
    'Pro Git + workflow aliases'
}

p13n_apply_git_aliases() {
  local dir="$HOME/.config/genesis" inc="$HOME/.config/genesis/git-aliases.inc"
  mkdir -p -- "$dir"
  p13n_content_git_aliases > "$inc"
  p13n_git_ensure_include '~/.config/genesis/git-aliases.inc'
}

# --- #2: Git Modern Branch & Rebase/Push Workflow ---
p13n_content_git_workflow() {
  cat <<'EOF'
[init]
    defaultBranch = main
[pull]
    rebase = true
[rebase]
    autoStash = true
[push]
    autoSetupRemote = true
[fetch]
    prune = true
EOF
}

p13n_state_git_workflow() {
  p13n_managed_git_inc_state \
    "$HOME/.config/genesis/git-workflow.inc" \
    '~/.config/genesis/git-workflow.inc' \
    p13n_content_git_workflow \
    'rebase + autoStash + autoSetupRemote'
}

p13n_apply_git_workflow() {
  local dir="$HOME/.config/genesis" inc="$HOME/.config/genesis/git-workflow.inc"
  mkdir -p -- "$dir"
  p13n_content_git_workflow > "$inc"
  p13n_git_ensure_include '~/.config/genesis/git-workflow.inc'
}

# --- #4: Git Beyond Compare Diff & Merge Integration ---
p13n_content_git_bc() {
  cat <<'EOF'
[diff]
    tool = bc
[difftool]
    prompt = false
[difftool "bc"]
    trustExitCode = true
    cmd = "/Applications/Beyond Compare.app/Contents/MacOS/bcomp" "$LOCAL" "$REMOTE"
[merge]
    tool = bc
[mergetool]
    prompt = false
    keepBackup = false
[mergetool "bc"]
    trustExitCode = true
    cmd = "/Applications/Beyond Compare.app/Contents/MacOS/bcomp" "$LOCAL" "$REMOTE" "$BASE" "$MERGED"
EOF
}

p13n_state_git_bc() {
  p13n_managed_git_inc_state \
    "$HOME/.config/genesis/git-bc.inc" \
    '~/.config/genesis/git-bc.inc' \
    p13n_content_git_bc \
    'diff.tool & merge.tool = bc'
}

p13n_apply_git_bc() {
  local dir="$HOME/.config/genesis" inc="$HOME/.config/genesis/git-bc.inc"
  mkdir -p -- "$dir"
  p13n_content_git_bc > "$inc"
  p13n_git_ensure_include '~/.config/genesis/git-bc.inc'
}

# --- #5: Global .gitignore_global ---
p13n_state_gitignore_global() {
  system_has_working_git || { printf 'unavailable:git not available\n'; return 0; }
  local cur
  cur=$(git config --file "$HOME/.gitconfig" --get core.excludesfile 2>/dev/null) || cur=''
  if [[ -f "$HOME/.gitignore_global" && -n $cur ]]; then
    printf 'configured:%s\n' "$cur"
  else
    printf 'missing\n'
  fi
}

p13n_apply_gitignore_global() {
  local cur
  dotfiles_create_if_missing "$P13N_ROOT_DIR/dotfiles/gitignore_global" "$HOME/.gitignore_global" || return 1
  cur=$(git config --file "$HOME/.gitconfig" --get core.excludesfile 2>/dev/null) || cur=''
  if [[ -z $cur ]]; then
    git config --file "$HOME/.gitconfig" core.excludesfile '~/.gitignore_global' || return 1
  fi
}

# --- #8: Oh My Zsh Autosuggestions & Syntax Highlighting ---
p13n_omz_custom_dir() {
  local omz_dir=${ZSH:-$HOME/.oh-my-zsh}
  printf '%s\n' "${ZSH_CUSTOM:-$omz_dir/custom}"
}

p13n_content_omz_plugins() {
  cat <<'EOF'
# Load zsh-autosuggestions and zsh-syntax-highlighting (must be sourced near end of zshrc)
_genesis_omz_custom="${ZSH_CUSTOM:-${ZSH:-$HOME/.oh-my-zsh}/custom}"
if [[ -r "$_genesis_omz_custom/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh" ]] && ! (( $+functions[_zsh_autosuggest_start] )); then
  source "$_genesis_omz_custom/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh"
fi
if [[ -r "$_genesis_omz_custom/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]] && [[ -z "${ZSH_HIGHLIGHT_VERSION:-}" ]]; then
  source "$_genesis_omz_custom/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
fi
unset _genesis_omz_custom
EOF
}

p13n_state_omz_plugins() {
  system_has_working_git || { printf 'unavailable:git not available\n'; return 0; }
  local custom mod="$HOME/.config/genesis/zsh.d/10-omz-plugins.zsh"
  custom=$(p13n_omz_custom_dir)
  if [[ ! -d "$custom/plugins/zsh-autosuggestions" && ! -d "$custom/plugins/zsh-syntax-highlighting" && ! -f $mod ]]; then
    printf 'missing\n'
  elif [[ -d "$custom/plugins/zsh-autosuggestions" && -d "$custom/plugins/zsh-syntax-highlighting" ]] &&
       p13n_managed_file_matches "$mod" p13n_content_omz_plugins && p13n_has_zsh_loader; then
    printf 'configured:autosuggestions + syntax-highlighting\n'
  else
    printf 'outdated:autosuggestions + syntax-highlighting\n'
  fi
}

p13n_apply_omz_plugins() {
  local custom mod="$HOME/.config/genesis/zsh.d/10-omz-plugins.zsh"
  custom=$(p13n_omz_custom_dir)
  mkdir -p -- "$custom/plugins"
  if [[ ! -e "$custom/plugins/zsh-autosuggestions" ]]; then
    git clone --depth 1 -- https://github.com/zsh-users/zsh-autosuggestions.git "$custom/plugins/zsh-autosuggestions" || return 1
  fi
  if [[ ! -e "$custom/plugins/zsh-syntax-highlighting" ]]; then
    git clone --depth 1 -- https://github.com/zsh-users/zsh-syntax-highlighting.git "$custom/plugins/zsh-syntax-highlighting" || return 1
  fi
  p13n_ensure_zsh_loader
  p13n_content_omz_plugins > "$mod"
}

# --- #11: Zsh Large Deduplicated History & Space-Prefix Privacy ---
p13n_content_zsh_history() {
  cat <<'EOF'
HISTSIZE=50000
SAVEHIST=50000
setopt SHARE_HISTORY
setopt HIST_IGNORE_ALL_DUPS
setopt HIST_REDUCE_BLANKS
setopt HIST_IGNORE_SPACE
EOF
}

p13n_state_zsh_history() {
  p13n_managed_zsh_mod_state \
    "$HOME/.config/genesis/zsh.d/15-history.zsh" \
    p13n_content_zsh_history \
    '50k dedup + HIST_IGNORE_SPACE'
}

p13n_apply_zsh_history() {
  p13n_ensure_zsh_loader
  p13n_content_zsh_history > "$HOME/.config/genesis/zsh.d/15-history.zsh"
}

# --- #10: fzf + bat + fd Keybindings & Common Shell Aliases ---
p13n_content_zsh_fzf_aliases() {
  cat <<'EOF'
if (( $+commands[fd] )); then
  export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
  export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
fi
if (( $+commands[bat] )); then
  export FZF_CTRL_T_OPTS="--preview 'bat --style=numbers --color=always --line-range :300 {} 2>/dev/null'"
fi
if (( $+commands[fzf] )); then
  eval "$(fzf --zsh 2>/dev/null)" || true
fi

alias ll='ls -lah'
alias la='ls -A'
alias ..='cd ..'
alias ...='cd ../..'
EOF
}

p13n_state_zsh_fzf_aliases() {
  p13n_managed_zsh_mod_state \
    "$HOME/.config/genesis/zsh.d/20-fzf-aliases.zsh" \
    p13n_content_zsh_fzf_aliases \
    'Ctrl+R/Ctrl+T + bat preview + aliases'
}

p13n_apply_zsh_fzf_aliases() {
  p13n_ensure_zsh_loader
  p13n_content_zsh_fzf_aliases > "$HOME/.config/genesis/zsh.d/20-fzf-aliases.zsh"
}

# --- #13: .NET CLI Telemetry Opt-Out, NoLogo & Tools PATH ---
p13n_content_dotnet_env() {
  cat <<'EOF'
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_NOLOGO=1
for _d in /usr/local/share/dotnet "$HOME/.dotnet" "$HOME/.dotnet/tools"; do
  if [[ -d "$_d" && ":$PATH:" != *":$_d:"* ]]; then
    export PATH="$PATH:$_d"
  fi
done
unset _d
EOF
}

p13n_state_dotnet_env() {
  p13n_managed_zsh_mod_state \
    "$HOME/.config/genesis/zsh.d/30-dotnet-env.zsh" \
    p13n_content_dotnet_env \
    'Telemetry Opt-Out + NoLogo + PATH'
}

p13n_apply_dotnet_env() {
  p13n_ensure_zsh_loader
  p13n_content_dotnet_env > "$HOME/.config/genesis/zsh.d/30-dotnet-env.zsh"
}

# --- #14: ASP.NET Core Local HTTPS Development Certificate ---
p13n_state_dotnet_dev_certs() {
  local bin
  if ! bin=$(dotnet_find_bin); then
    printf 'unavailable:.NET SDK not installed\n'
    return 0
  fi
  if "$bin" dev-certs https --check --trust >/dev/null 2>&1; then
    printf 'configured:HTTPS dev cert trusted\n'
  else
    printf 'missing\n'
  fi
}

p13n_apply_dotnet_dev_certs() {
  local bin
  bin=$(dotnet_find_bin) || return 1
  "$bin" dev-certs https --trust
}

# --- #15: mise Activation & pnpm Shortcuts ---
p13n_content_mise_pnpm() {
  cat <<'EOF'
if (( $+commands[mise] )); then
  eval "$(mise activate zsh)"
fi
alias pn='pnpm'
alias pnx='pnpm dlx'
EOF
}

p13n_state_mise_pnpm() {
  p13n_managed_zsh_mod_state \
    "$HOME/.config/genesis/zsh.d/40-mise-pnpm.zsh" \
    p13n_content_mise_pnpm \
    'mise activate + pn/pnx'
}

p13n_apply_mise_pnpm() {
  p13n_ensure_zsh_loader
  p13n_content_mise_pnpm > "$HOME/.config/genesis/zsh.d/40-mise-pnpm.zsh"
}

# --- #16: VS Code / Grok Build Core Full-Stack Extensions ---
p13n_find_vscode_cli() {
  if command -v code >/dev/null 2>&1; then
    command -v code
  elif [[ -x '/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code' ]]; then
    printf '/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code\n'
  elif [[ -x "$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" ]]; then
    printf '%s\n' "$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
  else
    return 1
  fi
}

p13n_find_grok_build_cli() {
  if command -v grok-build >/dev/null 2>&1; then
    command -v grok-build
  elif [[ -x '/Applications/Grok Build.app/Contents/Resources/app/bin/grok-build' ]]; then
    printf '/Applications/Grok Build.app/Contents/Resources/app/bin/grok-build\n'
  elif [[ -x "$HOME/Applications/Grok Build.app/Contents/Resources/app/bin/grok-build" ]]; then
    printf '%s\n' "$HOME/Applications/Grok Build.app/Contents/Resources/app/bin/grok-build"
  else
    return 1
  fi
}

p13n_state_editor_exts() {
  local code_bin='' grok_bin='' line ext_id target_editors installed_code='' installed_grok=''
  code_bin=$(p13n_find_vscode_cli) || code_bin=''
  grok_bin=$(p13n_find_grok_build_cli) || grok_bin=''
  if [[ -z $code_bin && -z $grok_bin ]]; then
    printf 'unavailable:VS Code / Grok Build not installed\n'
    return 0
  fi
  [[ -n $code_bin ]] && { installed_code=$("$code_bin" --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]') || installed_code=''; }
  [[ -n $grok_bin ]] && { installed_grok=$("$grok_bin" --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]') || installed_grok=''; }

  while IFS= read -r line || [[ -n $line ]]; do
    line=$(catalog_trim "$line")
    case $line in ''|\#*) continue ;; esac
    ext_id=$(catalog_trim "${line%%|*}")
    local rest=${line#*|}
    target_editors=$(catalog_trim "${rest%%|*}")
    local ext_lower
    ext_lower=$(printf '%s' "$ext_id" | tr '[:upper:]' '[:lower:]')

    if [[ -n $code_bin ]] && ! grep -Fxq "$ext_lower" <<< "$installed_code"; then
      printf 'missing\n'
      return 0
    fi
    if [[ -n $grok_bin && $target_editors == all ]] && ! grep -Fxq "$ext_lower" <<< "$installed_grok"; then
      printf 'missing\n'
      return 0
    fi
  done < "$P13N_ROOT_DIR/catalog/editor-extensions.list"

  printf 'configured:all core extensions installed\n'
}

p13n_apply_editor_exts() {
  local code_bin='' grok_bin='' line ext_id target_editors installed_code='' installed_grok='' rc=0
  code_bin=$(p13n_find_vscode_cli) || code_bin=''
  grok_bin=$(p13n_find_grok_build_cli) || grok_bin=''
  [[ -n $code_bin || -n $grok_bin ]] || return 1

  [[ -n $code_bin ]] && { installed_code=$("$code_bin" --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]') || installed_code=''; }
  [[ -n $grok_bin ]] && { installed_grok=$("$grok_bin" --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]') || installed_grok=''; }

  while IFS= read -r line || [[ -n $line ]]; do
    line=$(catalog_trim "$line")
    case $line in ''|\#*) continue ;; esac
    ext_id=$(catalog_trim "${line%%|*}")
    local rest=${line#*|}
    target_editors=$(catalog_trim "${rest%%|*}")
    local ext_lower
    ext_lower=$(printf '%s' "$ext_id" | tr '[:upper:]' '[:lower:]')

    if [[ -n $code_bin ]] && ! grep -Fxq "$ext_lower" <<< "$installed_code"; then
      "$code_bin" --install-extension "$ext_id" --force || rc=1
    fi
    if [[ -n $grok_bin && $target_editors == all ]] && ! grep -Fxq "$ext_lower" <<< "$installed_grok"; then
      "$grok_bin" --install-extension "$ext_id" --force || rc=1
    fi
  done < "$P13N_ROOT_DIR/catalog/editor-extensions.list"

  return "$rc"
}

# --- #17: macOS Developer Defaults (Finder, .DS_Store, Fast Key Repeat) ---
p13n_state_macos_defaults() {
  local v1 v2 v3 v4 v5
  v1=$(defaults read NSGlobalDomain AppleShowAllExtensions 2>/dev/null) || v1=''
  v2=$(defaults read com.apple.finder ShowPathbar 2>/dev/null) || v2=''
  v3=$(defaults read com.apple.finder ShowStatusBar 2>/dev/null) || v3=''
  v4=$(defaults read com.apple.desktopservices DSDontWriteNetworkStores 2>/dev/null) || v4=''
  v5=$(defaults read com.apple.desktopservices DSDontWriteUSBStores 2>/dev/null) || v5=''
  if [[ $v1 == 1 && $v2 == 1 && $v3 == 1 && $v4 == 1 && $v5 == 1 ]]; then
    printf 'configured:Finder + .DS_Store + KeyRepeat\n'
  else
    printf 'missing\n'
  fi
}

p13n_apply_macos_defaults() {
  defaults write NSGlobalDomain AppleShowAllExtensions -bool true &&
    defaults write com.apple.finder ShowPathbar -bool true &&
    defaults write com.apple.finder ShowStatusBar -bool true &&
    defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true &&
    defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true &&
    defaults write NSGlobalDomain KeyRepeat -int 2 &&
    defaults write NSGlobalDomain InitialKeyRepeat -int 15
}

p13n_register_configs() {
  P13N_ROOT_DIR=$1

  # Group: dotfiles & git (#5, #1, #2, #4)
  registry_register_config gitignore_global dotfiles '~/.gitignore_global' \
    '全局忽略 .DS_Store、Thumbs.db、IDE 与本地环境文件' true p13n_state_gitignore_global p13n_apply_gitignore_global
  registry_register_config git_aliases git 'Git Aliases' \
    '配置 Pro Git 官方经典别名 (co/br/ci/st/unstage/last) 与扩展短命令' true p13n_state_git_aliases p13n_apply_git_aliases
  registry_register_config git_workflow git 'Git Workflow' \
    '默认 main 分支、pull 自动变基暂存与 push 自动关联远程分支' true p13n_state_git_workflow p13n_apply_git_workflow
  registry_register_config git_bc git 'Git Beyond Compare' \
    '将 Beyond Compare 配置为 Git 默认图形化 Diff / Merge 工具' true p13n_state_git_bc p13n_apply_git_bc

  # Group: shell & runtime (#8, #11, #10, #13, #14, #15)
  registry_register_config omz_plugins 'shell & runtime' 'Oh My Zsh Plugins' \
    '安装并启用 zsh-autosuggestions 与 zsh-syntax-highlighting' true p13n_state_omz_plugins p13n_apply_omz_plugins
  registry_register_config zsh_history 'shell & runtime' 'Zsh History & Privacy' \
    '50,000 条跨会话去重历史 + 空格开头敏感命令不留痕' true p13n_state_zsh_history p13n_apply_zsh_history
  registry_register_config zsh_fzf_aliases 'shell & runtime' 'fzf + bat + fd Shell' \
    '打通 Ctrl+R/Ctrl+T 模糊搜索高亮预览与 ll/la/../... 别名' true p13n_state_zsh_fzf_aliases p13n_apply_zsh_fzf_aliases
  registry_register_config dotnet_env 'shell & runtime' '.NET CLI Environment' \
    '默认关闭 .NET 遥测与启动横幅，自动挂载全局工具 PATH' true p13n_state_dotnet_env p13n_apply_dotnet_env
  registry_register_config dotnet_dev_certs 'shell & runtime' 'ASP.NET HTTPS Cert' \
    '一键生成并信任本地 ASP.NET Core HTTPS 开发证书' true p13n_state_dotnet_dev_certs p13n_apply_dotnet_dev_certs
  registry_register_config mise_pnpm 'shell & runtime' 'mise & pnpm Shell' \
    'Zsh 自动激活 mise 多版本环境并配置 pn / pnx 快捷别名' true p13n_state_mise_pnpm p13n_apply_mise_pnpm

  # Group: editor & system (#16, #17)
  registry_register_config editor_exts 'editor & system' 'VS Code / Grok Build Exts' \
    '一键补齐 C# Dev Kit、ESLint、Prettier、GitLens 等核心扩展' true p13n_state_editor_exts p13n_apply_editor_exts
  registry_register_config macos_defaults 'editor & system' 'macOS Dev Defaults' \
    'Finder 显示扩展名/路径栏/状态栏、禁外部盘 .DS_Store、键盘加速' true p13n_state_macos_defaults p13n_apply_macos_defaults
}
