# Adapter layer: Global AI Agent Skills (~/.agents/skills via `npx skills`) discovery, lockfile tracking, and installation.

agent_skill_find_npx() {
  if command -v npx >/dev/null 2>&1; then
    command -v npx
  elif [[ -x "$HOME/.local/share/mise/shims/npx" ]]; then
    printf '%s\n' "$HOME/.local/share/mise/shims/npx"
  else
    return 1
  fi
}

agent_skill_is_ready() {
  agent_skill_find_npx >/dev/null 2>&1 && system_has_working_git
}

agent_skill_provider_available() {
  agent_skill_is_ready || brew_is_available
}

agent_skill_unavail_reason() {
  if ! agent_skill_find_npx >/dev/null 2>&1; then
    printf 'Node.js (npx) not installed\n'
  else
    printf 'git not available\n'
  fi
}

agent_skill_missing_prereqs() {
  local idx=${1:-}
  if ! system_has_working_git; then
    printf 'git\n'
  fi
  if ! agent_skill_find_npx >/dev/null 2>&1; then
    printf 'node\n'
  fi
  if [[ -n $idx && ${CATALOG_IDS[idx]:-} == ffmpeg-skill ]] && ! command -v ffmpeg >/dev/null 2>&1; then
    printf 'ffmpeg\n'
  fi
}

agent_skill_validate_spec() {
  [[ $1 =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+#[a-z0-9][a-z0-9._-]*$ ]]
}

agent_skill_cli_label() {
  local repo=${1%%#*} skill_name=${1#*#}
  printf 'npx skills: %s (%s)\n' "$repo" "$skill_name"
}

agent_skill_detect_version() {
  local spec=$1 repo=${1%%#*} skill_name=${1#*#}
  local skill_md="$HOME/.agents/skills/$skill_name/SKILL.md"
  local lock_file="$HOME/.agents/.skill-lock.json"

  [[ -f $skill_md && -f $lock_file ]] || return 1

  awk -v name="$skill_name" -v repo="$repo" '
    { buf = buf " " $0 }
    END {
      key = "\"" name "\""
      pos = index(buf, key)
      while (pos > 0) {
        rest = substr(buf, pos + length(key))
        if (rest ~ /^[[:space:]]*:[[:space:]]*\{/) {
          sub(/^[[:space:]]*:[[:space:]]*\{/, "", rest)
          end_brace = index(rest, "}")
          if (end_brace > 0) {
            block = substr(rest, 1, end_brace - 1)
            if (match(block, /"source"[[:space:]]*:[[:space:]]*"[^"]*"/)) {
              pair = substr(block, RSTART, RLENGTH)
              sub(/^"source"[[:space:]]*:[[:space:]]*"/, "", pair)
              sub(/"$/, "", pair)
              if (pair == repo) {
                ver = "tracked"
                if (match(block, /"commit"[[:space:]]*:[[:space:]]*"[0-9a-fA-F]+"/)) {
                  sha = substr(block, RSTART, RLENGTH)
                  sub(/^"commit"[[:space:]]*:[[:space:]]*"/, "", sha)
                  sub(/"$/, "", sha)
                  if (length(sha) >= 7) ver = substr(sha, 1, 7)
                  else if (length(sha) > 0) ver = sha
                }
                print ver
                found = 1
                break
              }
            }
          }
        }
        buf = substr(buf, pos + length(key))
        pos = index(buf, key)
      }
      exit(found ? 0 : 1)
    }
  ' "$lock_file"
}

agent_skill_install_single() {
  local spec=$1 repo=${1%%#*} skill_name=${1#*#}
  local npx_bin='' npx_dir='' agents_csv=${GENESIS_SKILL_AGENTS:-codex,cursor,github-copilot}
  local -a agents_arr=() _raw_agents=()
  local _ag

  if ! npx_bin=$(agent_skill_find_npx); then
    printf 'GENESIS: Node.js (npx) is required before installing skill "%s"\n' "$skill_name" >&2
    return 1
  fi
  if ! system_has_working_git; then
    printf 'GENESIS: git is required before installing skill "%s"\n' "$skill_name" >&2
    return 1
  fi

  npx_dir=$(dirname -- "$npx_bin")
  if [[ -n $npx_dir && ":$PATH:" != *":$npx_dir:"* ]]; then
    export PATH="$npx_dir:$PATH"
  fi

  IFS=',' read -r -a _raw_agents <<< "$agents_csv"
  for _ag in ${_raw_agents[@]+"${_raw_agents[@]}"}; do
    _ag=$(catalog_trim "$_ag")
    [[ -n $_ag ]] && agents_arr+=("$_ag")
  done

  if ((${#agents_arr[@]} > 0)); then
    "$npx_bin" --yes skills add "$repo" -g -s "$skill_name" -a "${agents_arr[@]}" -y
  else
    "$npx_bin" --yes skills add "$repo" -g -s "$skill_name" -y
  fi
}

agent_skill_upgrade_all() {
  local npx_bin='' npx_dir=''
  if ! npx_bin=$(agent_skill_find_npx); then
    printf 'GENESIS: Node.js (npx) is required to upgrade global skills\n' >&2
    return 1
  fi
  if ! system_has_working_git; then
    printf 'GENESIS: git is required to upgrade global skills\n' >&2
    return 1
  fi
  npx_dir=$(dirname -- "$npx_bin")
  if [[ -n $npx_dir && ":$PATH:" != *":$npx_dir:"* ]]; then
    export PATH="$npx_dir:$PATH"
  fi
  "$npx_bin" --yes skills update -g -y
}

agent_skill_noop() {
  return 0
}

agent_skill_register_plugins() {
  # Priority 25 ensures Homebrew (10/11) installs git, Node.js, and FFmpeg before npx skills runs.
  registry_register_provider npx-skill 25 agent_skill_provider_available agent_skill_unavail_reason \
    agent_skill_noop '' agent_skill_install_single agent_skill_noop \
    agent_skill_validate_spec agent_skill_cli_label '' agent_skill_missing_prereqs
  registry_register_detector npx-skill agent_skill_detect_version agent_skill_validate_spec
}
