# UI layer: interactive setup wizard, status/version menus, prompts, and summary report.

MENU_ROW_TYPES=()
MENU_ROW_LABELS=()
MENU_ROW_SOURCES=()
MENU_ROW_EXTRAS=()
MENU_ROW_CAT_IDX=()
MENU_ROW_PRECHECKED=()

SINGLE_ROW_IDS=()
SINGLE_ROW_TITLES=()
SINGLE_ROW_DESCS=()

WIZARD_PRESELECT_INDICES=()
WIZARD_PRESELECT_P13N=''
WIZARD_ROLE_ACTIVE=false

ui_reset_menu_rows() {
  MENU_ROW_TYPES=()
  MENU_ROW_LABELS=()
  MENU_ROW_SOURCES=()
  MENU_ROW_EXTRAS=()
  MENU_ROW_CAT_IDX=()
  MENU_ROW_PRECHECKED=()
}

ui_add_menu_row() {
  MENU_ROW_TYPES+=("$1")
  MENU_ROW_LABELS+=("$2")
  MENU_ROW_SOURCES+=("$3")
  MENU_ROW_EXTRAS+=("$4")
  MENU_ROW_CAT_IDX+=("$5")
  MENU_ROW_PRECHECKED+=("${6:-0}")
}

ui_is_item_preselected() {
  local target=$1 idx
  if ((${#WIZARD_PRESELECT_INDICES[@]} == 0)); then return 1; fi
  for idx in "${WIZARD_PRESELECT_INDICES[@]}"; do
    if ((idx == target)); then return 0; fi
  done
  return 1
}

ui_is_config_preselected() {
  local c_idx=$1 key=${CFG_KEYS[$1]}
  if [[ -n $WIZARD_PRESELECT_P13N ]] && service_config_key_selected "$key" "$WIZARD_PRESELECT_P13N"; then
    return 0
  fi
  if $WIZARD_ROLE_ACTIVE && [[ ${CFG_INTERACTIVE_ONLY[c_idx]} == false ]]; then
    return 0
  fi
  return 1
}

ui_print_preflight() {
  local os_ver arch brew_state clt_state git_id
  os_ver=$(sw_vers -productVersion 2>/dev/null || printf 'macOS')
  arch=$(uname -m)
  if brew_is_available; then
    brew_state="${C_GREEN}ready${C_RESET}"
  else
    brew_state="${C_YELLOW}not installed${C_RESET} ${C_DIM}(will auto-install)${C_RESET}"
  fi
  if system_has_clt; then
    clt_state="${C_GREEN}ready${C_RESET}"
  else
    clt_state="${C_YELLOW}not detected${C_RESET} ${C_DIM}(installed with Homebrew)${C_RESET}"
  fi
  if git_id=$(dotfiles_git_identity_summary 2>/dev/null); then
    git_id="${C_CYAN}${git_id}${C_RESET}"
  else
    git_id="${C_YELLOW}not configured${C_RESET}"
  fi

  printf '%s============================================================%s\n' "$C_BLUE_BOLD" "$C_RESET"
  printf '%sGENESIS macOS Interactive Setup%s\n' "$C_BOLD" "$C_RESET"
  printf '%s============================================================%s\n' "$C_BLUE_BOLD" "$C_RESET"
  printf '  macOS:     %s%s (%s)%s\n' "$C_CYAN" "$os_ver" "$arch" "$C_RESET"
  printf '  Homebrew:  %s\n' "$brew_state"
  printf '  Xcode CLT: %s\n' "$clt_state"
  printf '  Git user:  %s\n' "$git_id"
}

ui_build_auto_menu() {
  local profile i version auto scheme p_idx avail_fn unavail_fn source_tag desc row_summary printed_header
  ui_reset_menu_rows

  for profile in "${CATALOG_PROFILE_LIST[@]}"; do
    printed_header=false
    for ((i = 0; i < CATALOG_COUNT; i++)); do
      [[ ${CATALOG_PROFILES[i]} == "$profile" ]] || continue
      catalog_has_auto "$i" || continue
      if ! $printed_header; then
        ui_add_menu_row group "$profile" '' '' -1
        printed_header=true
      fi

      auto=${CATALOG_AUTOS[i]}
      scheme=${auto%%:*}
      case $scheme in
        brew|cask) source_tag="$auto" ;;
        *)         source_tag="$scheme" ;;
      esac
      desc=${CATALOG_DESCS[i]}
      if [[ -n $desc ]]; then
        row_summary="$desc [$source_tag]"
      else
        row_summary="$source_tag"
      fi

      p_idx=$(registry_find_provider "$scheme")
      avail_fn=${PROV_AVAIL_FNS[p_idx]}
      unavail_fn=${PROV_UNAVAIL_REASONS[p_idx]}

      if version=$(inventory_item_version "$i"); then
        ui_add_menu_row installed "${CATALOG_NAMES[i]}" "$row_summary" "$version" "$i" 0
      elif ! "$avail_fn"; then
        ui_add_menu_row unavailable "${CATALOG_NAMES[i]}" "$row_summary" "$("$unavail_fn")" "$i" 0
      else
        local pre=0
        ui_is_item_preselected "$i" && pre=1
        ui_add_menu_row selectable "${CATALOG_NAMES[i]}" "$row_summary" '' "$i" "$pre"
      fi
    done
  done
}

ui_build_official_menu() {
  local profile i version method desc row_summary printed_header
  ui_reset_menu_rows

  for profile in "${CATALOG_PROFILE_LIST[@]}"; do
    printed_header=false
    for ((i = 0; i < CATALOG_COUNT; i++)); do
      [[ ${CATALOG_PROFILES[i]} == "$profile" ]] || continue
      catalog_has_official "$i" || continue
      if ! $printed_header; then
        ui_add_menu_row group "$profile" '' '' -1
        printed_header=true
      fi

      if [[ ${CATALOG_DMGS[i]} != - ]]; then
        method='官方 DMG'
      else
        method='官方下载页'
      fi
      desc=${CATALOG_DESCS[i]}
      if [[ -n $desc ]]; then
        row_summary="$desc [$method]"
      else
        row_summary="$method"
      fi

      if version=$(inventory_item_version "$i"); then
        ui_add_menu_row installed "${CATALOG_NAMES[i]}" "$row_summary" "$version" "$i" 0
      else
        local pre=0
        ui_is_item_preselected "$i" && pre=1
        ui_add_menu_row selectable "${CATALOG_NAMES[i]}" "$row_summary" '' "$i" "$pre"
      fi
    done
  done
}

ui_build_config_menu() {
  local c_idx g state seen_groups='|'
  local -a groups=()
  ui_reset_menu_rows
  CONFIG_ACTION_KEYS=()

  for ((c_idx = 0; c_idx < CFG_COUNT; c_idx++)); do
    g=${CFG_GROUPS[c_idx]}
    if [[ $seen_groups != *"|$g|"* ]]; then
      seen_groups="${seen_groups}${g}|"
      groups+=("$g")
    fi
  done

  for g in "${groups[@]}"; do
    ui_add_menu_row group "$g" '' '' -1
    for ((c_idx = 0; c_idx < CFG_COUNT; c_idx++)); do
      [[ ${CFG_GROUPS[c_idx]} == "$g" ]] || continue
      state=$("${CFG_STATE_FNS[c_idx]}")
      case $state in
        unavailable:*)
          ui_add_menu_row unavailable "${CFG_LABELS[c_idx]}" "${CFG_DESCS[c_idx]}" "${state#unavailable:}" -1
          ;;
        template)
          ui_add_menu_row installed "${CFG_LABELS[c_idx]}" "${CFG_DESCS[c_idx]}" 'GENESIS template' -1
          ;;
        preserved)
          ui_add_menu_row installed "${CFG_LABELS[c_idx]}" "${CFG_DESCS[c_idx]}" 'existing file preserved' -1
          ;;
        configured:*)
          ui_add_menu_row installed "${CFG_LABELS[c_idx]}" "${CFG_DESCS[c_idx]}" "${state#configured:}" -1
          ;;
        missing)
          local pre=0
          ui_is_config_preselected "$c_idx" && pre=1
          ui_add_menu_row selectable "${CFG_LABELS[c_idx]}" "${CFG_DESCS[c_idx]}" '' "${#CONFIG_ACTION_KEYS[@]}" "$pre"
          CONFIG_ACTION_KEYS+=("${CFG_KEYS[c_idx]}")
          ;;
        outdated|outdated:*)
          local pre=0
          ui_is_config_preselected "$c_idx" && pre=1
          ui_add_menu_row selectable "${CFG_LABELS[c_idx]}" "${CFG_DESCS[c_idx]}" 'update available' "${#CONFIG_ACTION_KEYS[@]}" "$pre"
          CONFIG_ACTION_KEYS+=("${CFG_KEYS[c_idx]}")
          ;;
      esac
    done
  done
}

