#!/bin/bash
export LC_NUMERIC=C
export PATH="$HOME/.bun/bin:$HOME/.npm-global/bin:$HOME/.nvm/versions/node/$(ls "$HOME/.nvm/versions/node/" 2>/dev/null | tail -1)/bin:/usr/local/bin:/opt/homebrew/bin:$PATH"

CACHE_FILE="/tmp/claude-statusline-cache"
LOCK_FILE="/tmp/claude-statusline-cache.lock"
CCUSAGE_BIN=$(which ccusage 2>/dev/null)
INPUT_FILE="/tmp/claude-statusline-input"
USAGE_PLIST="$HOME/Library/Group Containers/group.com.amirhayek.ClaudeUsage/Library/Preferences/group.com.amirhayek.ClaudeUsage.plist"

# Un seul processus à la fois (macOS compatible)
if [ -f "$LOCK_FILE" ]; then
    OLD_PID=$(cat "$LOCK_FILE" 2>/dev/null)
    if kill -0 "$OLD_PID" 2>/dev/null; then
        exit 0
    fi
fi
echo $$ > "$LOCK_FILE"
trap "rm -f '$LOCK_FILE'" EXIT

# Charger les dernières valeurs valides du cache existant
PREV_L5H="0" ; PREV_L5H_RESET="" ; PREV_L7D="0" ; PREV_L7D_RESET=""
if [ -f "$CACHE_FILE" ]; then
    IFS='|' read -r _ _ _ PREV_L5H PREV_L5H_RESET PREV_L7D PREV_L7D_RESET < "$CACHE_FILE"
fi
L5H="${PREV_L5H:-0}" ; L5H_RESET="${PREV_L5H_RESET:-}"
L7D="${PREV_L7D:-0}" ; L7D_RESET="${PREV_L7D_RESET:-}"

# --- Usage : lire depuis le plist de "Usage for Claude" (zéro API call) ---
# Convertit "Resets in X hr Y min" en ISO timestamp
# $1 = texte reset, $2 = fetchedAt ISO (référence temporelle)
parse_5h_reset() {
    local text="$1" fetched_at="$2"
    local hours=0 mins=0
    hours=$(echo "$text" | grep -oE '[0-9]+ hr' | grep -oE '[0-9]+')
    mins=$(echo "$text" | grep -oE '[0-9]+ min' | grep -oE '[0-9]+')
    [ -z "$hours" ] && hours=0
    [ -z "$mins" ] && mins=0
    local secs=$(( hours * 3600 + mins * 60 ))
    # Base = fetchedAt si disponible, sinon now
    # TZ=UTC pour parser correctement le "Z" (UTC) du fetchedAt
    local base
    if [ -n "$fetched_at" ]; then
        base=$(TZ=UTC date -j -f "%Y-%m-%dT%H:%M:%SZ" "$fetched_at" +%s 2>/dev/null)
    fi
    [ -z "$base" ] && base=$(date +%s)
    date -u -j -f "%s" "$(( base + secs ))" "+%Y-%m-%dT%H:%M:%SZ" 2>/dev/null
}

# Convertit "Resets mer., 19:00" en ISO timestamp (prochain jour de la semaine)
parse_weekly_reset() {
    local text="$1"
    # Extraire l'heure HH:MM
    local time_part=$(echo "$text" | grep -oE '[0-9]{1,2}:[0-9]{2}')
    [ -z "$time_part" ] && return

    local target_h=${time_part%%:*}
    local target_m=${time_part##*:}

    # Extraire le jour (lun/mar/mer/jeu/ven/sam/dim ou Mon/Tue/Wed...)
    local day_abbr=$(echo "$text" | grep -oiE '(lun|mar|mer|jeu|ven|sam|dim|mon|tue|wed|thu|fri|sat|sun)' | head -1)
    local target_dow=""
    case "$(echo "$day_abbr" | tr '[:upper:]' '[:lower:]')" in
        lun|mon) target_dow=1 ;; mar|tue) target_dow=2 ;; mer|wed) target_dow=3 ;;
        jeu|thu) target_dow=4 ;; ven|fri) target_dow=5 ;; sam|sat) target_dow=6 ;;
        dim|sun) target_dow=0 ;;
    esac
    [ -z "$target_dow" ] && return

    # Calculer le prochain jour cible
    local current_dow=$(date +%w)
    local days_ahead=$(( (target_dow - current_dow + 7) % 7 ))
    [ "$days_ahead" -eq 0 ] && days_ahead=7

    local target_date=$(date -v+${days_ahead}d "+%Y-%m-%d")
    echo "${target_date}T${target_h}:${target_m}:00Z"
}

