#!/bin/sh
# GENESIS zero-Git one-line installer (strict POSIX sh — compatible with Debian/Ubuntu dash & macOS sh).
#
# Interactive setup:
#   curl -fsSL https://raw.githubusercontent.com/AGIBuild/genesis/main/install.sh | sh
#
# Headless / cloud-init setup:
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
    *)      die "unsupported OS: $os (use install.ps1 or windows/Setup.ps1 on Windows)" ;;
  esac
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

main() {
  platform="$(detect_os)"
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

  entry_rel="${platform}/bootstrap.sh"
  [ -f "${stage_dir}/${entry_rel}" ] || die "invalid archive: missing ${entry_rel}"

  mkdir -p "$(dirname "$GENESIS_INSTALL_DIR")"
  rm -rf -- "$GENESIS_INSTALL_DIR"
  mv "$stage_dir" "$GENESIS_INSTALL_DIR"
  chmod +x "${GENESIS_INSTALL_DIR}/${entry_rel}"

  mkdir -p "$GENESIS_BIN_DIR"
  cat > "${GENESIS_BIN_DIR}/genesis" <<EOF
#!/bin/sh
exec "${GENESIS_INSTALL_DIR}/${entry_rel}" "\$@"
EOF
  chmod +x "${GENESIS_BIN_DIR}/genesis"

  say "Installed GENESIS to ${GENESIS_INSTALL_DIR} (command: ${GENESIS_BIN_DIR}/genesis)"

  if [ "$GENESIS_SKIP_RUN" = "1" ]; then
    exit 0
  fi

  entry="${GENESIS_INSTALL_DIR}/${entry_rel}"
  if [ "$#" -gt 0 ]; then
    exec "$entry" "$@"
  fi

  if [ -t 0 ]; then
    exec "$entry" setup
  elif [ -r /dev/tty ] && [ -w /dev/tty ]; then
    exec "$entry" setup </dev/tty
  else
    say "Non-interactive environment detected. Run:"
    say "  ${GENESIS_BIN_DIR}/genesis apply --profile base,sbc --personalize all --yes"
  fi
}

main "$@"
