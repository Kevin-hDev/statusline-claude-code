# Dependencies

Node.js and npm are already present if Claude Code is installed.
Bash, curl and core utilities (stat, date) are natively included on each OS.

## Linux

```bash
sudo apt install jq git
npm i -g ccusage
```

- **jq** — JSON parsing (config, API, ccusage)
- **git** — branch display and ahead/behind tracking
- **ccusage** — cost tracking (daily, weekly, burn rate)

## macOS

```bash
brew install jq
npm i -g ccusage
```

- **jq** — JSON parsing (config, API, ccusage)
- **ccusage** — cost tracking (daily, weekly, burn rate)
- git is already included via Xcode Command Line Tools

## Windows

Use Git Bash (provided with Git for Windows) to run the scripts.

```bash
choco install jq
npm i -g ccusage
```

- **jq** — JSON parsing (config, API, ccusage)
- **ccusage** — cost tracking (daily, weekly, burn rate)
- git and bash are provided by Git for Windows
