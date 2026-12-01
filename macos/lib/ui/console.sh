# UI layer: interactive setup wizard, status/version menus, prompts, and summary report.

MENU_ROW_TYPES=()
MENU_ROW_LABELS=()
MENU_ROW_SOURCES=()
MENU_ROW_EXTRAS=()
MENU_ROW_CAT_IDX=()
MENU_ROW_PRECHECKED=()
MENU_ROW_GROUPS=()
MENU_ROW_META_KIND=()
MENU_ROW_META_REF=()
MENU_ROW_META_TAG=()
MENU_ROW_META_EXTRA_KEY=()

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
  MENU_ROW_GROUPS=()
  MENU_ROW_META_KIND=()
  MENU_ROW_META_REF=()
  MENU_ROW_META_TAG=()
  MENU_ROW_META_EXTRA_KEY=()
}

ui_add_menu_row() {
  MENU_ROW_TYPES+=("$1")
  MENU_ROW_LABELS+=("$2")
  MENU_ROW_SOURCES+=("$3")
  MENU_ROW_EXTRAS+=("$4")
  MENU_ROW_CAT_IDX+=("$5")
  MENU_ROW_PRECHECKED+=("${6:-0}")
  MENU_ROW_GROUPS+=("${7:-}")
  MENU_ROW_META_KIND+=("${8:-}")
  MENU_ROW_META_REF+=("${9:-}")
  MENU_ROW_META_TAG+=("${10:-}")
  MENU_ROW_META_EXTRA_KEY+=("${11:-}")
}

ui_localize_menu_rows() {
  local r count=${#MENU_ROW_TYPES[@]} kind ref tag desc method extra_k
  for ((r = 0; r < count; r++)); do
    kind=${MENU_ROW_META_KIND[r]}
    ref=${MENU_ROW_META_REF[r]}
    tag=${MENU_ROW_META_TAG[r]}
    extra_k=${MENU_ROW_META_EXTRA_KEY[r]}
    case $kind in
      group)
        MENU_ROW_LABELS[r]=$(i18n_group_label "$ref")
        ;;
      item_auto)
        MENU_ROW_LABELS[r]=$(i18n_item_name "${CATALOG_IDS[ref]}" "${CATALOG_NAMES[ref]}")
        desc=$(i18n_item_desc "${CATALOG_IDS[ref]}" "${CATALOG_DESCS[ref]}")
        if [[ -n $desc ]]; then
          MENU_ROW_SOURCES[r]="$desc [$tag]"
        else
          MENU_ROW_SOURCES[r]="$tag"
        fi
        ;;
      item_official)
        MENU_ROW_LABELS[r]=$(i18n_item_name "${CATALOG_IDS[ref]}" "${CATALOG_NAMES[ref]}")
        if [[ $tag == dmg ]]; then
          method=$(i18n_t ui.method.official_dmg 'Official DMG')
        else
          method=$(i18n_t ui.method.official_page 'Official Download Page')
        fi
        desc=$(i18n_item_desc "${CATALOG_IDS[ref]}" "${CATALOG_DESCS[ref]}")
        if [[ -n $desc ]]; then
          MENU_ROW_SOURCES[r]="$desc [$method]"
        else
          MENU_ROW_SOURCES[r]="$method"
        fi
        ;;
      config)
        MENU_ROW_SOURCES[r]=$(i18n_cfg_desc "${CFG_KEYS[ref]}" "${CFG_DESCS[ref]}")
        case $extra_k in
          template)         MENU_ROW_EXTRAS[r]=$(i18n_t ui.badge.template 'GENESIS template') ;;
          preserved)        MENU_ROW_EXTRAS[r]=$(i18n_t ui.badge.preserved 'existing file preserved') ;;
          update_available) MENU_ROW_EXTRAS[r]=$(i18n_t ui.badge.update_available 'update available') ;;
        esac
        ;;
    esac
  done
}

