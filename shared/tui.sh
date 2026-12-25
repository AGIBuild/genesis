# UI layer: Space + Arrow-Key interactive TUI widgets (Bash 3.2 compatible; shared by macOS and Linux).
#
# Rendering model (flicker-free, fork-free key handling):
#   1. A menu builds its frame as a list of strings (TUI_FRAME[]) using plain variable concatenation.
#      Per-row strings are rendered lazily once and cached; arrow keys only pick cached variants.
#   2. tui_paint() diffs TUI_FRAME[] against the previous frame and rewrites only the changed lines
#      (no clear-then-draw blank state) in a single write.

TUI_SAVED_STTY=''
TUI_ACTIVE=false
SELECTED_INDICES=()
SELECTED_SINGLE_INDEX=0
SELECTED_SINGLE_ID=''

TUI_ESC=$'\033'
TUI_FRAME=()
TUI_PREV=()
TUI_PREV_COUNT=0
TUI_REPAINT=false
TUI_ROWS=0
TUI_COLS=0

tui_cleanup_terminal() {
  if $TUI_ACTIVE; then
    if [[ -n $TUI_SAVED_STTY ]]; then
      stty "$TUI_SAVED_STTY" 2>/dev/null || true
    fi
    printf '\033[?7h\033[?25h'
    TUI_ACTIVE=false
  fi
}

tui_enter_raw_mode() {
  TUI_SAVED_STTY=$(stty -g)
  TUI_ACTIVE=true
  trap 'tui_cleanup_terminal' INT TERM EXIT
  stty -echo -icanon min 1 time 0
  printf '\033[?25l\033[?7l'
}

tui_leave_raw_mode() {
  tui_cleanup_terminal
  trap - INT TERM EXIT
}

tui_read_key() {
  local c1='' c2='' c3='' tmo=1
  if ((BASH_VERSINFO[0] >= 4)); then tmo='0.1'; fi
  TUI_KEY=''
  IFS= read -r -n 1 -d '' c1 || {
    TUI_KEY=QUIT
    return 0
  }

  if [[ $c1 == $'\x1b' ]]; then
    IFS= read -r -t "$tmo" -n 1 -d '' c2 || c2=''
    if [[ $c2 == '[' || $c2 == 'O' ]]; then
      IFS= read -r -t "$tmo" -n 1 -d '' c3 || c3=''
    fi
    case "$c2$c3" in
      '[A'|'OA') TUI_KEY=UP ;;
      '[B'|'OB') TUI_KEY=DOWN ;;
      '')        TUI_KEY=QUIT ;;
      *)         TUI_KEY=OTHER ;;
    esac
    return 0
  fi

  case $c1 in
    $'\n'|$'\r')         TUI_KEY=ENTER ;;
    ' ')                 TUI_KEY=SPACE ;;
    k|K)                 TUI_KEY=UP ;;
    j|J)                 TUI_KEY=DOWN ;;
    g|G)                 TUI_KEY=GROUP ;;
    a|A)                 TUI_KEY=ALL ;;
    l|L)                 TUI_KEY=LANG ;;
    q|Q|$'\x03'|$'\x04') TUI_KEY=QUIT ;;
    *)                   TUI_KEY=OTHER ;;
  esac
}

tui_confirm() {
  local prompt=$1 default_yes=${2:-false} suffix answer
  if [[ ${GENESIS_AUTO_YES:-false} == true ]]; then
    return 0
  fi
  if $default_yes; then suffix='[Y/n]'; else suffix='[y/N]'; fi
  while true; do
    printf '%s %s: ' "$prompt" "$suffix"
    IFS= read -r answer || {
      printf '\nGENESIS: %s\n' "$(i18n_t ui.tui.input_ended 'input ended; setup stopped.')" >&2
      exit 1
    }
    case $answer in
      '')
        if $default_yes; then return 0; else return 1; fi
        ;;
      [Yy]|[Yy][Ee][Ss]) return 0 ;;
      [Nn]|[Nn][Oo]) return 1 ;;
      *) printf '%s\n' "$(i18n_t ui.tui.enter_yn 'Please enter y or n.')" ;;
    esac
  done
}

