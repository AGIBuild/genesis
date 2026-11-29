# UI layer: interactive setup wizard for Linux (Ubuntu / Debian SBCs), preflight hardware summary, and report.

MENU_ROW_TYPES=()
MENU_ROW_LABELS=()
MENU_ROW_SOURCES=()
MENU_ROW_EXTRAS=()
MENU_ROW_CAT_IDX=()

ui_reset_menu_rows() {
  MENU_ROW_TYPES=()
  MENU_ROW_LABELS=()
  MENU_ROW_SOURCES=()
  MENU_ROW_EXTRAS=()
  MENU_ROW_CAT_IDX=()
}

ui_add_menu_row() {
  MENU_ROW_TYPES+=("$1")
  MENU_ROW_LABELS+=("$2")
  MENU_ROW_SOURCES+=("$3")
  MENU_ROW_EXTRAS+=("$4")
  MENU_ROW_CAT_IDX+=("$5")
}

ui_print_preflight() {
  local distro arch mem_mb mem_note apt_state git_id
  distro=$(system_distro_pretty)
  arch=$(system_arch_raw)
  mem_mb=$(system_mem_mb)
  if ((mem_mb > 0)); then
    if system_is_low_mem; then
      mem_note="${C_YELLOW}${mem_mb} MB (low-RAM SBC: recommend base + sbc + zram)${C_RESET}"
    else
      mem_note="${C_CYAN}${mem_mb} MB${C_RESET}"
    fi
  else
    mem_note="${C_DIM}unknown${C_RESET}"
  fi
  if apt_is_available; then
    apt_state="${C_GREEN}ready${C_RESET}"
  else
    apt_state="${C_YELLOW}not available${C_RESET}"
  fi
  if git_id=$(dotfiles_git_identity_summary 2>/dev/null); then
    git_id="${C_CYAN}${git_id}${C_RESET}"
  else
    git_id="${C_YELLOW}not configured${C_RESET}"
  fi

  printf '%s============================================================%s\n' "$C_BLUE_BOLD" "$C_RESET"
  printf '%sGENESIS Linux Interactive Setup (Ubuntu / Debian SBC)%s\n' "$C_BOLD" "$C_RESET"
  printf '%s============================================================%s\n' "$C_BLUE_BOLD" "$C_RESET"
  printf '  Distro:    %s%s (%s)%s\n' "$C_CYAN" "$distro" "$arch" "$C_RESET"
  printf '  Memory:    %s\n' "$mem_note"
  printf '  APT:       %s\n' "$apt_state"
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
        local grp_label=$profile
        if [[ $profile == runtime ]] && system_is_low_mem; then
          grp_label='runtime · low-RAM warning'
        fi
        ui_add_menu_row group "$grp_label" '' '' -1
        printed_header=true
      fi

      auto=${CATALOG_AUTOS[i]}
      scheme=${auto%%:*}
      case $scheme in
        apt)        source_tag="$auto" ;;
        gh-release) source_tag="gh-release" ;;
        *)          source_tag="$scheme" ;;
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
        ui_add_menu_row installed "${CATALOG_NAMES[i]}" "$row_summary" "$version" "$i"
      elif ! "$avail_fn"; then
        ui_add_menu_row unavailable "${CATALOG_NAMES[i]}" "$row_summary" "$("$unavail_fn")" "$i"
      else
        ui_add_menu_row selectable "${CATALOG_NAMES[i]}" "$row_summary" '' "$i"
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
          ui_add_menu_row selectable "${CFG_LABELS[c_idx]}" "${CFG_DESCS[c_idx]}" '' "${#CONFIG_ACTION_KEYS[@]}"
          CONFIG_ACTION_KEYS+=("${CFG_KEYS[c_idx]}")
          ;;
        outdated|outdated:*)
          ui_add_menu_row selectable "${CFG_LABELS[c_idx]}" "${CFG_DESCS[c_idx]}" 'update available' "${#CONFIG_ACTION_KEYS[@]}"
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
  printf '  Personalization & config: %s%s%s\n' "$C_CYAN" "$SUMMARY_DOTFILES" "$C_RESET"
  if ((${#SUMMARY_FAILED[@]} > 0)); then
    local item
    printf '  %sFailed items: %d%s\n' "$C_RED" "${#SUMMARY_FAILED[@]}" "$C_RESET"
    for item in "${SUMMARY_FAILED[@]}"; do printf '    %s! %s%s\n' "$C_RED" "$item" "$C_RESET"; done
  fi
}

ui_run_wizard() {
  local root_dir=$1 idx git_name git_email

  [[ -t 0 ]] || {
    printf 'GENESIS: setup requires an interactive terminal (use "apply --profile base,sbc --yes" for headless runs)\n' >&2
    return 1
  }

  service_reset_summary
  service_refresh_all_inventories false
  ui_print_preflight

  printf '\n'
  theme_section '1. Automatic installation (APT & GitHub Releases)'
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
  theme_section '2. Tool & SBC System Personalization (existing files are never overwritten)'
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
    if tui_confirm "Apply these ${#SELECTED_INDICES[@]} configuration item(s)?" true; then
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

  ui_print_summary
  ((${#SUMMARY_FAILED[@]} == 0))
}
