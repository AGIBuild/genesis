# Adapter layer: GitHub Releases prebuilt binary installer (zero-git, ARM64/AMD64/ARMHF).
# Spec format: <owner>/<repo>:<binary_name>

gh_release_has_downloader() {
  command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1
}

gh_release_is_available() {
  (gh_release_has_downloader && command -v tar >/dev/null 2>&1) || apt_is_available
}

gh_release_missing_prereq_ids() {
  if ! gh_release_has_downloader; then
    printf 'curl\n'
    printf 'ca-certificates\n'
  fi
}

gh_release_unavail_reason() {
  printf 'curl/wget or tar not found\n'
}

gh_release_noop() {
  return 0
}

gh_release_validate_spec() {
  [[ $1 =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+:[A-Za-z0-9._-]+$ ]]
}

gh_release_cli_label() {
  local repo=${1%:*} bin=${1##*:}
  printf 'GitHub Release: %s (%s)\n' "$repo" "$bin"
}

gh_release_proxy_url() {
  local url=$1 proxy=${GENESIS_GH_PROXY:-}
  if [[ -n $proxy ]]; then
    proxy="${proxy%/}/"
    printf '%s%s\n' "$proxy" "$url"
  else
    printf '%s\n' "$url"
  fi
}

gh_release_http_get() {
  local url=$1 out=$2
  if command -v curl >/dev/null 2>&1; then
    if [[ -n $out ]]; then
      curl -fsSL --retry 3 --output "$out" "$url"
    else
      curl -fsSL --retry 3 -H 'Accept: application/vnd.github+json' "$url"
    fi
  elif command -v wget >/dev/null 2>&1; then
    if [[ -n $out ]]; then
      wget -qO "$out" "$url"
    else
      wget -qO- --header='Accept: application/vnd.github+json' "$url"
    fi
  else
    return 1
  fi
}

# Selects the best matching Linux prebuilt archive URL from a GitHub Releases API JSON payload.
gh_release_pick_asset_url() {
  local json=$1 arch_norm=$2 arch_pat=''
  case $arch_norm in
    arm64) arch_pat='(aarch64|arm64)' ;;
    amd64) arch_pat='(x86_64|amd64)' ;;
    armhf) arch_pat='(armv7|armhf|arm-unknown-linux-gnueabihf)' ;;
    *)     arch_pat="$arch_norm" ;;
  esac

  printf '%s\n' "$json" |
    grep -oE '"browser_download_url"[[:space:]]*:[[:space:]]*"https://[^"]+"' |
    sed -E 's/^"browser_download_url"[[:space:]]*:[[:space:]]*"([^"]+)"$/\1/' |
    awk -v arch="$arch_pat" '
      BEGIN { IGNORECASE = 1; best_score = -1; best_url = "" }
      {
        u = $0
        if (u !~ /linux/) next
        if (u !~ arch) next
        if (u ~ /\.(deb|rpm|apk|sha256|sha512|sig|asc|pem|sbom|json|txt|minisig)$/) next
        if (u ~ /musl-static/ || u ~ /unknown-linux-musl/) score = 100
        else if (u ~ /musl/) score = 90
        else if (u ~ /gnu/) score = 80
        else score = 70

        if (u ~ /\.tar\.gz$/ || u ~ /\.tgz$/) score += 20
        else if (u ~ /\.tar\.xz$/) score += 15
        else if (u ~ /\.zip$/) score += 5
        else if (u ~ /\.(gz|xz)$/) score += 2
        else score += 10

        if (score > best_score) {
          best_score = score
          best_url = u
        }
      }
      END {
        if (best_url != "") print best_url
        else exit 1
      }
    '
}