read_usage_from_plist() {
    [ ! -f "$USAGE_PLIST" ] && return 1

    local json
    json=$(uv run python3 -c "
import plistlib, json, sys
try:
    with open('$USAGE_PLIST', 'rb') as f:
        data = plistlib.load(f)
    raw = data.get('claudeUsageData', b'')
    if isinstance(raw, bytes):
        print(raw.decode('utf-8'))
    else:
        print(raw)
except Exception:
    sys.exit(1)
" 2>/dev/null)
    [ -z "$json" ] && return 1

    local pct_5h pct_7d reset_5h_text reset_7d_text fetched_at
    pct_5h=$(echo "$json" | jq -r '.currentSession.percentage // empty' 2>/dev/null)
    pct_7d=$(echo "$json" | jq -r '.weeklyLimits.allModelsPercentage // empty' 2>/dev/null)
    reset_5h_text=$(echo "$json" | jq -r '.currentSession.resetTime // empty' 2>/dev/null)
    reset_7d_text=$(echo "$json" | jq -r '.weeklyLimits.resetTime // empty' 2>/dev/null)
    fetched_at=$(echo "$json" | jq -r '.fetchedAt // empty' 2>/dev/null)

    [ -z "$pct_5h" ] && return 1

    if [[ "$pct_5h" =~ ^[0-9]+$ ]]; then L5H="$pct_5h"; fi
    if [[ "$pct_7d" =~ ^[0-9]+$ ]]; then L7D="$pct_7d"; fi

    if [ -n "$reset_5h_text" ]; then
        local parsed=$(parse_5h_reset "$reset_5h_text" "$fetched_at")
        [ -n "$parsed" ] && L5H_RESET="$parsed"
    fi
    if [ -n "$reset_7d_text" ]; then
        local parsed=$(parse_weekly_reset "$reset_7d_text")
        [ -n "$parsed" ] && L7D_RESET="$parsed"
    fi
    return 0
}

# Priorité : plist local > API (fallback)
if ! read_usage_from_plist; then
    # Fallback API avec cooldown
    USAGE_COOLDOWN=300
    USAGE_LAST_CALL="/tmp/claude-usage-last-call"
    NOW=$(date +%s)
    LAST_CALL=$(cat "$USAGE_LAST_CALL" 2>/dev/null || echo 0)
    USAGE_AGE=$(( NOW - LAST_CALL ))

    if [ "$USAGE_AGE" -ge "$USAGE_COOLDOWN" ]; then
        # Lire credentials depuis keychain (gère hex macOS récent)
        RAW=$(security find-generic-password -s "Claude Code-credentials" -w 2>/dev/null)
        if [ -n "$RAW" ]; then
            if [[ "$RAW" == "{"* ]]; then CREDS="$RAW"
            else CREDS=$(echo "$RAW" | xxd -r -p 2>/dev/null); fi

            TOKEN=$(echo "$CREDS" | jq -r '.claudeAiOauth.accessToken // empty' 2>/dev/null)
            if [ -n "$TOKEN" ]; then
                echo "$(date +%s)" > "$USAGE_LAST_CALL"
                RESP_FILE="/tmp/claude-usage-resp"
                HTTP=$(curl -s -o "$RESP_FILE" -w "%{http_code}" --max-time 5 \
                    "https://api.anthropic.com/api/oauth/usage" \
                    -H "Authorization: Bearer $TOKEN" \
                    -H "anthropic-beta: oauth-2025-04-20" 2>/dev/null)

                if [ "$HTTP" = "200" ] && [ -f "$RESP_FILE" ]; then
                    USAGE=$(cat "$RESP_FILE")
                    NEW_L5H=$(echo "$USAGE" | jq -r '.five_hour.utilization // 0' | cut -d. -f1)
                    NEW_L5H_RESET=$(echo "$USAGE" | jq -r '.five_hour.resets_at // empty')
                    NEW_L7D=$(echo "$USAGE" | jq -r '.seven_day.utilization // 0' | cut -d. -f1)
                    NEW_L7D_RESET=$(echo "$USAGE" | jq -r '.seven_day.resets_at // empty')
                    [[ "$NEW_L5H" =~ ^[0-9]+$ ]] && L5H="$NEW_L5H"
                    [ -n "$NEW_L5H_RESET" ] && L5H_RESET="$NEW_L5H_RESET"
                    [[ "$NEW_L7D" =~ ^[0-9]+$ ]] && L7D="$NEW_L7D"
                    [ -n "$NEW_L7D_RESET" ] && L7D_RESET="$NEW_L7D_RESET"
                fi
                rm -f "$RESP_FILE"
            fi
        fi
    fi
fi

# --- Coûts ccusage ---
DAILY="0" ; WEEKLY="0" ; BURN="0"
if [ -n "$CCUSAGE_BIN" ] && [ -x "$CCUSAGE_BIN" ]; then
    TODAY=$(date +%Y%m%d)
    DAILY=$("$CCUSAGE_BIN" daily --json --since "$TODAY" --offline 2>/dev/null | jq -r '.daily[0].totalCost // 0' 2>/dev/null)
    WEEK_AGO=$(date -v-7d +%Y%m%d)
    WEEKLY=$("$CCUSAGE_BIN" daily --json --since "$WEEK_AGO" --offline 2>/dev/null | jq -r '[.daily[].totalCost] | add // 0' 2>/dev/null)
    if [ -f "$INPUT_FILE" ]; then
        BLOCKS=$(cat "$INPUT_FILE" | "$CCUSAGE_BIN" blocks --json --offline 2>/dev/null)
        BURN=$(echo "$BLOCKS" | jq -r '.blocks[] | select(.isActive == true) | .burnRate.costPerHour // 0' 2>/dev/null)
    fi
fi

echo "${DAILY:-0}|${WEEKLY:-0}|${BURN:-0}|${L5H:-0}|${L5H_RESET:-}|${L7D:-0}|${L7D_RESET:-}" > "$CACHE_FILE"
