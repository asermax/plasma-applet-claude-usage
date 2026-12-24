# Claude Code Usage Plasma Applet

A KDE Plasma 6 system tray widget that displays Claude Code usage statistics.

## Features

- Displays session (5-hour) and weekly (7-day) usage percentages
- Tracks several services side by side: Claude, GLM (z.ai), Codex, Antigravity and Vercel Token Pass
- Color-coded status (green/yellow/red based on thresholds)
- Configurable refresh interval

## Requirements

- KDE Plasma 6.0 or higher
- A subscription for at least one of the services you want to track
- The matching CLI, logged in, for the services that need one (see Configuration)

## Installation

### Quick Install

```bash
./install.sh
```

Then right-click on your panel → Add Widgets → search for "Claude Code Usage".

### Manual Install

```bash
mkdir -p ~/.local/share/plasma/plasmoids/com.github.claude-usage
cp -r contents metadata.json ~/.local/share/plasma/plasmoids/com.github.claude-usage/
```

## Configuration

Right-click the widget and select "Configure" to access settings:

1. **Enabled** (Claude, Codex, Antigravity): All three are read from their CLIs, so there is nothing to paste
   - Claude: the `claude` binary from `claude-code`, logged in
   - Codex: the `codex` binary from the Codex CLI, logged in
   - Antigravity: the `agy` binary from `antigravity-cli`, logged in
   - Each switch stays disabled when its CLI is not in `PATH`

2. **GLM Token**: Open platform token from z.ai, pasted from the browser

3. **AI Gateway API key** (Vercel Token Pass): Any AI Gateway API key of the team that holds the pass

4. **Refresh interval**: How often to update (default: 5 minutes)

5. **Warning threshold**: Percentage for yellow color (default: 75%)

6. **Critical threshold**: Percentage for red color (default: 90%)

Claude needs no token either. The widget runs
`claude -p "/usage" --output-format json` and parses the session and weekly lines from the report,
so it needs the [Claude Code](https://github.com/anthropics/claude-code) CLI (`claude-code`,
providing `claude`) installed and logged in on the same machine. The switch stays disabled when
`claude` is not in `PATH`.

That command runs locally and costs no API usage, so polling it does not eat into the limits the
widget reports. A poll takes about six seconds.

### Codex

Codex needs no token. The Codex CLI has no usage command, so `contents/code/codex-rate-limits.sh`
starts `codex app-server` and asks it for the account's rate limits, the same windows ChatGPT
shows. It needs the Codex CLI (providing `codex`) installed and logged in on the same machine, and
takes about a second per poll. Each window is labelled by its length: Plus reports a 5-hour session
and a weekly allowance, Free a single monthly one.

### Antigravity

Antigravity needs no token. The widget runs `agy -p "/quota" --output-format json` and reads the
Gemini model group's 5-hour and weekly windows, so it needs the
[Antigravity CLI](https://antigravity.google) (`antigravity-cli`, providing `agy`) installed and
logged in on the same machine. The switch stays disabled when `agy` is not in `PATH`.

Antigravity takes about four seconds per poll, since each refresh starts the CLI.

### Vercel Token Pass

The widget reads the team's Token Pass credit from `https://ai-gateway.vercel.sh/v1/credits`, so it
needs an AI Gateway API key. Create one in the Vercel dashboard under AI Gateway → API Keys, or with
`vercel ai-gateway api-keys create --name plasma-widget`. The Vercel CLI login token does not work:
AI Gateway rejects it.

The ring (`V`) shows the 5-hour window, and the popup also shows the monthly allowance used. Token
Pass Plus has no 5-hour windows, so the widget cannot track that tier.

The remaining credit alone does not give the monthly usage, so the widget also reads the pass spend
for the billing cycle with `vercel metrics`. This needs the [Vercel CLI](https://vercel.com/docs/cli)
installed, logged in and set to the team that holds the pass. Without it, the popup shows only the
5-hour window.

## How It Works

Each service is read from a CLI or an HTTPS endpoint:

- Claude: `claude -p "/usage" --output-format json`
- GLM: `https://api.z.ai/api/monitor/usage/quota/limit` with your token
- Codex: `account/rateLimits/read` on the Codex CLI's app server (`contents/code/codex-rate-limits.sh`)
- Antigravity: `agy -p "/quota" --output-format json`
- Vercel Token Pass: `https://ai-gateway.vercel.sh/v1/credits` with your AI Gateway API key

All processing happens locally in QML/JavaScript - no external services or backends needed.

## Troubleshooting

### "Claude Code CLI (claude) not found in PATH"

Install the `claude-code` package and run `claude` once to log in.

### "Claude Code CLI failed"

The CLI exited with an error, usually an expired login. Run `claude` in a terminal and check that
`/usage` prints a report there.

### "Antigravity CLI (agy) not found in PATH"

Install the `antigravity-cli` package. The widget only shells out to the CLI for Antigravity quota and
cannot read it any other way.

### Widget shows "?"
The widget hasn't fetched data yet or no service is configured.

## Development

### File Structure

```
plasma-applet-claude-usage/
├── metadata.json              # Plasma 6 plugin metadata
├── contents/
│   ├── code/
│   │   └── codex-rate-limits.sh # Reads Codex usage from the Codex CLI's app server
│   ├── ui/
│   │   ├── main.qml           # Fetching, the services list, tray and popup layout
│   │   ├── UsageRing.qml      # One tray ring
│   │   ├── ServiceSection.qml # One provider's block in the popup
│   │   ├── UsageBar.qml       # One usage window row in the popup
│   │   ├── LoadingRow.qml
│   │   └── configGeneral.qml   # Configuration UI
│   └── config/
│       ├── config.qml          # Config model
│       └── main.xml            # KConfig schema
├── install.sh
└── README.md
```

### Adding a provider

1. Add its state (`<name>UsageData`, `<name>Error`, `<name>Loading`) and a fetch function that stores
   each usage window as `{ used, resets_in }`, with `used` as a percentage
2. Add its `cfg_` properties, a `has<Name>Config` flag and the config entries in `main.xml` and
   `configGeneral.qml`
3. Add an entry to the `services` list in `main.qml`, naming the letter for its ring and the keys of
   its usage windows

The tray ring, the popup section and the tooltip lines come from that entry.

## License

MIT License
