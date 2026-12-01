# UI layer: Real-time Live Installation Status Board (Bash 3.2 compatible).
# Displays per-item live states (queued -> downloading/verifying/installing + elapsed timer -> installed vX.Y.Z / failed)
# instead of static "Installing..." text, with sliding viewport support and sudo-prompt safety.

LIVE_BOARD_ACTIVE=false
LIVE_BOARD_DRAWN_LINES=0
LIVE_BOARD_SCROLL_TOP=0
LIVE_BOARD_COL1=24
LIVE_BOARD_COL2=34
LIVE_BOARD_FOOTER_NOTE=''
LIVE_BOARD_SPINNER_IDX=0
LIVE_BOARD_SPIN_FRAMES=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')

LIVE_ITEMS_TOTAL=0
LIVE_ITEM_NAMES=()
LIVE_ITEM_SPECS=()
LIVE_ITEM_STATES=()
LIVE_ITEM_DETAILS=()
LIVE_ITEM_TIMES=()
LIVE_FAILURE_LOGS=()
LIVE_BREW_CACHE_DIR=''

live_board_is_tty() {
  [[ -t 1 ]]
}

live_board_init() {
  local idx w
  LIVE_ITEMS_TOTAL=$#
  LIVE_ITEM_NAMES=()
  LIVE_ITEM_SPECS=()
  LIVE_ITEM_STATES=()
  LIVE_ITEM_DETAILS=()
  LIVE_ITEM_TIMES=()
  LIVE_FAILURE_LOGS=()
  LIVE_BOARD_DRAWN_LINES=0
  LIVE_BOARD_SCROLL_TOP=0
  LIVE_BOARD_COL1=24
  LIVE_BOARD_COL2=34
  LIVE_BOARD_FOOTER_NOTE=''
  LIVE_BOARD_SPINNER_IDX=0

  for idx in "$@"; do
    local name
    name=$(i18n_item_name "${CATALOG_IDS[idx]}" "${CATALOG_NAMES[idx]}")
    local spec=${CATALOG_AUTOS[idx]}
    LIVE_ITEM_NAMES+=("$name")
    LIVE_ITEM_SPECS+=("$spec")
    LIVE_ITEM_STATES+=('queued')
    LIVE_ITEM_DETAILS+=('')
    LIVE_ITEM_TIMES+=('')
    w=$(tui_display_width "$name")
    if ((w + 2 > LIVE_BOARD_COL1)); then LIVE_BOARD_COL1=$((w + 2)); fi
    if ((LIVE_BOARD_COL1 > 32)); then LIVE_BOARD_COL1=32; fi
  done

  if live_board_is_tty && ((LIVE_ITEMS_TOTAL > 0)); then
    if brew_is_available; then
      LIVE_BREW_CACHE_DIR=$(brew --cache 2>/dev/null) || LIVE_BREW_CACHE_DIR="$HOME/Library/Caches/Homebrew"
    fi
    LIVE_BOARD_ACTIVE=true
    printf '\n'
    theme_section "$(i18n_t ui.live.title 'Installing {0} selected item(s) — live status' "$LIVE_ITEMS_TOTAL")"
    printf '\033[?25l\033[?7l'
    live_board_draw 0
  else
    LIVE_BOARD_ACTIVE=false
  fi
}

