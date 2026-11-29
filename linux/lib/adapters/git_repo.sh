# Adapter layer: Git-cloned shell frameworks (Oh My Zsh).

omz_expand_path() {
  local spec=$1
  if [[ $spec == '~/.oh-my-zsh' ]]; then
    printf '%s\n' "${ZSH:-$HOME/.oh-my-zsh}"
  elif [[ $spec == '~/'* ]]; then
    printf '%s/%s\n' "$HOME" "${spec#\~/}"
  else
    printf '%s\n' "$spec"
  fi
}

omz_version() {
  local target version=''
  target=$(omz_expand_path "${1:-~/.oh-my-zsh}")
  [[ -r "$target/oh-my-zsh.sh" ]] || return 1
  if [[ -e "$target/.git" ]] && system_has_working_git; then
    version=$(git -C "$target" rev-parse --short HEAD 2>/dev/null) || version=''
  fi
  if [[ -n $version ]]; then
    printf 'commit %s\n' "$version"
  else
    printf 'installed\n'
  fi
}

omz_install() {
  local repo_url=$1 target
  target=$(omz_expand_path "${2:-~/.oh-my-zsh}")
  if [[ -e $target || -L $target ]]; then
    printf 'GENESIS: target path already exists and will not be overwritten: %s\n' "$target" >&2
    return 1
  fi
  if ! system_has_working_git; then
    printf 'GENESIS: working git is required to clone %s\n' "$repo_url" >&2
    return 1
  fi
  git clone --depth 1 -- "$repo_url" "$target"
}

git_repo_provider_available() {
  system_has_working_git || apt_is_available
}

git_repo_unavail_reason() {
  printf 'git not available\n'
}

git_repo_missing_prereq_ids() {
  system_has_working_git && return 0
  printf 'git\n'
}

git_repo_noop() {
  return 0
}

git_repo_validate_url() {
  [[ $1 =~ ^https://[^[:space:]]+$ ]]
}

git_repo_validate_omz_spec() {
  [[ -n $1 ]]
}

git_repo_cli_label() {
  printf 'official Git repo: %s\n' "$1"
}

git_repo_install_item() {
  local repo_url=$1 item_idx=$2 detect=${CATALOG_DETECTS[$2]}
  omz_install "$repo_url" "${detect#omz:}"
}

git_repo_register_plugins() {
  registry_register_provider git 30 git_repo_provider_available git_repo_unavail_reason \
    git_repo_noop '' git_repo_install_item git_repo_noop \
    git_repo_validate_url git_repo_cli_label '' git_repo_missing_prereq_ids
  registry_register_detector omz omz_version git_repo_validate_omz_spec
}
