#!/bin/bash
export LC_NUMERIC=C
input=$(cat)

CONFIG_FILE="$HOME/.claude/statusline-config.json"
CACHE_FILE="/tmp/claude-statusline-cache"

# --- Lecture config JSON ---
cfg_val() { jq -r "$1 // $2" "$CONFIG_FILE" 2>/dev/null || echo "$2"; }

CTX_WARN=$(cfg_val '.thresholds.context_warning' '70')
CTX_CRIT=$(cfg_val '.thresholds.context_critical' '90')
LIM_WARN=$(cfg_val '.thresholds.limit_warning' '70')
LIM_CRIT=$(cfg_val '.thresholds.limit_critical' '90')
CACHE_MAX_AGE=$(cfg_val '.cache_max_age' '20')
BAR_WIDTH=$(cfg_val '.progress_bar.width' '10')
BAR_FILLED=$(cfg_val '.progress_bar.filled' '"█"')
BAR_EMPTY=$(cfg_val '.progress_bar.empty' '"░"')
SHOW_PACING=$(cfg_val '.show.pacing_delta' 'true')
SHOW_BAR=$(cfg_val '.show.progress_bar' 'true')
SHOW_DURATION=$(cfg_val '.show.session_duration' 'true')
SHOW_BURN=$(cfg_val '.show.burn_rate' 'true')

# --- Extraction données input ---
MODEL=$(echo "$input" | jq -r '.model.display_name // "?"')
SESSION_COST=$(echo "$input" | jq -r '.cost.total_cost_usd // 0')
PCT=$(echo "$input" | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)
DURATION_MS=$(echo "$input" | jq -r '.cost.total_duration_ms // 0' | cut -d. -f1)

SESSION_FMT=$(printf '$%.2f' "$SESSION_COST")

# Sauvegarder l'input pour le cache-update
echo "$input" > /tmp/claude-statusline-input

# --- Couleurs ---
RESET='\033[0m'
CYAN='\033[36m'
YELLOW='\033[33m'
GREEN='\033[32m'
RED='\033[31m'
DIM='\033[2m'

color_by_threshold() {
    local val="${1:-0}" warn="$2" crit="$3"
    if [ "$val" -ge "$crit" ]; then echo "$RED"
    elif [ "$val" -ge "$warn" ]; then echo "$YELLOW"
    else echo "$GREEN"; fi
}

# --- Barre de progression ---
progress_bar() {
    local pct="$1" width="$2" filled="$3" empty="$4"
    local fill=$(( pct * width / 100 ))
    [ "$fill" -gt "$width" ] && fill="$width"
    local bar=""
    for ((i=0; i<fill; i++)); do bar+="$filled"; done
    for ((i=fill; i<width; i++)); do bar+="$empty"; done
    echo "$bar"
}

# --- Durée de session ---
format_duration() {
    local ms="$1"
    local total_sec=$(( ms / 1000 ))
    local h=$(( total_sec / 3600 ))
    local m=$(( (total_sec % 3600) / 60 ))
    if [ "$h" -gt 0 ]; then
        echo "${h}h${m}m"
    else
        echo "${m}m"
    fi
}

# --- Pacing delta (5h) ---
# Compare usage réel vs usage attendu à ce point du cycle
pacing_delta() {
    local usage="$1" reset_at="$2"
    [ -z "$reset_at" ] || [ "$reset_at" = "null" ] && return
    [ "$usage" -eq 0 ] 2>/dev/null && return

    local reset_epoch now elapsed expected delta
    reset_epoch=$(TZ=UTC date -j -f "%Y-%m-%dT%H:%M:%SZ" "$reset_at" +%s 2>/dev/null)
    [ -z "$reset_epoch" ] && return
    now=$(date +%s)
    local remaining=$(( reset_epoch - now ))
    [ "$remaining" -le 0 ] && return

    local window=18000  # 5h en secondes
    elapsed=$(( window - remaining ))
    [ "$elapsed" -le 0 ] && return

    expected=$(( elapsed * 100 / window ))
    delta=$(( usage - expected ))

    if [ "$delta" -gt 0 ]; then
        echo " \033[31m↑+${delta}\033[0m"
    elif [ "$delta" -lt -5 ]; then
        echo " \033[32m↓${delta}\033[0m"
    fi
}

# --- Temps restant ---
time_remaining() {
    local reset_at="$1"
    [ -z "$reset_at" ] || [ "$reset_at" = "null" ] && return
    local reset_epoch=$(TZ=UTC date -j -f "%Y-%m-%dT%H:%M:%SZ" "$reset_at" +%s 2>/dev/null)
    local now=$(date +%s)
    local diff=$(( reset_epoch - now ))
    [ "$diff" -le 0 ] && echo "0m" && return
    local h=$((diff / 3600))
    local m=$(( (diff % 3600) / 60 ))
    echo "${h}h${m}m"
}

