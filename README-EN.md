# Claude Code Statusline

A custom statusline for Claude Code that displays real-time usage, costs and session info directly in your terminal.

![Statusline preview](statusline.png)

## What it displays

### Line 1 — Session

| Element | Description |
|---------|-------------|
| Model | Active model name (Haiku, Sonnet, Opus, etc.) |
| Session cost | Total cost of the current session in USD |
| Context window | Context usage percentage with color-coded progress bar (green → yellow → red) |
| Duration | Elapsed time since session started |
| Git branch | Current branch name with ahead/behind commit count vs remote |

### Line 2 — Limits & costs

| Element | Description |
|---------|-------------|
| L (5h limit) | Usage percentage of your 5-hour rate limit |
| Pacing delta | Whether you're ahead (+) or behind (-) your expected usage pace within the 5h window |
| 5h reset | Time remaining until the 5-hour limit resets |
| W (7-day limit) | Usage percentage of your weekly rate limit |
| 7-day reset | Time remaining until the weekly limit resets |
| Daily cost | Total cost accumulated today |
| Weekly cost | Total cost over the last 7 days |
| Burn rate | Current spending rate per hour |

## Installation

### 1. Install dependencies

See [dependencies.md](dependencies.md) for details.

**Quick install:**

| OS | Command |
|----|---------|
| Linux | `sudo apt install jq git && npm i -g ccusage` |
| macOS | `brew install jq && npm i -g ccusage` |
| Windows | `choco install jq && npm i -g ccusage` |

> Node.js is already installed if you have Claude Code.

### 2. Copy the files

Copy the 3 files from your OS folder (`linux/`, `macOS/` or `windows/`) into `~/.claude/`:

```bash
cp <os-folder>/statusline.sh ~/.claude/
cp <os-folder>/statusline-cache-update.sh ~/.claude/
cp <os-folder>/statusline-config.json ~/.claude/
chmod +x ~/.claude/statusline.sh ~/.claude/statusline-cache-update.sh
```

### 3. Enable the statusline in Claude Code

Add to your `~/.claude/settings.json`:

```json
{
  "status_line": {
    "command": "~/.claude/statusline.sh"
  }
}
```

## Configuration

Edit `~/.claude/statusline-config.json` to customize:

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
| `thresholds` | Percentage thresholds for color changes (green → yellow → red) |
| `cache_max_age` | Seconds before refreshing cached data |
| `progress_bar` | Width and characters for the context bar |
| `show` | Toggle individual elements on/off |
