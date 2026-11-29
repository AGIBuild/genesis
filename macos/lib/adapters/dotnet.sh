# Adapter layer: .NET SDK & .NET Global Tools discovery, version inventory, and installation.

DOTNET_SDKS_OUTPUT=''
DOTNET_TOOLS_OUTPUT=''
DOTNET_INVENTORY_LOADED=false

dotnet_init_env() {
  local dir
  for dir in "${DOTNET_ROOT:-}" /usr/local/share/dotnet "$HOME/.dotnet" "$HOME/.dotnet/tools"; do
    if [[ -n $dir && -d $dir && ":$PATH:" != *":$dir:"* ]]; then
      export PATH="$PATH:$dir"
    fi
  done
  export DOTNET_CLI_TELEMETRY_OPTOUT=1
  export DOTNET_NOLOGO=1
  export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
}

dotnet_find_bin() {
  local bin
  if [[ -n ${DOTNET_ROOT:-} && -x "$DOTNET_ROOT/dotnet" ]]; then
    printf '%s\n' "$DOTNET_ROOT/dotnet"
    return 0
  fi
  if bin=$(command -v dotnet 2>/dev/null); then
    printf '%s\n' "$bin"
    return 0
  fi
  for bin in /usr/local/share/dotnet/dotnet "$HOME/.dotnet/dotnet"; do
    if [[ -x $bin ]]; then
      printf '%s\n' "$bin"
      return 0
    fi
  done
  return 1
}

dotnet_is_available() {
  dotnet_find_bin >/dev/null 2>&1
}

dotnet_refresh_inventory() {
  local bin
  DOTNET_SDKS_OUTPUT=''
  DOTNET_TOOLS_OUTPUT=''
  DOTNET_INVENTORY_LOADED=false
  dotnet_init_env
  bin=$(dotnet_find_bin) || return 0
  DOTNET_SDKS_OUTPUT=$("$bin" --list-sdks 2>/dev/null) || DOTNET_SDKS_OUTPUT=''
  DOTNET_TOOLS_OUTPUT=$("$bin" tool list --global 2>/dev/null) || DOTNET_TOOLS_OUTPUT=''
  DOTNET_INVENTORY_LOADED=true
}

dotnet_ensure_inventory() {
  if ! $DOTNET_INVENTORY_LOADED; then
    dotnet_refresh_inventory
  fi
}

dotnet_sdk_version() {
  local major=$1 ver=''
  dotnet_ensure_inventory
  if [[ -n $DOTNET_SDKS_OUTPUT ]]; then
    if [[ $major == any ]]; then
      ver=$(awk 'NF >= 1 && $1 ~ /^[0-9]+\./ { v = $1 } END { if (v != "") print v; else exit 1 }' <<< "$DOTNET_SDKS_OUTPUT") || ver=''
    else
      ver=$(awk -v m="${major}." 'NF >= 1 && index($1, m) == 1 { v = $1 } END { if (v != "") print v; else exit 1 }' <<< "$DOTNET_SDKS_OUTPUT") || ver=''
    fi
  fi
  [[ -n $ver ]] || return 1
  printf '%s\n' "$ver"
}

dotnet_global_tool_version() {
  local pkg_lower
  pkg_lower=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
  dotnet_ensure_inventory
  [[ -n $DOTNET_TOOLS_OUTPUT ]] || return 1
  awk -v pkg="$pkg_lower" '
    NF >= 2 && tolower($1) == pkg && $2 ~ /^[0-9]/ {
      print $2
      found = 1
      exit
    }
    END { exit !found }
  ' <<< "$DOTNET_TOOLS_OUTPUT"
}

dotnet_install_global_tool() {
  local pkg=$1 bin
  dotnet_init_env
  if ! bin=$(dotnet_find_bin); then
    printf 'GENESIS: .NET SDK is required before installing global tool "%s"\n' "$pkg" >&2
    return 1
  fi
  "$bin" tool install --global "$pkg"
}

dotnet_provider_available() {
  dotnet_is_available || brew_is_available
}

dotnet_unavail_reason() {
  printf '.NET SDK not installed\n'
}

dotnet_missing_prereq_id() {
  dotnet_sdk_version any >/dev/null 2>&1 && return 0
  printf 'dotnet-sdk\n'
}

dotnet_noop() {
  return 0
}

dotnet_validate_tool_spec() {
  [[ $1 =~ ^[a-zA-Z0-9._-]+$ ]]
}

dotnet_validate_sdk_spec() {
  [[ $1 == any ]]
}

dotnet_cli_label_tool() {
  printf 'dotnet tool: %s\n' "$1"
}

dotnet_register_plugins() {
  # Priority 20 ensures OS package managers (priority 10/11) install .NET SDK first in single-pass runs!
  registry_register_provider dotnet-tool 20 dotnet_provider_available dotnet_unavail_reason \
    dotnet_noop '' dotnet_install_global_tool dotnet_refresh_inventory \
    dotnet_validate_tool_spec dotnet_cli_label_tool '' dotnet_missing_prereq_id
  registry_register_detector dotnet-sdk dotnet_sdk_version dotnet_validate_sdk_spec
  registry_register_detector dotnet-tool dotnet_global_tool_version dotnet_validate_tool_spec
}
