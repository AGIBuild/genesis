# UI layer: Space + Arrow-Key interactive multi-select TUI widget (Bash 3.2 compatible).

TUI_SAVED_STTY=''
TUI_ACTIVE=false
SELECTED_INDICES=()
SELECTED_SINGLE_INDEX=0
SELECTED_SINGLE_ID=''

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
  local c1 c2 c3
  TUI_KEY=''
  IFS= read -r -n 1 -d '' c1 || {
    TUI_KEY=QUIT
    return 0
  }

  if [[ $c1 == $'\x1b' ]]; then
    stty min 0 time 1
    IFS= read -r -n 1 -d '' c2 || c2=''
    if [[ $c2 == '[' || $c2 == 'O' ]]; then
      IFS= read -r -n 1 -d '' c3 || c3=''
    fi
    stty min 1 time 0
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
tui_display_width() {
  local norm=${1//·/.}
  local LC_ALL=C
  local ascii=${norm//[^ -~]/}
  local non_ascii_bytes=$(( ${#norm} - ${#ascii} ))
  printf '%d\n' "$(( ${#ascii} + (non_ascii_bytes * 2 + 1) / 3 ))"
}

# Pure Bash 3.2 UTF-8 & CJK display-width truncation (appends '…' without splitting multi-byte chars).
tui_truncate_to_width() {
  local text=$1 max_w=$2
  local norm=${text//·/.}
  local LC_ALL=C
  local ascii=${norm//[^ -~]/}
  local non_ascii=$(( ${#norm} - ${#ascii} ))
  local total_w=$(( ${#ascii} + (non_ascii * 2 + 1) / 3 ))
  if ((max_w <= 1 || total_w <= max_w)); then
    printf '%s' "$text"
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
  printf '%s…' "${text:0:i}"
}

tui_terminal_rows() {
  if [[ -n ${GENESIS_TUI_HEIGHT:-} ]]; then
    printf '%s\n' "$GENESIS_TUI_HEIGHT"
    return 0
  fi
  local sz rows=0
  sz=$(stty size 2>/dev/null) || sz=''
  if [[ -n $sz ]]; then
    rows=${sz%% *}
  fi
  printf '%d\n' "${rows:-0}"
}

tui_terminal_cols() {
  if [[ -n ${GENESIS_TUI_WIDTH:-} ]]; then
    printf '%s\n' "$GENESIS_TUI_WIDTH"
    return 0
  fi
  local sz cols=0
  sz=$(stty size 2>/dev/null) || sz=''
  if [[ -n $sz ]]; then
    cols=${sz#* }
  fi
  printf '%d\n' "${cols:-0}"
}

# Renders and runs an interactive checkbox list with:
#   - Dynamic CJK-aware 3-column alignment (Name | Status · Version | — Description)
#   - Automatic viewport scrolling when menu height exceeds terminal window height
#   - Group toggle ('g'), select-all ('a'), live language switch ('l'), Space toggle, Arrow/j/k navigation
tui_run_checkbox_menu() {
  local refresh_cb=${1:-} header_key=${2:-} header_fallback=${3:-}
  local row_count=${#MENU_ROW_TYPES[@]}
  local -a sel_row_map=() sel_groups=() row_to_sel=() checked=()
  local r s cursor=0 sel_count=0 lines_drawn=0 scroll_top=0 all_on cur_grp=''
  local col1_target=24 col2_target=28 w st_txt
  local pointer box name_color badge plain_status name_w status_w name_pad status_pad summary_col

  tui_compute_checkbox_layout() {
    local rr st_t ww lbl_inst lbl_uninst lbl_unavail
    col1_target=24
    col2_target=28
    lbl_inst=$(i18n_t ui.badge.installed 'installed')
    lbl_uninst=$(i18n_t ui.badge.not_installed 'not installed')
    for ((rr = 0; rr < row_count; rr++)); do
      if [[ ${MENU_ROW_TYPES[rr]} == group ]]; then
        continue
      fi
      ww=$(tui_display_width "${MENU_ROW_LABELS[rr]}")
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
      ww=$(tui_display_width "$st_t")
      if ((ww + 2 > col2_target)); then col2_target=$((ww + 2)); fi
      if ((col2_target > 38)); then col2_target=38; fi
    done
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
  tui_compute_checkbox_layout

  tui_draw_frame() {
    local redraw_header=${1:-false}
    local i s_idx is_cur=false is_chk=0 count_checked=0
    local term_h term_w budget start_row=0 end_row=$row_count focus_row anchor_row
    local lbl_inst lbl_uninst lbl_sel lang_badge hdr_text avail_desc_w desc_txt

    lbl_inst=$(i18n_t ui.badge.installed 'installed')
    lbl_uninst=$(i18n_t ui.badge.not_installed 'not installed')
    lbl_sel=$(i18n_t ui.badge.selected 'selected')
    lang_badge=$(i18n_t lang.badge 'EN')

    for ((s_idx = 0; s_idx < sel_count; s_idx++)); do
      if ((checked[s_idx] == 1)); then count_checked=$((count_checked + 1)); fi
    done

    term_h=$(tui_terminal_rows)
    term_w=$(tui_terminal_cols)
    local extra_chrome=2
    [[ -n $header_key ]] && extra_chrome=3
    if ((sel_count > 0 && term_h > 0 && row_count + extra_chrome > term_h)); then
      budget=$((term_h - extra_chrome - 2))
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

    if ((lines_drawn > 0)); then
      if [[ $redraw_header == true && -n $header_key ]]; then
        printf '\033[%dA\r' "$((lines_drawn + 1))"
      else
        printf '\033[%dA\r' "$lines_drawn"
      fi
    fi

    if [[ -n $header_key ]] && { ((lines_drawn == 0)) || [[ $redraw_header == true ]]; }; then
      hdr_text=$(i18n_t "$header_key" "$header_fallback")
      printf '\033[2K%s==> %s%s %s[%s]%s\n' "$C_BLUE_BOLD" "$hdr_text" "$C_RESET" "$C_DIM" "$lang_badge" "$C_RESET"
    fi
    lines_drawn=0

    if ((start_row > 0)); then
      printf '\033[2K  %s%s%s\n' "$C_DIM" "$(i18n_t ui.tui.more_above '↑ {0} more above' "$start_row")" "$C_RESET"
      lines_drawn=$((lines_drawn + 1))
    fi

    for ((i = start_row; i < end_row; i++)); do
      printf '\033[2K'
      if [[ ${MENU_ROW_TYPES[i]} == group ]]; then
        printf '  %s[%s]%s\n' "$C_BLUE_BOLD" "${MENU_ROW_LABELS[i]}" "$C_RESET"
        lines_drawn=$((lines_drawn + 1))
        continue
      fi

      name_w=$(tui_display_width "${MENU_ROW_LABELS[i]}")
      name_pad=$((col1_target - name_w))
      if ((name_pad < 1)); then name_pad=1; fi
      summary_col=''
      if [[ -n ${MENU_ROW_SOURCES[i]} ]]; then
        desc_txt=${MENU_ROW_SOURCES[i]}
        if ((term_w >= 40)); then
          avail_desc_w=$((term_w - 11 - col1_target - col2_target))
          if ((avail_desc_w >= 8)); then
            desc_txt=$(tui_truncate_to_width "$desc_txt" "$avail_desc_w")
          fi
        fi
        summary_col=" ${C_DIM}— ${desc_txt}${C_RESET}"
      fi

      case ${MENU_ROW_TYPES[i]} in
        installed)
          plain_status="${lbl_inst} · ${MENU_ROW_EXTRAS[i]}"
          status_w=$(tui_display_width "$plain_status")
          status_pad=$((col2_target - status_w))
          if ((status_pad < 1)); then status_pad=1; fi
          printf '    %s[✓] %s%s%*s%s%*s%s\n' \
            "$C_GREEN" "${MENU_ROW_LABELS[i]}" "$C_RESET" \
            "$name_pad" '' \
            "$(theme_badge_installed "${MENU_ROW_EXTRAS[i]}")" \
            "$status_pad" '' \
            "$summary_col"
          ;;
        unavailable)
          plain_status=$(i18n_t ui.badge.unavailable 'unavailable: {0}' "${MENU_ROW_EXTRAS[i]}")
          status_w=$(tui_display_width "$plain_status")
          status_pad=$((col2_target - status_w))
          if ((status_pad < 1)); then status_pad=1; fi
          printf '    %s[-] %s%s%*s%s%*s%s\n' \
            "$C_DIM" "${MENU_ROW_LABELS[i]}" "$C_RESET" \
            "$name_pad" '' \
            "$(theme_badge_unavailable "${MENU_ROW_EXTRAS[i]}")" \
            "$status_pad" '' \
            "$summary_col"
          ;;
        selectable)
          s_idx=${row_to_sel[i]}
          if ((s_idx == cursor)); then is_cur=true; else is_cur=false; fi
          is_chk=${checked[s_idx]}
          if ((is_chk == 1)); then
            box="${C_MAGENTA_BOLD}[●]${C_RESET}"
            badge=$(theme_badge_selected)
            plain_status=$lbl_sel
          elif [[ -n ${MENU_ROW_EXTRAS[i]} ]]; then
            box="[ ]"
            badge=$(theme_badge_update "${MENU_ROW_EXTRAS[i]}")
            plain_status=${MENU_ROW_EXTRAS[i]}
          else
            box="[ ]"
            badge=$(theme_badge_uninstalled)
            plain_status=$lbl_uninst
          fi
          status_w=$(tui_display_width "$plain_status")
          status_pad=$((col2_target - status_w))
          if ((status_pad < 1)); then status_pad=1; fi
          if $is_cur && ((sel_count > 0)); then
            pointer="${C_CYAN_BOLD}❯${C_RESET}"
            name_color="$C_CYAN_BOLD"
          else
            pointer=" "
            name_color="$C_BOLD"
          fi
          printf '  %s %s %s%s%s%*s%s%*s%s\n' \
            "$pointer" "$box" "$name_color" "${MENU_ROW_LABELS[i]}" "$C_RESET" \
            "$name_pad" '' \
            "$badge" \
            "$status_pad" '' \
            "$summary_col"
          ;;
      esac
      lines_drawn=$((lines_drawn + 1))
    done

    if ((end_row < row_count)); then
      printf '\033[2K  %s%s%s\n' "$C_DIM" "$(i18n_t ui.tui.more_below '↓ {0} more below' "$((row_count - end_row))")" "$C_RESET"
      lines_drawn=$((lines_drawn + 1))
    fi

    if ((sel_count > 0)); then
      printf '\033[2K  %s%s%s %s(%s)%s\n' \
        "$C_CYAN_BOLD" "$(i18n_t ui.tui.selected_count 'Selected: {0}/{1}' "$count_checked" "$sel_count")" "$C_RESET" \
        "$C_DIM" "$(i18n_t ui.tui.hint_multi '↑/↓ move · Space toggle · g group · a all · l 中文 · Enter confirm · q quit')" "$C_RESET"
      lines_drawn=$((lines_drawn + 1))
    fi
  }

  if ((sel_count == 0)); then
    cursor=-1
    tui_draw_frame
    printf '  %s%s%s\n' "$C_GREEN" "$(i18n_t ui.tui.all_installed 'All available items in this section are already installed.')" "$C_RESET"
    return 0
  fi

  tui_enter_raw_mode
  tui_draw_frame

  while true; do
    tui_read_key
    case $TUI_KEY in
      UP)
        cursor=$(((cursor - 1 + sel_count) % sel_count))
        tui_draw_frame
        ;;
      DOWN)
        cursor=$(((cursor + 1) % sel_count))
        tui_draw_frame
        ;;
      SPACE)
        if ((checked[cursor] == 1)); then
          checked[cursor]=0
        else
          checked[cursor]=1
        fi
        tui_draw_frame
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
        tui_draw_frame
        ;;
      ALL)
        all_on=true
        for ((s = 0; s < sel_count; s++)); do
          if ((checked[s] == 0)); then all_on=false; break; fi
        done
        for ((s = 0; s < sel_count; s++)); do
          if $all_on; then checked[s]=0; else checked[s]=1; fi
        done
        tui_draw_frame
        ;;
      LANG)
        if command -v i18n_cycle_lang >/dev/null 2>&1; then
          i18n_cycle_lang
          [[ -n $refresh_cb ]] && "$refresh_cb"
          tui_compute_checkbox_layout
          tui_draw_frame true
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
  local cursor=0 lines_drawn=0 i w col1_target=18 name_w pad pointer radio name_color desc_col

  SELECTED_SINGLE_INDEX=0
  SELECTED_SINGLE_ID=''
  ((item_count > 0)) || return 0

  tui_compute_single_layout() {
    local ii ww
    col1_target=18
    for ((ii = 0; ii < item_count; ii++)); do
      ww=$(tui_display_width "${SINGLE_ROW_TITLES[ii]}")
      if ((ww + 2 > col1_target)); then col1_target=$((ww + 2)); fi
      if ((col1_target > 30)); then col1_target=30; fi
    done
  }
  tui_compute_single_layout

  tui_draw_single_frame() {
    local redraw_header=${1:-false}
    local idx term_w avail_desc_w desc_txt lang_badge hdr_text
    term_w=$(tui_terminal_cols)
    lang_badge=$(i18n_t lang.badge 'EN')
    if ((lines_drawn > 0)); then
      if [[ $redraw_header == true && -n $header_key ]]; then
        printf '\033[%dA\r' "$((lines_drawn + 1))"
      else
        printf '\033[%dA\r' "$lines_drawn"
      fi
    fi

    if [[ -n $header_key ]] && { ((lines_drawn == 0)) || [[ $redraw_header == true ]]; }; then
      hdr_text=$(i18n_t "$header_key" "$header_fallback")
      printf '\033[2K%s==> %s%s %s[%s]%s\n' "$C_BLUE_BOLD" "$hdr_text" "$C_RESET" "$C_DIM" "$lang_badge" "$C_RESET"
    fi
    lines_drawn=0

    for ((idx = 0; idx < item_count; idx++)); do
      printf '\033[2K'
      name_w=$(tui_display_width "${SINGLE_ROW_TITLES[idx]}")
      pad=$((col1_target - name_w))
      if ((pad < 1)); then pad=1; fi
      desc_col=''
      if [[ -n ${SINGLE_ROW_DESCS[idx]} ]]; then
        desc_txt=${SINGLE_ROW_DESCS[idx]}
        if ((term_w >= 40)); then
          avail_desc_w=$((term_w - 11 - col1_target))
          if ((avail_desc_w >= 8)); then
            desc_txt=$(tui_truncate_to_width "$desc_txt" "$avail_desc_w")
          fi
        fi
        desc_col=" ${C_DIM}— ${desc_txt}${C_RESET}"
      fi
      if ((idx == cursor)); then
        pointer="${C_CYAN_BOLD}❯${C_RESET}"
        radio="${C_MAGENTA_BOLD}(●)${C_RESET}"
        name_color="$C_CYAN_BOLD"
      else
        pointer=" "
        radio="( )"
        name_color="$C_BOLD"
      fi
      printf '  %s %s %s%s%s%*s%s\n' \
        "$pointer" "$radio" "$name_color" "${SINGLE_ROW_TITLES[idx]}" "$C_RESET" \
        "$pad" '' "$desc_col"
      lines_drawn=$((lines_drawn + 1))
    done

    printf '\033[2K  %s%s%s %s(%s)%s\n' \
      "$C_CYAN_BOLD" "$(i18n_t ui.role.footer_label 'Role preset: {0}' "${SINGLE_ROW_IDS[cursor]}")" "$C_RESET" \
      "$C_DIM" "$(i18n_t ui.tui.hint_single '↑/↓ move · l 中文 · Enter select · q quit')" "$C_RESET"
    lines_drawn=$((lines_drawn + 1))
  }

  tui_enter_raw_mode
  tui_draw_single_frame

  while true; do
    tui_read_key
    case $TUI_KEY in
      UP)
        cursor=$(((cursor - 1 + item_count) % item_count))
        tui_draw_single_frame
        ;;
      DOWN)
        cursor=$(((cursor + 1) % item_count))
        tui_draw_single_frame
        ;;
      LANG)
        if command -v i18n_cycle_lang >/dev/null 2>&1; then
          i18n_cycle_lang
          [[ -n $refresh_cb ]] && "$refresh_cb"
          tui_compute_single_layout
          tui_draw_single_frame true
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