# Locale-independent UTF-8 terminal column width (immune to BSD zh_CN.UTF-8 [ -~] collation quirks).
# tui_width_into VAR TEXT assigns without a subshell; VAR must not be one of: norm ascii non_ascii_bytes.
tui_width_into() {
  local norm=${2//·/.}
  local LC_ALL=C
  local ascii=${norm//[^ -~]/}
  local non_ascii_bytes=$(( ${#norm} - ${#ascii} ))
  printf -v "$1" '%d' "$(( ${#ascii} + (non_ascii_bytes * 2 + 1) / 3 ))"
}

tui_display_width() {
  local w
  tui_width_into w "$1"
  printf '%d\n' "$w"
}

# Pure Bash 3.2 UTF-8 & CJK display-width truncation (appends '…' without splitting multi-byte chars).
# tui_truncate_into VAR TEXT MAX_WIDTH assigns without a subshell; VAR must not collide with this function's locals.
tui_truncate_into() {
  local text=$2 max_w=$3 total_w=0
  tui_width_into total_w "$text"
  if ((max_w <= 1 || total_w <= max_w)); then
    printf -v "$1" '%s' "$text"
    return 0
  fi
  local limit=$((max_w - 1))
  local len=${#text} i=0 w=0 ch byte step cw
  while ((i < len)); do
    ch=${text:i:1}
    printf -v byte '%d' "'$ch"
    byte=$((byte & 255))
    if ((byte < 128)); then
      step=1; cw=1
    elif ((byte < 224)); then
      step=2; cw=1
    elif ((byte < 240)); then
      step=3; cw=2
    else
      step=4; cw=2
    fi
    if ((w + cw > limit)); then break; fi
    w=$((w + cw))
    i=$((i + step))
  done
  printf -v "$1" '%s…' "${text:0:i}"
}

# Reads the terminal size into TUI_ROWS/TUI_COLS with at most one stty exec
# (GENESIS_TUI_HEIGHT / GENESIS_TUI_WIDTH override it for tests).
tui_query_size() {
  if [[ -n ${GENESIS_TUI_HEIGHT:-} && -n ${GENESIS_TUI_WIDTH:-} ]]; then
    TUI_ROWS=$GENESIS_TUI_HEIGHT
    TUI_COLS=$GENESIS_TUI_WIDTH
    return 0
  fi
  local sz
  sz=$(stty size 2>/dev/null) || sz=''
  sz=${sz:-0 0}
  TUI_ROWS=${GENESIS_TUI_HEIGHT:-${sz%% *}}
  TUI_COLS=${GENESIS_TUI_WIDTH:-${sz#* }}
}

# Re-queries the size once per frame; a changed size forces the next paint to rewrite every line.
tui_refresh_size() {
  local rows=$TUI_ROWS cols=$TUI_COLS
  tui_query_size
  if ((TUI_ROWS != rows || TUI_COLS != cols)); then
    TUI_REPAINT=true
  fi
}

tui_paint_reset() {
  TUI_PREV=()
  TUI_PREV_COUNT=0
  TUI_REPAINT=false
}

# Paints TUI_FRAME[] and leaves the cursor at column 0 of the line below it.
# Same height as the previous frame: only changed lines are rewritten (relative cursor moves, erase-to-EOL
# after the text, never a blank intermediate state). Different height or resize: rewrite the whole frame.
tui_paint() {
  local n=${#TUI_FRAME[@]} i cur out=''
  if ((n != TUI_PREV_COUNT)) || $TUI_REPAINT; then
    if ((TUI_PREV_COUNT > 0)); then
      out="${TUI_ESC}[${TUI_PREV_COUNT}A"
    fi
    for ((i = 0; i < n; i++)); do
      out="${out}"$'\r'"${TUI_FRAME[i]}${TUI_ESC}[K"$'\n'
    done
    out="${out}${TUI_ESC}[J"
  else
    cur=$n
    for ((i = 0; i < n; i++)); do
      if [[ ${TUI_FRAME[i]} != "${TUI_PREV[i]}" ]]; then
        if ((cur > i)); then
          out="${out}${TUI_ESC}[$((cur - i))A"
        elif ((cur < i)); then
          out="${out}${TUI_ESC}[$((i - cur))B"
        fi
        out="${out}"$'\r'"${TUI_FRAME[i]}${TUI_ESC}[K"
        cur=$i
      fi
    done
    if ((cur < n)); then
      out="${out}${TUI_ESC}[$((n - cur))B"$'\r'
    fi
  fi
  printf '%s' "$out"

  TUI_PREV=()
  for ((i = 0; i < n; i++)); do
    TUI_PREV[i]=${TUI_FRAME[i]}
  done
  TUI_PREV_COUNT=$n
  TUI_REPAINT=false
}

# Renders and runs an interactive checkbox list with:
#   - Dynamic CJK-aware 3-column alignment (Name | Status · Version | — Description)
#   - Automatic viewport scrolling when menu height exceeds terminal window height
#   - Group toggle ('g'), select-all ('a'), live language switch ('l'), Space toggle, Arrow/j/k navigation
# Nested helpers below share this function's locals (dynamic scope).
tui_run_checkbox_menu() {
  local refresh_cb=${1:-} header_key=${2:-} header_fallback=${3:-}
  local row_count=${#MENU_ROW_TYPES[@]}
  local -a sel_row_map=() sel_groups=() row_to_sel=() checked=() row_cache=()
  local r s cursor=0 sel_count=0 scroll_top=0 all_on cur_grp=''
  local col1_target=24 col2_target=28 cache_cols=-1
  local lbl_inst lbl_uninst lbl_sel hint_text hdr_line=''
  local memo_cnt=-1 memo_above=-1 memo_below=-1 foot_line='' above_line='' below_line=''

  # Static texts that only change with the language.
  tui_cb_refresh_text() {
    local lang_badge hdr_text
    lbl_inst=$(i18n_t ui.badge.installed 'installed')
    lbl_uninst=$(i18n_t ui.badge.not_installed 'not installed')
    lbl_sel=$(i18n_t ui.badge.selected 'selected')
    hint_text=$(i18n_t ui.tui.hint_multi '↑/↓ move · Space toggle · g group · a all · l 中文 · Enter confirm · q quit')
    if [[ -n $header_key ]]; then
      lang_badge=$(i18n_t lang.badge 'EN')
      hdr_text=$(i18n_t "$header_key" "$header_fallback")
      hdr_line="${C_BLUE_BOLD}==> ${hdr_text}${C_RESET} ${C_DIM}[${lang_badge}]${C_RESET}"
    fi
    row_cache=()
    memo_cnt=-1
    memo_above=-1
    memo_below=-1
  }

  tui_compute_checkbox_layout() {
    local rr ww st_t lbl_unavail
    col1_target=24
    col2_target=28
    for ((rr = 0; rr < row_count; rr++)); do
      if [[ ${MENU_ROW_TYPES[rr]} == group ]]; then
        continue
      fi
      tui_width_into ww "${MENU_ROW_LABELS[rr]}"
      if ((ww + 2 > col1_target)); then col1_target=$((ww + 2)); fi
      if ((col1_target > 32)); then col1_target=32; fi

      case ${MENU_ROW_TYPES[rr]} in
        installed)   st_t="${lbl_inst} · ${MENU_ROW_EXTRAS[rr]}" ;;
        unavailable)
          lbl_unavail=$(i18n_t ui.badge.unavailable 'unavailable: {0}' "${MENU_ROW_EXTRAS[rr]}")
          st_t="$lbl_unavail"
          ;;
        selectable)
          st_t=${MENU_ROW_EXTRAS[rr]:-$lbl_uninst}
          ;;
      esac
      tui_width_into ww "$st_t"
      if ((ww + 2 > col2_target)); then col2_target=$((ww + 2)); fi
      if ((col2_target > 38)); then col2_target=38; fi
    done
  }

  # Renders every cached variant of row $1 (index = row*4 + cursor*2 + checked; non-selectable rows use variant 0).
  tui_cb_build_row() {
    local i=$1 label=${MENU_ROW_LABELS[i]}
    local name_w name_n name_pad status_w status_n status_pad summary_col='' desc_txt avail_desc_w
    local plain_status badge box pointer name_color chk cur

    if [[ ${MENU_ROW_TYPES[i]} == group ]]; then
      row_cache[i * 4]="  ${C_BLUE_BOLD}[${label}]${C_RESET}"
      return 0
    fi

    tui_width_into name_w "$label"
    name_n=$((col1_target - name_w))
    if ((name_n < 1)); then name_n=1; fi
    printf -v name_pad '%*s' "$name_n" ''

    if [[ -n ${MENU_ROW_SOURCES[i]} ]]; then
      desc_txt=${MENU_ROW_SOURCES[i]}
      if ((TUI_COLS >= 40)); then
        # Leave 1 col before the right edge so trailing CSI K under DECAWM-off never erases '…'.
        avail_desc_w=$((TUI_COLS - 12 - col1_target - col2_target))
        if ((avail_desc_w >= 8)); then
          tui_truncate_into desc_txt "$desc_txt" "$avail_desc_w"
        fi
      fi
      summary_col=" ${C_DIM}— ${desc_txt}${C_RESET}"
    fi

    case ${MENU_ROW_TYPES[i]} in
      installed)
        plain_status="${lbl_inst} · ${MENU_ROW_EXTRAS[i]}"
        tui_width_into status_w "$plain_status"
        status_n=$((col2_target - status_w))
        if ((status_n < 1)); then status_n=1; fi
        printf -v status_pad '%*s' "$status_n" ''
        badge="${C_GREEN}${lbl_inst}${C_RESET} · ${C_CYAN}${MENU_ROW_EXTRAS[i]}${C_RESET}"
        row_cache[i * 4]="    ${C_GREEN}[✓] ${label}${C_RESET}${name_pad}${badge}${status_pad}${summary_col}"
        ;;
      unavailable)
        plain_status=$(i18n_t ui.badge.unavailable 'unavailable: {0}' "${MENU_ROW_EXTRAS[i]}")
        tui_width_into status_w "$plain_status"
        status_n=$((col2_target - status_w))
        if ((status_n < 1)); then status_n=1; fi
        printf -v status_pad '%*s' "$status_n" ''
        badge="${C_RED}${plain_status}${C_RESET}"
        row_cache[i * 4]="    ${C_DIM}[-] ${label}${C_RESET}${name_pad}${badge}${status_pad}${summary_col}"
        ;;
      selectable)
        for chk in 0 1; do
          if ((chk == 1)); then
            box="${C_MAGENTA_BOLD}[●]${C_RESET}"
            badge="${C_MAGENTA_BOLD}${lbl_sel}${C_RESET}"
            plain_status=$lbl_sel
          elif [[ -n ${MENU_ROW_EXTRAS[i]} ]]; then
            box="[ ]"
            badge="${C_YELLOW}${MENU_ROW_EXTRAS[i]}${C_RESET}"
            plain_status=${MENU_ROW_EXTRAS[i]}
          else
            box="[ ]"
            badge="${C_YELLOW}${lbl_uninst}${C_RESET}"
            plain_status=$lbl_uninst
          fi
          tui_width_into status_w "$plain_status"
          status_n=$((col2_target - status_w))
          if ((status_n < 1)); then status_n=1; fi
          printf -v status_pad '%*s' "$status_n" ''
          for cur in 0 1; do
            if ((cur == 1)); then
              pointer="${C_CYAN_BOLD}❯${C_RESET}"
              name_color=$C_CYAN_BOLD
            else
              pointer=" "
              name_color=$C_BOLD
            fi
            row_cache[i * 4 + cur * 2 + chk]="  ${pointer} ${box} ${name_color}${label}${C_RESET}${name_pad}${badge}${status_pad}${summary_col}"
          done
        done
        ;;
    esac
  }

  tui_cb_build_frame() {
    local i s_idx v count_checked=0
    local budget start_row=0 end_row=$row_count focus_row anchor_row extra_chrome=2

    tui_refresh_size
    if ((TUI_COLS != cache_cols)); then
      row_cache=()
      cache_cols=$TUI_COLS
    fi

    for ((s_idx = 0; s_idx < sel_count; s_idx++)); do
      if ((checked[s_idx] == 1)); then count_checked=$((count_checked + 1)); fi
    done

    [[ -n $header_key ]] && extra_chrome=3
    if ((sel_count > 0 && TUI_ROWS > 0 && row_count + extra_chrome > TUI_ROWS)); then
      budget=$((TUI_ROWS - extra_chrome - 2))
      if ((budget < 5)); then budget=5; fi
      if ((budget < row_count)); then
        focus_row=${sel_row_map[cursor]}
        anchor_row=$focus_row
        if ((focus_row > 0)) && [[ ${MENU_ROW_TYPES[focus_row - 1]} == group ]]; then
          anchor_row=$((focus_row - 1))
        fi
        if ((anchor_row < scroll_top)); then
          scroll_top=$anchor_row
        elif ((focus_row >= scroll_top + budget)); then
          scroll_top=$((focus_row - budget + 1))
        fi
        if ((scroll_top + budget > row_count)); then
          scroll_top=$((row_count - budget))
        fi
        if ((scroll_top < 0)); then scroll_top=0; fi
        start_row=$scroll_top
        end_row=$((scroll_top + budget))
      fi
    fi

    TUI_FRAME=()
    if [[ -n $header_key ]]; then
      TUI_FRAME+=("$hdr_line")
    fi

    if ((start_row > 0)); then
      if ((start_row != memo_above)); then
        memo_above=$start_row
        above_line="  ${C_DIM}$(i18n_t ui.tui.more_above '↑ {0} more above' "$start_row")${C_RESET}"
      fi
      TUI_FRAME+=("$above_line")
    fi

    for ((i = start_row; i < end_row; i++)); do
      v=0
      if [[ ${MENU_ROW_TYPES[i]} == selectable ]]; then
        s_idx=${row_to_sel[i]}
        v=$((checked[s_idx]))
        if ((s_idx == cursor)); then v=$((v + 2)); fi
      fi
      if [[ -z ${row_cache[i * 4 + v]:-} ]]; then
        tui_cb_build_row "$i"
      fi
      TUI_FRAME+=("${row_cache[i * 4 + v]}")
    done

    if ((end_row < row_count)); then
      if ((row_count - end_row != memo_below)); then
        memo_below=$((row_count - end_row))
        below_line="  ${C_DIM}$(i18n_t ui.tui.more_below '↓ {0} more below' "$memo_below")${C_RESET}"
      fi
      TUI_FRAME+=("$below_line")
    fi

    if ((sel_count > 0)); then
      if ((count_checked != memo_cnt)); then
        memo_cnt=$count_checked
        foot_line="  ${C_CYAN_BOLD}$(i18n_t ui.tui.selected_count 'Selected: {0}/{1}' "$count_checked" "$sel_count")${C_RESET} ${C_DIM}(${hint_text})${C_RESET}"
      fi
      TUI_FRAME+=("$foot_line")
    fi
  }

  tui_cb_render() {
    tui_cb_build_frame
    tui_paint
  }

  SELECTED_INDICES=()
  for ((r = 0; r < row_count; r++)); do
    row_to_sel[r]=-1
    if [[ ${MENU_ROW_TYPES[r]} == group ]]; then
      cur_grp=${MENU_ROW_GROUPS[r]:-${MENU_ROW_LABELS[r]}}
      continue
    fi
    if [[ ${MENU_ROW_TYPES[r]} == selectable ]]; then
      row_to_sel[r]=${#sel_row_map[@]}
      sel_row_map+=("$r")
      sel_groups+=("$cur_grp")
      checked+=("${MENU_ROW_PRECHECKED[r]:-0}")
    fi
  done
  sel_count=${#sel_row_map[@]}
  tui_cb_refresh_text
  tui_compute_checkbox_layout
  tui_paint_reset

  if ((sel_count == 0)); then
    cursor=-1
    tui_cb_render
    printf '  %s%s%s\n' "$C_GREEN" "$(i18n_t ui.tui.all_installed 'All available items in this section are already installed.')" "$C_RESET"
    return 0
  fi

  tui_enter_raw_mode
  tui_cb_render

  while true; do
    tui_read_key
    case $TUI_KEY in
      UP)
        cursor=$(((cursor - 1 + sel_count) % sel_count))
        tui_cb_render
        ;;
      DOWN)
        cursor=$(((cursor + 1) % sel_count))
        tui_cb_render
        ;;
      SPACE)
        if ((checked[cursor] == 1)); then
          checked[cursor]=0
        else
          checked[cursor]=1
        fi
        tui_cb_render
        ;;
      GROUP)
        local target_grp=${sel_groups[cursor]} grp_all_on=true
        for ((s = 0; s < sel_count; s++)); do
          if [[ ${sel_groups[s]} == "$target_grp" ]] && ((checked[s] == 0)); then
            grp_all_on=false
            break
          fi
        done
        for ((s = 0; s < sel_count; s++)); do
          if [[ ${sel_groups[s]} == "$target_grp" ]]; then
            if $grp_all_on; then checked[s]=0; else checked[s]=1; fi
          fi
        done
        tui_cb_render
        ;;
      ALL)
        all_on=true
        for ((s = 0; s < sel_count; s++)); do
          if ((checked[s] == 0)); then all_on=false; break; fi
        done
        for ((s = 0; s < sel_count; s++)); do
          if $all_on; then checked[s]=0; else checked[s]=1; fi
        done
        tui_cb_render
        ;;
      LANG)
        if command -v i18n_cycle_lang >/dev/null 2>&1; then
          i18n_cycle_lang
          [[ -n $refresh_cb ]] && "$refresh_cb"
          tui_cb_refresh_text
          tui_compute_checkbox_layout
          tui_cb_render
        fi
        ;;
      ENTER)
        break
        ;;
      QUIT)
        tui_leave_raw_mode
        printf '%s\n' "$(i18n_t ui.tui.setup_stopped 'Setup stopped.')"
        exit 0
        ;;
    esac
  done

  tui_leave_raw_mode

  for ((s = 0; s < sel_count; s++)); do
    if ((checked[s] == 1)); then
      r=${sel_row_map[s]}
      SELECTED_INDICES+=("${MENU_ROW_CAT_IDX[r]}")
    fi
  done
}

