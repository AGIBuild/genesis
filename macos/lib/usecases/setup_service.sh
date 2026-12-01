# Use-case layer: pure application orchestration (zero ANSI / zero terminal formatting).
# Depends only on Domain & Port Registries; all presentation is delegated via presenter_emit.

SUMMARY_INSTALLED=()
SUMMARY_ALREADY=()
SUMMARY_MANUAL=()
SUMMARY_FAILED=()
SUMMARY_DOTFILES='skipped'

service_reset_summary() {
  SUMMARY_INSTALLED=()
  SUMMARY_ALREADY=()
  SUMMARY_MANUAL=()
  SUMMARY_FAILED=()
  SUMMARY_DOTFILES='skipped'
}

service_refresh_all_inventories() {
  local strict=${1:-false} i fn seen=' '
  for ((i = 0; i < PROV_COUNT; i++)); do
    fn=${PROV_REFRESH_FNS[i]}
    [[ -n $fn ]] || continue
    if [[ $seen == *" $fn "* ]]; then continue; fi
    seen="$seen$fn "
    if ! "$fn"; then
      if [[ $strict == true ]]; then
        presenter_emit error "failed to query ${PROV_SCHEMES[i]} inventory"
        return 1
      fi
    fi
  done
  return 0
}

# Chain of Responsibility: cached package-manager fast path (for cmd) -> primary detector -> provider fallback detector.
inventory_item_version() {
  local idx=$1 detect=${CATALOG_DETECTS[$1]} auto=${CATALOG_AUTOS[$1]}
  local det_scheme=${detect%%:*} det_arg=${detect#*:}
  local auto_scheme=${auto%%:*} auto_arg=${auto#*:}
  local fb_scheme='' d_idx version=''

  case $auto_scheme in
    brew) fb_scheme=formula ;;
    cask) fb_scheme=cask ;;
  esac

  if [[ $det_scheme == cmd && -n $fb_scheme ]]; then
    if d_idx=$(registry_find_detector "$fb_scheme"); then
      version=$("${DET_FNS[d_idx]}" "$auto_arg" 2>/dev/null) || version=''
    fi
  fi

  if [[ -z $version ]]; then
    if d_idx=$(registry_find_detector "$det_scheme"); then
      version=$("${DET_FNS[d_idx]}" "$det_arg" 2>/dev/null) || version=''
    fi
  fi

  if [[ -z $version && -n $fb_scheme && $fb_scheme != "$det_scheme" ]]; then
    if d_idx=$(registry_find_detector "$fb_scheme"); then
      version=$("${DET_FNS[d_idx]}" "$auto_arg" 2>/dev/null) || version=''
    fi
  fi

  [[ -n $version ]] || return 1
  printf '%s\n' "$version"
}

EXPANDED_INDICES=()
AUTO_ADDED_PREREQ_INDICES=()

service_index_in_list() {
  local target=$1 item
  shift
  for item in "$@"; do
    if ((item == target)); then return 0; fi
  done
  return 1
}

# Automatically includes missing catalog prerequisites required by selected items (e.g., dotnet-sdk for dotnet-tool, git + node for npx-skill).
service_expand_prerequisites() {
  EXPANDED_INDICES=("$@")
  AUTO_ADDED_PREREQ_INDICES=()
  local changed=true idx scheme p_idx prereq_fn prereq_out prereq_id req_idx

  while $changed; do
    changed=false
    for idx in ${EXPANDED_INDICES[@]+"${EXPANDED_INDICES[@]}"}; do
      scheme=${CATALOG_AUTOS[idx]%%:*}
      p_idx=$(registry_find_provider "$scheme") || continue
      prereq_fn=${PROV_PREREQ_FNS[p_idx]}
      [[ -n $prereq_fn ]] || continue
      prereq_out=$("$prereq_fn" "$idx" 2>/dev/null) || prereq_out=''
      [[ -n $prereq_out ]] || continue
      while IFS= read -r prereq_id || [[ -n $prereq_id ]]; do
        prereq_id=$(catalog_trim "$prereq_id")
        [[ -n $prereq_id ]] || continue
        req_idx=$(catalog_find_id "$prereq_id" 2>/dev/null) || continue
        if inventory_item_version "$req_idx" >/dev/null 2>&1; then
          continue
        fi
        if ! service_index_in_list "$req_idx" ${EXPANDED_INDICES[@]+"${EXPANDED_INDICES[@]}"}; then
          EXPANDED_INDICES+=("$req_idx")
          AUTO_ADDED_PREREQ_INDICES+=("$req_idx")
          changed=true
        fi
      done <<< "$prereq_out"
    done
  done
}

