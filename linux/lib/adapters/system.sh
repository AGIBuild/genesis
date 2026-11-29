# Adapter layer: Linux OS/distro/hardware probes (Raspberry Pi Ubuntu, DragonBoard 410c Debian),
# privilege escalation helper, APT mirror switcher, and command version detector.

system_is_linux() {
  local os=${GENESIS_OS_OVERRIDE:-$(uname -s)}
  [[ $os == Linux ]]
}

system_init_env() {
  local dir
  for dir in "$HOME/.local/bin" "$HOME/.dotnet" "$HOME/.dotnet/tools"; do
    if [[ -d "$dir" && ":$PATH:" != *":$dir:"* ]]; then
      export PATH="$dir:$PATH"
    fi
  done
}

system_arch_raw() {
  printf '%s\n' "${GENESIS_ARCH_OVERRIDE:-$(uname -m)}"
}

# Maps kernel machine name to normalized dpkg/Go/GitHub architecture token.
system_arch_norm() {
  local raw
  raw=$(system_arch_raw)
  case $raw in
    aarch64|arm64) printf 'arm64\n' ;;
    x86_64|amd64)  printf 'amd64\n' ;;
    armv7l|armv7*|armhf) printf 'armhf\n' ;;
    *)             printf '%s\n' "$raw" ;;
  esac
}

system_os_release_field() {
  local key=$1 file=${GENESIS_OS_RELEASE_FILE:-/etc/os-release}
  [[ -r $file ]] || return 1
  awk -F= -v k="$key" '
    $1 == k {
      val = substr($0, index($0, "=") + 1)
      gsub(/^["'\'']|["'\'']$/, "", val)
      print val
      found = 1
      exit
    }
    END { exit !found }
  ' "$file"
}

system_distro_id() {
  system_os_release_field ID 2>/dev/null || printf 'linux\n'
}

system_distro_pretty() {
  system_os_release_field PRETTY_NAME 2>/dev/null || printf 'Linux\n'
}

system_distro_codename() {
  system_os_release_field VERSION_CODENAME 2>/dev/null || printf ''
}

system_mem_mb() {
  local file=${GENESIS_MEMINFO_FILE:-/proc/meminfo} kb=''
  if [[ -r $file ]]; then
    kb=$(awk '/^MemTotal:/ { print $2; exit }' "$file" 2>/dev/null) || kb=''
  fi
  if [[ $kb =~ ^[0-9]+$ ]]; then
    printf '%d\n' "$((kb / 1024))"
  else
    printf '0\n'
  fi
}

system_is_low_mem() {
  local mb
  mb=$(system_mem_mb)
  ((mb > 0 && mb < 1800))
}

system_has_working_git() {
  command -v git >/dev/null 2>&1
}

system_run_privileged() {
  if [[ -n ${GENESIS_SUDO_CMD:-} ]]; then
    "$GENESIS_SUDO_CMD" "$@"
    return $?
  fi
  if [[ $(id -u) -eq 0 ]]; then
    "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo "$@"
  else
    printf 'GENESIS: root privileges or sudo required to run: %s\n' "$1" >&2
    return 1
  fi
}

# Rewrites Ubuntu/Debian APT sources to a domestic mirror with a one-time .genesis.bak backup.
system_apply_apt_mirror() {
  local mirror=$1 distro arch host ubuntu_path debian_path sources_dir
  local sources_list=${GENESIS_APT_SOURCES_LIST:-/etc/apt/sources.list}
  local ubuntu_sources=${GENESIS_APT_UBUNTU_SOURCES:-/etc/apt/sources.list.d/ubuntu.sources}
  local debian_sources=${GENESIS_APT_DEBIAN_SOURCES:-/etc/apt/sources.list.d/debian.sources}

  case $mirror in
    tuna)   host='mirrors.tuna.tsinghua.edu.cn' ;;
    ustc)   host='mirrors.ustc.edu.cn' ;;
    aliyun) host='mirrors.aliyun.com' ;;
    *)
      printf 'GENESIS: unsupported mirror "%s"\n' "$mirror" >&2
      return 1
      ;;
  esac

  distro=$(system_distro_id)
  arch=$(system_arch_norm)
  if [[ $arch == amd64 ]]; then
    ubuntu_path="https://${host}/ubuntu"
  else
    ubuntu_path="https://${host}/ubuntu-ports"
  fi
  debian_path="https://${host}/debian"

  local target=''
  if [[ $distro == ubuntu && -f $ubuntu_sources ]]; then
    target=$ubuntu_sources
  elif [[ $distro == debian && -f $debian_sources ]]; then
    target=$debian_sources
  elif [[ -f $sources_list ]]; then
    target=$sources_list
  else
    printf 'GENESIS: no APT sources file found to configure mirror\n' >&2
    return 1
  fi

  if [[ ! -f "${target}.genesis.bak" ]]; then
    system_run_privileged cp -a "$target" "${target}.genesis.bak" || return 1
  fi

  local tmp
  tmp=$(mktemp "${TMPDIR:-/tmp}/genesis-mirror.XXXXXXXX") || return 1
  if [[ $distro == ubuntu ]]; then
    sed -E \
      -e "s#https?://[a-zA-Z0-9.-]+/ubuntu(-ports)?(/|[[:space:]]|\$)#${ubuntu_path}\2#g" \
      "$target" > "$tmp"
  else
    sed -E \
      -e "s#https?://[a-zA-Z0-9.-]+/debian-security(/|[[:space:]]|\$)#https://${host}/debian-security\1#g" \
      -e "s#https?://[a-zA-Z0-9.-]+/debian(/|[[:space:]]|\$)#${debian_path}\1#g" \
      "$target" > "$tmp"
  fi

  system_run_privileged cp "$tmp" "$target" || {
    rm -f -- "$tmp"
    return 1
  }
  rm -f -- "$tmp"
  presenter_emit mirror_applied "$mirror" "$target"
}

system_cmd_version() {
  local bin=$1 exe='' raw ver
  if exe=$(command -v "$bin" 2>/dev/null); then
    :
  elif [[ -x "$HOME/.local/bin/$bin" ]]; then
    exe="$HOME/.local/bin/$bin"
  else
    return 1
  fi
  raw=$("$exe" --version 2>/dev/null | head -n 1) ||
    raw=$("$exe" -version 2>/dev/null | head -n 1) ||
    raw=$("$exe" -V 2>/dev/null | head -n 1) || return 1
  ver=$(sed -E 's/^[^0-9]*v?([0-9]+(\.[0-9A-Za-z._-]+)*).*$/\1/' <<< "$raw")
  [[ -n $ver && $ver != "$raw" ]] || ver='installed'
  printf '%s\n' "$ver"
}

system_validate_cmd_spec() {
  [[ $1 =~ ^[a-zA-Z0-9_+./-]+$ ]]
}

system_register_detectors() {
  registry_register_detector cmd system_cmd_version system_validate_cmd_spec
}
