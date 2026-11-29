# Adapter layer: architecture-agnostic Homebrew gateway, Provider Strategies (brew, cask), and Detector Strategies.

BREW_FORMULA_VERSIONS=''
BREW_CASK_VERSIONS=''
BREW_INVENTORY_LOADED=false
BREW_INDEX_SYNCED=false

# Probe candidate Homebrew prefixes without hardcoding CPU architecture names.
brew_init_env() {
  local dir
  local -a search_dirs=()
  if ! command -v brew >/dev/null 2>&1; then
    if [[ -n ${HOMEBREW_PREFIX:-} ]]; then
      search_dirs+=("$HOMEBREW_PREFIX/bin")
    fi
    if [[ ${GENESIS_SKIP_DEFAULT_BREW_DIRS:-0} != 1 ]]; then
      search_dirs+=(/opt/homebrew/bin /usr/local/bin)
    fi
    for dir in ${search_dirs[@]+"${search_dirs[@]}"}; do
      if [[ -n $dir && -x "$dir/brew" ]]; then
        export PATH="$dir:$PATH"
        break
      fi
    done
  fi
  export HOMEBREW_NO_AUTO_UPDATE=1
  export HOMEBREW_NO_INSTALL_CLEANUP=1
  export HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
  export HOMEBREW_CURL_RETRIES=3
}

brew_is_available() {
  command -v brew >/dev/null 2>&1
}

brew_unavail_reason() {
  printf 'Homebrew not installed\n'
}

# Installs Homebrew via its official installer (which also installs Xcode Command Line Tools if missing).
brew_install_official() {
  brew_is_available && return 0
  local url=${GENESIS_HOMEBREW_INSTALL_URL:-https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh}
  local tmp_script rc=0
  tmp_script=$(mktemp "${TMPDIR:-/tmp}/genesis-brew-install.XXXXXXXX") || return 1
  if ! curl --disable --fail --show-error --location --silent --proto '=https' \
    --proto-redir '=https' --output "$tmp_script" "$url"; then
    rm -f -- "$tmp_script"
    return 1
  fi
  if [[ -t 0 ]]; then
    /bin/bash "$tmp_script" || rc=$?
  else
    NONINTERACTIVE=1 /bin/bash "$tmp_script" || rc=$?
  fi
  rm -f -- "$tmp_script"
  ((rc == 0)) || return "$rc"
  brew_init_env
  hash -r
  brew_is_available
}

brew_validate_pkg_spec() {
  [[ $1 =~ ^[a-zA-Z0-9_+./-]+$ ]]
}

brew_cli_label_formula() {
  if ! brew_is_available; then
    printf 'brew:%s — will auto-install Homebrew\n' "$1"
  else
    printf 'Homebrew brew: %s\n' "$1"
  fi
}

brew_cli_label_cask() {
  if ! brew_is_available; then
    printf 'cask:%s — will auto-install Homebrew\n' "$1"
  else
    printf 'Homebrew cask: %s\n' "$1"
  fi
}

brew_refresh_inventory() {
  BREW_FORMULA_VERSIONS=''
  BREW_CASK_VERSIONS=''
  BREW_INVENTORY_LOADED=false
  brew_is_available || return 0
  BREW_FORMULA_VERSIONS=$(brew list --formula --versions) || return 1
  BREW_CASK_VERSIONS=$(brew list --cask --versions) || return 1
  BREW_INVENTORY_LOADED=true
}

brew_ensure_inventory() {
  if ! $BREW_INVENTORY_LOADED; then
    brew_refresh_inventory
  fi
}

brew_formula_version() {
  local pkg=$1
  brew_ensure_inventory || return 1
  [[ -n $BREW_FORMULA_VERSIONS ]] || return 1
  awk -v name="$pkg" 'NF > 1 && $1 == name { sub(/^[^[:space:]]+[[:space:]]+/, ""); print; found=1; exit } END { exit !found }' <<< "$BREW_FORMULA_VERSIONS"
}

brew_cask_version() {
  local pkg=$1
  brew_ensure_inventory || return 1
  [[ -n $BREW_CASK_VERSIONS ]] || return 1
  awk -v name="$pkg" 'NF > 1 && $1 == name { sub(/^[^[:space:]]+[[:space:]]+/, ""); print; found=1; exit } END { exit !found }' <<< "$BREW_CASK_VERSIONS"
}

brew_index_is_fresh() {
  local ttl_mins=${GENESIS_INDEX_TTL_MINS:-360} cache_dir repo_dir hit=''
  ((ttl_mins > 0)) || return 1
  cache_dir=$(brew --cache 2>/dev/null) || cache_dir=''
  if [[ -n $cache_dir && -d "$cache_dir/api" ]]; then
    hit=$(find "$cache_dir/api" -maxdepth 2 \( -name '*.jws.json' -o -name 'cask_names.txt' -o -name 'formula_names.txt' \) -mmin "-${ttl_mins}" -print -quit 2>/dev/null) || hit=''
    [[ -n $hit ]] && return 0
  fi
  repo_dir=$(brew --repository 2>/dev/null) || repo_dir=''
  if [[ -n $repo_dir && -f "$repo_dir/.git/FETCH_HEAD" ]]; then
    hit=$(find "$repo_dir/.git/FETCH_HEAD" -mmin "-${ttl_mins}" -print -quit 2>/dev/null) || hit=''
    [[ -n $hit ]] && return 0
  fi
  return 1
}

brew_kill_pid_tree() {
  local root_pid=$1 cpid
  for cpid in $(ps -axo pid=,ppid= 2>/dev/null | awk -v r="$root_pid" '
    { ppid[$1] = $2 }
    END {
      for (p in ppid) {
        cur = p
        while (cur != "" && cur != 0 && cur != 1) {
          if (cur == r) { print p; break }
          cur = ppid[cur]
        }
      }
    }
  '); do
    kill "$cpid" 2>/dev/null || true
  done
  kill "$root_pid" 2>/dev/null || true
}

brew_update_bounded() {
  local max_secs=${GENESIS_SYNC_TIMEOUT_SECS:-20} elapsed=0 pid
  brew update &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if ((elapsed >= max_secs)); then
      brew_kill_pid_tree "$pid"
      wait "$pid" 2>/dev/null || true
      return 0
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done
  wait "$pid" 2>/dev/null || return 0
}

brew_sync_latest_index() {
  brew_is_available || return 0
  if $BREW_INDEX_SYNCED; then return 0; fi
  BREW_INDEX_SYNCED=true
  if brew_index_is_fresh; then
    return 0
  fi
  presenter_emit sync_index 'Homebrew'
  runner_exec 0 brew_update_bounded || true
}

# Run `brew install` directly per item (instead of `brew bundle`) so Homebrew streams live curl
# download progress bars to the TTY and finishes each app immediately rather than pre-fetching all casks silently.
brew_single_formula() {
  brew install --formula -- "$1"
}

brew_single_cask() {
  brew install --cask -- "$1"
}

brew_register_plugins() {
  registry_register_provider brew 10 brew_is_available brew_unavail_reason \
    brew_sync_latest_index '' brew_single_formula brew_refresh_inventory \
    brew_validate_pkg_spec brew_cli_label_formula brew_install_official ''
  registry_register_provider cask 11 brew_is_available brew_unavail_reason \
    brew_sync_latest_index '' brew_single_cask brew_refresh_inventory \
    brew_validate_pkg_spec brew_cli_label_cask brew_install_official ''
  registry_register_detector formula brew_formula_version brew_validate_pkg_spec
  registry_register_detector cask brew_cask_version brew_validate_pkg_spec
}