ui_print_summary() {
  printf '\n%s============================================================%s\n' "$C_BLUE_BOLD" "$C_RESET"
  printf '%sSetup Summary%s\n' "$C_BOLD" "$C_RESET"
  printf '%s============================================================%s\n' "$C_BLUE_BOLD" "$C_RESET"
  printf '  Installed automatically: %s%d%s\n' "$C_GREEN" "${#SUMMARY_INSTALLED[@]}" "$C_RESET"
  if ((${#SUMMARY_INSTALLED[@]} > 0)); then
    local item
    for item in "${SUMMARY_INSTALLED[@]}"; do printf '    %s✓ %s%s\n' "$C_GREEN" "$item" "$C_RESET"; done
  fi
  printf '  Official downloads opened: %s%d%s\n' "$C_CYAN" "${#SUMMARY_MANUAL[@]}" "$C_RESET"
  if ((${#SUMMARY_MANUAL[@]} > 0)); then
    local item
    for item in "${SUMMARY_MANUAL[@]}"; do printf '    %s→ %s%s\n' "$C_CYAN" "$item" "$C_RESET"; done
    printf '    %s(Finish installing opened apps, then run "./macos/bootstrap.sh check" to verify.)%s\n' "$C_DIM" "$C_RESET"
  fi
  printf '  Personalization & config: %s%s%s\n' "$C_CYAN" "$SUMMARY_DOTFILES" "$C_RESET"
  if ((${#SUMMARY_FAILED[@]} > 0)); then
    local item
    printf '  %sFailed items: %d%s\n' "$C_RED" "${#SUMMARY_FAILED[@]}" "$C_RESET"
    for item in "${SUMMARY_FAILED[@]}"; do printf '    %s! %s%s\n' "$C_RED" "$item" "$C_RESET"; done
  fi
}

ui_ensure_prerequisites() {
  if brew_is_available; then
    return 0
  fi

  printf '\n'
  theme_section '0. Required Prerequisites'
  printf '  %sHomebrew is required for automatic installation of software and dependent tools.%s\n' "$C_YELLOW" "$C_RESET"
  if ! system_has_clt; then
    printf '  %sXcode Command Line Tools will also be installed automatically by Homebrew.%s\n' "$C_DIM" "$C_RESET"
  fi
  if tui_confirm 'Install Homebrew now?' true; then
    presenter_emit bootstrap_provider_start brew
    if brew_install_official; then
      service_refresh_all_inventories false
      presenter_emit bootstrap_provider_done brew
    else
      presenter_emit bootstrap_provider_failed brew
      SUMMARY_FAILED+=('Homebrew')
    fi
  else
    printf '  %sSkipped Homebrew installation (automatic packages will remain unavailable).%s\n' "$C_DIM" "$C_RESET"
  fi
}

ui_select_role_preset() {
  local only_csv=$1 p13n_csv=$2
  shift 2
  local -a cli_profiles=("$@")
  local r

  WIZARD_PRESELECT_INDICES=()
  WIZARD_PRESELECT_P13N=$p13n_csv
  WIZARD_ROLE_ACTIVE=false

  if [[ -n $only_csv ]] || ((${#cli_profiles[@]} > 0)); then
    catalog_filter_indices "$only_csv" ${cli_profiles[@]+"${cli_profiles[@]}"} || return 1
    WIZARD_PRESELECT_INDICES=(${FILTERED_INDICES[@]+"${FILTERED_INDICES[@]}"})
    WIZARD_ROLE_ACTIVE=true
    if [[ -z $WIZARD_PRESELECT_P13N ]] && ((${#cli_profiles[@]} > 0)); then
      WIZARD_PRESELECT_P13N=$(role_resolve_personalize_csv "${cli_profiles[@]}")
    fi
    local label_list=''
    if ((${#cli_profiles[@]} > 0)); then label_list="${cli_profiles[*]}"; fi
    if [[ -n $only_csv ]]; then label_list="${label_list:+$label_list + }$only_csv"; fi
    printf '\n  %sRole / profile pre-selected:%s %s%s%s %s(all items remain visible — toggle freely with Space)%s\n' \
      "$C_CYAN" "$C_RESET" "$C_MAGENTA_BOLD" "$label_list" "$C_RESET" "$C_DIM" "$C_RESET"
    return 0
  fi

  if ((ROLE_COUNT == 0)); then
    return 0
  fi

  printf '\n'
  theme_section 'Role Preset (pre-selects items; you can freely customize every stage)'
  SINGLE_ROW_IDS=('custom')
  SINGLE_ROW_TITLES=('Custom (Manual)')
  SINGLE_ROW_DESCS=('不预勾选，在完整软件与 AI Skills 列表中按需自由选择')
  for ((r = 0; r < ROLE_COUNT; r++)); do
    SINGLE_ROW_IDS+=("${ROLE_IDS[r]}")
    SINGLE_ROW_TITLES+=("${ROLE_IDS[r]} · ${ROLE_TITLES[r]}")
    SINGLE_ROW_DESCS+=("${ROLE_DESCS[r]}")
  done

  tui_run_single_select
  if [[ -n $SELECTED_SINGLE_ID && $SELECTED_SINGLE_ID != custom ]]; then
    catalog_filter_indices '' "$SELECTED_SINGLE_ID" || return 1
    WIZARD_PRESELECT_INDICES=(${FILTERED_INDICES[@]+"${FILTERED_INDICES[@]}"})
    WIZARD_ROLE_ACTIVE=true
    if [[ -z $WIZARD_PRESELECT_P13N ]]; then
      WIZARD_PRESELECT_P13N=$(role_resolve_personalize_csv "$SELECTED_SINGLE_ID")
    fi
  fi
  return 0
}

ui_run_wizard() {
  local root_dir=$1 only_csv=${2:-} p13n_csv=${3:-} upgrade_skills=${4:-false} idx git_name git_email
  shift $(( $# >= 4 ? 4 : $# ))
  local -a cli_profiles=("$@")

  [[ -t 0 ]] || {
    printf 'GENESIS: setup requires an interactive terminal\n' >&2
    return 1
  }

  service_reset_summary
  service_refresh_all_inventories false
  ui_print_preflight
  ui_ensure_prerequisites
  ui_select_role_preset "$only_csv" "$p13n_csv" ${cli_profiles[@]+"${cli_profiles[@]}"} || return 1

  printf '\n'
  theme_section '1. Automatic installation (versions from this Mac)'
  ui_build_auto_menu
  tui_run_checkbox_menu
  if ((${#SELECTED_INDICES[@]} > 0)); then
    service_expand_prerequisites "${SELECTED_INDICES[@]}"
    printf 'Selected for automatic installation:\n'
    for idx in "${SELECTED_INDICES[@]}"; do
      printf '  %s● %s%s %s[%s]%s\n' "$C_MAGENTA_BOLD" "${CATALOG_NAMES[idx]}" "$C_RESET" "$C_DIM" "${CATALOG_PROFILES[idx]}" "$C_RESET"
    done
    if ((${#AUTO_ADDED_PREREQ_INDICES[@]} > 0)); then
      printf 'Auto-added required prerequisites:\n'
      for idx in "${AUTO_ADDED_PREREQ_INDICES[@]}"; do
        printf '  %s● %s%s %s[%s · required]%s\n' "$C_CYAN" "${CATALOG_NAMES[idx]}" "$C_RESET" "$C_DIM" "${CATALOG_PROFILES[idx]}" "$C_RESET"
      done
    fi
    if tui_confirm "Install these ${#EXPANDED_INDICES[@]} item(s) automatically?" true; then
      service_install_auto_indices "${EXPANDED_INDICES[@]}"
      service_refresh_all_inventories false
    fi
  fi

  printf '\n'
  theme_section '2. Official downloads (finish installation yourself)'
  ui_build_official_menu
  tui_run_checkbox_menu
  if ((${#SELECTED_INDICES[@]} > 0)); then
    printf 'Selected official downloads:\n'
    for idx in "${SELECTED_INDICES[@]}"; do
      printf '  %s● %s%s\n' "$C_MAGENTA_BOLD" "${CATALOG_NAMES[idx]}" "$C_RESET"
    done
    if tui_confirm "Open official installers or download pages for these ${#SELECTED_INDICES[@]} item(s)?" true; then
      service_open_official_indices "${SELECTED_INDICES[@]}"
    fi
  fi

  printf '\n'
  theme_section '3. Tool & System Personalization (existing files are never overwritten)'
  ui_build_config_menu
  tui_run_checkbox_menu
  if ((${#SELECTED_INDICES[@]} > 0)); then
    local cfg_key c_idx created_any=0
    printf 'Selected configuration items:\n'
    for idx in "${SELECTED_INDICES[@]}"; do
      cfg_key=${CONFIG_ACTION_KEYS[idx]}
      c_idx=$(registry_find_config "$cfg_key")
      printf '  %s● %s%s\n' "$C_MAGENTA_BOLD" "${CFG_LABELS[c_idx]}" "$C_RESET"
    done
    if tui_confirm "Create these ${#SELECTED_INDICES[@]} missing configuration item(s)?" true; then
      for idx in "${SELECTED_INDICES[@]}"; do
        cfg_key=${CONFIG_ACTION_KEYS[idx]}
        if [[ $cfg_key == git_identity ]]; then
          printf 'Git user.name: '
          IFS= read -r git_name || git_name=''
          printf 'Git user.email: '
          IFS= read -r git_email || git_email=''
          git_name=$(catalog_trim "$git_name")
          git_email=$(catalog_trim "$git_email")
          if [[ -n $git_name && -n $git_email ]]; then
            if dotfiles_write_local_git_identity "$git_name" "$git_email"; then
              printf '%sSaved local Git identity to ~/.gitconfig.local.%s\n' "$C_GREEN" "$C_RESET"
              created_any=$((created_any + 1))
            else
              SUMMARY_FAILED+=('Git local identity')
            fi
          else
            printf 'Skipped local Git identity (name or email was empty).\n'
          fi
        else
          if service_install_config_target "$cfg_key"; then
            created_any=$((created_any + 1))
          fi
        fi
      done
      SUMMARY_DOTFILES="configured $created_any item(s)"
    fi
  else
    SUMMARY_DOTFILES='preserved / unchanged'
  fi

  if [[ $upgrade_skills == true ]]; then
    printf '\n'
    theme_section 'Upgrading installed global AI Agent Skills'
    if agent_skill_upgrade_all; then
      SUMMARY_INSTALLED+=('Global AI Skills (upgraded)')
    else
      SUMMARY_FAILED+=('Global AI Skills upgrade')
    fi
  fi

  ui_print_summary
  ((${#SUMMARY_FAILED[@]} == 0))
}
