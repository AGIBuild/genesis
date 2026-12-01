#!/bin/sh
# GENESIS unified root entry point & zero-Git one-line installer (strict POSIX sh).
#
# Local repository clone (runs local scripts directly — zero GitHub Release download):
#   ./install.sh
#   ./install.sh --profile fullstack
#   ./install.sh apply --profile dotnet --personalize all
#
# Fresh machine without Git / clone (downloads & verifies latest GitHub Release):
#   curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh
#   curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- --profile fullstack
#   curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh -s -- apply --profile base,sbc --personalize all --yes

set -eu

GENESIS_REPO="${GENESIS_REPO:-AGIBuild/genesis}"
GENESIS_VERSION="${GENESIS_VERSION:-latest}"
GENESIS_GH_PROXY="${GENESIS_GH_PROXY:-}"
GENESIS_INSTALL_DIR="${GENESIS_INSTALL_DIR:-$HOME/.local/share/genesis}"
GENESIS_BIN_DIR="${GENESIS_BIN_DIR:-$HOME/.local/bin}"
GENESIS_ARCHIVE_URL="${GENESIS_ARCHIVE_URL:-}"
GENESIS_CHECKSUMS_URL="${GENESIS_CHECKSUMS_URL:-}"
GENESIS_SKIP_RUN="${GENESIS_SKIP_RUN:-0}"
GENESIS_FORCE_RELEASE="${GENESIS_FORCE_RELEASE:-0}"
GENESIS_NO_SHIM="${GENESIS_NO_SHIM:-0}"

usage() {
  cat <<EOF
Usage:
  ./install.sh [setup] [--profile <role_or_profile,...>] [--only <id,...>] [--lang <en|zh-CN|zh-TW>]
  ./install.sh <plan|apply|check> [--profile <role_or_profile,...>] [--only <id,...>] [--personalize <key,...|all>] [--lang <en|zh-CN|zh-TW>] [--upgrade-skills] [--packages-only] [--yes]

Modes:
  - Inside a cloned repository: executes local platform scripts directly without downloading a GitHub Release.
  - Standalone or via 'curl ... | sh': downloads & verifies the latest platform release archive first.
EOF
}

say() {
  printf 'GENESIS: %s\n' "$*"
}

die() {
  printf 'GENESIS: %s\n' "$*" >&2
  exit 1
}

detect_os() {
  os="${GENESIS_OS_OVERRIDE:-$(uname -s)}"
  case "$os" in
    Linux)  printf 'linux\n' ;;
    Darwin) printf 'macos\n' ;;
    *)      die "unsupported OS: $os (use .\\install.ps1 on Windows)" ;;
  esac
}

resolve_local_checkout() {
  platform="$1"
  if [ -n "$GENESIS_ARCHIVE_URL" ] || [ "$GENESIS_FORCE_RELEASE" = "1" ]; then
    return 1
  fi
  case "$0" in
    */*) script_path="$0" ;;
    *)   return 1 ;;
  esac
  [ -f "$script_path" ] || return 1
  script_dir="$(CDPATH= cd -- "$(dirname -- "$script_path")" && pwd -P)" || return 1
  if [ -f "${script_dir}/${platform}/bootstrap.sh" ] && [ -f "${script_dir}/${platform}/catalog/software.list" ]; then
    printf '%s\n' "$script_dir"
    return 0
  fi
  return 1
}

write_cli_shim() {
  target_entry="$1"
  [ "$GENESIS_NO_SHIM" = "1" ] && return 0
  mkdir -p "$GENESIS_BIN_DIR" 2>/dev/null || return 0
  cat > "${GENESIS_BIN_DIR}/genesis" <<EOF
#!/bin/sh
exec "${target_entry}" "\$@"
EOF
  chmod +x "${GENESIS_BIN_DIR}/genesis" 2>/dev/null || true
}

apply_proxy() {
  url="$1"
  if [ -n "$GENESIS_GH_PROXY" ]; then
    proxy="${GENESIS_GH_PROXY%/}/"
    printf '%s%s\n' "$proxy" "$url"
  else
    printf '%s\n' "$url"
  fi
}

download_file() {
  url="$1"
  dest="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --retry 3 --output "$dest" "$url"
    return $?
  fi
  if command -v wget >/dev/null 2>&1; then
    wget -qO "$dest" "$url"
    return $?
  fi
  if command -v python3 >/dev/null 2>&1; then
    python3 -c '
import sys, urllib.request
urllib.request.urlretrieve(sys.argv[1], sys.argv[2])
' "$url" "$dest"
    return $?
  fi
  die 'no downloader found (curl, wget, or python3). On Ubuntu/Debian run: sudo apt-get update && sudo apt-get install -y curl ca-certificates'
}

sha256_file() {
  file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$file" | awk '{print $1}'
    return 0
  fi
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$file" | awk '{print $1}'
    return 0
  fi
  if command -v python3 >/dev/null 2>&1; then
    python3 -c '
import hashlib, sys
h = hashlib.sha256()
with open(sys.argv[1], "rb") as f:
    for chunk in iter(lambda: f.read(65536), b""):
        h.update(chunk)
print(h.hexdigest())
' "$file"
    return 0
  fi
  return 1
}

verify_checksum() {
  archive_file="$1"
  archive_name="$2"
  sums_file="$3"

  expected="$(awk -v name="$archive_name" '
    {
      f = $2
      sub(/^\*/, "", f)
      if (f == name) { print $1; exit }
    }
  ' "$sums_file")"

  if [ -z "$expected" ]; then
    die "checksum entry for $archive_name not found in SHA256SUMS"
  fi

  actual="$(sha256_file "$archive_file")" || die 'cannot verify SHA256 (missing sha256sum/shasum/python3)'
  if [ "$actual" != "$expected" ]; then
    die "SHA256 mismatch for $archive_name (expected $expected, got $actual)"
  fi
}

