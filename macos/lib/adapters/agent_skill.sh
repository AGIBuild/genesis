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
  local spec=$1 source=${1%%#*}
  [[ $spec =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*#(\*|[a-z0-9][a-z0-9._-]*)$ ]] || return 1
  [[ "/$source/" != *'/../'* && "/$source/" != *'/./'* ]]
}

agent_skill_cli_label() {
  local source=${1%%#*} skill_name=${1#*#}
  printf 'npx skills: %s (%s)\n' "$source" "$skill_name"
}

agent_skill_detect_version() {
  local spec=$1 source=${1%%#*} skill_name=${1#*#}
  local owner='' rest='' repo='' subpath=''
  local lock_file="$HOME/.agents/.skill-lock.json"
  local matches='' entry_name='' entry_ver='' count=0 first_ver='' unit='skills'

  owner=${source%%/*}
  rest=${source#*/}
  if [[ $rest == */* ]]; then
    repo="$owner/${rest%%/*}"
    subpath="${rest#*/}"
  else
    repo="$source"
  fi

  [[ -f $lock_file ]] || return 1
  if [[ $skill_name != '*' ]]; then
    [[ -f "$HOME/.agents/skills/$skill_name/SKILL.md" ]] || return 1
  else
    [[ -d "$HOME/.agents/skills" ]] || return 1
  fi

  matches=$(awk -v target="$skill_name" -v repo="$repo" -v subpath="$subpath" '
    { buf = buf " " $0 }
    END {
      if (!match(buf, /"skills"[[:space:]]*:[[:space:]]*\{/)) exit 1
      rest = substr(buf, RSTART + RLENGTH)
      found = 0
      while (1) {
        sub(/^[[:space:],]*/, "", rest)
        if (substr(rest, 1, 1) == "}" || length(rest) == 0) break
        if (!match(rest, /^"[^"]+"[[:space:]]*:[[:space:]]*\{/)) break
        hdr = substr(rest, RSTART, RLENGTH)
        entry = hdr
        sub(/^"/, "", entry)
        sub(/"[[:space:]]*:[[:space:]]*\{$/, "", entry)
        rest = substr(rest, RSTART + RLENGTH)

        depth = 1
        block = ""
        while (depth > 0 && match(rest, /[{}]/)) {
          ch = substr(rest, RSTART, 1)
          if (ch == "{") {
            depth++
            block = block substr(rest, 1, RSTART)
          } else {
            depth--
            if (depth > 0) block = block substr(rest, 1, RSTART)
            else block = block substr(rest, 1, RSTART - 1)
          }
          rest = substr(rest, RSTART + 1)
        }
        if (depth != 0) break

        if (target != "*" && entry != target) continue

        src = ""
        if (match(block, /"source"[[:space:]]*:[[:space:]]*"[^"]*"/)) {
          src = substr(block, RSTART, RLENGTH)
          sub(/^"source"[[:space:]]*:[[:space:]]*"/, "", src)
          sub(/"$/, "", src)
        }
        if (src != repo) continue

        if (length(subpath) > 0) {
          sp = ""
          if (match(block, /"skillPath"[[:space:]]*:[[:space:]]*"[^"]*"/)) {
            sp = substr(block, RSTART, RLENGTH)
            sub(/^"skillPath"[[:space:]]*:[[:space:]]*"/, "", sp)
            sub(/"$/, "", sp)
          }
          if (substr(sp, 1, length(subpath) + 1) != subpath "/") continue
        }

        ver = "tracked"
        if (match(block, /"commit"[[:space:]]*:[[:space:]]*"[0-9a-fA-F]+"/)) {
          sha = substr(block, RSTART, RLENGTH)
          sub(/^"commit"[[:space:]]*:[[:space:]]*"/, "", sha)
          sub(/"$/, "", sha)
          if (length(sha) >= 7) ver = substr(sha, 1, 7)
          else if (length(sha) > 0) ver = sha
        }
        printf "%s\t%s\n", entry, ver
        found = 1
        if (target != "*") break
      }
      exit(found ? 0 : 1)
    }
  ' "$lock_file") || return 1

  while IFS=$'\t' read -r entry_name entry_ver; do
    [[ -n $entry_name ]] || continue
    [[ -f "$HOME/.agents/skills/$entry_name/SKILL.md" ]] || continue
    if ((count == 0)); then
      first_ver=$entry_ver
    fi
    count=$((count + 1))
  done <<< "$matches"

  ((count > 0)) || return 1

  if [[ $skill_name != '*' ]]; then
    printf '%s\n' "$first_ver"
    return 0
  fi

  ((count == 1)) && unit='skill'
  if [[ -n $first_ver && $first_ver != tracked ]]; then
    printf '%s · %d %s\n' "$first_ver" "$count" "$unit"
  else
    printf '%d %s\n' "$count" "$unit"
  fi
}

agent_skill_install_single() {
  local spec=$1 source=${1%%#*} skill_name=${1#*#}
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
    "$npx_bin" --yes skills add "$source" -g -s "$skill_name" -a "${agents_arr[@]}" -y
  else
    "$npx_bin" --yes skills add "$source" -g -s "$skill_name" -y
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