# Automatically bootstraps missing provider runtimes (e.g., Homebrew + Xcode CLT) before starting the live install board.
service_ensure_provider_bootstraps() {
  local -a indices=("$@")
  local p idx scheme avail_fn bootstrap_fn seen_fn=' ' needed

  for ((p = 0; p < PROV_COUNT; p++)); do
    scheme=${PROV_SCHEMES[p]}
    needed=false
    for idx in ${indices[@]+"${indices[@]}"}; do
      if [[ ${CATALOG_AUTOS[idx]%%:*} == "$scheme" ]]; then
        needed=true
        break
      fi
    done
    $needed || continue

    avail_fn=${PROV_AVAIL_FNS[p]}
    bootstrap_fn=${PROV_BOOTSTRAP_FNS[p]}
    [[ -n $bootstrap_fn ]] || continue
    if "$avail_fn"; then continue; fi
    if [[ $seen_fn == *" $bootstrap_fn "* ]]; then continue; fi
    seen_fn="$seen_fn$bootstrap_fn "

    presenter_emit bootstrap_provider_start "$scheme"
    if "$bootstrap_fn"; then
      service_refresh_all_inventories false
      presenter_emit bootstrap_provider_done "$scheme"
    else
      presenter_emit bootstrap_provider_failed "$scheme"
    fi
  done
}

