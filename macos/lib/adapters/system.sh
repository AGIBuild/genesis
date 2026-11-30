# Adapter layer: OS-resilient macOS probes, multi-strategy .app version reader, quarantined installer handoff, and System Settings launcher.

LAST_INSTALLER_FILE=''

system_is_macos() {
  [[ ${GENESIS_OS_OVERRIDE:-$(uname -s)} == Darwin ]]
}

system_has_clt() {
  xcode-select -p >/dev/null 2>&1
}

# Avoid invoking /usr/bin/git when Xcode CLT is missing, which pops a macOS GUI dialog.
system_has_working_git() {
  local git_bin
  git_bin=$(command -v git 2>/dev/null) || return 1
  if [[ $git_bin == /usr/bin/git ]] && ! system_has_clt; then
    return 1
  fi
  return 0
}

system_extract_plist_version() {
  local app_dir=$1 plist="$1/Contents/Info.plist" version=''
  [[ -f $plist ]] || return 1
  version=$(plutil -extract CFBundleShortVersionString raw -o - "$plist" 2>/dev/null) ||
    version=$(plutil -extract CFBundleVersion raw -o - "$plist" 2>/dev/null) ||
    version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$plist" 2>/dev/null) ||
    version=''
  if [[ -z $version ]] && command -v mdls >/dev/null 2>&1; then
    version=$(mdls -raw -name kMDItemVersion "$app_dir" 2>/dev/null) || version=''
    [[ $version == '(null)' ]] && version=''
  fi
  if [[ -z $version ]] && command -v python3 >/dev/null 2>&1; then
    version=$(python3 - "$plist" <<'PY' 2>/dev/null
import plistlib, sys
with open(sys.argv[1], "rb") as f:
    d = plistlib.load(f)
v = d.get("CFBundleShortVersionString") or d.get("CFBundleVersion") or ""
if v:
    print(v)
PY
) || version=''
  fi
  printf '%s\n' "${version:-installed}"
}

system_app_version() {
  local bundle=$1 candidate found_path
  for candidate in "/Applications/$bundle" "$HOME/Applications/$bundle" "/System/Applications/$bundle"; do
    if [[ -d $candidate ]]; then
      system_extract_plist_version "$candidate" && return 0
    fi
  done
  # Fallback to Spotlight index only when testing against the real user HOME, avoiding cross-directory leakage in isolated sandboxes.
  if [[ ${GENESIS_ENABLE_SPOTLIGHT:-0} == 1 ]] && command -v mdfind >/dev/null 2>&1; then
    found_path=$(mdfind "kMDItemFSName == '$bundle'" 2>/dev/null | head -n 1) || found_path=''
    if [[ -n $found_path && -d $found_path ]]; then
      system_extract_plist_version "$found_path" && return 0
    fi
  fi
  return 1
}

system_validate_app_spec() {
  [[ $1 =~ ^[^/]+\.app$ ]]
}

system_font_version() {
  local prefix=$1 font_dir match
  for font_dir in "$HOME/Library/Fonts" "/Library/Fonts"; do
    [[ -d $font_dir ]] || continue
    match=$(find "$font_dir" -maxdepth 1 -iname "${prefix}*NerdFont*" -print -quit 2>/dev/null) || match=''
    if [[ -n $match ]]; then
      printf 'installed\n'
      return 0
    fi
  done
  return 1
}

system_validate_font_spec() {
  [[ $1 =~ ^[a-zA-Z0-9._-]+$ ]]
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
  if [[ $bin == git ]] && ! system_has_working_git; then return 1; fi
  raw=$("$exe" --version 2>/dev/null | head -n 1) ||
    raw=$("$exe" -version 2>/dev/null | head -n 1) || return 1
  ver=$(sed -E 's/^[^0-9]*v?([0-9]+(\.[0-9A-Za-z._-]+)*).*$/\1/' <<< "$raw")
  [[ -n $ver && $ver != "$raw" ]] || ver='installed'
  printf '%s\n' "$ver"
}

system_validate_cmd_spec() {
  [[ $1 =~ ^[a-zA-Z0-9_+./-]+$ ]]
}

system_infer_installer_ext() {
  local url=${1%%\?*}
  case $url in
    *.pkg) printf '.pkg\n' ;;
    *.zip) printf '.zip\n' ;;
    *)     printf '.dmg\n' ;;
  esac
}

system_download_and_open_installer() {
  local id=$1 url=$2 fallback_page=$3 dir ext file timestamp
  LAST_INSTALLER_FILE=''
  ext=$(system_infer_installer_ext "$url")
  dir=$(mktemp -d "${TMPDIR:-/tmp}/genesis-installer.XXXXXXXX") || {
    printf 'GENESIS: could not create temporary installer directory\n' >&2
    return 1
  }
  file="$dir/${id}${ext}"
  if ! curl --disable --fail --show-error --location --proto '=https' \
    --proto-redir '=https' --output "$file" "$url"; then
    rm -f -- "$file"
    rmdir -- "$dir" 2>/dev/null || true
    printf 'GENESIS: download failed for %s; official page: %s\n' "$id" "$fallback_page" >&2
    return 1
  fi
  # curl downloads lack browser quarantine metadata; tag explicitly so Gatekeeper verifies signature.
  timestamp=$(printf '%x' "$(date +%s)")
  if ! xattr -w com.apple.quarantine "0081;$timestamp;GENESIS;" "$file"; then
    rm -f -- "$file"
    rmdir -- "$dir" 2>/dev/null || true
    printf 'GENESIS: could not set quarantine attribute on %s; use official page: %s\n' "$file" "$fallback_page" >&2
    return 1
  fi
  if ! open "$file"; then
    printf 'GENESIS: could not open %s; official page: %s\n' "$file" "$fallback_page" >&2
    return 1
  fi
  LAST_INSTALLER_FILE=$file
}

system_open_url() {
  local url=$1
  open "$url" || {
    printf 'GENESIS: could not open URL: %s\n' "$url" >&2
    return 1
  }
}

system_register_detectors() {
  registry_register_detector app system_app_version system_validate_app_spec
  registry_register_detector cmd system_cmd_version system_validate_cmd_spec
  registry_register_detector font system_font_version system_validate_font_spec
}
