# Adapter layer: non-destructive Linux & SBC tool configurations (Bash-first + optional Zsh, Git, tmux, zram, mDNS).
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

p13n_has_bash_loader() {
  [[ -f "$HOME/.bashrc" ]] && grep -Fq '.config/genesis/bash.d' "$HOME/.bashrc"
}

p13n_ensure_bash_loader() {
  local target="$HOME/.bashrc"
  mkdir -p -- "$HOME/.config/genesis/bash.d"
  if [[ -f $target ]] && grep -Fq '.config/genesis/bash.d' "$target"; then
    return 0
  fi
  cat >> "$target" <<'EOF'

# >>> GENESIS modular shell config >>>
if [ -d "$HOME/.config/genesis/bash.d" ]; then
  for _genesis_mod in "$HOME/.config/genesis/bash.d"/*.sh; do
    [ -r "$_genesis_mod" ] && . "$_genesis_mod"
  done
  unset _genesis_mod
fi
# <<< GENESIS modular shell config <<<
EOF
}

p13n_has_zsh_loader_if_present() {
  if ! [[ -f "$HOME/.zshrc" ]] && ! command -v zsh >/dev/null 2>&1; then
    return 0
  fi
  [[ -f "$HOME/.zshrc" ]] && grep -Fq '.config/genesis/zsh.d' "$HOME/.zshrc"
}

p13n_ensure_zsh_loader_if_present() {
  [[ -f "$HOME/.zshrc" ]] || command -v zsh >/dev/null 2>&1 || return 0
  local target="$HOME/.zshrc"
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

p13n_managed_bash_mod_state() {
  local file=$1 content_fn=$2 note=$3
  if [[ ! -f $file ]]; then
    printf 'missing\n'
  elif p13n_managed_file_matches "$file" "$content_fn" && p13n_has_bash_loader; then
    printf 'configured:%s\n' "$note"
  else
    printf 'outdated:%s\n' "$note"
  fi
}

# --- #1: Debian/Ubuntu CLI Shims (batcat -> bat, fdfind -> fd, ~/.local/bin PATH) ---
p13n_content_cli_shims() {
  cat <<'EOF'
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac
EOF
}

p13n_state_cli_shims() {
  local need_bat=false need_fd=false path_file="$HOME/.config/genesis/bash.d/05-path.sh"
  command -v batcat >/dev/null 2>&1 && need_bat=true
  command -v fdfind >/dev/null 2>&1 && need_fd=true

  if [[ ! -f $path_file ]]; then
    printf 'missing\n'
    return 0
  fi
  if $need_bat && [[ ! -e "$HOME/.local/bin/bat" ]] && ! command -v bat >/dev/null 2>&1; then
    printf 'outdated:missing bat shim\n'
    return 0
  fi
  if $need_fd && [[ ! -e "$HOME/.local/bin/fd" ]] && ! command -v fd >/dev/null 2>&1; then
    printf 'outdated:missing fd shim\n'
    return 0
  fi
  if ! p13n_managed_file_matches "$path_file" p13n_content_cli_shims || ! p13n_has_bash_loader; then
    printf 'outdated:~/.local/bin PATH + bat/fd shims\n'
    return 0
  fi
  printf 'configured:~/.local/bin PATH + bat/fd shims\n'
}

p13n_apply_cli_shims() {
  local batcat_bin='' fdfind_bin=''
  mkdir -p -- "$HOME/.local/bin"
  if batcat_bin=$(command -v batcat 2>/dev/null) && [[ ! -e "$HOME/.local/bin/bat" && ! -L "$HOME/.local/bin/bat" ]]; then
    ln -s "$batcat_bin" "$HOME/.local/bin/bat"
  fi
  if fdfind_bin=$(command -v fdfind 2>/dev/null) && [[ ! -e "$HOME/.local/bin/fd" && ! -L "$HOME/.local/bin/fd" ]]; then
    ln -s "$fdfind_bin" "$HOME/.local/bin/fd"
  fi
  p13n_ensure_bash_loader
  p13n_content_cli_shims > "$HOME/.config/genesis/bash.d/05-path.sh"
}

# --- #2: Global .gitignore_global ---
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

# --- #3: Git Aliases ---
p13n_content_git_aliases() {
  cat <<'EOF'
# Managed by GENESIS — canonical Pro Git Book aliases + workflow extensions
[alias]
    co = checkout
    br = branch
    ci = commit
    st = status
    unstage = reset HEAD --
    last = log -1 HEAD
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

# --- #4: Git Modern Branch & Rebase/Push Workflow ---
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

# --- #5: Bash History & Space-Prefix Privacy ---
p13n_content_bash_history() {
  cat <<'EOF'
export HISTSIZE=50000
export HISTFILESIZE=50000
export HISTCONTROL=ignoreboth:erasedups
shopt -s histappend 2>/dev/null || true
EOF
}

p13n_state_bash_history() {
  p13n_managed_bash_mod_state \
    "$HOME/.config/genesis/bash.d/15-history.sh" \
    p13n_content_bash_history \
    '50k dedup + ignoreboth'
}

p13n_apply_bash_history() {
  p13n_ensure_bash_loader
  p13n_content_bash_history > "$HOME/.config/genesis/bash.d/15-history.sh"
}

# --- #6: fzf + bat + fd Keybindings & Common Aliases ---
p13n_content_bash_fzf_aliases() {
  cat <<'EOF'
if command -v fd >/dev/null 2>&1; then
  export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
  export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
elif command -v fdfind >/dev/null 2>&1; then
  export FZF_DEFAULT_COMMAND='fdfind --type f --hidden --follow --exclude .git'
  export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
fi
if command -v bat >/dev/null 2>&1; then
  export FZF_CTRL_T_OPTS="--preview 'bat --style=numbers --color=always --line-range :300 {} 2>/dev/null'"
elif command -v batcat >/dev/null 2>&1; then
  export FZF_CTRL_T_OPTS="--preview 'batcat --style=numbers --color=always --line-range :300 {} 2>/dev/null'"
fi
if command -v fzf >/dev/null 2>&1; then
  eval "$(fzf --bash 2>/dev/null)" || true
fi

alias ll='ls -lah'
alias la='ls -A'
alias ..='cd ..'
alias ...='cd ../..'
EOF
}

p13n_state_bash_fzf_aliases() {
  p13n_managed_bash_mod_state \
    "$HOME/.config/genesis/bash.d/20-fzf-aliases.sh" \
    p13n_content_bash_fzf_aliases \
    'Ctrl+R/Ctrl+T + bat preview + aliases'
}

p13n_apply_bash_fzf_aliases() {
  p13n_ensure_bash_loader
  p13n_content_bash_fzf_aliases > "$HOME/.config/genesis/bash.d/20-fzf-aliases.sh"
}

# --- #7: tmux Starter Config (non-destructive) ---
p13n_state_tmux_config() {
  dotfiles_file_state "$P13N_ROOT_DIR/dotfiles/dot_tmux.conf" "$HOME/.tmux.conf"
}

p13n_apply_tmux_config() {
  dotfiles_create_if_missing "$P13N_ROOT_DIR/dotfiles/dot_tmux.conf" "$HOME/.tmux.conf"
}

# --- #8: mise Activation ---
p13n_content_mise_shell() {
  cat <<'EOF'
if command -v mise >/dev/null 2>&1; then
  eval "$(mise activate bash)"
fi
EOF
}

p13n_state_mise_shell() {
  p13n_managed_bash_mod_state \
    "$HOME/.config/genesis/bash.d/30-mise.sh" \
    p13n_content_mise_shell \
    'mise activate bash'
}

p13n_apply_mise_shell() {
  p13n_ensure_bash_loader
  p13n_content_mise_shell > "$HOME/.config/genesis/bash.d/30-mise.sh"
}

# --- #9: Starship Prompt Activation ---
p13n_content_starship_bash() {
  cat <<'EOF'
if command -v starship >/dev/null 2>&1; then
  eval "$(starship init bash)"
fi
EOF
}

p13n_content_starship_zsh() {
  cat <<'EOF'
if (( $+commands[starship] )); then
  eval "$(starship init zsh)"
fi
EOF
}

p13n_state_starship_prompt() {
  local bash_mod="$HOME/.config/genesis/bash.d/40-starship.sh"
  local zsh_mod="$HOME/.config/genesis/zsh.d/40-starship.zsh"
  if ! command -v starship >/dev/null 2>&1 && [[ ! -x "$HOME/.local/bin/starship" ]]; then
    printf 'unavailable:starship not installed\n'
    return 0
  fi
  if [[ ! -f $bash_mod ]]; then
    printf 'missing\n'
    return 0
  fi
  if ! p13n_managed_file_matches "$bash_mod" p13n_content_starship_bash || ! p13n_has_bash_loader; then
    printf 'outdated:starship init bash\n'
    return 0
  fi
  if [[ -f "$HOME/.zshrc" ]] || command -v zsh >/dev/null 2>&1; then
    if ! p13n_managed_file_matches "$zsh_mod" p13n_content_starship_zsh || ! p13n_has_zsh_loader_if_present; then
      printf 'outdated:starship init zsh\n'
      return 0
    fi
  fi
  printf 'configured:starship init bash\n'
}

p13n_apply_starship_prompt() {
  p13n_ensure_bash_loader
  p13n_content_starship_bash > "$HOME/.config/genesis/bash.d/40-starship.sh"
  p13n_ensure_zsh_loader_if_present
  if [[ -d "$HOME/.config/genesis/zsh.d" ]]; then
    p13n_content_starship_zsh > "$HOME/.config/genesis/zsh.d/40-starship.zsh"
  fi
}

# --- #10: SBC zram Swap Tuning (DragonBoard 410c 1GB RAM anti-OOM) ---
p13n_state_zram_swap() {
  local cfg=${GENESIS_ZRAM_CONFIG:-/etc/default/zramswap}
  if ! apt_dpkg_version zram-tools >/dev/null 2>&1 && [[ ! -f $cfg ]]; then
    printf 'unavailable:zram-tools not installed\n'
    return 0
  fi
  if [[ ! -f $cfg ]]; then
    printf 'missing\n'
  elif grep -qE '^PERCENT=50' "$cfg" && grep -qE '^ALGO=lz4' "$cfg"; then
    printf 'configured:zram lz4 50%%\n'
  else
    printf 'outdated:zram lz4 50%%\n'
  fi
}

p13n_apply_zram_swap() {
  local cfg=${GENESIS_ZRAM_CONFIG:-/etc/default/zramswap} tmp
  tmp=$(mktemp "${TMPDIR:-/tmp}/genesis-zram.XXXXXXXX") || return 1
  cat > "$tmp" <<'EOF'
# Managed by GENESIS for low-RAM SBCs
ALGO=lz4
PERCENT=50
PRIORITY=100
EOF
  system_run_privileged mkdir -p "$(dirname -- "$cfg")" || { rm -f -- "$tmp"; return 1; }
  system_run_privileged cp "$tmp" "$cfg" || { rm -f -- "$tmp"; return 1; }
  rm -f -- "$tmp"
  if command -v systemctl >/dev/null 2>&1; then
    system_run_privileged systemctl enable --now zramswap.service >/dev/null 2>&1 || true
  fi
}

# --- #11: Avahi mDNS & SSH Service Enablement ---
p13n_state_avahi_mdns() {
  if ! command -v systemctl >/dev/null 2>&1; then
    printf 'unavailable:systemctl not available\n'
    return 0
  fi
  if ! apt_dpkg_version avahi-daemon >/dev/null 2>&1; then
    printf 'unavailable:avahi-daemon not installed\n'
    return 0
  fi
  if systemctl is-enabled avahi-daemon >/dev/null 2>&1; then
    printf 'configured:avahi-daemon enabled\n'
  else
    printf 'missing\n'
  fi
}

p13n_apply_avahi_mdns() {
  command -v systemctl >/dev/null 2>&1 || return 1
  system_run_privileged systemctl enable --now avahi-daemon >/dev/null 2>&1 || return 1
  if apt_dpkg_version openssh-server >/dev/null 2>&1; then
    system_run_privileged systemctl enable --now ssh >/dev/null 2>&1 || true
  fi
}

p13n_register_configs() {
  P13N_ROOT_DIR=$1

  # Group: dotfiles & git
  registry_register_config cli_shims dotfiles 'bat/fd Shims & PATH' \
    '自动映射 Debian/Ubuntu 的 batcat->bat、fdfind->fd 并挂载 ~/.local/bin' false p13n_state_cli_shims p13n_apply_cli_shims
  registry_register_config gitignore_global dotfiles '~/.gitignore_global' \
    '全局忽略临时文件、编辑器缓存与本地环境密钥文件' true p13n_state_gitignore_global p13n_apply_gitignore_global
  registry_register_config git_aliases git 'Git Aliases' \
    '配置 Pro Git 经典别名 (co/br/ci/st/unstage/last) 与扩展短命令' true p13n_state_git_aliases p13n_apply_git_aliases
  registry_register_config git_workflow git 'Git Workflow' \
    '默认 main 分支、pull 自动变基暂存与 push 自动关联远程分支' true p13n_state_git_workflow p13n_apply_git_workflow

  # Group: shell & terminal
  registry_register_config bash_history 'shell & terminal' 'Bash History & Privacy' \
    '50,000 条去重历史 + 空格开头敏感命令不留痕' true p13n_state_bash_history p13n_apply_bash_history
  registry_register_config bash_fzf_aliases 'shell & terminal' 'fzf + bat + fd Shell' \
    '打通 Ctrl+R/Ctrl+T 模糊搜索高亮预览与 ll/la/../... 别名' true p13n_state_bash_fzf_aliases p13n_apply_bash_fzf_aliases
  registry_register_config tmux_config 'shell & terminal' '~/.tmux.conf' \
    '启用鼠标滚轮、256色与 20k 历史缓冲（不覆盖已有配置）' true p13n_state_tmux_config p13n_apply_tmux_config
  registry_register_config mise_shell 'shell & terminal' 'mise Shell Activation' \
    'Bash 自动激活 mise 多语言运行时环境' true p13n_state_mise_shell p13n_apply_mise_shell
  registry_register_config starship_prompt 'shell & terminal' 'Starship Prompt' \
    '在 Bash/Zsh 中启用轻量级 Starship 提示符' true p13n_state_starship_prompt p13n_apply_starship_prompt

  # Group: sbc system
  registry_register_config zram_swap 'sbc system' 'zram Memory Swap' \
    '配置 lz4 50% 内存压缩交换分区（强烈推荐 DragonBoard 410c）' true p13n_state_zram_swap p13n_apply_zram_swap
  registry_register_config avahi_mdns 'sbc system' 'Avahi mDNS & SSH' \
    '开机自启 avahi-daemon 与 SSH，支持局域网 <hostname>.local 直连' true p13n_state_avahi_mdns p13n_apply_avahi_mdns
}