dispatch_entry() {
  entry="$1"
  shift

  if [ "$#" -eq 0 ]; then
    set -- setup
  else
    case "$1" in
      -*) set -- setup "$@" ;;
    esac
  fi

  if [ "$1" = "setup" ]; then
    if [ -t 0 ]; then
      exec "$entry" "$@"
    elif ( : </dev/tty ) 2>/dev/null; then
      exec "$entry" "$@" </dev/tty
    else
      say "Non-interactive environment detected. Run:"
      say "  ${GENESIS_BIN_DIR}/genesis apply --profile base --personalize all --yes"
      exit 0
    fi
  fi

  exec "$entry" "$@"
}

main() {
  case "${1:-}" in
    -h|--help)
      usage
      exit 0
      ;;
  esac

  platform="$(detect_os)"
  entry_rel="${platform}/bootstrap.sh"

  if checkout_dir="$(resolve_local_checkout "$platform")"; then
    entry="${checkout_dir}/${entry_rel}"
    chmod +x "$entry" 2>/dev/null || true

    first_arg="${1:-setup}"
    case "$first_arg" in
      -*) first_arg="setup" ;;
    esac
    if [ "$GENESIS_SKIP_RUN" = "1" ] || { [ "$first_arg" != "plan" ] && [ "$first_arg" != "check" ]; }; then
      write_cli_shim "$entry"
    fi

    say "Using local repository checkout at ${checkout_dir} (skipping release download)."
    if [ "$GENESIS_SKIP_RUN" = "1" ]; then
      exit 0
    fi
    dispatch_entry "$entry" "$@"
  fi

  archive_name="genesis-${platform}.tar.gz"
  command -v tar >/dev/null 2>&1 || die 'tar is required to extract GENESIS'

  if [ -n "$GENESIS_ARCHIVE_URL" ]; then
    archive_url="$GENESIS_ARCHIVE_URL"
    sums_url="$GENESIS_CHECKSUMS_URL"
  else
    if [ "$GENESIS_VERSION" = "latest" ]; then
      base_url="https://github.com/${GENESIS_REPO}/releases/latest/download"
    else
      base_url="https://github.com/${GENESIS_REPO}/releases/download/${GENESIS_VERSION}"
    fi
    archive_url="$(apply_proxy "${base_url}/${archive_name}")"
    sums_url="$(apply_proxy "${base_url}/SHA256SUMS")"
  fi

  tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/genesis-install.XXXXXX")"
  trap 'rm -rf -- "$tmpdir"' EXIT INT TERM

  archive_path="${tmpdir}/${archive_name}"
  say "Downloading ${archive_name} (${GENESIS_VERSION})..."
  download_file "$archive_url" "$archive_path" || die "failed to download $archive_url"

  if [ -n "$sums_url" ]; then
    sums_path="${tmpdir}/SHA256SUMS"
    if download_file "$sums_url" "$sums_path" 2>/dev/null; then
      verify_checksum "$archive_path" "$archive_name" "$sums_path"
      say "Verified SHA256 checksum for ${archive_name}."
    elif [ -n "$GENESIS_CHECKSUMS_URL" ]; then
      die "failed to download checksums from $sums_url"
    else
      say "Warning: SHA256SUMS not available for this release; skipping verification."
    fi
  fi

  stage_dir="${tmpdir}/stage"
  mkdir -p "$stage_dir"
  tar -xzf "$archive_path" -C "$stage_dir"

  [ -f "${stage_dir}/${entry_rel}" ] || die "invalid archive: missing ${entry_rel}"

  mkdir -p "$(dirname "$GENESIS_INSTALL_DIR")"
  rm -rf -- "$GENESIS_INSTALL_DIR"
  mv "$stage_dir" "$GENESIS_INSTALL_DIR"
  chmod +x "${GENESIS_INSTALL_DIR}/${entry_rel}"

  entry="${GENESIS_INSTALL_DIR}/${entry_rel}"
  write_cli_shim "$entry"
  say "Installed GENESIS to ${GENESIS_INSTALL_DIR} (command: ${GENESIS_BIN_DIR}/genesis)"

  if [ "$GENESIS_SKIP_RUN" = "1" ]; then
    exit 0
  fi

  dispatch_entry "$entry" "$@"
}

main "$@"
