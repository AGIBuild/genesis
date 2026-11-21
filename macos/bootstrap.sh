#!/bin/bash
set -euo pipefail

usage() {
  cat <<EOF
Usage:
  $0 setup
  $0 <plan|apply|check> [--profile <name>]... [--only <id,...>] [--personalize <key,...|all>] [--app-source <brew|official>] [--oh-my-zsh] [--packages-only]
EOF
}

die() {
  printf 'GENESIS: %s\n' "$*" >&2
  exit 1
}

case ${1:-} in
  -h|--help) usage; exit 0 ;;
  setup|plan|apply|check) action=$1; shift ;;
  *) usage >&2; exit 2 ;;
esac

# Composition Root: wire layers inward-out (Domain -> Use Cases -> Adapters -> UI/Presenter).
root=$(cd -- "$(dirname -- "$0")" && pwd -P)
source "$root/lib/domain/registry.sh"
source "$root/lib/domain/catalog.sh"
source "$root/lib/usecases/setup_service.sh"
source "$root/lib/adapters/system.sh"
source "$root/lib/adapters/homebrew.sh"
source "$root/lib/adapters/dotnet.sh"
source "$root/lib/adapters/git_repo.sh"
source "$root/lib/adapters/dotfiles.sh"
source "$root/lib/adapters/personalization.sh"
source "$root/lib/ui/theme.sh"
source "$root/lib/ui/tui.sh"
source "$root/lib/ui/live_board.sh"
source "$root/lib/ui/presenter.sh"
source "$root/lib/ui/console.sh"

system_is_macos || die 'this entry point requires macOS'
theme_init
presenter_bind ui_presenter_handle
runner_bind live_board_run_cmd

brew_init_env
dotnet_init_env
system_register_detectors
brew_register_plugins
dotnet_register_plugins
git_repo_register_plugins
dotfiles_register_configs "$root"
p13n_register_configs "$root"

catalog_load "$root/catalog/software.list" || exit 1

if [[ $action == setup ]]; then
  (($# == 0)) || die 'setup selects options interactively and does not take arguments'
  ui_run_wizard "$root"
  exit $?
fi

selected_profiles=(base)
only_ids=''
personalize_keys=''
app_source=brew
packages_only=false

add_profile() {
  local target=$1 p
  catalog_has_profile "$target" || die "unknown profile '$target' (available: ${CATALOG_PROFILE_LIST[*]})"
  for p in "${selected_profiles[@]}"; do
    if [[ $p == "$target" ]]; then return 0; fi
  done
  selected_profiles+=("$target")
}

while (($#)); do
  case $1 in
    --profile)
      [[ -n ${2:-} ]] || die '--profile requires a profile name'
      add_profile "$2"
      shift 2
      ;;
    --only)
      [[ -n ${2:-} ]] || die '--only requires comma-separated software IDs'
      only_ids=${only_ids:+$only_ids,}$2
      shift 2
      ;;
    --personalize)
      [[ -n ${2:-} ]] || die '--personalize requires comma-separated config keys or all'
      if [[ $2 == all ]]; then
        personalize_keys=all
      else
        IFS=',' read -r -a _req_keys <<< "$2"
        for _rk in "${_req_keys[@]}"; do
          _rk=$(catalog_trim "$_rk")
          [[ -n $_rk ]] || continue
          registry_find_config "$_rk" >/dev/null || die "unknown personalization key '$_rk'"
        done
        personalize_keys=${personalize_keys:+$personalize_keys,}$2
      fi
      shift 2
      ;;
    --app-source)
      case ${2:-} in
        brew|official) app_source=$2 ;;
        *) die '--app-source requires brew or official' ;;
      esac
      shift 2
      ;;
    --oh-my-zsh)
      add_profile shell
      shift
      ;;
    --packages-only)
      packages_only=true
      shift
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

catalog_filter_indices "$only_ids" "${selected_profiles[@]}" || exit 1
service_run_cli "$action" "$app_source" "$packages_only" "$personalize_keys" ${FILTERED_INDICES[@]+"${FILTERED_INDICES[@]}"}
