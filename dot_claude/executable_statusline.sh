#!/usr/bin/env bash
# Status line: model, effort and context on line 1; cache timer and usage on line 2.
input=$(cat)

# One jq call: tab-separated, "-" marks a missing value.
IFS=$'\t' read -r model effort ctx warm ttl expires five_pct five_reset week_pct week_reset < <(
  jq -r '[
    (.model.display_name // "-"),
    (.effort.level // "-"),
    (.context_window.used_percentage // "-"),
    (.prompt_cache.warm // "-"),
    (.prompt_cache.ttl // "-"),
    (.prompt_cache.expires_at // "-"),
    (.rate_limits.five_hour.used_percentage // "-"),
    (.rate_limits.five_hour.resets_at // "-"),
    (.rate_limits.seven_day.used_percentage // "-"),
    (.rate_limits.seven_day.resets_at // "-")
  ] | @tsv' <<<"$input"
)

now=$(date +%s)
sep=$'\033[90m | \033[0m'
paint() { printf '\033[38;5;%sm%s\033[39m' "$1" "$2"; }

# Time left as H:MM or M:SS
fmt_left() {
  local s=$1
  if [ "$s" -ge 3600 ]; then
    printf '%d:%02d' $((s / 3600)) $(((s % 3600) / 60))
  else
    printf '%d:%02d' $((s / 60)) $((s % 60))
  fi
}

# Line 1
line1=""
[ "$model" != "-" ] && line1+=$(paint 2 "$model")
[ "$effort" != "-" ] && line1+="$sep$(paint 10 "$effort")"
if [ "$ctx" != "-" ]; then
  pct=$(printf '%.0f' "$ctx")
  filled=$((pct / 10))
  bar=""
  for i in 1 2 3 4 5 6 7 8 9 10; do
    if [ "$i" -le "$filled" ]; then bar+="█"; else bar+="░"; fi
  done
  line1+="$sep$(paint 15 "$bar ${pct}%")"
fi

# Line 2: prompt cache countdown
line2=""
if [ "$expires" != "-" ] && [ "$warm" = "true" ]; then
  left=$((expires - now))
  if [ "$left" -le 0 ]; then
    line2+=$(paint 33 "❄ COLD")
  else
    total=3600
    [ "$ttl" = "5m" ] && total=300
    if [ "$left" -gt $((total * 20 / 60)) ]; then code=208
    elif [ "$left" -gt $((total * 5 / 60)) ]; then code=220
    else code=134; fi
    # Blink in the last 5/60 of the TTL
    if [ "$left" -le $((total * 5 / 60)) ] && [ $((now % 2)) -eq 1 ]; then code=244; fi
    if [ "$left" -gt $((total * 3 / 4)) ]; then icon="●"
    elif [ "$left" -gt $((total / 2)) ]; then icon="◕"
    elif [ "$left" -gt $((total / 4)) ]; then icon="◑"
    else icon="◔"; fi
    line2+=$(paint "$code" "$icon $(fmt_left "$left")")
  fi
elif [ "$warm" = "false" ]; then
  line2+=$(paint 33 "❄ COLD")
fi

add2() { if [ -n "$line2" ]; then line2+="$sep$1"; else line2="$1"; fi; }

if [ "$five_reset" != "-" ]; then
  left=$((five_reset - now)); [ "$left" -lt 0 ] && left=0
  add2 "$(paint 244 "5h reset $(fmt_left "$left")")"
fi
[ "$five_pct" != "-" ] && add2 "$(paint 11 "5h $(printf '%.0f' "$five_pct")%")"
if [ "$week_reset" != "-" ]; then
  left=$((week_reset - now)); [ "$left" -lt 0 ] && left=0
  d=$((left / 86400)); h=$(((left % 86400) / 3600))
  add2 "$(paint 244 "wk reset ${d}d${h}h")"
fi
[ "$week_pct" != "-" ] && add2 "$(paint 11 "wk $(printf '%.0f' "$week_pct")%")"

[ -n "$line1" ] && printf '%s\n' "$line1"
[ -n "$line2" ] && printf '%s\n' "$line2"
exit 0
