#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<EOF
Usage:
  $0 [setup] [--profile <role_or_profile[,...]>]... [--only <id,...>] [--personalize <key,...|all>] [--lang <en|zh-CN|zh-TW>] [--mirror <tuna|ustc|aliyun>]
  $0 <plan|apply|check> [--profile <role_or_profile[,...]>]... [--only <id,...>] [--personalize <key,...|all>] [--lang <en|zh-CN|zh-TW>] [--mirror <tuna|ustc|aliyun>] [--packages-only] [--yes]
EOF
}

die() {
  printf 'GENESIS: %s\n' "$*" >&2
  exit 1
}

if (($# == 0)); then
  action=setup
else
  case ${1:-} in
    -h|--help) usage; exit 0 ;;
    setup|plan|apply|check) action=$1; shift ;;
    -*) action=setup ;;
    *) usage >&2; exit 2 ;;
  esac
fi

# Composition Root: wire layers inward-out (Domain -> Use Cases -> Adapters -> UI/Presenter).
root=$(cd -- "$(dirname -- "$0")" && pwd -P)
source "$root/lib/domain/registry.sh"
source "$root/lib/domain/catalog.sh"
source "$root/lib/usecases/setup_service.sh"
source "$root/lib/adapters/system.sh"
source "$root/lib/adapters/apt.sh"
source "$root/lib/adapters/gh_release.sh"
source "$root/lib/adapters/git_repo.sh"
source "$root/lib/adapters/dotfiles.sh"
source "$root/lib/adapters/personalization.sh"
source "$root/../shared/i18n.sh"
source "$root/../shared/theme.sh"
source "$root/../shared/tui.sh"
source "$root/lib/ui/live_board.sh"
source "$root/lib/ui/presenter.sh"
source "$root/lib/ui/console.sh"

system_is_linux || die 'this entry point requires Linux (Ubuntu / Debian)'
system_init_env
theme_init
presenter_bind ui_presenter_handle
runner_bind live_board_run_cmd

system_register_detectors
apt_register_plugins
gh_release_register_plugins
git_repo_register_plugins
dotfiles_register_configs "$root"
p13n_register_configs "$root"

catalog_load "$root/catalog/software.list" || exit 1
roles_load "$root/catalog/roles.list" || exit 1

explicit_profiles=()
only_ids=''
personalize_keys=''
app_source=auto
packages_only=false
apt_mirror=''
auto_yes=false
cli_lang=''

add_profile() {
  local raw=$1 tok p
  IFS=',' read -r -a _prof_toks <<< "$raw"
  for tok in ${_prof_toks[@]+"${_prof_toks[@]}"}; do
    tok=$(catalog_trim "$tok")
    [[ -n $tok ]] || continue
    catalog_has_role_or_profile "$tok" || die "unknown profile or role '$tok' (roles: ${ROLE_IDS[*]:-none}; profiles: ${CATALOG_PROFILE_LIST[*]})"
    for p in ${explicit_profiles[@]+"${explicit_profiles[@]}"}; do
      if [[ $p == "$tok" ]]; then tok=''; break; fi
    done
    [[ -n $tok ]] && explicit_profiles+=("$tok")
  done
}

while (($#)); do
  case $1 in
    --profile|--role)
      [[ -n ${2:-} ]] || die "$1 requires a role or profile name"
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
    --lang)
      [[ -n ${2:-} ]] || die '--lang requires a language code (en, zh-CN, or zh-TW)'
      cli_lang=$2
      shift 2
      ;;
    --mirror)
      case ${2:-} in
        tuna|ustc|aliyun) apt_mirror=$2 ;;
        *) die '--mirror requires tuna, ustc, or aliyun' ;;
      esac
      shift 2
      ;;
    --app-source)
      case ${2:-} in
        auto|apt|official) app_source=$2 ;;
        *) die '--app-source requires auto or official' ;;
      esac
      shift 2
      ;;
    --packages-only)
      packages_only=true
      shift
      ;;
    --yes|-y|--non-interactive)
      auto_yes=true
      shift
      ;;
    --upgrade-skills)
      shift
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

export GENESIS_APT_MIRROR="$apt_mirror"
export GENESIS_AUTO_YES="$auto_yes"

i18n_init "$root" linux "$cli_lang" || die "unsupported language '$cli_lang' (expected: en, zh-CN, zh-TW)"

if [[ $action == setup ]]; then
  if [[ -n $apt_mirror ]]; then
    system_apply_apt_mirror "$apt_mirror" || die "failed to apply APT mirror '$apt_mirror'"
  fi
  ui_run_wizard "$root" "$only_ids" "$personalize_keys" ${explicit_profiles[@]+"${explicit_profiles[@]}"}
  exit $?
fi

if [[ $action == apply && -n $apt_mirror ]]; then
  system_apply_apt_mirror "$apt_mirror" || die "failed to apply APT mirror '$apt_mirror'"
fi

selected_profiles=(base)
for _ep in ${explicit_profiles[@]+"${explicit_profiles[@]}"}; do
  if [[ $_ep != base ]]; then
    selected_profiles+=("$_ep")
  fi
done
if [[ -n $only_ids ]] && ((${#explicit_profiles[@]} == 0)); then
  catalog_filter_indices "$only_ids" || exit 1
else
  catalog_filter_indices "$only_ids" "${selected_profiles[@]}" || exit 1
fi
service_run_cli "$action" "$app_source" "$packages_only" "$personalize_keys" ${FILTERED_INDICES[@]+"${FILTERED_INDICES[@]}"}
