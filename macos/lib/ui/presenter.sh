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
      local name=$1 ver=$2 desc=$3 suffix=''
      if [[ -n $desc ]]; then suffix=" ${C_DIM}— $desc${C_RESET}"; fi
      printf '%sInstalled:%s %s (%s%s%s)%s\n' "$C_GREEN" "$C_RESET" "$name" "$C_CYAN" "$ver" "$C_RESET" "$suffix"
      ;;
    software_missing)
      local name=$1 detail=$2 desc=$3 suffix=''
      if [[ -n $desc ]]; then suffix=" ${C_DIM}— $desc${C_RESET}"; fi
      printf '%sMissing:%s   %s %s(%s)%s%s\n' "$C_YELLOW" "$C_RESET" "$name" "$C_DIM" "$detail" "$C_RESET" "$suffix"
      ;;
    prereq_auto_added)
      local name=$1 spec=$2
      printf '%sAuto-added prerequisite:%s %s %s(%s)%s\n' "$C_CYAN" "$C_RESET" "$name" "$C_DIM" "$spec" "$C_RESET"
      ;;
    bootstrap_provider_start)
      local label=$1
      case $label in
        brew|cask) label='Homebrew (and Xcode CLT if needed)' ;;
      esac
      printf '\n%s==> Installing required prerequisite: %s...%s\n' "$C_BLUE_BOLD" "$label" "$C_RESET"
      ;;
    bootstrap_provider_done)
      local label=$1
      case $label in
        brew|cask) label='Homebrew' ;;
      esac
      printf '%s  ✓ %s is ready.%s\n' "$C_GREEN" "$label" "$C_RESET"
      ;;
    bootstrap_provider_failed)
      local label=$1
      case $label in
        brew|cask) label='Homebrew' ;;
      esac
      printf '%s  ! Failed to install required prerequisite: %s.%s\n' "$C_RED" "$label" "$C_RESET" >&2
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
        LIVE_BOARD_FOOTER_NOTE="Syncing $1 index to ensure latest package versions..."
        live_board_draw 0
      else
        printf '%s==> Syncing %s index to ensure latest package versions...%s\n' "$C_BLUE_BOLD" "$1" "$C_RESET"
      fi
      ;;
    install_item_start)
      local cur=$1 tot=$2 name=$3 spec=$4
      if [[ ${LIVE_BOARD_ACTIVE:-false} == true ]]; then
        LIVE_BOARD_FOOTER_NOTE=''
        LIVE_ITEM_STATES[cur - 1]='running'
        LIVE_ITEM_DETAILS[cur - 1]='starting...'
        LIVE_ITEM_TIMES[cur - 1]='0s'
        live_board_draw "$((cur - 1))"
      else
        printf '\n%s[%d/%d] Installing %s%s %s(%s)%s\n' "$C_CYAN_BOLD" "$cur" "$tot" "$name" "$C_RESET" "$C_DIM" "$spec" "$C_RESET"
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
        printf '%s  ✓ [%d/%d] %s installed (%s, %s).%s\n' "$C_GREEN" "$cur" "$tot" "$name" "$ver" "$elapsed" "$C_RESET"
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
        printf '%s  ! [%d/%d] %s failed (%s) — continuing with remaining items.%s\n' "$C_RED" "$cur" "$tot" "$name" "$reason" "$C_RESET" >&2
      fi
      ;;
    installer_opened)
      local name=$1 file=$2
      printf 'Opened installer for %s: %s\n' "$name" "$file"
      printf 'Finish installing %s, unmount/close the installer if needed, then delete %s when done.\n' "$name" "$file"
      ;;
    website_opened)
      local name=$1 url=$2
      printf 'Opened official download page for %s: %s\n' "$name" "$url"
      ;;
    config_status)
      local status=$1 label=$2 note=$3
      case $status in
        template)
          printf '%sInstalled:%s %s (%sGENESIS template%s)\n' "$C_GREEN" "$C_RESET" "$label" "$C_CYAN" "$C_RESET"
          ;;
        preserved)
          printf '%sInstalled:%s %s (%sexisting file preserved · never overwritten%s)\n' "$C_GREEN" "$C_RESET" "$label" "$C_CYAN" "$C_RESET"
          ;;
        configured)
          printf '%sInstalled:%s %s (%s%s%s)\n' "$C_GREEN" "$C_RESET" "$label" "$C_CYAN" "$note" "$C_RESET"
          ;;
        created)
          printf '%sCreated:%s %s\n' "$C_GREEN" "$C_RESET" "$label"
          ;;
        updated)
          printf '%sUpdated:%s %s\n' "$C_GREEN" "$C_RESET" "$label"
          ;;
        skipped)
          printf '%sSkipped:%s %s %s(%s)%s\n' "$C_YELLOW" "$C_RESET" "$label" "$C_DIM" "$note" "$C_RESET"
          ;;
        missing_plan)
          printf '%sMissing:%s %s %s(will create from template; existing files are never overwritten)%s\n' \
            "$C_YELLOW" "$C_RESET" "$label" "$C_DIM" "$C_RESET"
          ;;
        outdated_plan)
          printf '%sOutdated:%s %s %s(will update GENESIS-managed config; user dotfiles preserved)%s\n' \
            "$C_YELLOW" "$C_RESET" "$label" "$C_DIM" "$C_RESET"
          ;;
        missing_check)
          printf '%sMissing:%s %s\n' "$C_YELLOW" "$C_RESET" "$label"
          ;;
        outdated_check)
          printf '%sOutdated:%s %s %s(%s)%s\n' "$C_YELLOW" "$C_RESET" "$label" "$C_DIM" "$note" "$C_RESET"
          ;;
      esac
      ;;
    error)
      printf 'GENESIS: %s\n' "$1" >&2
      ;;
  esac
}