ui_localize_single_rows() {
  local r
  SINGLE_ROW_IDS=('custom')
  SINGLE_ROW_TITLES=("$(i18n_role_title custom 'Custom (Manual)')")
  SINGLE_ROW_DESCS=("$(i18n_role_desc custom 'No pre-selection; freely pick any software, AI skills, or configs')")
  for ((r = 0; r < ROLE_COUNT; r++)); do
    SINGLE_ROW_IDS+=("${ROLE_IDS[r]}")
    SINGLE_ROW_TITLES+=("${ROLE_IDS[r]} · ${ROLE_TITLES[r]}")
    SINGLE_ROW_DESCS+=("$(i18n_role_desc "${ROLE_IDS[r]}" "${ROLE_DESCS[r]}")")
  done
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
  local os_ver arch brew_state clt_state git_id lang_name
  os_ver=$(sw_vers -productVersion 2>/dev/null || printf 'macOS')
  arch=$(uname -m)
  if brew_is_available; then
    brew_state="${C_GREEN}$(i18n_t ui.preflight.ready 'ready')${C_RESET}"
  else
    brew_state="${C_YELLOW}$(i18n_t ui.preflight.not_installed 'not installed')${C_RESET} ${C_DIM}$(i18n_t ui.preflight.will_auto_install '(will auto-install)')${C_RESET}"
  fi
  if system_has_clt; then
    clt_state="${C_GREEN}$(i18n_t ui.preflight.ready 'ready')${C_RESET}"
  else
    clt_state="${C_YELLOW}$(i18n_t ui.preflight.not_detected 'not detected')${C_RESET} ${C_DIM}$(i18n_t ui.preflight.installed_with_brew '(installed with Homebrew)')${C_RESET}"
  fi
  if git_id=$(dotfiles_git_identity_summary 2>/dev/null); then
    git_id="${C_CYAN}${git_id}${C_RESET}"
  else
    git_id="${C_YELLOW}$(i18n_t ui.preflight.not_configured 'not configured')${C_RESET}"
  fi
  lang_name=$(i18n_t lang.name 'English')

  printf '%s============================================================%s\n' "$C_BLUE_BOLD" "$C_RESET"
  printf '%s%s%s\n' "$C_BOLD" "$(i18n_t ui.banner.macos 'GENESIS macOS Interactive Setup')" "$C_RESET"
  printf '%s============================================================%s\n' "$C_BLUE_BOLD" "$C_RESET"
  printf '  macOS:     %s%s (%s)%s\n' "$C_CYAN" "$os_ver" "$arch" "$C_RESET"
  printf '  Homebrew:  %s\n' "$brew_state"
  printf '  Xcode CLT: %s\n' "$clt_state"
  printf '  Git user:  %s\n' "$git_id"
  printf '  %s  %s%s%s %s(l · --lang)%s\n' "$(i18n_t ui.preflight.lang_label 'Language:')" "$C_CYAN" "$lang_name" "$C_RESET" "$C_DIM" "$C_RESET"
}

ui_build_auto_menu() {
  local profile i version auto scheme p_idx avail_fn unavail_fn source_tag printed_header
  ui_reset_menu_rows

  for profile in "${CATALOG_PROFILE_LIST[@]}"; do
    printed_header=false
    for ((i = 0; i < CATALOG_COUNT; i++)); do
      [[ ${CATALOG_PROFILES[i]} == "$profile" ]] || continue
      catalog_has_auto "$i" || continue
      if ! $printed_header; then
        ui_add_menu_row group "$profile" '' '' -1 0 "$profile" group "$profile" '' ''
        printed_header=true
      fi

      auto=${CATALOG_AUTOS[i]}
      scheme=${auto%%:*}
      case $scheme in
        brew|cask) source_tag="$auto" ;;
        *)         source_tag="$scheme" ;;
      esac

      p_idx=$(registry_find_provider "$scheme")
      avail_fn=${PROV_AVAIL_FNS[p_idx]}
      unavail_fn=${PROV_UNAVAIL_REASONS[p_idx]}

      if version=$(inventory_item_version "$i"); then
        ui_add_menu_row installed "${CATALOG_NAMES[i]}" '' "$version" "$i" 0 "$profile" item_auto "$i" "$source_tag" ''
      elif ! "$avail_fn"; then
        ui_add_menu_row unavailable "${CATALOG_NAMES[i]}" '' "$("$unavail_fn")" "$i" 0 "$profile" item_auto "$i" "$source_tag" ''
      else
        local pre=0
        ui_is_item_preselected "$i" && pre=1
        ui_add_menu_row selectable "${CATALOG_NAMES[i]}" '' '' "$i" "$pre" "$profile" item_auto "$i" "$source_tag" ''
      fi
    done
  done
  ui_localize_menu_rows
}

