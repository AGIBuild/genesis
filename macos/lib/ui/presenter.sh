# UI Layer: Concrete CLI/Console Presenter implementing the Presenter Port.
# Translates pure Use-Case domain events into themed terminal output.

ui_presenter_handle() {
  local event=$1
  shift
  case $event in
    section)
      theme_section "$1"
      ;;
    newline_section)
      printf '\n'
      theme_section "$1"
      ;;
    software_installed)
      local name=$1 ver=$2 desc=$3 item_id=${4:-} suffix=''
      if [[ -n $item_id ]]; then
        name=$(i18n_item_name "$item_id" "$name")
        desc=$(i18n_item_desc "$item_id" "$desc")
      fi
      if [[ -n $desc ]]; then suffix=" ${C_DIM}— $desc${C_RESET}"; fi
      printf '%s%s%s %s (%s%s%s)%s\n' "$C_GREEN" "$(i18n_t ui.presenter.installed 'Installed:')" "$C_RESET" "$name" "$C_CYAN" "$ver" "$C_RESET" "$suffix"
      ;;
    software_missing)
      local name=$1 detail=$2 desc=$3 item_id=${4:-} suffix=''
      if [[ -n $item_id ]]; then
        name=$(i18n_item_name "$item_id" "$name")
        desc=$(i18n_item_desc "$item_id" "$desc")
      fi
      if [[ -n $desc ]]; then suffix=" ${C_DIM}— $desc${C_RESET}"; fi
      printf '%s%s%s   %s %s(%s)%s%s\n' "$C_YELLOW" "$(i18n_t ui.presenter.missing 'Missing:')" "$C_RESET" "$name" "$C_DIM" "$detail" "$C_RESET" "$suffix"
      ;;
    prereq_auto_added)
      local name=$1 spec=$2
      printf '%s%s%s %s %s(%s)%s\n' "$C_CYAN" "$(i18n_t ui.presenter.prereq_added 'Auto-added prerequisite:')" "$C_RESET" "$name" "$C_DIM" "$spec" "$C_RESET"
      ;;
    bootstrap_provider_start)
      local label=$1
      case $label in
        brew|cask) label='Homebrew (and Xcode CLT if needed)' ;;
      esac
      printf '\n%s==> %s%s\n' "$C_BLUE_BOLD" "$(i18n_t ui.presenter.bootstrap_start 'Installing required prerequisite: {0}...' "$label")" "$C_RESET"
      ;;
    bootstrap_provider_done)
      local label=$1
      case $label in
        brew|cask) label='Homebrew' ;;
      esac
      printf '%s  ✓ %s%s\n' "$C_GREEN" "$(i18n_t ui.presenter.bootstrap_done '{0} is ready.' "$label")" "$C_RESET"
      ;;
    bootstrap_provider_failed)
      local label=$1
      case $label in
        brew|cask) label='Homebrew' ;;
      esac
      printf '%s  ! %s%s\n' "$C_RED" "$(i18n_t ui.presenter.bootstrap_failed 'Failed to install required prerequisite: {0}.' "$label")" "$C_RESET" >&2
      ;;
    batch_plan_init)
      if command -v live_board_init >/dev/null 2>&1; then
        live_board_init "$@"
      fi
      ;;
    batch_plan_finish)
      if command -v live_board_finish >/dev/null 2>&1; then
        live_board_finish
      fi
      ;;
    sync_index)
      if [[ ${LIVE_BOARD_ACTIVE:-false} == true ]]; then
        LIVE_BOARD_FOOTER_NOTE=$(i18n_t ui.presenter.sync_index 'Syncing {0} index to ensure latest package versions...' "$1")
        live_board_draw 0
      else
        printf '%s==> %s%s\n' "$C_BLUE_BOLD" "$(i18n_t ui.presenter.sync_index 'Syncing {0} index to ensure latest package versions...' "$1")" "$C_RESET"
      fi
      ;;
    install_item_start)
      local cur=$1 tot=$2 name=$3 spec=$4
      if [[ ${LIVE_BOARD_ACTIVE:-false} == true ]]; then
        LIVE_BOARD_FOOTER_NOTE=''
        LIVE_ITEM_STATES[cur - 1]='running'
        LIVE_ITEM_DETAILS[cur - 1]=$(i18n_t ui.live.starting 'starting...')
        LIVE_ITEM_TIMES[cur - 1]='0s'
        live_board_draw "$((cur - 1))"
      else
        printf '\n%s%s%s %s(%s)%s\n' "$C_CYAN_BOLD" "$(i18n_t ui.presenter.installing_step '[{0}/{1}] Installing {2}' "$cur" "$tot" "$name")" "$C_RESET" "$C_DIM" "$spec" "$C_RESET"
      fi
      ;;
    install_item_done)
      local cur=$1 tot=$2 name=$3 ver=${4:-installed} elapsed=${5:-0s}
      if [[ ${LIVE_BOARD_ACTIVE:-false} == true ]]; then
        LIVE_ITEM_STATES[cur - 1]='done'
        LIVE_ITEM_DETAILS[cur - 1]="$ver"
        LIVE_ITEM_TIMES[cur - 1]="$elapsed"
        live_board_draw "$((cur - 1))"
      else
        printf '%s  ✓ %s%s\n' "$C_GREEN" "$(i18n_t ui.presenter.step_done '[{0}/{1}] {2} installed ({3}, {4}).' "$cur" "$tot" "$name" "$ver" "$elapsed")" "$C_RESET"
      fi
      ;;
    install_item_failed)
      local cur=$1 tot=$2 name=$3 reason=$4 elapsed=${5:-0s}
      if [[ ${LIVE_BOARD_ACTIVE:-false} == true ]]; then
        LIVE_ITEM_STATES[cur - 1]='failed'
        LIVE_ITEM_DETAILS[cur - 1]="$reason"
        LIVE_ITEM_TIMES[cur - 1]="$elapsed"
        live_board_draw "$((cur - 1))"
      else
        printf '%s  ! %s%s\n' "$C_RED" "$(i18n_t ui.presenter.step_failed '[{0}/{1}] {2} failed ({3}) — continuing with remaining items.' "$cur" "$tot" "$name" "$reason")" "$C_RESET" >&2
      fi
      ;;
    installer_opened)
      local name=$1 file=$2
      printf '%s\n' "$(i18n_t ui.presenter.installer_opened 'Opened installer for {0}: {1}' "$name" "$file")"
      printf '%s\n' "$(i18n_t ui.presenter.installer_cleanup 'Finish installing {0}, unmount/close the installer if needed, then delete {1} when done.' "$name" "$file")"
      ;;
    website_opened)
      local name=$1 url=$2
      printf '%s\n' "$(i18n_t ui.presenter.website_opened 'Opened official download page for {0}: {1}' "$name" "$url")"
      ;;
    config_status)
      local status=$1 label=$2 note=$3
      case $status in
        template)
          printf '%s%s%s %s (%s%s%s)\n' "$C_GREEN" "$(i18n_t ui.presenter.installed 'Installed:')" "$C_RESET" "$label" "$C_CYAN" "$(i18n_t ui.badge.template 'GENESIS template')" "$C_RESET"
          ;;
        preserved)
          printf '%s%s%s %s (%s%s%s)\n' "$C_GREEN" "$(i18n_t ui.presenter.installed 'Installed:')" "$C_RESET" "$label" "$C_CYAN" "$(i18n_t ui.presenter.preserved_note 'existing file preserved · never overwritten')" "$C_RESET"
          ;;
        configured)
          printf '%s%s%s %s (%s%s%s)\n' "$C_GREEN" "$(i18n_t ui.presenter.installed 'Installed:')" "$C_RESET" "$label" "$C_CYAN" "$note" "$C_RESET"
          ;;
        created)
          printf '%s%s%s %s\n' "$C_GREEN" "$(i18n_t ui.presenter.created 'Created:')" "$C_RESET" "$label"
          ;;
        updated)
          printf '%s%s%s %s\n' "$C_GREEN" "$(i18n_t ui.presenter.updated 'Updated:')" "$C_RESET" "$label"
          ;;
        skipped)
          printf '%s%s%s %s %s(%s)%s\n' "$C_YELLOW" "$(i18n_t ui.presenter.skipped 'Skipped:')" "$C_RESET" "$label" "$C_DIM" "$note" "$C_RESET"
          ;;
        missing_plan)
          printf '%s%s%s %s %s%s%s\n' \
            "$C_YELLOW" "$(i18n_t ui.presenter.missing 'Missing:')" "$C_RESET" "$label" "$C_DIM" "$(i18n_t ui.presenter.missing_plan_note '(will create from template; existing files are never overwritten)')" "$C_RESET"
          ;;
        outdated_plan)
          printf '%s%s%s %s %s%s%s\n' \
            "$C_YELLOW" "$(i18n_t ui.presenter.outdated 'Outdated:')" "$C_RESET" "$label" "$C_DIM" "$(i18n_t ui.presenter.outdated_plan_note '(will update GENESIS-managed config; user dotfiles preserved)')" "$C_RESET"
          ;;
        missing_check)
          printf '%s%s%s %s\n' "$C_YELLOW" "$(i18n_t ui.presenter.missing 'Missing:')" "$C_RESET" "$label"
          ;;
        outdated_check)
          printf '%s%s%s %s %s(%s)%s\n' "$C_YELLOW" "$(i18n_t ui.presenter.outdated 'Outdated:')" "$C_RESET" "$label" "$C_DIM" "$note" "$C_RESET"
          ;;
      esac
      ;;
    error)
      printf 'GENESIS: %s\n' "$1" >&2
      ;;
  esac
}