live_board_finish() {
  if $LIVE_BOARD_ACTIVE; then
    LIVE_BOARD_FOOTER_NOTE=''
    live_board_draw -1
    printf '\033[?7h\033[?25h'
    LIVE_BOARD_ACTIVE=false
  fi
  if ((${#LIVE_FAILURE_LOGS[@]} > 0)); then
    local entry
    for entry in "${LIVE_FAILURE_LOGS[@]}"; do
      printf '\n%s%s%s\n' "$C_RED" "$entry" "$C_RESET" >&2
    done
  fi
}

live_board_draw() {
  $LIVE_BOARD_ACTIVE || return 0
  local focus_idx=${1:-0}
  local i done_count=0 fail_count=0 cur_name=''
  local term_h budget start_row=0 end_row=$LIVE_ITEMS_TOTAL
  local spin=${LIVE_BOARD_SPIN_FRAMES[LIVE_BOARD_SPINNER_IDX]}
  local icon name_col badge plain_badge name_w badge_w name_pad badge_pad right_info

  for ((i = 0; i < LIVE_ITEMS_TOTAL; i++)); do
    case ${LIVE_ITEM_STATES[i]} in
      done)    done_count=$((done_count + 1)) ;;
      failed)  fail_count=$((fail_count + 1)) ;;
      running|password) cur_name=${LIVE_ITEM_NAMES[i]} ;;
    esac
  done

  term_h=$(tui_terminal_rows)
  if ((LIVE_ITEMS_TOTAL > 0 && term_h > 0 && LIVE_ITEMS_TOTAL + 3 > term_h)); then
    budget=$((term_h - 4))
    if ((budget < 5)); then budget=5; fi
    if ((budget < LIVE_ITEMS_TOTAL && focus_idx >= 0)); then
      if ((focus_idx < LIVE_BOARD_SCROLL_TOP)); then
        LIVE_BOARD_SCROLL_TOP=$focus_idx
      elif ((focus_idx >= LIVE_BOARD_SCROLL_TOP + budget)); then
        LIVE_BOARD_SCROLL_TOP=$((focus_idx - budget + 1))
      fi
      if ((LIVE_BOARD_SCROLL_TOP + budget > LIVE_ITEMS_TOTAL)); then
        LIVE_BOARD_SCROLL_TOP=$((LIVE_ITEMS_TOTAL - budget))
      fi
      if ((LIVE_BOARD_SCROLL_TOP < 0)); then LIVE_BOARD_SCROLL_TOP=0; fi
      start_row=$LIVE_BOARD_SCROLL_TOP
      end_row=$((LIVE_BOARD_SCROLL_TOP + budget))
    fi
  fi

  if ((LIVE_BOARD_DRAWN_LINES > 0)); then
    printf '\033[%dA\r' "$LIVE_BOARD_DRAWN_LINES"
  fi
  LIVE_BOARD_DRAWN_LINES=0

  if ((start_row > 0)); then
    printf '\033[2K  %s%s%s\n' "$C_DIM" "$(i18n_t ui.live.earlier '↑ {0} earlier item(s)' "$start_row")" "$C_RESET"
    LIVE_BOARD_DRAWN_LINES=$((LIVE_BOARD_DRAWN_LINES + 1))
  fi

  local lbl_queued lbl_installed lbl_failed lbl_pw_wait lbl_pw_hint lbl_installing
  lbl_queued=$(i18n_t ui.badge.queued 'queued')
  lbl_installed=$(i18n_t ui.badge.installed 'installed')
  lbl_failed=$(i18n_t ui.badge.failed 'failed')
  lbl_pw_wait=$(i18n_t ui.live.password_wait 'waiting for macOS password')
  lbl_pw_hint=$(i18n_t ui.live.password_hint 'enter sudo password below')
  lbl_installing=$(i18n_t ui.live.installing 'installing...')

  for ((i = start_row; i < end_row; i++)); do
    printf '\033[2K'
    name_w=$(tui_display_width "${LIVE_ITEM_NAMES[i]}")
    name_pad=$((LIVE_BOARD_COL1 - name_w))
    if ((name_pad < 1)); then name_pad=1; fi

    case ${LIVE_ITEM_STATES[i]} in
      queued)
        icon="${C_DIM}[·]${C_RESET}"
        name_col="${C_DIM}${LIVE_ITEM_NAMES[i]}${C_RESET}"
        plain_badge="$lbl_queued"
        badge="${C_DIM}${lbl_queued}${C_RESET}"
        right_info="${C_DIM}[${LIVE_ITEM_SPECS[i]}]${C_RESET}"
        ;;
      running)
        icon="${C_CYAN_BOLD}[${spin}]${C_RESET}"
        name_col="${C_CYAN_BOLD}${LIVE_ITEM_NAMES[i]}${C_RESET}"
        plain_badge="${LIVE_ITEM_DETAILS[i]:-$lbl_installing}"
        badge="${C_YELLOW}${plain_badge}${C_RESET}"
        right_info="${C_CYAN}${LIVE_ITEM_TIMES[i]}${C_RESET} ${C_DIM}[${LIVE_ITEM_SPECS[i]}]${C_RESET}"
        ;;
      password)
        icon="${C_YELLOW}[!]${C_RESET}"
        name_col="${C_BOLD}${LIVE_ITEM_NAMES[i]}${C_RESET}"
        plain_badge="$lbl_pw_wait"
        badge="${C_YELLOW}${plain_badge}${C_RESET}"
        right_info="${C_YELLOW}${lbl_pw_hint}${C_RESET}"
        ;;
      done)
        icon="${C_GREEN}[✓]${C_RESET}"
        name_col="${C_GREEN}${LIVE_ITEM_NAMES[i]}${C_RESET}"
        plain_badge="${lbl_installed} · ${LIVE_ITEM_DETAILS[i]}"
        badge="$(theme_badge_installed "${LIVE_ITEM_DETAILS[i]}")"
        right_info="${C_DIM}(${LIVE_ITEM_TIMES[i]})${C_RESET}"
        ;;
      failed)
        icon="${C_RED}[✗]${C_RESET}"
        name_col="${C_RED}${LIVE_ITEM_NAMES[i]}${C_RESET}"
        plain_badge="${lbl_failed} · ${LIVE_ITEM_DETAILS[i]}"
        badge="${C_RED}${plain_badge}${C_RESET}"
        right_info="${C_DIM}(${LIVE_ITEM_TIMES[i]})${C_RESET}"
        ;;
    esac

    badge_w=$(tui_display_width "$plain_badge")
    badge_pad=$((LIVE_BOARD_COL2 - badge_w))
    if ((badge_pad < 1)); then badge_pad=1; fi

    printf '  %s %s%*s%s%*s%s\n' \
      "$icon" "$name_col" "$name_pad" '' "$badge" "$badge_pad" '' "$right_info"
    LIVE_BOARD_DRAWN_LINES=$((LIVE_BOARD_DRAWN_LINES + 1))
  done

  if ((end_row < LIVE_ITEMS_TOTAL)); then
    printf '\033[2K  %s%s%s\n' "$C_DIM" "$(i18n_t ui.live.remaining '↓ {0} remaining item(s)' "$((LIVE_ITEMS_TOTAL - end_row))")" "$C_RESET"
    LIVE_BOARD_DRAWN_LINES=$((LIVE_BOARD_DRAWN_LINES + 1))
  fi

  printf '\033[2K'
  if [[ -n $LIVE_BOARD_FOOTER_NOTE ]]; then
    printf '  %s%s %s%s\n' "$C_BLUE_BOLD" "$spin" "$LIVE_BOARD_FOOTER_NOTE" "$C_RESET"
  elif [[ -n $cur_name ]]; then
    printf '  %s%s%s · %s%s%s · %s%s%s\n' \
      "$C_CYAN_BOLD" "$(i18n_t ui.live.progress 'Progress: {0}/{1} installed' "$done_count" "$LIVE_ITEMS_TOTAL")" "$C_RESET" \
      "$C_DIM" "$(i18n_t ui.live.failed_count '{0} failed' "$fail_count")" "$C_RESET" \
      "$C_CYAN" "$(i18n_t ui.live.active 'active: {0}' "$cur_name")" "$C_RESET"
  else
    printf '  %s%s%s · %s%s%s\n' \
      "$C_GREEN" "$(i18n_t ui.live.completed 'Completed: {0}/{1} installed' "$done_count" "$LIVE_ITEMS_TOTAL")" "$C_RESET" \
      "$C_DIM" "$(i18n_t ui.live.failed_count '{0} failed' "$fail_count")" "$C_RESET"
  fi
  LIVE_BOARD_DRAWN_LINES=$((LIVE_BOARD_DRAWN_LINES + 1))
}