# Executes registered Provider Strategies ordered by priority, emitting live per-item status transitions.
service_install_auto_indices() {
  local -a indices=("$@") sorted_p=() ordered_indices=() group_indices=() group_args=()
  local p i step best_p idx auto scheme arg avail_fn unavail_fn sync_fn single_fn refresh_fn
  local total_items=0 current_step=0 t0 elapsed ver
  local -a visited=()

  ((${#indices[@]} > 0)) || return 0

  service_expand_prerequisites "${indices[@]}"
  if ((${#AUTO_ADDED_PREREQ_INDICES[@]} > 0)); then
    for idx in "${AUTO_ADDED_PREREQ_INDICES[@]}"; do
      presenter_emit prereq_auto_added "${CATALOG_NAMES[idx]}" "${CATALOG_AUTOS[idx]}"
    done
  fi
  indices=("${EXPANDED_INDICES[@]}")
  total_items=${#indices[@]}

  service_ensure_provider_bootstraps "${indices[@]}"

  for ((p = 0; p < PROV_COUNT; p++)); do visited[p]=0; done
  for ((step = 0; step < PROV_COUNT; step++)); do
    best_p=-1
    for ((p = 0; p < PROV_COUNT; p++)); do
      if ((visited[p] == 0)); then
        if ((best_p < 0)); then
          best_p=$p
        elif ((PROV_PRIORITIES[p] < PROV_PRIORITIES[best_p])); then
          best_p=$p
        fi
      fi
    done
    visited[best_p]=1
    sorted_p+=("$best_p")
    scheme=${PROV_SCHEMES[best_p]}
    for idx in "${indices[@]}"; do
      if [[ ${CATALOG_AUTOS[idx]%%:*} == "$scheme" ]]; then
        ordered_indices+=("$idx")
      fi
    done
  done

  presenter_emit batch_plan_init "${ordered_indices[@]}"

  for p in "${sorted_p[@]}"; do
    scheme=${PROV_SCHEMES[p]}
    group_indices=()
    group_args=()
    for idx in "${indices[@]}"; do
      auto=${CATALOG_AUTOS[idx]}
      if [[ ${auto%%:*} == "$scheme" ]]; then
        group_indices+=("$idx")
        group_args+=("${auto#*:}")
      fi
    done
    ((${#group_indices[@]} > 0)) || continue

    avail_fn=${PROV_AVAIL_FNS[p]}
    unavail_fn=${PROV_UNAVAIL_REASONS[p]}
    sync_fn=${PROV_SYNC_FNS[p]}
    single_fn=${PROV_SINGLE_FNS[p]}
    refresh_fn=${PROV_REFRESH_FNS[p]}

    if ! "$avail_fn"; then
      local reason
      reason=$("$unavail_fn")
      for idx in "${group_indices[@]}"; do
        current_step=$((current_step + 1))
        presenter_emit install_item_failed "$current_step" "$total_items" "${CATALOG_NAMES[idx]}" "$reason" '0s'
        SUMMARY_FAILED+=("${CATALOG_NAMES[idx]} ($reason)")
      done
      continue
    fi

    [[ -n $sync_fn ]] && "$sync_fn"

    for ((i = 0; i < ${#group_indices[@]}; i++)); do
      idx=${group_indices[i]}
      arg=${group_args[i]}
      current_step=$((current_step + 1))
      t0=$(date +%s)
      presenter_emit install_item_start "$current_step" "$total_items" "${CATALOG_NAMES[idx]}" "${CATALOG_AUTOS[idx]}"
      if runner_exec "$current_step" "$single_fn" "$arg" "$idx"; then
        [[ -n $refresh_fn ]] && { "$refresh_fn" || true; }
        hash -r
        ver=$(inventory_item_version "$idx" 2>/dev/null) || ver='installed'
        elapsed="$(( $(date +%s) - t0 ))s"
        SUMMARY_INSTALLED+=("${CATALOG_NAMES[idx]}")
        presenter_emit install_item_done "$current_step" "$total_items" "${CATALOG_NAMES[idx]}" "$ver" "$elapsed"
      else
        elapsed="$(( $(date +%s) - t0 ))s"
        SUMMARY_FAILED+=("${CATALOG_NAMES[idx]}")
        presenter_emit install_item_failed "$current_step" "$total_items" "${CATALOG_NAMES[idx]}" 'install command failed' "$elapsed"
      fi
    done
  done

  presenter_emit batch_plan_finish
}

service_open_official_indices() {
  local idx dmg page name
  for idx in "$@"; do
    name=${CATALOG_NAMES[idx]}
    dmg=${CATALOG_DMGS[idx]}
    page=${CATALOG_PAGES[idx]}
    if [[ $dmg != - ]]; then
      if system_download_and_open_installer "${CATALOG_IDS[idx]}" "$dmg" "$page"; then
        presenter_emit installer_opened "$name" "$LAST_INSTALLER_FILE"
        SUMMARY_MANUAL+=("$name (installer)")
      else
        SUMMARY_FAILED+=("$name (installer)")
      fi
    else
      if system_open_url "$page"; then
        presenter_emit website_opened "$name" "$page"
        SUMMARY_MANUAL+=("$name (website)")
      else
        SUMMARY_FAILED+=("$name (website)")
      fi
    fi
  done
}

service_install_config_target() {
  local key=$1 c_idx label state_fn apply_fn state
  c_idx=$(registry_find_config "$key") || return 1
  label=${CFG_LABELS[c_idx]}
  state_fn=${CFG_STATE_FNS[c_idx]}
  apply_fn=${CFG_APPLY_FNS[c_idx]}

  state=$("$state_fn")
  case $state in
    unavailable:*)
      presenter_emit config_status skipped "$label" "${state#unavailable:}"
      return 0
      ;;
    template|preserved|configured:*)
      presenter_emit config_status preserved "$label" ''
      return 0
      ;;
    missing)
      if [[ -n $apply_fn ]] && "$apply_fn"; then
        presenter_emit config_status created "$label" ''
        return 0
      fi
      SUMMARY_FAILED+=("$label")
      return 1
      ;;
    outdated|outdated:*)
      if [[ -n $apply_fn ]] && "$apply_fn"; then
        presenter_emit config_status updated "$label" ''
        return 0
      fi
      SUMMARY_FAILED+=("$label")
      return 1
      ;;
  esac
}

service_config_key_selected() {
  local key=$1 csv=$2 tok
  [[ -n $csv ]] || return 1
  if [[ $csv == all ]]; then
    [[ $key != git_identity ]]
    return $?
  fi
  IFS=',' read -r -a _p_toks <<< "$csv"
  for tok in "${_p_toks[@]}"; do
    tok=$(catalog_trim "$tok")
    if [[ $tok == "$key" ]]; then return 0; fi
  done
  return 1
}

service_handle_dotfiles() {
  local mode=$1 personalize_csv=${2:-} c_idx key label state_fn apply_fn state missing_count=0 created_count=0 rc=0

  presenter_emit newline_section "Tool & System Personalization ($mode)"

  for ((c_idx = 0; c_idx < CFG_COUNT; c_idx++)); do
    key=${CFG_KEYS[c_idx]}
    if [[ ${CFG_INTERACTIVE_ONLY[c_idx]} == true ]] && ! service_config_key_selected "$key" "$personalize_csv"; then
      continue
    fi
    label=${CFG_LABELS[c_idx]}
    state_fn=${CFG_STATE_FNS[c_idx]}
    apply_fn=${CFG_APPLY_FNS[c_idx]}
    state=$("$state_fn")

    case $state in
      unavailable:*)
        presenter_emit config_status skipped "$label" "${state#unavailable:}"
        ;;
      template)
        presenter_emit config_status template "$label" ''
        ;;
      preserved)
        presenter_emit config_status preserved "$label" ''
        ;;
      configured:*)
        presenter_emit config_status configured "$label" "${state#configured:}"
        ;;
      missing)
        missing_count=$((missing_count + 1))
        case $mode in
          plan)
            presenter_emit config_status missing_plan "$label" ''
            ;;
          check)
            presenter_emit config_status missing_check "$label" ''
            rc=1
            ;;
          apply)
            if [[ -n $apply_fn ]] && "$apply_fn"; then
              presenter_emit config_status created "$label" ''
              created_count=$((created_count + 1))
            else
              presenter_emit error "failed to configure $label"
              SUMMARY_FAILED+=("$label")
              rc=1
            fi
            ;;
        esac
        ;;
      outdated|outdated:*)
        missing_count=$((missing_count + 1))
        case $mode in
          plan)
            presenter_emit config_status outdated_plan "$label" "${state#outdated:}"
            ;;
          check)
            presenter_emit config_status outdated_check "$label" "${state#outdated:}"
            rc=1
            ;;
          apply)
            if [[ -n $apply_fn ]] && "$apply_fn"; then
              presenter_emit config_status updated "$label" ''
              created_count=$((created_count + 1))
            else
              presenter_emit error "failed to update $label"
              SUMMARY_FAILED+=("$label")
              rc=1
            fi
            ;;
        esac
        ;;
    esac
  done

  if ((rc != 0)); then
    SUMMARY_DOTFILES='missing or failed'
  elif ((created_count > 0)); then
    SUMMARY_DOTFILES="created $created_count file(s)"
  elif ((missing_count > 0)); then
    SUMMARY_DOTFILES="$missing_count missing"
  else
    SUMMARY_DOTFILES='preserved / up to date'
  fi
  return "$rc"
}

