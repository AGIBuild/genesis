# Adapter layer: non-destructive (no-clobber) dotfiles management and local Git identity (~/.gitconfig.local).

dotfiles_custom_zdotdir() {
  [[ ${ZDOTDIR:-$HOME} != "$HOME" ]]
}

# Returns: 'missing' | 'template' | 'preserved'
dotfiles_file_state() {
  local src=$1 dst=$2
  if [[ ! -e $dst && ! -L $dst ]]; then
    printf 'missing\n'
    return 0
  fi
  if [[ -f $dst ]] && cmp -s "$src" "$dst"; then
    printf 'template\n'
  else
    printf 'preserved\n'
  fi
}

# Atomically creates dst from src using O_EXCL (noclobber); never overwrites existing files or symlinks.
dotfiles_create_if_missing() {
  local src=$1 dst=$2
  if [[ -e $dst || -L $dst ]]; then
    return 0
  fi
  mkdir -p -- "$(dirname -- "$dst")"
  (set -o noclobber; cat -- "$src" > "$dst")
}

dotfiles_git_identity_summary() {
  system_has_working_git || return 1
  local name email
  name=$(git config --get user.name 2>/dev/null) || name=''
  email=$(git config --get user.email 2>/dev/null) || email=''
  [[ -n $name && -n $email ]] || return 1
  printf '%s <%s>\n' "$name" "$email"
}

dotfiles_write_local_git_identity() {
  local name=$1 email=$2 file="$HOME/.gitconfig.local" cur_name cur_email
  system_has_working_git || return 1
  cur_name=$(git config --get user.name 2>/dev/null) || cur_name=''
  cur_email=$(git config --get user.email 2>/dev/null) || cur_email=''
  if [[ -z $cur_name && -n $name ]]; then
    git config --file "$file" user.name "$name" || return 1
  fi
  if [[ -z $cur_email && -n $email ]]; then
    git config --file "$file" user.email "$email" || return 1
  fi
}

# --- Config Target Strategy Implementations ---
DOTFILES_ROOT_DIR=''

dotfiles_state_zshrc() {
  if dotfiles_custom_zdotdir; then
    printf 'unavailable:custom ZDOTDIR\n'
    return 0
  fi
  dotfiles_file_state "$DOTFILES_ROOT_DIR/dotfiles/dot_zshrc" "$HOME/.zshrc"
}

dotfiles_apply_zshrc() {
  dotfiles_custom_zdotdir && return 0
  dotfiles_create_if_missing "$DOTFILES_ROOT_DIR/dotfiles/dot_zshrc" "$HOME/.zshrc"
}

dotfiles_state_gitconfig() {
  dotfiles_file_state "$DOTFILES_ROOT_DIR/dotfiles/dot_gitconfig" "$HOME/.gitconfig"
}

dotfiles_apply_gitconfig() {
  dotfiles_create_if_missing "$DOTFILES_ROOT_DIR/dotfiles/dot_gitconfig" "$HOME/.gitconfig"
}

dotfiles_state_git_identity() {
  local summary
  if summary=$(dotfiles_git_identity_summary 2>/dev/null); then
    printf 'configured:%s\n' "$summary"
  elif system_has_working_git; then
    printf 'missing\n'
  else
    printf 'unavailable:git not available\n'
  fi
}

dotfiles_register_configs() {
  DOTFILES_ROOT_DIR=$1
  registry_register_config zshrc dotfiles '~/.zshrc' 'Zsh 启动与 Oh My Zsh 加载配置' \
    false dotfiles_state_zshrc dotfiles_apply_zshrc
  registry_register_config gitconfig dotfiles '~/.gitconfig' 'Git 默认分支与本机身份引入配置' \
    false dotfiles_state_gitconfig dotfiles_apply_gitconfig
  registry_register_config git_identity git 'Git user.name & email' '写入 ~/.gitconfig.local 本机提交身份' \
    true dotfiles_state_git_identity ''
}
