# UI layer: semantic ANSI color palette and status badge formatters.
# Respects NO_COLOR and automatically disables ANSI sequences when stdout is not a terminal.

C_RESET=''
C_BOLD=''
C_DIM=''
C_GREEN=''
C_YELLOW=''
C_CYAN=''
C_BLUE_BOLD=''
C_CYAN_BOLD=''
C_MAGENTA_BOLD=''
C_RED=''

theme_init() {
  if [[ -z ${NO_COLOR:-} ]] && { [[ -t 1 ]] || [[ ${GENESIS_FORCE_COLOR:-0} == 1 ]]; }; then
    C_RESET=$'\033[0m'
    C_BOLD=$'\033[1m'
    C_DIM=$'\033[2m'
    C_GREEN=$'\033[32m'
    C_YELLOW=$'\033[33m'
    C_CYAN=$'\033[36m'
    C_BLUE_BOLD=$'\033[1;34m'
    C_CYAN_BOLD=$'\033[1;36m'
    C_MAGENTA_BOLD=$'\033[1;35m'
    C_RED=$'\033[31m'
  else
    C_RESET=''
    C_BOLD=''
    C_DIM=''
    C_GREEN=''
    C_YELLOW=''
    C_CYAN=''
    C_BLUE_BOLD=''
    C_CYAN_BOLD=''
    C_MAGENTA_BOLD=''
    C_RED=''
  fi
}

# Fallback i18n shims when theme.sh is sourced standalone (e.g. minimal unit tests).
if ! command -v i18n_t >/dev/null 2>&1; then
  i18n_t() {
    local fallback=${2:-} out i=0 arg tok
    shift $(( $# >= 2 ? 2 : $# ))
    for arg in "$@"; do
      tok="{${i}}"
      out=''
      while [[ $fallback == *"$tok"* ]]; do
        out="${out}${fallback%%"$tok"*}${arg}"
        fallback=${fallback#*"$tok"}
      done
      fallback="${out}${fallback}"
      i=$((i + 1))
    done
    printf '%s' "$fallback"
  }
  i18n_item_name() { printf '%s' "$2"; }
  i18n_item_desc() { printf '%s' "$2"; }
  i18n_role_title() { printf '%s' "$2"; }
  i18n_role_desc() { printf '%s' "$2"; }
  i18n_cfg_desc() { printf '%s' "$2"; }
  i18n_group_label() { printf '%s' "$1"; }
fi

theme_section() {
  printf '%s==> %s%s\n' "$C_BLUE_BOLD" "$1" "$C_RESET"
}

theme_group() {
  printf '%s[%s]%s\n' "$C_BLUE_BOLD" "$1" "$C_RESET"
}

theme_badge_installed() {
  local version=$1 lbl
  lbl=$(i18n_t ui.badge.installed 'installed')
  printf '%s%s%s · %s%s%s' "$C_GREEN" "$lbl" "$C_RESET" "$C_CYAN" "$version" "$C_RESET"
}

theme_badge_uninstalled() {
  printf '%s%s%s' "$C_YELLOW" "$(i18n_t ui.badge.not_installed 'not installed')" "$C_RESET"
}

theme_badge_selected() {
  printf '%s%s%s' "$C_MAGENTA_BOLD" "$(i18n_t ui.badge.selected 'selected')" "$C_RESET"
}

theme_badge_update() {
  local reason=${1:-$(i18n_t ui.badge.update_available 'update available')}
  printf '%s%s%s' "$C_YELLOW" "$reason" "$C_RESET"
}

theme_badge_unavailable() {
  local reason=$1
  printf '%s%s%s' "$C_RED" "$(i18n_t ui.badge.unavailable 'unavailable: {0}' "$reason")" "$C_RESET"
}