ui_build_official_menu() {
  local profile i version method_key printed_header
  ui_reset_menu_rows

  for profile in "${CATALOG_PROFILE_LIST[@]}"; do
    printed_header=false
    for ((i = 0; i < CATALOG_COUNT; i++)); do
      [[ ${CATALOG_PROFILES[i]} == "$profile" ]] || continue
      catalog_has_official "$i" || continue
      if ! $printed_header; then
        ui_add_menu_row group "$profile" '' '' -1 0 "$profile" group "$profile" '' ''
        printed_header=true
      fi

      if [[ ${CATALOG_DMGS[i]} != - ]]; then
        method_key='dmg'
      else
        method_key='page'
      fi

      if version=$(inventory_item_version "$i"); then
        ui_add_menu_row installed "${CATALOG_NAMES[i]}" '' "$version" "$i" 0 "$profile" item_official "$i" "$method_key" ''
      else
        local pre=0
        ui_is_item_preselected "$i" && pre=1
        ui_add_menu_row selectable "${CATALOG_NAMES[i]}" '' '' "$i" "$pre" "$profile" item_official "$i" "$method_key" ''
      fi
    done
  done
  ui_localize_menu_rows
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
    ui_add_menu_row group "$g" '' '' -1 0 "$g" group "$g" '' ''
    for ((c_idx = 0; c_idx < CFG_COUNT; c_idx++)); do
      [[ ${CFG_GROUPS[c_idx]} == "$g" ]] || continue
      state=$("${CFG_STATE_FNS[c_idx]}")
      case $state in
        unavailable:*)
          ui_add_menu_row unavailable "${CFG_LABELS[c_idx]}" '' "${state#unavailable:}" -1 0 "$g" config "$c_idx" '' ''
          ;;
        template)
          ui_add_menu_row installed "${CFG_LABELS[c_idx]}" '' '' -1 0 "$g" config "$c_idx" '' template
          ;;
        preserved)
          ui_add_menu_row installed "${CFG_LABELS[c_idx]}" '' '' -1 0 "$g" config "$c_idx" '' preserved
          ;;
        configured:*)
          ui_add_menu_row installed "${CFG_LABELS[c_idx]}" '' "${state#configured:}" -1 0 "$g" config "$c_idx" '' ''
          ;;
        missing)
          local pre=0
          ui_is_config_preselected "$c_idx" && pre=1
          ui_add_menu_row selectable "${CFG_LABELS[c_idx]}" '' '' "${#CONFIG_ACTION_KEYS[@]}" "$pre" "$g" config "$c_idx" '' ''
          CONFIG_ACTION_KEYS+=("${CFG_KEYS[c_idx]}")
          ;;
        outdated|outdated:*)
          local pre=0
          ui_is_config_preselected "$c_idx" && pre=1
          ui_add_menu_row selectable "${CFG_LABELS[c_idx]}" '' '' "${#CONFIG_ACTION_KEYS[@]}" "$pre" "$g" config "$c_idx" '' update_available
          CONFIG_ACTION_KEYS+=("${CFG_KEYS[c_idx]}")
          ;;
      esac
    done
  done
  ui_localize_menu_rows
}