service_run_cli() {
  local mode=$1 app_source=$2 packages_only=$3 personalize_csv=$4
  shift 4
  local -a indices=("$@") auto_queue=() official_queue=()
  local idx name desc version method detail p_idx exit_code=0 strict_inv=true

  service_reset_summary
  [[ $mode == plan ]] && strict_inv=false
  service_refresh_all_inventories "$strict_inv" || return 1

  presenter_emit section "Software ($mode)"
  for idx in ${indices[@]+"${indices[@]}"}; do
    name=${CATALOG_NAMES[idx]}
    desc=${CATALOG_DESCS[idx]}
    method=$(catalog_resolve_method "$idx" "$app_source")
    if version=$(inventory_item_version "$idx"); then
      presenter_emit software_installed "$name" "$version" "$desc" "${CATALOG_IDS[idx]}"
      SUMMARY_ALREADY+=("$name ($version)")
      continue
    fi

    case $method in
      dmg)
        detail="official DMG: ${CATALOG_DMGS[idx]}"
        official_queue+=("$idx")
        ;;
      website)
        detail="official download page: ${CATALOG_PAGES[idx]}"
        official_queue+=("$idx")
        ;;
      *)
        p_idx=$(registry_find_provider "$method")
        detail=$("${PROV_CLI_LABEL_FNS[p_idx]}" "${CATALOG_AUTOS[idx]#*:}")
        auto_queue+=("$idx")
        ;;
    esac

    presenter_emit software_missing "$name" "$detail" "$desc" "${CATALOG_IDS[idx]}"
    if [[ $mode == check ]]; then exit_code=1; fi
  done

  if [[ $mode == apply ]]; then
    if ((${#auto_queue[@]} > 0)); then
      service_install_auto_indices "${auto_queue[@]}"
    fi
    if ((${#official_queue[@]} > 0)); then
      service_open_official_indices "${official_queue[@]}"
    fi
    if ((${#SUMMARY_FAILED[@]} > 0)); then exit_code=1; fi
  fi

  if ! $packages_only || [[ -n $personalize_csv ]]; then
    if ! service_handle_dotfiles "$mode" "$personalize_csv"; then
      exit_code=1
    fi
  fi

  return "$exit_code"
}
