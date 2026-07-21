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
IFS=$'\x1f' read -r MODEL SESSION_ID PROMPT_ID IN OUT PCT CUR_IN CUR_OUT CUR_CW CUR_CR \
  FIVE_H FIVE_RESET_EPOCH WEEK WEEK_RESET_EPOCH <<< "$(echo "$input" | jq -r '
  [
    (.model.display_name // "?"),
    (.session_id // ""),
    (.prompt_id // ""),
    (.context_window.total_input_tokens // 0),
    (.context_window.total_output_tokens // 0),
    (.context_window.used_percentage // 0 | floor),
    (.context_window.current_usage.input_tokens // 0),
    (.context_window.current_usage.output_tokens // 0),
    (.context_window.current_usage.cache_creation_input_tokens // 0),
    (.context_window.current_usage.cache_read_input_tokens // 0),
    (.rate_limits.five_hour.used_percentage // -1 | floor),
    (.rate_limits.five_hour.resets_at // 0),
    (.rate_limits.seven_day.used_percentage // -1 | floor),
    (.rate_limits.seven_day.resets_at // 0)
  ] | join("")
')"

# --- людинозрозумілі числа: 12345 -> 12.3k, 1234567 -> 1.2M ---
fmt_num() {
  local n=$1
  if [ "$n" -ge 1000000 ]; then
    awk -v n="$n" 'BEGIN{printf "%.1fM", n/1000000}'
  elif [ "$n" -ge 1000 ]; then
    awk -v n="$n" 'BEGIN{printf "%.1fk", n/1000}'
  else
    echo "$n"
  fi
}

# --- прогрес-бар із 10 блоків: bar 59 -> [██████░░░░] ---
bar() {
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
[ "$FIVE_H" != "-1" ] && FIVE_STR="5h $(bar "$FIVE_H") ${FIVE_H}%"
[ -n "$FIVE_RESET" ] && FIVE_STR="$FIVE_STR@$FIVE_RESET"

WEEK_STR="7d —"
[ "$WEEK" != "-1" ] && WEEK_STR="7d $(bar "$WEEK") ${WEEK}%"
[ -n "$WEEK_RESET" ] && WEEK_STR="$WEEK_STR@$WEEK_RESET"

# --- накопичення лічильників: сесія + весь час, із захистом від гонок і подвійного підрахунку ---
NOW_EPOCH=$(date +%s)

(
  flock -x 200
  if [ ! -f "$STATS_FILE" ]; then
    jq -n --arg since "$(date +%d.%m.%y)" '{all_time:{since:$since,in:0,out:0,cw:0,cr:0}, sessions:{}}' > "$STATS_FILE" 2>/dev/null
  fi

  if [ -n "$PROMPT_ID" ] && [ -n "$SESSION_ID" ]; then
    LAST_PROMPT=$(jq -r --arg sid "$SESSION_ID" '.sessions[$sid].last_prompt_id // ""' "$STATS_FILE" 2>/dev/null)
    if [ "$LAST_PROMPT" != "$PROMPT_ID" ]; then
      TMP=$(mktemp)
      jq \
        --arg sid "$SESSION_ID" \
        --arg pid "$PROMPT_ID" \
        --argjson in "$CUR_IN" \
        --argjson out "$CUR_OUT" \
        --argjson cw "$CUR_CW" \
        --argjson cr "$CUR_CR" \
        --argjson now "$NOW_EPOCH" \
        '
        .sessions[$sid].in = ((.sessions[$sid].in // 0) + $in) |
        .sessions[$sid].out = ((.sessions[$sid].out // 0) + $out) |
        .sessions[$sid].cw = ((.sessions[$sid].cw // 0) + $cw) |
        .sessions[$sid].cr = ((.sessions[$sid].cr // 0) + $cr) |
        .sessions[$sid].last_prompt_id = $pid |
        .sessions[$sid].last_seen = $now |
        .all_time.in = ((.all_time.in // 0) + $in) |
        .all_time.out = ((.all_time.out // 0) + $out) |
        .all_time.cw = ((.all_time.cw // 0) + $cw) |
        .all_time.cr = ((.all_time.cr // 0) + $cr) |
        .sessions |= with_entries(select(.value.last_seen // 0 > ($now - 604800)))
        ' "$STATS_FILE" > "$TMP" 2>/dev/null && mv "$TMP" "$STATS_FILE"
    fi
  fi
) 200>"$LOCK_FILE"

IFS=$'\t' read -r SESS_IN SESS_OUT SESS_CW SESS_CR <<< "$(jq -r --arg sid "$SESSION_ID" '.sessions[$sid] // {in:0,out:0,cw:0,cr:0} | "\(.in // 0)\t\(.out // 0)\t\(.cw // 0)\t\(.cr // 0)"' "$STATS_FILE" 2>/dev/null)"
IFS=$'\t' read -r ALL_IN ALL_OUT ALL_CW ALL_CR ALL_SINCE <<< "$(jq -r '.all_time | "\(.in // 0)\t\(.out // 0)\t\(.cw // 0)\t\(.cr // 0)\t\(.since // "")"' "$STATS_FILE" 2>/dev/null)"

# --- складання виводу ---
printf '%s │ ctx %s %s%% │ in:%s out:%s\n' "$MODEL" "$(bar "$PCT")" "$PCT" "$(fmt_num "$IN")" "$(fmt_num "$OUT")"
printf '%s  %s\n' "$FIVE_STR" "$WEEK_STR"
printf 'session ↓%s↑%s   total (с %s) ↓%s↑%s\n' \
  "$(fmt_num "${SESS_IN:-0}")" "$(fmt_num "${SESS_OUT:-0}")" \
  "${ALL_SINCE:-?}" "$(fmt_num "${ALL_IN:-0}")" "$(fmt_num "${ALL_OUT:-0}")"
printf 'cache  session write:%s read:%s   total write:%s read:%s\n' \
  "$(fmt_num "${SESS_CW:-0}")" "$(fmt_num "${SESS_CR:-0}")" \
  "$(fmt_num "${ALL_CW:-0}")" "$(fmt_num "${ALL_CR:-0}")"