tui_run_single_select() {
  local refresh_cb=${1:-} header_key=${2:-} header_fallback=${3:-}
  local item_count=${#SINGLE_ROW_IDS[@]}
  local cursor=0 col1_target=18 cache_cols=-1 hint_text hdr_line=''
  local -a item_cache=() foot_cache=()

  SELECTED_SINGLE_INDEX=0
  SELECTED_SINGLE_ID=''
  ((item_count > 0)) || return 0

  tui_ss_refresh_text() {
    local lang_badge hdr_text
    hint_text=$(i18n_t ui.tui.hint_single '↑/↓ move · l 中文 · Enter select · q quit')
    if [[ -n $header_key ]]; then
      lang_badge=$(i18n_t lang.badge 'EN')
      hdr_text=$(i18n_t "$header_key" "$header_fallback")
      hdr_line="${C_BLUE_BOLD}==> ${hdr_text}${C_RESET} ${C_DIM}[${lang_badge}]${C_RESET}"
    fi
    item_cache=()
    foot_cache=()
  }

  tui_compute_single_layout() {
    local ii ww
    col1_target=18
    for ((ii = 0; ii < item_count; ii++)); do
      tui_width_into ww "${SINGLE_ROW_TITLES[ii]}"
      if ((ww + 2 > col1_target)); then col1_target=$((ww + 2)); fi
      if ((col1_target > 30)); then col1_target=30; fi
    done
  }

  # Renders both variants (index = item*2 + is_cursor) of item $1.
  tui_ss_build_item() {
    local i=$1 name_w pad_n pad desc_txt avail_desc_w desc_col='' cur pointer radio name_color
    tui_width_into name_w "${SINGLE_ROW_TITLES[i]}"
    pad_n=$((col1_target - name_w))
    if ((pad_n < 1)); then pad_n=1; fi
    printf -v pad '%*s' "$pad_n" ''
    if [[ -n ${SINGLE_ROW_DESCS[i]} ]]; then
      desc_txt=${SINGLE_ROW_DESCS[i]}
      if ((TUI_COLS >= 40)); then
        # Leave 1 col before the right edge so trailing CSI K under DECAWM-off never erases '…'.
        avail_desc_w=$((TUI_COLS - 12 - col1_target))
        if ((avail_desc_w >= 8)); then
          tui_truncate_into desc_txt "$desc_txt" "$avail_desc_w"
        fi
      fi
      desc_col=" ${C_DIM}— ${desc_txt}${C_RESET}"
    fi
    for cur in 0 1; do
      if ((cur == 1)); then
        pointer="${C_CYAN_BOLD}❯${C_RESET}"
        radio="${C_MAGENTA_BOLD}(●)${C_RESET}"
        name_color=$C_CYAN_BOLD
      else
        pointer=" "
        radio="( )"
        name_color=$C_BOLD
      fi
      item_cache[i * 2 + cur]="  ${pointer} ${radio} ${name_color}${SINGLE_ROW_TITLES[i]}${C_RESET}${pad}${desc_col}"
    done
  }

  tui_ss_render() {
    local idx cur
    tui_refresh_size
    if ((TUI_COLS != cache_cols)); then
      item_cache=()
      cache_cols=$TUI_COLS
    fi

    TUI_FRAME=()
    if [[ -n $header_key ]]; then
      TUI_FRAME+=("$hdr_line")
    fi
    for ((idx = 0; idx < item_count; idx++)); do
      cur=0
      if ((idx == cursor)); then cur=1; fi
      if [[ -z ${item_cache[idx * 2 + cur]:-} ]]; then
        tui_ss_build_item "$idx"
      fi
      TUI_FRAME+=("${item_cache[idx * 2 + cur]}")
    done
    if [[ -z ${foot_cache[cursor]:-} ]]; then
      foot_cache[cursor]="  ${C_CYAN_BOLD}$(i18n_t ui.role.footer_label 'Role preset: {0}' "${SINGLE_ROW_IDS[cursor]}")${C_RESET} ${C_DIM}(${hint_text})${C_RESET}"
    fi
    TUI_FRAME+=("${foot_cache[cursor]}")
    tui_paint
  }

  tui_ss_refresh_text
  tui_compute_single_layout
  tui_paint_reset
  tui_enter_raw_mode
  tui_ss_render

  while true; do
    tui_read_key
    case $TUI_KEY in
      UP)
        cursor=$(((cursor - 1 + item_count) % item_count))
        tui_ss_render
        ;;
      DOWN)
        cursor=$(((cursor + 1) % item_count))
        tui_ss_render
        ;;
      LANG)
        if command -v i18n_cycle_lang >/dev/null 2>&1; then
          i18n_cycle_lang
          [[ -n $refresh_cb ]] && "$refresh_cb"
          tui_ss_refresh_text
          tui_compute_single_layout
          tui_ss_render
        fi
        ;;
      SPACE|ENTER)
        break
        ;;
      QUIT)
        tui_leave_raw_mode
        printf '%s\n' "$(i18n_t ui.tui.setup_stopped 'Setup stopped.')"
        exit 0
        ;;
    esac
  done

  tui_leave_raw_mode
  SELECTED_SINGLE_INDEX=$cursor
  SELECTED_SINGLE_ID=${SINGLE_ROW_IDS[cursor]}
}
