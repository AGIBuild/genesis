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
      printf '\nGENESIS: input ended; setup stopped.\n' >&2
      exit 1
    }
    case $answer in
      '')
        if $default_yes; then return 0; else return 1; fi
        ;;
      [Yy]|[Yy][Ee][Ss]) return 0 ;;
      [Nn]|[Nn][Oo]) return 1 ;;
      *) printf 'Please enter y or n.\n' ;;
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

# Renders and runs an interactive checkbox list with:
#   - Dynamic CJK-aware 3-column alignment (Name | Status · Version | — Description)
#   - Automatic viewport scrolling when menu height exceeds terminal window height
#   - Group toggle ('g'), select-all ('a'), Space toggle, Arrow/j/k navigation
tui_run_checkbox_menu() {
  local row_count=${#MENU_ROW_TYPES[@]}
  local -a sel_row_map=() sel_groups=() row_to_sel=() checked=()
  local r s cursor=0 sel_count=0 lines_drawn=0 scroll_top=0 all_on cur_grp=''
  local col1_target=24 col2_target=28 w st_txt
  local pointer box name_color badge plain_status name_w status_w name_pad status_pad summary_col

  SELECTED_INDICES=()
  for ((r = 0; r < row_count; r++)); do
    row_to_sel[r]=-1
    if [[ ${MENU_ROW_TYPES[r]} == group ]]; then
      cur_grp=${MENU_ROW_LABELS[r]}
      continue
    fi

    w=$(tui_display_width "${MENU_ROW_LABELS[r]}")
    if ((w + 2 > col1_target)); then col1_target=$((w + 2)); fi
    if ((col1_target > 32)); then col1_target=32; fi

    case ${MENU_ROW_TYPES[r]} in
      installed)   st_txt="installed · ${MENU_ROW_EXTRAS[r]}" ;;
      unavailable) st_txt="unavailable: ${MENU_ROW_EXTRAS[r]}" ;;
      selectable)
        st_txt=${MENU_ROW_EXTRAS[r]:-not installed}
        row_to_sel[r]=${#sel_row_map[@]}
        sel_row_map+=("$r")
        sel_groups+=("$cur_grp")
        checked+=("${MENU_ROW_PRECHECKED[r]:-0}")
        ;;
    esac
    w=$(tui_display_width "$st_txt")
    if ((w + 2 > col2_target)); then col2_target=$((w + 2)); fi
    if ((col2_target > 38)); then col2_target=38; fi
  done
  sel_count=${#sel_row_map[@]}

  tui_draw_frame() {
    local i s_idx is_cur=false is_chk=0 count_checked=0
    local term_h budget start_row=0 end_row=$row_count focus_row anchor_row

    for ((s_idx = 0; s_idx < sel_count; s_idx++)); do
      if ((checked[s_idx] == 1)); then count_checked=$((count_checked + 1)); fi
    done

    term_h=$(tui_terminal_rows)
    if ((sel_count > 0 && term_h > 0 && row_count + 2 > term_h)); then
      budget=$((term_h - 4))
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
      printf '\033[%dA\r' "$lines_drawn"
    fi
    lines_drawn=0

    if ((start_row > 0)); then
      printf '\033[2K  %s↑ %d more above%s\n' "$C_DIM" "$start_row" "$C_RESET"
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
        summary_col=" ${C_DIM}— ${MENU_ROW_SOURCES[i]}${C_RESET}"
      fi

      case ${MENU_ROW_TYPES[i]} in
        installed)
          plain_status="installed · ${MENU_ROW_EXTRAS[i]}"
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
          plain_status="unavailable: ${MENU_ROW_EXTRAS[i]}"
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
            plain_status='selected'
          elif [[ -n ${MENU_ROW_EXTRAS[i]} ]]; then
            box="[ ]"
            badge=$(theme_badge_update "${MENU_ROW_EXTRAS[i]}")
            plain_status=${MENU_ROW_EXTRAS[i]}
          else
            box="[ ]"
            badge=$(theme_badge_uninstalled)
            plain_status='not installed'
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
      printf '\033[2K  %s↓ %d more below%s\n' "$C_DIM" "$((row_count - end_row))" "$C_RESET"
      lines_drawn=$((lines_drawn + 1))
    fi

    if ((sel_count > 0)); then
      printf '\033[2K  %sSelected: %d/%d%s %s(↑/↓ move · Space toggle · g group · a all · Enter confirm · q quit)%s\n' \
        "$C_CYAN_BOLD" "$count_checked" "$sel_count" "$C_RESET" "$C_DIM" "$C_RESET"
      lines_drawn=$((lines_drawn + 1))
    fi
  }

  if ((sel_count == 0)); then
    cursor=-1
    tui_draw_frame
    printf '  %sAll available items in this section are already installed.%s\n' "$C_GREEN" "$C_RESET"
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
      ENTER)
        break
        ;;
      QUIT)
        tui_leave_raw_mode
        printf 'Setup stopped.\n'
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
  local item_count=${#SINGLE_ROW_IDS[@]}
  local cursor=0 lines_drawn=0 i w col1_target=18 name_w pad pointer radio name_color desc_col

  SELECTED_SINGLE_INDEX=0
  SELECTED_SINGLE_ID=''
  ((item_count > 0)) || return 0

  for ((i = 0; i < item_count; i++)); do
    w=$(tui_display_width "${SINGLE_ROW_TITLES[i]}")
    if ((w + 2 > col1_target)); then col1_target=$((w + 2)); fi
    if ((col1_target > 30)); then col1_target=30; fi
  done

  tui_draw_single_frame() {
    local idx
    if ((lines_drawn > 0)); then
      printf '\033[%dA\r' "$lines_drawn"
    fi
    lines_drawn=0

    for ((idx = 0; idx < item_count; idx++)); do
      printf '\033[2K'
      name_w=$(tui_display_width "${SINGLE_ROW_TITLES[idx]}")
      pad=$((col1_target - name_w))
      if ((pad < 1)); then pad=1; fi
      desc_col=''
      if [[ -n ${SINGLE_ROW_DESCS[idx]} ]]; then
        desc_col=" ${C_DIM}— ${SINGLE_ROW_DESCS[idx]}${C_RESET}"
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

    printf '\033[2K  %sRole preset: %s%s %s(↑/↓ move · Enter select · q quit)%s\n' \
      "$C_CYAN_BOLD" "${SINGLE_ROW_IDS[cursor]}" "$C_RESET" "$C_DIM" "$C_RESET"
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
      SPACE|ENTER)
        break
        ;;
      QUIT)
        tui_leave_raw_mode
        printf 'Setup stopped.\n'
        exit 0
        ;;
    esac
  done

  tui_leave_raw_mode
  SELECTED_SINGLE_INDEX=$cursor
  SELECTED_SINGLE_ID=${SINGLE_ROW_IDS[cursor]}
}
