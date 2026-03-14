#!/bin/bash
export LC_NUMERIC=C
export PATH="$HOME/.bun/bin:$HOME/.npm-global/bin:$HOME/.nvm/versions/node/$(ls "$HOME/.nvm/versions/node/" 2>/dev/null | tail -1)/bin:/usr/local/bin:$PATH"

CACHE_FILE="/tmp/claude-statusline-cache"
OAUTH_CACHE_FILE="/tmp/claude-statusline-oauth-cache"
LOCK_FILE="/tmp/claude-statusline-cache.lock"
CCUSAGE_BIN=$(which ccusage 2>/dev/null)
CREDS_FILE="$HOME/.claude/.credentials.json"
INPUT_FILE="/tmp/claude-statusline-input"
OAUTH_MAX_AGE=300  # 5 minutes entre chaque appel API OAuth

# Un seul processus à la fois
exec 9>"$LOCK_FILE"
flock -n 9 || exit 0

# Limites OAuth — récupérer les anciennes valeurs du cache en cas d'échec API
L5H="0" ; L5H_RESET="" ; L7D="0" ; L7D_RESET=""
if [ -f "$CACHE_FILE" ]; then
    IFS='|' read -r _D _W _B OLD_L5H OLD_L5H_RESET OLD_L7D OLD_L7D_RESET < "$CACHE_FILE"
    L5H="${OLD_L5H:-0}" ; L5H_RESET="${OLD_L5H_RESET:-}" ; L7D="${OLD_L7D:-0}" ; L7D_RESET="${OLD_L7D_RESET:-}"
fi
if [ -f "$CREDS_FILE" ]; then
    TOKEN=$(jq -r '.claudeAiOauth.accessToken // empty' "$CREDS_FILE" 2>/dev/null)
    if [ -n "$TOKEN" ]; then
        OAUTH_AGE=$(( $(date +%s) - $(stat -c %Y "$OAUTH_CACHE_FILE" 2>/dev/null || echo 0) ))
        if [ ! -f "$OAUTH_CACHE_FILE" ] || [ "$OAUTH_AGE" -gt "$OAUTH_MAX_AGE" ]; then
            USAGE=$(curl -sf --max-time 3 "https://api.anthropic.com/api/oauth/usage" \
                -H "Authorization: Bearer $TOKEN" \
                -H "anthropic-beta: oauth-2025-04-20" 2>/dev/null)
            if [ -n "$USAGE" ]; then
                L5H=$(echo "$USAGE" | jq -r '.five_hour.utilization // 0' | cut -d. -f1)
                L5H_RESET=$(echo "$USAGE" | jq -r '.five_hour.resets_at // empty')
                L7D=$(echo "$USAGE" | jq -r '.seven_day.utilization // 0' | cut -d. -f1)
                L7D_RESET=$(echo "$USAGE" | jq -r '.seven_day.resets_at // empty')
                echo "${L5H}|${L5H_RESET}|${L7D}|${L7D_RESET}" > "$OAUTH_CACHE_FILE"
            else
                # API échouée (429, réseau...) : toucher le fichier pour activer le cooldown 5 min
                # Sans ça, le script appelle l'API toutes les 30s et maintient le rate limit indéfiniment
                touch "$OAUTH_CACHE_FILE"
            fi
        else
            OAUTH_CONTENT=$(cat "$OAUTH_CACHE_FILE")
            if [ -n "$OAUTH_CONTENT" ]; then
                IFS='|' read -r L5H L5H_RESET L7D L7D_RESET <<< "$OAUTH_CONTENT"
            fi
            # Si fichier vide (échec précédent) : garder les valeurs du cache principal
        fi
    fi
fi

# Coûts ccusage
DAILY="0" ; WEEKLY="0" ; BURN="0"
if [ -n "$CCUSAGE_BIN" ] && [ -x "$CCUSAGE_BIN" ]; then
    TODAY=$(date +%Y%m%d)
    DAILY=$("$CCUSAGE_BIN" daily --json --since "$TODAY" --offline 2>/dev/null | jq -r '.daily[0].totalCost // 0' 2>/dev/null)
    WEEK_AGO=$(date -d '7 days ago' +%Y%m%d)
    WEEKLY=$("$CCUSAGE_BIN" daily --json --since "$WEEK_AGO" --offline 2>/dev/null | jq -r '[.daily[].totalCost] | add // 0' 2>/dev/null)
    if [ -f "$INPUT_FILE" ]; then
        BLOCKS=$(cat "$INPUT_FILE" | "$CCUSAGE_BIN" blocks --json --offline 2>/dev/null)
        BURN=$(echo "$BLOCKS" | jq -r '.blocks[] | select(.isActive == true) | .burnRate.costPerHour // 0' 2>/dev/null)
    fi
fi

echo "${DAILY:-0}|${WEEKLY:-0}|${BURN:-0}|${L5H:-0}|${L5H_RESET:-}|${L7D:-0}|${L7D_RESET:-}" > "$CACHE_FILE"