gh_release_install_item() {
  local spec=$1
  local repo=${spec%:*} bin=${spec##*:}
  local api_base=${GENESIS_GH_API_BASE:-https://api.github.com}
  local api_url="${api_base%/}/repos/${repo}/releases/latest"
  local arch_norm json asset_url dl_url tmpdir archive found_bin

  arch_norm=$(system_arch_norm)
  json=$(gh_release_http_get "$api_url" '') || {
    printf 'GENESIS: failed to query GitHub release API for %s\n' "$repo" >&2
    return 1
  }

  asset_url=$(gh_release_pick_asset_url "$json" "$arch_norm") || {
    printf 'GENESIS: no matching Linux (%s) release asset found for %s\n' "$arch_norm" "$repo" >&2
    return 1
  }

  dl_url=$(gh_release_proxy_url "$asset_url")
  tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/genesis-gh.XXXXXXXX") || return 1
  archive="$tmpdir/$(basename -- "${asset_url%%\?*}")"

  if ! gh_release_http_get "$dl_url" "$archive"; then
    rm -rf -- "$tmpdir"
    printf 'GENESIS: failed to download %s\n' "$dl_url" >&2
    return 1
  fi

  case $archive in
    *.tar.gz|*.tgz)
      tar -xzf "$archive" -C "$tmpdir" || { rm -rf -- "$tmpdir"; return 1; }
      ;;
    *.tar.xz)
      tar -xJf "$archive" -C "$tmpdir" || { rm -rf -- "$tmpdir"; return 1; }
      ;;
    *.zip)
      if command -v unzip >/dev/null 2>&1; then
        unzip -qo "$archive" -d "$tmpdir" || { rm -rf -- "$tmpdir"; return 1; }
      else
        rm -rf -- "$tmpdir"
        printf 'GENESIS: unzip required to extract %s\n' "$archive" >&2
        return 1
      fi
      ;;
    *)
      chmod +x "$archive"
      ;;
  esac

  found_bin=$(find "$tmpdir" -type f -name "$bin" ! -name '*.tar.*' ! -name '*.zip' -print -quit 2>/dev/null) || found_bin=''
  if [[ -z $found_bin && -x $archive && ! $archive =~ \.(tar\.gz|tgz|tar\.xz|zip)$ ]]; then
    found_bin=$archive
  fi
  if [[ -z $found_bin ]]; then
    rm -rf -- "$tmpdir"
    printf 'GENESIS: binary "%s" not found in release archive for %s\n' "$bin" "$repo" >&2
    return 1
  fi

  mkdir -p -- "$HOME/.local/bin"
  install -m 0755 "$found_bin" "$HOME/.local/bin/$bin" || {
    cp "$found_bin" "$HOME/.local/bin/$bin" && chmod +x "$HOME/.local/bin/$bin"
  } || {
    rm -rf -- "$tmpdir"
    return 1
  }

  rm -rf -- "$tmpdir"
  system_init_env
}

script_provider_available() {
  gh_release_has_downloader || apt_is_available
}

script_unavail_reason() {
  printf 'curl/wget not found\n'
}

script_validate_url() {
  [[ $1 =~ ^https://[^[:space:]]+$ ]]
}

script_cli_label() {
  printf 'official install script: %s\n' "$1"
}

script_install_item() {
  local url=$1 tmp_script rc=0
  if ! gh_release_has_downloader; then
    printf 'GENESIS: curl or wget is required to run %s\n' "$url" >&2
    return 1
  fi
  tmp_script=$(mktemp "${TMPDIR:-/tmp}/genesis-script.XXXXXXXX") || return 1
  if ! gh_release_http_get "$url" "$tmp_script"; then
    rm -f -- "$tmp_script"
    return 1
  fi
  chmod +x "$tmp_script"
  if [[ $url == *dotnet-install.sh* ]]; then
    /bin/bash "$tmp_script" --channel LTS --install-dir "$HOME/.dotnet" || rc=$?
  else
    /bin/bash "$tmp_script" || rc=$?
  fi
  rm -f -- "$tmp_script"
  ((rc == 0)) || return "$rc"
  system_init_env
  hash -r
}

gh_release_register_plugins() {
  registry_register_provider gh-release 20 gh_release_is_available gh_release_unavail_reason \
    gh_release_noop '' gh_release_install_item gh_release_noop \
    gh_release_validate_spec gh_release_cli_label '' gh_release_missing_prereq_ids
  registry_register_provider script 25 script_provider_available script_unavail_reason \
    gh_release_noop '' script_install_item gh_release_noop \
    script_validate_url script_cli_label '' gh_release_missing_prereq_ids
}
