# Claude Code Statusline

Une statusline personnalisee pour Claude Code qui affiche en temps reel l'utilisation, les couts et les infos de session directement dans le terminal.

![Apercu de la statusline](statusline.png)

## Ce qui est affiche

### Ligne 1 — Session

| Element | Description |
|---------|-------------|
| Modele | Nom du modele actif (Haiku, Sonnet, Opus, etc.) |
| Cout session | Cout total de la session en cours en USD |
| Fenetre de contexte | Pourcentage d'utilisation du contexte avec barre de progression coloree (vert → jaune → rouge) |
| Duree | Temps ecoule depuis le debut de la session |
| Branche Git | Nom de la branche actuelle avec nombre de commits ahead/behind par rapport au remote |

### Ligne 2 — Limites et couts

| Element | Description |
|---------|-------------|
| L (limite 5h) | Pourcentage d'utilisation de la limite 5 heures |
| Pacing delta | En avance (+) ou en retard (-) sur le rythme prevu dans la fenetre de 5h |
| Reset 5h | Temps restant avant la reinitialisation de la limite 5h |
| W (limite 7j) | Pourcentage d'utilisation de la limite hebdomadaire |
| Reset 7j | Temps restant avant la reinitialisation de la limite hebdo |
| Cout du jour | Cout total accumule aujourd'hui |
| Cout semaine | Cout total sur les 7 derniers jours |
| Burn rate | Rythme de depense actuel par heure |

## Installation

### 1. Installer les dependances

Voir [dependencies.md](dependencies.md) pour le detail.

**Installation rapide :**

| OS | Commande |
|----|----------|
| Linux | `sudo apt install jq git && npm i -g ccusage` |
| macOS | `brew install jq && npm i -g ccusage` |
| Windows | `choco install jq && npm i -g ccusage` |

> Node.js est deja installe si vous avez Claude Code.

### 2. Copier les fichiers

Copiez les 3 fichiers du dossier correspondant a votre OS (`linux/`, `macOS/` ou `windows/`) dans `~/.claude/` :

```bash
cp <dossier-os>/statusline.sh ~/.claude/
cp <dossier-os>/statusline-cache-update.sh ~/.claude/
cp <dossier-os>/statusline-config.json ~/.claude/
chmod +x ~/.claude/statusline.sh ~/.claude/statusline-cache-update.sh
```

### 3. Activer la statusline dans Claude Code

Ajoutez dans votre `~/.claude/settings.json` :

```json
{
  "status_line": {
    "command": "~/.claude/statusline.sh"
  }
}
```

## Configuration

Editez `~/.claude/statusline-config.json` pour personnaliser :

```json
{
  "thresholds": {
    "context_warning": 70,
    "context_critical": 90,
    "limit_warning": 70,
    "limit_critical": 90
  },
  "cache_max_age": 30,
  "progress_bar": {
    "width": 10,
    "filled": "█",
    "empty": "░"
  },
  "show": {
    "pacing_delta": true,
    "progress_bar": true,
    "session_duration": true,
    "burn_rate": true
  }
}
```

| Option | Description |
|--------|-------------|
| `thresholds` | Seuils en pourcentage pour les changements de couleur (vert → jaune → rouge) |
| `cache_max_age` | Secondes avant de rafraichir les donnees en cache |
| `progress_bar` | Largeur et caracteres de la barre de contexte |
| `show` | Activer/desactiver les elements individuellement |
