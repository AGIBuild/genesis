#!/bin/bash
set -euo pipefail

usage() {
  cat <<EOF
Usage:
  $0 [setup] [--profile <role_or_profile,...>]... [--only <id,...>] [--personalize <key,...|all>] [--lang <en|zh-CN|zh-TW>] [--oh-my-zsh] [--upgrade-skills]
  $0 <plan|apply|check> [--profile <role_or_profile,...>]... [--only <id,...>] [--personalize <key,...|all>] [--lang <en|zh-CN|zh-TW>] [--app-source <brew|official>] [--oh-my-zsh] [--packages-only] [--upgrade-skills]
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
source "$root/lib/adapters/homebrew.sh"
source "$root/lib/adapters/dotnet.sh"
source "$root/lib/adapters/agent_skill.sh"
source "$root/lib/adapters/git_repo.sh"
source "$root/lib/adapters/dotfiles.sh"
source "$root/lib/adapters/personalization.sh"
source "$root/../shared/i18n.sh"
source "$root/../shared/theme.sh"
source "$root/../shared/tui.sh"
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
agent_skill_register_plugins
git_repo_register_plugins
dotfiles_register_configs "$root"
p13n_register_configs "$root"

catalog_load "$root/catalog/software.list" || exit 1
roles_load "$root/catalog/roles.list" || exit 1

explicit_profiles=()
only_ids=''
personalize_keys=''
app_source=brew
packages_only=false
upgrade_skills=false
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
    --upgrade-skills)
      upgrade_skills=true
      shift
      ;;
    --yes|-y|--non-interactive)
      shift
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

i18n_init "$root" macos "$cli_lang" || die "unsupported language '$cli_lang' (expected: en, zh-CN, zh-TW)"

if [[ $action == setup ]]; then
  ui_run_wizard "$root" "$only_ids" "$personalize_keys" "$upgrade_skills" ${explicit_profiles[@]+"${explicit_profiles[@]}"}
  exit $?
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

rc=0
service_run_cli "$action" "$app_source" "$packages_only" "$personalize_keys" ${FILTERED_INDICES[@]+"${FILTERED_INDICES[@]}"} || rc=$?
if [[ $action == apply && $upgrade_skills == true ]]; then
  presenter_emit newline_section 'Global AI Agent Skills (upgrade)'
  if ! agent_skill_upgrade_all; then
    rc=1
  fi
fi
exit "$rc"
