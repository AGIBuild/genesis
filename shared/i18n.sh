# UI layer: Zero-dependency internationalization (i18n) for Bash 3.2+.
# Supports 4-level language resolution (CLI --lang > GENESIS_LANG > ~/.config/genesis/lang > OS locale),
# automatic fallback chain (zh-TW -> zh-CN -> en), C/POSIX non-UTF-8 terminal protection,
# and instant live language switching ('l') inside interactive TUI menus.

I18N_LANG='en'
I18N_PLATFORM=''
I18N_LOCALES_DIR=''
_I18N_LOADED_VARS=()

i18n_normalize_lang() {
  local raw=${1:-} lower
  # Strip encoding (.UTF-8) and @modifier
  raw=${raw%%.*}
  raw=${raw%%@*}
  lower=$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')
  case $lower in
    en|en_*|en-*)
      printf 'en\n'
      return 0
      ;;
    zh_tw|zh-tw|zh_hk|zh-hk|zh_mo|zh-mo|zh_hant|zh-hant|zh_hant_*|zh-hant-*)
      printf 'zh-TW\n'
      return 0
      ;;
    zh|zh_cn|zh-cn|zh_sg|zh-sg|zh_hans|zh-hans|zh_hans_*|zh-hans-*|zh_*|zh-*)
      printf 'zh-CN\n'
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

i18n_pref_file() {
  if [[ -n ${GENESIS_LANG_FILE:-} ]]; then
    printf '%s\n' "$GENESIS_LANG_FILE"
  else
    printf '%s/.config/genesis/lang\n' "$HOME"
  fi
}

i18n_save_pref() {
  local lang=$1 file dir
  file=$(i18n_pref_file)
  dir=$(dirname -- "$file")
  mkdir -p -- "$dir" 2>/dev/null || return 0
  printf '%s\n' "$lang" > "$file" 2>/dev/null || true
}

i18n_read_pref() {
  local file raw
  file=$(i18n_pref_file)
  [[ -f $file ]] || return 1
  IFS= read -r raw < "$file" || return 1
  raw=${raw%$'\r'}
  i18n_normalize_lang "$raw"
}

i18n_detect_os_lang() {
  local loc='' enc=''
  if [[ -n ${LC_ALL:-} ]]; then
    loc=$LC_ALL
  elif [[ -n ${LC_MESSAGES:-} ]]; then
    loc=$LC_MESSAGES
  elif [[ -n ${LANG:-} ]]; then
    loc=$LANG
  fi

  # Protect non-UTF-8 consoles (C/POSIX, GBK, ISO-8859-*, serial SBC terminals) from garbled UTF-8 CJK glyphs.
  case $loc in
    C|POSIX)
      printf 'en\n'
      return 0
      ;;
  esac
  if [[ $loc == *.* ]]; then
    enc=${loc#*.}
    enc=${enc%%@*}
    enc=$(printf '%s' "$enc" | tr '[:upper:]' '[:lower:]')
    case $enc in
      utf-8|utf8) ;;
      *)
        printf 'en\n'
        return 0
        ;;
    esac
  fi

  if [[ -z $loc && $(uname -s 2>/dev/null || printf '') == Darwin ]] && [[ -z ${GENESIS_SKIP_APPLE_LOCALE:-} ]]; then
    if command -v defaults >/dev/null 2>&1; then
      loc=$(defaults read -g AppleLocale 2>/dev/null) || loc=''
    fi
  fi

  if [[ -n $loc ]]; then
    i18n_normalize_lang "$loc" 2>/dev/null && return 0
  fi
  printf 'en\n'
}

i18n_resolve_locales_dir() {
  local root=$1
  if [[ -n ${GENESIS_LOCALES_DIR:-} && -d ${GENESIS_LOCALES_DIR} ]]; then
    printf '%s\n' "$GENESIS_LOCALES_DIR"
    return 0
  fi
  if [[ -d "$root/../locales" ]]; then
    printf '%s/../locales\n' "$root"
    return 0
  fi
  if [[ -d "$root/locales" ]]; then
    printf '%s/locales\n' "$root"
    return 0
  fi
  return 1
}

_i18n_clear_vars() {
  local v
  for v in ${_I18N_LOADED_VARS[@]+"${_I18N_LOADED_VARS[@]}"}; do
    unset "$v"
  done
  _I18N_LOADED_VARS=()
}

