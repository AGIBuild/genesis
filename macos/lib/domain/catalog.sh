# Domain layer: declarative catalog schema, validation, and channel resolution.

CATALOG_COUNT=0
CATALOG_IDS=()
CATALOG_NAMES=()
CATALOG_PROFILES=()
CATALOG_AUTOS=()
CATALOG_DETECTS=()
CATALOG_DMGS=()
CATALOG_PAGES=()
CATALOG_DESCS=()
CATALOG_PROFILE_LIST=()

ROLE_COUNT=0
ROLE_IDS=()
ROLE_TITLES=()
ROLE_PROFILES=()
ROLE_EXTRA_IDS=()
ROLE_P13N_KEYS=()
ROLE_DESCS=()

catalog_trim() {
  local LC_ALL=C s=$1
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

catalog_has_profile() {
  local target=$1 p
  if ((${#CATALOG_PROFILE_LIST[@]} == 0)); then return 1; fi
  for p in "${CATALOG_PROFILE_LIST[@]}"; do
    if [[ $p == "$target" ]]; then return 0; fi
  done
  return 1
}

catalog_find_role() {
  local target=$1 i
  for ((i = 0; i < ROLE_COUNT; i++)); do
    if [[ ${ROLE_IDS[i]} == "$target" ]]; then
      printf '%d\n' "$i"
      return 0
    fi
  done
  return 1
}

catalog_has_role_or_profile() {
  local target=$1
  catalog_find_role "$target" >/dev/null 2>&1 || catalog_has_profile "$target"
}

roles_load() {
  local LC_ALL=C file=$1 line lineno=0 rest col
  local -a fields
  local rid rtitle rprofs rextra rp13n rdesc

  ROLE_COUNT=0
  ROLE_IDS=()
  ROLE_TITLES=()
  ROLE_PROFILES=()
  ROLE_EXTRA_IDS=()
  ROLE_P13N_KEYS=()
  ROLE_DESCS=()

  [[ -f $file ]] || return 0

  while IFS= read -r line || [[ -n $line ]]; do
    lineno=$((lineno + 1))
    col=$(catalog_trim "$line")
    case $col in ''|\#*) continue ;; esac

    fields=()
    rest="$line|"
    while [[ $rest == *'|'* ]]; do
      col=$(catalog_trim "${rest%%|*}")
      fields+=("$col")
      rest=${rest#*|}
    done

    if ((${#fields[@]} != 6)); then
      printf 'GENESIS: %s:%d: expected 6 pipe-separated columns in roles catalog, got %d\n' "$file" "$lineno" "${#fields[@]}" >&2
      return 1
    fi

    rid=${fields[0]}
    rtitle=${fields[1]}
    rprofs=${fields[2]}
    rextra=${fields[3]}
    rp13n=${fields[4]}
    rdesc=${fields[5]}

    [[ $rid =~ ^[a-z0-9][a-z0-9_-]*$ ]] || {
      printf 'GENESIS: %s:%d: invalid role id "%s"\n' "$file" "$lineno" "$rid" >&2
      return 1
    }
    [[ $rprofs == - ]] && rprofs=''
    [[ $rextra == - ]] && rextra=''
    [[ $rp13n == - ]] && rp13n=''

    ROLE_IDS+=("$rid")
    ROLE_TITLES+=("$rtitle")
    ROLE_PROFILES+=("$rprofs")
    ROLE_EXTRA_IDS+=("$rextra")
    ROLE_P13N_KEYS+=("$rp13n")
    ROLE_DESCS+=("$rdesc")
    ROLE_COUNT=$((ROLE_COUNT + 1))
  done < "$file"
}

catalog_find_id() {
  local target=$1 i
  for ((i = 0; i < CATALOG_COUNT; i++)); do
    if [[ ${CATALOG_IDS[i]} == "$target" ]]; then
      printf '%d\n' "$i"
      return 0
    fi
  done
  return 1
}

catalog_load() {
  local LC_ALL=C file=$1 line lineno=0 rest col i
  local -a fields
  local id name profile auto detect dmg page desc

  [[ -f $file ]] || {
    printf 'GENESIS: catalog file not found: %s\n' "$file" >&2
    return 1
  }

  CATALOG_COUNT=0
  CATALOG_IDS=()
  CATALOG_NAMES=()
  CATALOG_PROFILES=()
  CATALOG_AUTOS=()
  CATALOG_DETECTS=()
  CATALOG_DMGS=()
  CATALOG_PAGES=()
  CATALOG_DESCS=()
  CATALOG_PROFILE_LIST=()

  while IFS= read -r line || [[ -n $line ]]; do
    lineno=$((lineno + 1))
    col=$(catalog_trim "$line")
    case $col in ''|\#*) continue ;; esac

    fields=()
    rest="$line|"
    while [[ $rest == *'|'* ]]; do
      col=$(catalog_trim "${rest%%|*}")
      fields+=("$col")
      rest=${rest#*|}
    done

    if ((${#fields[@]} != 7 && ${#fields[@]} != 8)); then
      printf 'GENESIS: %s:%d: expected 7 or 8 pipe-separated columns, got %d\n' "$file" "$lineno" "${#fields[@]}" >&2
      return 1
    fi

    id=${fields[0]}
    name=${fields[1]}
    profile=${fields[2]}
    auto=${fields[3]}
    detect=${fields[4]}
    dmg=${fields[5]}
    page=${fields[6]}
    desc=${fields[7]:-}

    [[ $id =~ ^[a-z0-9][a-z0-9._-]*$ ]] || {
      printf 'GENESIS: %s:%d: invalid id "%s"\n' "$file" "$lineno" "$id" >&2
      return 1
    }
    if catalog_find_id "$id" >/dev/null 2>&1; then
      printf 'GENESIS: %s:%d: duplicate id "%s"\n' "$file" "$lineno" "$id" >&2
      return 1
    fi
    [[ -n $name ]] || {
      printf 'GENESIS: %s:%d: empty display name for "%s"\n' "$file" "$lineno" "$id" >&2
      return 1
    }
    [[ $profile =~ ^[a-z0-9][a-z0-9_-]*$ ]] || {
      printf 'GENESIS: %s:%d: invalid profile "%s"\n' "$file" "$lineno" "$profile" >&2
      return 1
    }
    if [[ $auto != - ]]; then
      if [[ $auto != *:* ]]; then
        printf 'GENESIS: %s:%d: invalid auto_source "%s"\n' "$file" "$lineno" "$auto" >&2
        return 1
      fi
      local auto_scheme=${auto%%:*} auto_arg=${auto#*:} p_idx
      if ! p_idx=$(registry_find_provider "$auto_scheme"); then
        printf 'GENESIS: %s:%d: unregistered auto_source provider "%s"\n' "$file" "$lineno" "$auto_scheme" >&2
        return 1
      fi
      if ! "${PROV_VALIDATE_FNS[p_idx]}" "$auto_arg"; then
        if [[ $auto_arg =~ @[0-9] ]]; then
          printf 'GENESIS: %s:%d: hardcoded version pin "%s" is not allowed; use the unversioned latest package\n' "$file" "$lineno" "$auto" >&2
        else
          printf 'GENESIS: %s:%d: invalid auto_source "%s"\n' "$file" "$lineno" "$auto" >&2
        fi
        return 1
      fi
    fi

    if [[ $detect != *:* ]]; then
      printf 'GENESIS: %s:%d: invalid detect spec "%s"\n' "$file" "$lineno" "$detect" >&2
      return 1
    fi
    local det_scheme=${detect%%:*} det_arg=${detect#*:} d_idx
    if ! d_idx=$(registry_find_detector "$det_scheme"); then
      printf 'GENESIS: %s:%d: unregistered detector "%s"\n' "$file" "$lineno" "$det_scheme" >&2
      return 1
    fi
    if ! "${DET_VALIDATE_FNS[d_idx]}" "$det_arg"; then
      printf 'GENESIS: %s:%d: invalid or version-pinned detect spec "%s"\n' "$file" "$lineno" "$detect" >&2
      return 1
    fi

    [[ $dmg == - || $dmg =~ ^https://[^[:space:]]+$ ]] || {
      printf 'GENESIS: %s:%d: invalid official_dmg URL "%s"\n' "$file" "$lineno" "$dmg" >&2
      return 1
    }
    if [[ $dmg != - && $dmg =~ [0-9]+\.[0-9]+\.[0-9]+ ]]; then
      printf 'GENESIS: %s:%d: hardcoded version in official_dmg "%s" is not allowed; use an evergreen URL or official_page\n' "$file" "$lineno" "$dmg" >&2
      return 1
    fi
    [[ $page == - || $page =~ ^https://[^[:space:]]+$ ]] || {
      printf 'GENESIS: %s:%d: invalid official_page URL "%s"\n' "$file" "$lineno" "$page" >&2
      return 1
    }
    if [[ $auto == - && $dmg == - && $page == - ]]; then
      printf 'GENESIS: %s:%d: "%s" has neither auto_source nor official download\n' "$file" "$lineno" "$id" >&2
      return 1
    fi
    if [[ $dmg != - && $page == - ]]; then
      printf 'GENESIS: %s:%d: "%s" defines official_dmg without a fallback official_page\n' "$file" "$lineno" "$id" >&2
      return 1
    fi

    CATALOG_IDS+=("$id")
    CATALOG_NAMES+=("$name")
    CATALOG_PROFILES+=("$profile")
    CATALOG_AUTOS+=("$auto")
    CATALOG_DETECTS+=("$detect")
    CATALOG_DMGS+=("$dmg")
    CATALOG_PAGES+=("$page")
    CATALOG_DESCS+=("$desc")
    CATALOG_COUNT=$((CATALOG_COUNT + 1))

    if ! catalog_has_profile "$profile"; then
      CATALOG_PROFILE_LIST+=("$profile")
    fi
  done < "$file"
}

catalog_has_auto() {
  [[ ${CATALOG_AUTOS[$1]} != - ]]
}

catalog_has_official() {
  [[ ${CATALOG_DMGS[$1]} != - || ${CATALOG_PAGES[$1]} != - ]]
}

catalog_resolve_method() {
  local idx=$1 app_source=$2 auto=${CATALOG_AUTOS[$1]}
  if [[ $app_source == official ]] && catalog_has_official "$idx"; then
    if [[ ${CATALOG_DMGS[idx]} != - ]]; then
      printf 'dmg\n'
    else
      printf 'website\n'
    fi
    return 0
  fi
  if [[ $auto != - ]]; then
    printf '%s\n' "${auto%%:*}"
    return 0
  fi
  if [[ ${CATALOG_DMGS[idx]} != - ]]; then
    printf 'dmg\n'
  else
    printf 'website\n'
  fi
}

catalog_append_unique_index() {
  local target=$1 existing
  if ((${#FILTERED_INDICES[@]} > 0)); then
    for existing in "${FILTERED_INDICES[@]}"; do
      if ((existing == target)); then return 0; fi
    done
  fi
  FILTERED_INDICES+=("$target")
}

catalog_filter_indices() {
  local only_csv=$1
  shift
  local -a profiles=("$@")
  local -a expanded_profs=() extra_id_list=()
  local token idx i p r_idx sub tok
  FILTERED_INDICES=()

  if [[ -n $only_csv ]]; then
    IFS=',' read -r -a tokens <<< "$only_csv"
    for token in "${tokens[@]}"; do
      token=$(catalog_trim "$token")
      [[ -n $token ]] || continue
      idx=$(catalog_find_id "$token") || {
        printf 'GENESIS: unknown software id "%s"\n' "$token" >&2
        return 1
      }
      catalog_append_unique_index "$idx"
    done
  fi

  if ((${#profiles[@]} > 0)); then
    for p in "${profiles[@]}"; do
      if r_idx=$(catalog_find_role "$p" 2>/dev/null); then
        if [[ -n ${ROLE_PROFILES[r_idx]} ]]; then
          IFS=',' read -r -a _rp_toks <<< "${ROLE_PROFILES[r_idx]}"
          for sub in ${_rp_toks[@]+"${_rp_toks[@]}"}; do
            sub=$(catalog_trim "$sub")
            [[ -n $sub ]] && expanded_profs+=("$sub")
          done
        fi
        if [[ -n ${ROLE_EXTRA_IDS[r_idx]} ]]; then
          IFS=',' read -r -a _re_toks <<< "${ROLE_EXTRA_IDS[r_idx]}"
          for tok in ${_re_toks[@]+"${_re_toks[@]}"}; do
            tok=$(catalog_trim "$tok")
            [[ -n $tok ]] && extra_id_list+=("$tok")
          done
        fi
      else
        expanded_profs+=("$p")
      fi
    done

    for ((i = 0; i < CATALOG_COUNT; i++)); do
      local item_matched=false
      for sub in ${expanded_profs[@]+"${expanded_profs[@]}"}; do
        if [[ ${CATALOG_PROFILES[i]} == "$sub" ]]; then
          item_matched=true
          break
        fi
      done
      if ! $item_matched; then
        for tok in ${extra_id_list[@]+"${extra_id_list[@]}"}; do
          if [[ ${CATALOG_IDS[i]} == "$tok" ]]; then
            item_matched=true
            break
          fi
        done
      fi
      if $item_matched; then
        catalog_append_unique_index "$i"
      fi
    done
  fi
  return 0
}

role_resolve_personalize_csv() {
  local p r_idx rp out='' tok
  for p in "$@"; do
    if r_idx=$(catalog_find_role "$p" 2>/dev/null); then
      rp=${ROLE_P13N_KEYS[r_idx]}
      [[ -n $rp ]] || continue
      if [[ $rp == all ]]; then
        printf 'all\n'
        return 0
      fi
      IFS=',' read -r -a _p_toks <<< "$rp"
      for tok in ${_p_toks[@]+"${_p_toks[@]}"}; do
        tok=$(catalog_trim "$tok")
        [[ -n $tok ]] || continue
        if [[ ",$out," != *",$tok,"* ]]; then
          out=${out:+$out,}$tok
        fi
      done
    fi
  done
  printf '%s\n' "$out"
}
