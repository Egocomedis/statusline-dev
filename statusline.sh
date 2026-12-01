#!/bin/bash
# Claude Code statusline: модель, контекст, ліміти, лічильники токенів (сесія + весь час)

input=$(cat)
STATS_FILE="$HOME/.claude/token_stats.json"
LOCK_FILE="$HOME/.claude/token_stats.lock"

# --- розбір вхідного JSON одним викликом jq ---
# роздільник \x1f (Unit Separator), а не \t: bash `read` схлопує сусідні \t
# (символ табуляції — "IFS whitespace"), тому порожні поля (напр. session_id
# до першого повідомлення) зсувають усі наступні колонки — саме звідси бралися
# дикі проценти на кшталт "1784652000%" (туди потрапляв epoch з resets_at).
IFS=$'\x1f' read -r MODEL SESSION_ID TRANSCRIPT CTX_USED CTX_SIZE PCT \
  FIVE_H FIVE_RESET_EPOCH WEEK WEEK_RESET_EPOCH <<< "$(echo "$input" | jq -r '
  [
    (.model.display_name // "?"),
    (.session_id // ""),
    (.transcript_path // ""),
    (.context_window.total_input_tokens // 0),
    (.context_window.context_window_size // 0),
    (.context_window.used_percentage // 0 | floor),
    (.rate_limits.five_hour.used_percentage // -1 | floor),
    (.rate_limits.five_hour.resets_at // 0),
    (.rate_limits.seven_day.used_percentage // -1 | floor),
    (.rate_limits.seven_day.resets_at // 0)
  ] | map(tostring) | join("\u001f")
')"

# поточні ліміти у файл (5h% reset 7d% reset), щоб Claude міг сам зупинитися на порозі
printf '%s %s %s %s\n' "$FIVE_H" "$FIVE_RESET_EPOCH" "$WEEK" "$WEEK_RESET_EPOCH" > "$HOME/.claude/limits_now.txt" 2>/dev/null

# --- кольори (truecolor), безпечні для дальтоніків: синій → помаранчевий → малиновий ---
# STATUSLINE_NO_COLOR=1 вимикає кольори (напр. у терміналі без truecolor)
if [ -n "$STATUSLINE_NO_COLOR" ]; then
  RST=""; B=""; DIM=""; C_MODEL=""; C_OK=""; C_WARN=""; C_HOT=""; C_IN=""; C_OUT=""; C_CACHE=""
else
  RST=$'\e[0m'; B=$'\e[1m'; DIM=$'\e[38;2;110;110;120m'
  C_MODEL=$'\e[1;38;2;95;60;190m'          # фіолетовий
  C_OK=$'\e[38;2;30;100;200m'               # синій: < 50%
  C_WARN=$'\e[38;2;200;100;0m'              # помаранчевий: 50–79%
  C_HOT=$'\e[1;38;2;190;0;110m'             # малиновий: ≥ 80%
  C_IN=$'\e[38;2;0;130;140m'                # бірюзовий: вхід
  C_OUT=$'\e[38;2;150;80;0m'                # бурштиновий: вихід
  C_CACHE=$'\e[38;2;90;90;150m'
fi
level_color() { local p=${1:-0}; if [ "$p" -ge 80 ] 2>/dev/null; then printf '%s' "$C_HOT"; elif [ "$p" -ge 50 ] 2>/dev/null; then printf '%s' "$C_WARN"; else printf '%s' "$C_OK"; fi; }

# --- людинозрозумілі числа: 12345 -> 12.3k, 1234567 -> 1.2M ---
fmt_num() {
  local n=${1:-0}
  if [ "$n" -ge 1000000 ] 2>/dev/null; then
    awk -v n="$n" 'BEGIN{printf "%.1fM", n/1000000}'
  elif [ "$n" -ge 1000 ] 2>/dev/null; then
    awk -v n="$n" 'BEGIN{printf "%.1fk", n/1000}'
  else
    echo "$n"
  fi
}

# --- прогрес-бар із 10 блоків: bar 59 -> [██████░░░░] ---
bar() { printf '%s%s%s' "$(level_color "$1")" "$(bar_raw "$1")" "$RST"; }
bar_raw() {
  local pct=$1 width=10
  [ "$pct" -lt 0 ] 2>/dev/null && { printf '[%s]' "$(printf '?%.0s' $(seq 1 $width))"; return; }
  [ "$pct" -gt 100 ] && pct=100
  local filled=$(( (pct * width + 50) / 100 ))
  local empty=$(( width - filled ))
  printf '['
  [ "$filled" -gt 0 ] && printf '█%.0s' $(seq 1 $filled)
  [ "$empty" -gt 0 ] && printf '░%.0s' $(seq 1 $empty)
  printf ']'
}

# --- час скидання лімітів ---
FIVE_RESET=""
[ "$FIVE_RESET_EPOCH" != "0" ] && FIVE_RESET=$(date -d "@$FIVE_RESET_EPOCH" +'%H:%M' 2>/dev/null)

WEEK_RESET=""
if [ "$WEEK_RESET_EPOCH" != "0" ]; then
  DOW_NUM=$(date -d "@$WEEK_RESET_EPOCH" +'%u' 2>/dev/null)
  DOW_TIME=$(date -d "@$WEEK_RESET_EPOCH" +'%H:%M' 2>/dev/null)
  case "$DOW_NUM" in
    1) DOW="Пн" ;; 2) DOW="Вт" ;; 3) DOW="Ср" ;; 4) DOW="Чт" ;;
    5) DOW="Пт" ;; 6) DOW="Сб" ;; 7) DOW="Нд" ;; *) DOW="" ;;
  esac
  [ -n "$DOW" ] && WEEK_RESET="$DOW $DOW_TIME"
fi

FIVE_STR="5h —"
[ "$FIVE_H" != "-1" ] && FIVE_STR="${DIM}5h${RST} $(bar "$FIVE_H") $(level_color "$FIVE_H")${B}${FIVE_H}%${RST}"
[ -n "$FIVE_RESET" ] && FIVE_STR="$FIVE_STR ${DIM}до $FIVE_RESET${RST}"

WEEK_STR="7d —"
[ "$WEEK" != "-1" ] && WEEK_STR="${DIM}7d${RST} $(bar "$WEEK") $(level_color "$WEEK")${B}${WEEK}%${RST}"
[ -n "$WEEK_RESET" ] && WEEK_STR="$WEEK_STR ${DIM}до $WEEK_RESET${RST}"

# --- токени сесії: точна сума з транскрипту (+ транскрипти сабагентів) ---
# Кожна відповідь API пишеться в транскрипт кілька разів (по блоку на рядок),
# тому рахуємо унікальні message.id. Перераховуємо лише коли файли виросли.
TRANSCRIPTS=()
if [ -n "$TRANSCRIPT" ] && [ -f "$TRANSCRIPT" ]; then
  TRANSCRIPTS+=("$TRANSCRIPT")
  for f in "${TRANSCRIPT%.jsonl}"/subagents/*.jsonl; do [ -f "$f" ] && TRANSCRIPTS+=("$f"); done
fi
TR_SIZE=0
[ ${#TRANSCRIPTS[@]} -gt 0 ] && TR_SIZE=$(cat "${TRANSCRIPTS[@]}" 2>/dev/null | wc -c)

sum_transcripts() {
  cat "${TRANSCRIPTS[@]}" 2>/dev/null | jq -c -n '
    [inputs | select(.type == "assistant" and .message.usage != null) | {id: .message.id, u: .message.usage}]
    | unique_by(.id) | map(.u)
    | {in: (map(.input_tokens // 0) | add // 0), out: (map(.output_tokens // 0) | add // 0),
       cw: (map(.cache_creation_input_tokens // 0) | add // 0), cr: (map(.cache_read_input_tokens // 0) | add // 0)}'
}

NOW_EPOCH=$(date +%s)
EMPTY_STATS='{"all_time":{"since":"'"$(date +%d.%m.%y)"'","in":0,"out":0,"cw":0,"cr":0},"sessions":{}}'

VIEW=$( {
  flock -x 200
  # порожній/битий файл (напр. після обірваного запису) — починаємо заново,
  # інакше jq на порожньому вході мовчки віддає порожнечу і файл не оживе ніколи
  if ! jq -e '.all_time and .sessions' "$STATS_FILE" >/dev/null 2>&1; then
    [ -s "$STATS_FILE" ] && cp "$STATS_FILE" "$STATS_FILE.broken" 2>/dev/null
    echo "$EMPTY_STATS" > "$STATS_FILE"
  fi

  if [ -n "$SESSION_ID" ] && [ "$TR_SIZE" -gt 0 ]; then
    LAST_SIZE=$(jq -r --arg sid "$SESSION_ID" '.sessions[$sid].size // 0' "$STATS_FILE")
    if [ "$LAST_SIZE" != "$TR_SIZE" ]; then
      SUMS=$(sum_transcripts)
      TMP=$(mktemp "$STATS_FILE.XXXXXX")
      # all_time += (нова сума сесії − стара), тож повторні перерахунки не дублюють
      if [ -n "$SUMS" ] && jq --arg sid "$SESSION_ID" --argjson s "$SUMS" \
          --argjson size "$TR_SIZE" --argjson now "$NOW_EPOCH" '
          (.sessions[$sid] // {in:0,out:0,cw:0,cr:0}) as $old
          | reduce ("in","out","cw","cr") as $k (.;
              .all_time[$k] = ((.all_time[$k] // 0) + ($s[$k] - ($old[$k] // 0))))
          | .sessions[$sid] = ($s + {size: $size, last_seen: $now})
          | .sessions |= with_entries(select(.value.last_seen // 0 > ($now - 604800)))
          ' "$STATS_FILE" > "$TMP" 2>/dev/null && [ -s "$TMP" ]; then
        mv "$TMP" "$STATS_FILE"
      else
        rm -f "$TMP"
      fi
    fi
  fi

  jq -r --arg sid "$SESSION_ID" '
    (.sessions[$sid] // {}) as $s | .all_time as $a
    | [$s.in // 0, $s.out // 0, $s.cw // 0, $s.cr // 0, $a.in // 0, $a.out // 0, $a.cw // 0, $a.cr // 0, $a.since // ""]
    | map(tostring) | join("\u001f")' "$STATS_FILE" 2>/dev/null
} 200>"$LOCK_FILE" )

IFS=$'\x1f' read -r SESS_IN SESS_OUT SESS_CW SESS_CR ALL_IN ALL_OUT ALL_CW ALL_CR ALL_SINCE <<< "$VIEW"

# --- складання виводу ---
CTX_STR=""
[ "$CTX_SIZE" -gt 0 ] 2>/dev/null && CTX_STR=" ${DIM}$(fmt_num "$CTX_USED")/$(fmt_num "$CTX_SIZE")${RST}"
SEP="${DIM}│${RST}"
io() { printf '%s↓%s%s %s↑%s%s' "$C_IN" "$(fmt_num "${1:-0}")" "$RST" "$C_OUT" "$(fmt_num "${2:-0}")" "$RST"; }
printf '%s%s%s %s ctx %s %s%s%%%s%s\n' "$C_MODEL" "$MODEL" "$RST" "$SEP" "$(bar "$PCT")" "$(level_color "$PCT")$B" "$PCT" "$RST" "$CTX_STR"
printf '%s   %s\n' "$FIVE_STR" "$WEEK_STR"
printf '%ssession%s %s   %stotal з %s%s %s\n' "$DIM" "$RST" "$(io "$SESS_IN" "$SESS_OUT")" "$DIM" "${ALL_SINCE:-?}" "$RST" "$(io "$ALL_IN" "$ALL_OUT")"
printf '%scache%s  %swrite %s read %s%s   %stotal%s %swrite %s read %s%s\n' \
  "$DIM" "$RST" "$C_CACHE" "$(fmt_num "${SESS_CW:-0}")" "$(fmt_num "${SESS_CR:-0}")" "$RST" \
  "$DIM" "$RST" "$C_CACHE" "$(fmt_num "${ALL_CW:-0}")" "$(fmt_num "${ALL_CR:-0}")" "$RST"
