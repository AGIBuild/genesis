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

theme_section() {
  printf '%s==> %s%s\n' "$C_BLUE_BOLD" "$1" "$C_RESET"
}

theme_group() {
  printf '%s[%s]%s\n' "$C_BLUE_BOLD" "$1" "$C_RESET"
}

theme_badge_installed() {
  local version=$1
  printf '%sinstalled%s · %s%s%s' "$C_GREEN" "$C_RESET" "$C_CYAN" "$version" "$C_RESET"
}

theme_badge_uninstalled() {
  printf '%snot installed%s' "$C_YELLOW" "$C_RESET"
}

theme_badge_selected() {
  printf '%sselected%s' "$C_MAGENTA_BOLD" "$C_RESET"
}

theme_badge_update() {
  local reason=${1:-update available}
  printf '%s%s%s' "$C_YELLOW" "$reason" "$C_RESET"
}

theme_badge_unavailable() {
  local reason=$1
  printf '%sunavailable: %s%s' "$C_RED" "$reason" "$C_RESET"
}