# Inspects the live kernel process tree of the installer child process.
# Because Homebrew's Ruby runtime buffers stdout when redirected to a file and passes `--silent` to curl,
# inspecting descendant processes (`sudo`, `curl --output <file>`, `unzip`, `hdiutil`, `installer`, etc.)
# gives zero-latency, unbuffered, 100% accurate phase + downloaded byte telemetry!
live_board_inspect_tree() {
  local root_pid=$1
  ps -eo pid=,ppid=,args= 2>/dev/null | awk -v r="$root_pid" '
    {
      pid = $1
      ppid[pid] = $2
      sub(/^[[:space:]]*[0-9]+[[:space:]]+[0-9]+[[:space:]]+/, "")
      args[pid] = $0
    }
    function is_desc(p,    cur) {
      cur = p
      while (cur != "" && cur != 0 && cur != 1) {
        if (cur == r) return 1
        cur = ppid[cur]
      }
      return 0
    }
    END {
      has_sudo = 0
      curl_out = ""
      has_curl = 0
      stage = ""
      for (p in args) {
        if (!is_desc(p) || p == r) continue
        cmd = args[p]
        split(cmd, tok, /[[:space:]]+/)
        exe = tok[1]
        sub(/^.*\//, "", exe)
        start_i = 2
        if ((exe == "bash" || exe == "sh") && length(tok) >= 2) {
          exe2 = tok[2]
          sub(/^.*\//, "", exe2)
          if (exe2 == "curl" || exe2 == "sudo" || exe2 == "git") {
            exe = exe2
            start_i = 3
          }
        }
        if (exe == "sudo") {
          has_sudo = 1
        } else if (exe == "curl") {
          has_curl = 1
          for (i = start_i; i <= length(tok); i++) {
            if ((tok[i] == "--output" || tok[i] == "-o") && (i + 1) <= length(tok)) {
              curl_out = tok[i + 1]
              break
            }
          }
        } else if (exe == "hdiutil") {
          stage = "mounting disk image..."
        } else if (exe == "unzip" || exe == "tar" || exe == "bsdtar" || exe == "ditto" || exe == "gunzip" || exe == "xz") {
          stage = "extracting archive..."
        } else if (exe == "installer") {
          stage = "running pkg installer..."
        } else if (exe == "shasum" || exe == "openssl") {
          stage = "verifying checksum..."
        } else if (exe == "git" || exe == "git-remote-https") {
          stage = "cloning repository..."
        }
      }
      if (has_sudo) {
        print "PASSWORD"
      } else if (has_curl) {
        print "CURL|" curl_out
      } else if (stage != "") {
        print "STAGE|" stage
      }
    }
  '
}

live_board_format_dl_telemetry() {
  local bytes=$1 bps=$2
  awk -v b="$bytes" -v r="$bps" 'BEGIN {
    if (b >= 1048576) sz = sprintf("%.1f MB", b / 1048576)
    else if (b >= 1024) sz = sprintf("%d KB", b / 1024)
    else sz = ""

    if (r >= 1048576) sp = sprintf("%.1f MB/s", r / 1048576)
    else if (r >= 1024) sp = sprintf("%d KB/s", r / 1024)
    else sp = ""

    if (sz != "" && sp != "") printf "downloading %s · %s\n", sz, sp
    else if (sz != "") printf "downloading %s\n", sz
    else printf "downloading...\n"
  }'
}

live_board_file_size() {
  stat -f%z "$1" 2>/dev/null || stat -c%s "$1" 2>/dev/null || printf '0\n'
}

live_board_extract_phase() {
  local log_file=$1 pkg_spec=$2 last_line pct dl_file bytes
  if [[ -s $log_file ]]; then
    last_line=$(tr '\r' '\n' < "$log_file" | awk 'NF { line=$0 } END { print line }')
    case $last_line in
      *'password may be necessary'*|*'Password:'*|*'Running installer for'*)
        printf 'PASSWORD\n'
        return 0
        ;;
      *[0-9]'%'*)
        pct=$(sed -E 's/.*[^0-9.]([0-9]+(\.[0-9]+)?%).*/\1/' <<< " $last_line")
        if [[ $pct == *'%' ]]; then
          printf 'downloading %s\n' "$pct"
          return 0
        fi
        ;;
      *'Downloading '*)
        printf 'downloading...\n'
        return 0
        ;;
      *'Verifying '*)
        printf 'verifying checksum...\n'
        return 0
        ;;
      *'Pouring '*)
        printf 'extracting bottle...\n'
        return 0
        ;;
      *'Moving App'*|*'Installing Cask'*|*'Linking '*)
        printf 'installing to system...\n'
        return 0
        ;;
      *'Cloning into'*)
        printf 'cloning repository...\n'
        return 0
        ;;
    esac
  fi

  if [[ $pkg_spec == brew:* || $pkg_spec == cask:* ]] && [[ -n $LIVE_BREW_CACHE_DIR && -d "$LIVE_BREW_CACHE_DIR/downloads" ]]; then
    dl_file=$(ls -t "$LIVE_BREW_CACHE_DIR/downloads"/*.incomplete 2>/dev/null | head -n 1) || dl_file=''
    if [[ -n $dl_file && -f $dl_file ]]; then
      bytes=$(live_board_file_size "$dl_file")
      if ((bytes > 0)); then
        live_board_format_dl_telemetry "$bytes" 0
        return 0
      fi
    fi
  fi
  printf 'installing...\n'
}

live_board_run_cmd() {
  local step=$1
  shift

  if ! $LIVE_BOARD_ACTIVE; then
    "$@"
    return $?
  fi

  local item_idx=$((step - 1))
  local log_file rc_file child_pid rc=0 t0 now_sec elapsed phase tree_info dl_path cur_bytes=0
  local prev_sample_sec=0 prev_sample_bytes=0 live_bps=0 paused_for_pw=false
  log_file=$(mktemp "${TMPDIR:-/tmp}/genesis-live.XXXXXXXX") || {
    "$@"
    return $?
  }
  rc_file="${log_file}.rc"
  t0=$(date +%s)
  prev_sample_sec=$t0

  (
    local sub_rc=0
    "$@" >"$log_file" 2>&1 || sub_rc=$?
    printf '%d\n' "$sub_rc" >"$rc_file"
  ) &
  child_pid=$!

  trap 'kill "$child_pid" 2>/dev/null || true; rm -f -- "$log_file" "$rc_file"; printf "\033[?7h\033[?25h\n"; exit 130' INT TERM

  while [[ ! -f $rc_file ]] && kill -0 "$child_pid" 2>/dev/null; do
    now_sec=$(date +%s)
    elapsed=$(( now_sec - t0 ))
    LIVE_BOARD_SPINNER_IDX=$(( (LIVE_BOARD_SPINNER_IDX + 1) % 10 ))

    if ((step == 0)); then
      LIVE_BOARD_FOOTER_NOTE=$(i18n_t ui.live.syncing_elapsed 'Syncing package index... ({0}s, auto-skip at {1}s)' "$elapsed" "${GENESIS_SYNC_TIMEOUT_SECS:-20}")
      live_board_draw 0
    else
      tree_info=$(live_board_inspect_tree "$child_pid")
      case $tree_info in
        PASSWORD)
          phase=PASSWORD
          ;;
        CURL\|*)
          dl_path=${tree_info#CURL|}
          cur_bytes=0
          if [[ -n $dl_path && -f $dl_path ]]; then
            cur_bytes=$(live_board_file_size "$dl_path")
          elif [[ -n $LIVE_BREW_CACHE_DIR && -d "$LIVE_BREW_CACHE_DIR/downloads" ]]; then
            dl_path=$(ls -t "$LIVE_BREW_CACHE_DIR/downloads"/*.incomplete 2>/dev/null | head -n 1) || dl_path=''
            [[ -n $dl_path && -f $dl_path ]] && cur_bytes=$(live_board_file_size "$dl_path")
          fi
          if ((now_sec > prev_sample_sec && cur_bytes >= prev_sample_bytes && prev_sample_bytes > 0)); then
            live_bps=$(( (cur_bytes - prev_sample_bytes) / (now_sec - prev_sample_sec) ))
            prev_sample_sec=$now_sec
            prev_sample_bytes=$cur_bytes
          elif ((prev_sample_bytes == 0 && cur_bytes > 0)); then
            prev_sample_sec=$now_sec
            prev_sample_bytes=$cur_bytes
          fi
          phase=$(live_board_format_dl_telemetry "$cur_bytes" "$live_bps")
          ;;
        STAGE\|*)
          phase=${tree_info#STAGE|}
          ;;
        *)
          phase=$(live_board_extract_phase "$log_file" "${LIVE_ITEM_SPECS[item_idx]}")
          ;;
      esac

      LIVE_ITEM_TIMES[item_idx]="${elapsed}s"
      if [[ $phase == PASSWORD ]]; then
        if ! $paused_for_pw; then
          LIVE_ITEM_STATES[item_idx]='password'
          live_board_draw "$item_idx"
          printf '\033[?7h\033[?25h\n'
          paused_for_pw=true
        fi
      else
        if $paused_for_pw; then
          paused_for_pw=false
          LIVE_BOARD_DRAWN_LINES=0
          printf '\033[?25l\033[?7l'
        fi
        LIVE_ITEM_STATES[item_idx]='running'
        LIVE_ITEM_DETAILS[item_idx]="$phase"
        live_board_draw "$item_idx"
      fi
    fi
    sleep 0.2
  done

  wait "$child_pid" 2>/dev/null || true
  trap - INT TERM

  if $paused_for_pw; then
    LIVE_BOARD_DRAWN_LINES=0
    printf '\033[?25l\033[?7l'
  fi

  if [[ -f $rc_file ]]; then
    rc=$(cat "$rc_file")
  else
    rc=1
  fi
  LIVE_BOARD_FOOTER_NOTE=''

  if ((rc != 0 && step > 0)) && [[ -s $log_file ]]; then
    local tail_msg
    tail_msg=$(tr '\r' '\n' < "$log_file" | tail -n 4)
    LIVE_FAILURE_LOGS+=("Error output for ${LIVE_ITEM_NAMES[item_idx]}:"$'\n'"$tail_msg")
  fi

  rm -f -- "$log_file" "$rc_file"
  return "$rc"
}