ui_print_summary() {
  printf '\n%s============================================================%s\n' "$C_BLUE_BOLD" "$C_RESET"
  printf '%s%s%s\n' "$C_BOLD" "$(i18n_t ui.summary.title 'Setup Summary')" "$C_RESET"
  printf '%s============================================================%s\n' "$C_BLUE_BOLD" "$C_RESET"
  printf '  %s %s%d%s\n' "$(i18n_t ui.summary.installed_auto 'Installed automatically:')" "$C_GREEN" "${#SUMMARY_INSTALLED[@]}" "$C_RESET"
  if ((${#SUMMARY_INSTALLED[@]} > 0)); then
    local item
    for item in "${SUMMARY_INSTALLED[@]}"; do printf '    %s✓ %s%s\n' "$C_GREEN" "$item" "$C_RESET"; done
  fi
  printf '  %s %s%d%s\n' "$(i18n_t ui.summary.official_opened 'Official downloads opened:')" "$C_CYAN" "${#SUMMARY_MANUAL[@]}" "$C_RESET"
  if ((${#SUMMARY_MANUAL[@]} > 0)); then
    local item
    for item in "${SUMMARY_MANUAL[@]}"; do printf '    %s→ %s%s\n' "$C_CYAN" "$item" "$C_RESET"; done
    printf '    %s%s%s\n' "$C_DIM" "$(i18n_t ui.summary.official_hint_macos '(Finish installing opened apps, then run "./macos/bootstrap.sh check" to verify.)')" "$C_RESET"
  fi
  printf '  %s %s%s%s\n' "$(i18n_t ui.summary.personalization 'Personalization & config:')" "$C_CYAN" "$SUMMARY_DOTFILES" "$C_RESET"
  if ((${#SUMMARY_FAILED[@]} > 0)); then
    local item
    printf '  %s%s%s\n' "$C_RED" "$(i18n_t ui.summary.failed 'Failed items: {0}' "${#SUMMARY_FAILED[@]}")" "$C_RESET"
    for item in "${SUMMARY_FAILED[@]}"; do printf '    %s! %s%s\n' "$C_RED" "$item" "$C_RESET"; done
  fi
}

ui_ensure_prerequisites() {
  if brew_is_available; then
    return 0
  fi

  printf '\n'
  theme_section "$(i18n_t ui.stage.prereq '0. Required Prerequisites')"
  printf '  %s%s%s\n' "$C_YELLOW" "$(i18n_t ui.prereq.brew_required 'Homebrew is required for automatic installation of software and dependent tools.')" "$C_RESET"
  if ! system_has_clt; then
    printf '  %s%s%s\n' "$C_DIM" "$(i18n_t ui.prereq.clt_note 'Xcode Command Line Tools will also be installed automatically by Homebrew.')" "$C_RESET"
  fi
  if tui_confirm "$(i18n_t ui.prereq.install_brew_prompt 'Install Homebrew now?')" true; then
    presenter_emit bootstrap_provider_start brew
    if brew_install_official; then
      service_refresh_all_inventories false
      presenter_emit bootstrap_provider_done brew
    else
      presenter_emit bootstrap_provider_failed brew
      SUMMARY_FAILED+=('Homebrew')
    fi
  else
    printf '  %s%s%s\n' "$C_DIM" "$(i18n_t ui.prereq.brew_skipped 'Skipped Homebrew installation (automatic packages will remain unavailable).')" "$C_RESET"
  fi
}

ui_select_role_preset() {
  local only_csv=$1 p13n_csv=$2
  shift 2
  local -a cli_profiles=("$@")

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
    printf '\n  %s%s%s %s%s%s %s%s%s\n' \
      "$C_CYAN" "$(i18n_t ui.role.preselected 'Role / profile pre-selected:')" "$C_RESET" \
      "$C_MAGENTA_BOLD" "$label_list" "$C_RESET" \
      "$C_DIM" "$(i18n_t ui.role.toggle_hint '(all items remain visible — toggle freely with Space)')" "$C_RESET"
    return 0
  fi

  if ((ROLE_COUNT == 0)); then
    return 0
  fi

  printf '\n'
  ui_localize_single_rows
  tui_run_single_select ui_localize_single_rows ui.stage.role_preset 'Role Preset (pre-selects items; you can freely customize every stage)'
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
  ui_build_auto_menu
  tui_run_checkbox_menu ui_localize_menu_rows ui.stage.auto.macos '1. Automatic installation (versions from this Mac)'
  if ((${#SELECTED_INDICES[@]} > 0)); then
    service_expand_prerequisites "${SELECTED_INDICES[@]}"
    printf '%s\n' "$(i18n_t ui.wizard.selected_auto 'Selected for automatic installation:')"
    for idx in "${SELECTED_INDICES[@]}"; do
      printf '  %s● %s%s %s[%s]%s\n' "$C_MAGENTA_BOLD" "$(i18n_item_name "${CATALOG_IDS[idx]}" "${CATALOG_NAMES[idx]}")" "$C_RESET" "$C_DIM" "${CATALOG_PROFILES[idx]}" "$C_RESET"
    done
    if ((${#AUTO_ADDED_PREREQ_INDICES[@]} > 0)); then
      printf '%s\n' "$(i18n_t ui.wizard.auto_added_prereqs 'Auto-added required prerequisites:')"
      for idx in "${AUTO_ADDED_PREREQ_INDICES[@]}"; do
        printf '  %s● %s%s %s[%s · %s]%s\n' "$C_CYAN" "$(i18n_item_name "${CATALOG_IDS[idx]}" "${CATALOG_NAMES[idx]}")" "$C_RESET" "$C_DIM" "${CATALOG_PROFILES[idx]}" "$(i18n_t ui.badge.required 'required')" "$C_RESET"
      done
    fi
    if tui_confirm "$(i18n_t ui.wizard.confirm_auto 'Install these {0} item(s) automatically?' "${#EXPANDED_INDICES[@]}")" true; then
      service_install_auto_indices "${EXPANDED_INDICES[@]}"
      service_refresh_all_inventories false
    fi
  fi

  printf '\n'
  ui_build_official_menu
  tui_run_checkbox_menu ui_localize_menu_rows ui.stage.official '2. Official downloads (finish installation yourself)'
  if ((${#SELECTED_INDICES[@]} > 0)); then
    printf '%s\n' "$(i18n_t ui.wizard.selected_official 'Selected official downloads:')"
    for idx in "${SELECTED_INDICES[@]}"; do
      printf '  %s● %s%s\n' "$C_MAGENTA_BOLD" "$(i18n_item_name "${CATALOG_IDS[idx]}" "${CATALOG_NAMES[idx]}")" "$C_RESET"
    done
    if tui_confirm "$(i18n_t ui.wizard.confirm_official 'Open official installers or download pages for these {0} item(s)?' "${#SELECTED_INDICES[@]}")" true; then
      service_open_official_indices "${SELECTED_INDICES[@]}"
    fi
  fi

  printf '\n'
  ui_build_config_menu
  tui_run_checkbox_menu ui_localize_menu_rows ui.stage.personalize.macos '3. Tool & System Personalization (existing files are never overwritten)'
  if ((${#SELECTED_INDICES[@]} > 0)); then
    local cfg_key c_idx created_any=0
    printf '%s\n' "$(i18n_t ui.wizard.selected_config 'Selected configuration items:')"
    for idx in "${SELECTED_INDICES[@]}"; do
      cfg_key=${CONFIG_ACTION_KEYS[idx]}
      c_idx=$(registry_find_config "$cfg_key")
      printf '  %s● %s%s\n' "$C_MAGENTA_BOLD" "${CFG_LABELS[c_idx]}" "$C_RESET"
    done
    if tui_confirm "$(i18n_t ui.wizard.confirm_config_create 'Create these {0} missing configuration item(s)?' "${#SELECTED_INDICES[@]}")" true; then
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
              printf '%s%s%s\n' "$C_GREEN" "$(i18n_t ui.wizard.git_saved 'Saved local Git identity to ~/.gitconfig.local.')" "$C_RESET"
              created_any=$((created_any + 1))
            else
              SUMMARY_FAILED+=('Git local identity')
            fi
          else
            printf '%s\n' "$(i18n_t ui.wizard.git_skipped 'Skipped local Git identity (name or email was empty).')"
          fi
        else
          if service_install_config_target "$cfg_key"; then
            created_any=$((created_any + 1))
          fi
        fi
      done
      SUMMARY_DOTFILES=$(i18n_t ui.summary.configured_n 'configured {0} item(s)' "$created_any")
    fi
  else
    SUMMARY_DOTFILES=$(i18n_t ui.summary.preserved 'preserved / unchanged')
  fi

  if [[ $upgrade_skills == true ]]; then
    printf '\n'
    theme_section "$(i18n_t ui.stage.upgrade_skills 'Upgrading installed global AI Agent Skills')"
    if agent_skill_upgrade_all; then
      SUMMARY_INSTALLED+=('Global AI Skills (upgraded)')
    else
      SUMMARY_FAILED+=('Global AI Skills upgrade')
    fi
  fi

  ui_print_summary
  ((${#SUMMARY_FAILED[@]} == 0))
}