_i18n_load_file() {
  local LC_ALL=C file=$1 line key val safe vname
  [[ -f $file ]] || return 0
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line%$'\r'}
    case $line in
      ''|\#*) continue ;;
    esac
    [[ $line == *=* ]] || continue
    key=${line%%=*}
    val=${line#*=}
    safe=${key//./_}
    safe=${safe//-/_}
    safe=${safe// /_}
    safe=${safe//&/_}
    [[ $safe =~ ^[A-Za-z0-9_]+$ ]] || continue
    vname="_I18N_${safe}"
    if [[ -z ${!vname:-} ]]; then
      _I18N_LOADED_VARS+=("$vname")
    fi
    printf -v "$vname" '%s' "$val"
  done < "$file"
}

i18n_load_lang() {
  local lang=$1
  I18N_LANG=$lang
  _i18n_clear_vars
  [[ -n $I18N_LOCALES_DIR ]] || return 0

  # Fallback overlay chain: en -> zh-CN -> zh-TW
  _i18n_load_file "$I18N_LOCALES_DIR/en.lang"
  case $lang in
    zh-CN)
      _i18n_load_file "$I18N_LOCALES_DIR/zh-CN.lang"
      ;;
    zh-TW)
      _i18n_load_file "$I18N_LOCALES_DIR/zh-CN.lang"
      _i18n_load_file "$I18N_LOCALES_DIR/zh-TW.lang"
      ;;
  esac
}

# Initializes i18n with 4-level precedence:
#   1. Explicit CLI --lang
#   2. GENESIS_LANG environment variable
#   3. Persisted ~/.config/genesis/lang
#   4. System locale auto-detection (with C/POSIX safety)
i18n_init() {
  local root=$1 platform=${2:-} cli_lang=${3:-} resolved=''
  I18N_PLATFORM=$platform
  I18N_LOCALES_DIR=$(i18n_resolve_locales_dir "$root" 2>/dev/null) || I18N_LOCALES_DIR=''

  if [[ -n $cli_lang ]]; then
    resolved=$(i18n_normalize_lang "$cli_lang") || return 1
  elif [[ -n ${GENESIS_LANG:-} ]]; then
    resolved=$(i18n_normalize_lang "$GENESIS_LANG") || resolved='en'
  elif resolved=$(i18n_read_pref 2>/dev/null); then
    :
  else
    resolved=$(i18n_detect_os_lang)
  fi

  i18n_load_lang "$resolved"
}

i18n_cycle_lang() {
  local next
  case $I18N_LANG in
    en)    next='zh-CN' ;;
    zh-CN) next='zh-TW' ;;
    *)     next='en' ;;
  esac
  i18n_load_lang "$next"
  i18n_save_pref "$next"
}

# Looks up a key into _I18N_OUT without spawning a subshell.
_i18n_get_into() {
  local key=$1 fallback=${2:-} safe vname
  safe=${key//./_}
  safe=${safe//-/_}
  safe=${safe// /_}
  safe=${safe//&/_}
  vname="_I18N_${safe}"
  if [[ $safe =~ ^[A-Za-z0-9_]+$ ]] && [[ -n ${!vname:-} ]]; then
    _I18N_OUT=${!vname}
    return 0
  fi
  _I18N_OUT=$fallback
  return 1
}

# Prints localized text for key (falling back to $2), replacing {0}, {1}, ... safely across Bash 3.2 - 5.3+.
# Avoids ${var//pat/$arg} (Bash 5.2+ patsub_replacement '&' hazard) and guarantees O(N) termination even if arg contains '{0}'.
i18n_t() {
  local LC_ALL=C key=$1 fallback=${2:-} msg out i=0 arg tok
  shift $(( $# >= 2 ? 2 : $# ))
  _i18n_get_into "$key" "$fallback" || true
  msg=$_I18N_OUT
  for arg in "$@"; do
    tok="{${i}}"
    out=''
    while [[ $msg == *"$tok"* ]]; do
      out="${out}${msg%%"$tok"*}${arg}"
      msg=${msg#*"$tok"}
    done
    msg="${out}${msg}"
    i=$((i + 1))
  done
  printf '%s' "$msg"
}

i18n_item_name() {
  local id=$1 fallback=$2
  if [[ -n $I18N_PLATFORM ]] && _i18n_get_into "item.${I18N_PLATFORM}.${id}.name" ''; then
    printf '%s' "$_I18N_OUT"
    return 0
  fi
  if _i18n_get_into "item.${id}.name" ''; then
    printf '%s' "$_I18N_OUT"
    return 0
  fi
  printf '%s' "$fallback"
}

i18n_item_desc() {
  local id=$1 fallback=$2
  if [[ -n $I18N_PLATFORM ]] && _i18n_get_into "item.${I18N_PLATFORM}.${id}.desc" ''; then
    printf '%s' "$_I18N_OUT"
    return 0
  fi
  if _i18n_get_into "item.${id}.desc" ''; then
    printf '%s' "$_I18N_OUT"
    return 0
  fi
  printf '%s' "$fallback"
}

i18n_role_title() {
  local id=$1 fallback=$2
  if [[ -n $I18N_PLATFORM ]] && _i18n_get_into "role.${I18N_PLATFORM}.${id}.title" ''; then
    printf '%s' "$_I18N_OUT"
    return 0
  fi
  if _i18n_get_into "role.${id}.title" ''; then
    printf '%s' "$_I18N_OUT"
    return 0
  fi
  printf '%s' "$fallback"
}

i18n_role_desc() {
  local id=$1 fallback=$2
  if [[ -n $I18N_PLATFORM ]] && _i18n_get_into "role.${I18N_PLATFORM}.${id}.desc" ''; then
    printf '%s' "$_I18N_OUT"
    return 0
  fi
  if _i18n_get_into "role.${id}.desc" ''; then
    printf '%s' "$_I18N_OUT"
    return 0
  fi
  printf '%s' "$fallback"
}

i18n_cfg_desc() {
  local key=$1 fallback=$2
  if [[ -n $I18N_PLATFORM ]] && _i18n_get_into "cfg.${I18N_PLATFORM}.${key}.desc" ''; then
    printf '%s' "$_I18N_OUT"
    return 0
  fi
  if _i18n_get_into "cfg.${key}.desc" ''; then
    printf '%s' "$_I18N_OUT"
    return 0
  fi
  printf '%s' "$fallback"
}

i18n_group_label() {
  local raw=$1 key=''
  case $raw in
    'shell & runtime')           key='ui.group.shell_runtime' ;;
    'shell & terminal')          key='ui.group.shell_terminal' ;;
    'editor & system')           key='ui.group.editor_system' ;;
    'sbc system')                key='ui.group.sbc_system' ;;
    'runtime · low-RAM warning') key='ui.group.runtime_low_ram' ;;
    *)                           key="ui.group.${raw}" ;;
  esac
  if _i18n_get_into "$key" ''; then
    printf '%s' "$_I18N_OUT"
  else
    printf '%s' "$raw"
  fi
}
