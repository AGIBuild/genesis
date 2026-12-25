#!/usr/bin/env bash
# Builds compact, zero-Git release artifacts for GitHub Releases:
#   - dist/genesis-linux.tar.gz   (Ubuntu / Debian — Raspberry Pi & DragonBoard 410c)
#   - dist/genesis-macos.tar.gz   (macOS)
#   - dist/genesis-windows.zip    (Windows)
#   - dist/genesis_<ver>_all.deb  (Debian/Ubuntu package)
#   - dist/SHA256SUMS

set -euo pipefail

repo_root=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
out_dir=${1:-"$repo_root/dist"}
version=${GENESIS_RELEASE_VERSION:-0.1.0}
version=${version#v}

rm -rf -- "$out_dir"
mkdir -p -- "$out_dir"
out_dir=$(cd -- "$out_dir" && pwd -P)

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/genesis-pkg.XXXXXXXX")
trap 'rm -rf -- "$tmpdir"' EXIT INT TERM

# 1. genesis-linux.tar.gz
linux_stage="$tmpdir/linux-bundle"
mkdir -p -- "$linux_stage"
cp -R "$repo_root/linux" "$linux_stage/"
cp -R "$repo_root/locales" "$repo_root/shared" "$linux_stage/"
rm -rf -- "$linux_stage/linux/tests" "$linux_stage/linux/__pycache__"
cp "$repo_root/install.sh" "$linux_stage/"
chmod +x "$linux_stage/install.sh" "$linux_stage/linux/bootstrap.sh"
tar -C "$linux_stage" -czf "$out_dir/genesis-linux.tar.gz" linux locales shared install.sh

# 2. genesis-macos.tar.gz
macos_stage="$tmpdir/macos-bundle"
mkdir -p -- "$macos_stage"
cp -R "$repo_root/macos" "$macos_stage/"
cp -R "$repo_root/locales" "$repo_root/shared" "$macos_stage/"
rm -rf -- "$macos_stage/macos/tests" "$macos_stage/macos/__pycache__"
cp "$repo_root/install.sh" "$macos_stage/"
chmod +x "$macos_stage/install.sh" "$macos_stage/macos/bootstrap.sh"
tar -C "$macos_stage" -czf "$out_dir/genesis-macos.tar.gz" macos locales shared install.sh

# 3. genesis-windows.zip
windows_stage="$tmpdir/windows-bundle"
mkdir -p -- "$windows_stage"
cp -R "$repo_root/windows" "$windows_stage/"
cp -R "$repo_root/locales" "$windows_stage/"
rm -rf -- "$windows_stage/windows/tests" "$windows_stage/windows/__pycache__"
cp "$repo_root/install.ps1" "$windows_stage/"
if command -v zip >/dev/null 2>&1; then
  (cd "$windows_stage" && zip -rq "$out_dir/genesis-windows.zip" windows locales install.ps1)
elif command -v python3 >/dev/null 2>&1; then
  python3 - "$windows_stage" "$out_dir/genesis-windows.zip" <<'PYEOF'
import os, sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dst, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for root, _, files in os.walk(src):
        for fn in sorted(files):
            full = os.path.join(root, fn)
            zf.write(full, os.path.relpath(full, src))
PYEOF
else
  printf 'GENESIS: neither zip nor python3 found to build genesis-windows.zip\n' >&2
  exit 1
fi

# 4. genesis_<version>_all.deb (works with dpkg-deb or pure ar+tar fallback)
deb_root="$tmpdir/deb-root"
mkdir -p -- "$deb_root/DEBIAN" "$deb_root/usr/share/genesis" "$deb_root/usr/bin"
cp -R "$linux_stage/linux" "$deb_root/usr/share/genesis/"
cp -R "$linux_stage/locales" "$linux_stage/shared" "$deb_root/usr/share/genesis/"
cat > "$deb_root/usr/bin/genesis" <<'EOF'
#!/bin/sh
exec /usr/share/genesis/linux/bootstrap.sh "$@"
EOF
chmod 0755 "$deb_root/usr/bin/genesis" "$deb_root/usr/share/genesis/linux/bootstrap.sh"

installed_kb=$(du -sk "$deb_root/usr" | awk '{print $1}')
cat > "$deb_root/DEBIAN/control" <<EOF
Package: genesis
Version: ${version}
Section: utils
Priority: optional
Architecture: all
Installed-Size: ${installed_kb}
Depends: bash, curl, ca-certificates, tar
Maintainer: AGIBuild <maintainers@agibuild.dev>
Description: GENESIS developer machine and SBC bootstrap tool
 Interactive and headless bootstrap tool for Ubuntu and Debian devices
 including Raspberry Pi and DragonBoard 410c.
EOF

deb_path="$out_dir/genesis_${version}_all.deb"
if command -v dpkg-deb >/dev/null 2>&1; then
  dpkg-deb --build --root-owner-group "$deb_root" "$deb_path" >/dev/null
else
  deb_work="$tmpdir/deb-ar"
  mkdir -p -- "$deb_work"
  printf '2.0\n' > "$deb_work/debian-binary"
  tar -C "$deb_root/DEBIAN" -czf "$deb_work/control.tar.gz" .
  tar -C "$deb_root" -czf "$deb_work/data.tar.gz" usr
  (cd "$deb_work" && ar rcS "$deb_path" debian-binary control.tar.gz data.tar.gz)
fi

# 5. SHA256SUMS
sha256_tool() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$@"
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$@"
  else
    printf 'GENESIS: neither sha256sum nor shasum found\n' >&2
    return 1
  fi
}

(
  cd "$out_dir"
  sha256_tool "genesis-linux.tar.gz" "genesis-macos.tar.gz" "genesis-windows.zip" "genesis_${version}_all.deb" > SHA256SUMS
)

printf 'Built release artifacts in %s:\n' "$out_dir"
ls -lh "$out_dir"