# --- Rafraîchir le cache si périmé ---
if [ ! -f "$CACHE_FILE" ] || [ $(($(date +%s) - $(stat -f %m "$CACHE_FILE" 2>/dev/null || echo 0))) -gt "$CACHE_MAX_AGE" ]; then
    ~/.claude/statusline-cache-update.sh >/dev/null 2>&1 &
fi

# --- LIGNE 1 : modèle, session, contexte, durée ---
CTX_COLOR=$(color_by_threshold "$PCT" "$CTX_WARN" "$CTX_CRIT")

CTX_DISPLAY="${CTX_COLOR}${PCT}%${RESET}"
if [ "$SHOW_BAR" = "true" ]; then
    BAR=$(progress_bar "$PCT" "$BAR_WIDTH" "$BAR_FILLED" "$BAR_EMPTY")
    CTX_DISPLAY="${CTX_COLOR}${BAR} ${PCT}%${RESET}"
fi

DURATION_DISPLAY=""
if [ "$SHOW_DURATION" = "true" ] && [ "$DURATION_MS" -gt 0 ] 2>/dev/null; then
    DURATION_DISPLAY=" | ${DIM}$(format_duration "$DURATION_MS")${RESET}"
fi

# --- Git : branche + ahead/behind ---
MAGENTA='\033[35m'
GIT_DISPLAY=""
BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
if [ -n "$BRANCH" ]; then
    if [ "$BRANCH" = "main" ] || [ "$BRANCH" = "master" ]; then
        GIT_DISPLAY=" | ${DIM}${BRANCH}${RESET}"
    else
        GIT_DISPLAY=" | ${MAGENTA}${BRANCH}${RESET}"
    fi
    AHEAD=$(git rev-list --count @{u}..HEAD 2>/dev/null)
    BEHIND=$(git rev-list --count HEAD..@{u} 2>/dev/null)
    [ "${AHEAD:-0}" -gt 0 ] && GIT_DISPLAY+=" ${YELLOW}↑${AHEAD}${RESET}"
    [ "${BEHIND:-0}" -gt 0 ] && GIT_DISPLAY+=" ${RED}↓${BEHIND}${RESET}"
fi

LINE1="${CYAN}${MODEL}${RESET} | ${YELLOW}${SESSION_FMT}${RESET} | ${CTX_DISPLAY}${DURATION_DISPLAY}${GIT_DISPLAY}"

# --- LIGNE 2 : limites + coûts ---
LINE2=""
if [ -f "$CACHE_FILE" ]; then
    IFS='|' read -r DAILY WEEKLY BURN L5H L5H_RESET L7D L7D_RESET < "$CACHE_FILE"

    L5H_COLOR=$(color_by_threshold "${L5H:-0}" "$LIM_WARN" "$LIM_CRIT")
    L7D_COLOR=$(color_by_threshold "${L7D:-0}" "$LIM_WARN" "$LIM_CRIT")
    L5H_TIME=$(time_remaining "$L5H_RESET")
    L7D_TIME=$(time_remaining "$L7D_RESET")

    PACING=""
    if [ "$SHOW_PACING" = "true" ]; then
        PACING=$(pacing_delta "${L5H:-0}" "$L5H_RESET")
    fi

    L5H_PART="L: ${L5H_COLOR}${L5H:-0}%${RESET}${PACING}"
    [ -n "$L5H_TIME" ] && L5H_PART+=" (${L5H_TIME})"

    L7D_PART="W: ${L7D_COLOR}${L7D:-0}%${RESET}"
    [ -n "$L7D_TIME" ] && L7D_PART+=" (${L7D_TIME})"

    DAILY_FMT=$(printf '$%.0f' "${DAILY:-0}")
    WEEKLY_FMT=$(printf '$%.0f' "${WEEKLY:-0}")

    BURN_PART=""
    if [ "$SHOW_BURN" = "true" ]; then
        BURN_FMT=$(printf '$%.2f/h' "${BURN:-0}")
        BURN_PART=" | ${BURN_FMT}"
    fi

    LINE2="${L5H_PART} | ${L7D_PART} | ${DAILY_FMT} | ${WEEKLY_FMT}w${BURN_PART}"
fi

printf '%b' "${LINE1}\n"
[ -n "$LINE2" ] && printf '%b' "${LINE2}\n"
exit 0
