# Adapter layer: APT/dpkg package manager gateway for Ubuntu & Debian.

APT_DPKG_VERSIONS=''
APT_INVENTORY_LOADED=false
APT_INDEX_SYNCED=false

apt_is_available() {
  command -v apt-get >/dev/null 2>&1 && command -v dpkg-query >/dev/null 2>&1
}

apt_unavail_reason() {
  printf 'apt-get / dpkg-query not found\n'
}

apt_validate_pkg_spec() {
  [[ $1 =~ ^[a-z0-9][a-z0-9+.-]+$ ]]
}

apt_cli_label() {
  if ! apt_is_available; then
    printf 'apt:%s — apt-get not found\n' "$1"
  else
    printf 'APT package: %s\n' "$1"
  fi
}

apt_refresh_inventory() {
  APT_DPKG_VERSIONS=''
  APT_INVENTORY_LOADED=false
  apt_is_available || return 0
  APT_DPKG_VERSIONS=$(dpkg-query -W -f='${Package}\t${Status}\t${Version}\n' 2>/dev/null | awk -F'\t' '$2 == "install ok installed" { print $1 "\t" $3 }') || return 1
  APT_INVENTORY_LOADED=true
}

apt_ensure_inventory() {
  if ! $APT_INVENTORY_LOADED; then
    apt_refresh_inventory
  fi
}

apt_dpkg_version() {
  local pkg=$1
  apt_ensure_inventory || return 1
  [[ -n $APT_DPKG_VERSIONS ]] || return 1
  awk -F'\t' -v name="$pkg" '$1 == name && $2 != "" { print $2; found=1; exit } END { exit !found }' <<< "$APT_DPKG_VERSIONS"
}

apt_index_is_fresh() {
  local ttl_mins=${GENESIS_INDEX_TTL_MINS:-360}
  local stamp=${GENESIS_APT_STAMP_FILE:-/var/lib/apt/periodic/update-success-stamp}
  local lists_dir=${GENESIS_APT_LISTS_DIR:-/var/lib/apt/lists}
  local hit=''
  ((ttl_mins > 0)) || return 1
  if [[ -f $stamp ]]; then
    hit=$(find "$stamp" -mmin "-${ttl_mins}" -print -quit 2>/dev/null) || hit=''
    [[ -n $hit ]] && return 0
  fi
  if [[ -d $lists_dir ]]; then
    hit=$(find "$lists_dir" -maxdepth 1 -type f -mmin "-${ttl_mins}" -print -quit 2>/dev/null) || hit=''
    [[ -n $hit ]] && return 0
  fi
  return 1
}

apt_sync_latest_index() {
  apt_is_available || return 0
  if $APT_INDEX_SYNCED; then return 0; fi
  APT_INDEX_SYNCED=true
  if [[ -z ${GENESIS_APT_MIRROR:-} ]] && apt_index_is_fresh; then
    return 0
  fi
  presenter_emit sync_index 'APT'
  runner_exec 0 system_run_privileged env DEBIAN_FRONTEND=noninteractive apt-get update -qq || true
}

apt_single_install() {
  local pkg=$1
  system_run_privileged env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$pkg"
}

apt_register_plugins() {
  registry_register_provider apt 10 apt_is_available apt_unavail_reason \
    apt_sync_latest_index '' apt_single_install apt_refresh_inventory \
    apt_validate_pkg_spec apt_cli_label
  registry_register_detector dpkg apt_dpkg_version apt_validate_pkg_spec
}
