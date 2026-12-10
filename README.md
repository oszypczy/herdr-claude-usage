# Claude Usage Mini

A simple, minimal Claude usage plugin for [herdr](https://herdr.dev). Every Claude agent shows its model (and, if you use several accounts, which one); the focused one also gets three tiny bars: context window (with tokens used / window size), 5-hour limit and 7-day limit, each with its reset countdown.

```
✳ my-project · Opus 5.5 · work
Fix auth flow
✳ landing · Opus 5.5 · personal
Hero section copy
ctx ━───── 10% 100k/1M
5h  ━━──── 38% 2h50m
7d  ────── 1% 4d16h
```

(The bars sit under the focused agent; the others keep a single line.)

Bars go yellow at 50% and red at 80%. Every Claude agent gets the Claude mark in place of herdr's state dot; the mark and workspace name are colored by state: green idle, yellow working, teal done, red blocked.

## Privacy

Everything stays on your machine. The plugin never reads credentials, never calls an API and has no network code: it only reformats the JSON that Claude Code already passes to your statusline, plus the account email in `.claude.json` to label the account. Non-Claude agents (Codex, Pi, …) and plain shells are never touched.

## How it works

There is no daemon and no polling. Claude Code already pipes context and rate-limit data to its statusline command as JSON. A one-line hook in your statusline script hands that JSON to `report.sh`, which caches the numbers. `sync.sh` then pushes three pane tokens (`herdr pane report-metadata`) to the focused Claude agent and clears them from every other pane. The sidebar renders them through `rows_by_agent.claude`.

The head row is one token, `$cu_head`: the Claude mark (`✳`, U+2733, the same mark Claude Code puts in its terminal title, so no extra font is needed), the workspace name and an invisible state tag (U+2061 working, U+2060 done, U+2062 blocked) that the config colors with `rules`. It is a single token because herdr puts ` · ` after every custom token.

`sync.sh` runs after every statusline update, on `pane.agent_status_changed` / `pane.agent_detected`, and on herdr's `pane.focused`, `tab.focused` and `workspace.focused` events, so the bars follow your focus. The 5h/7d limits are kept per account, so each agent shows the latest values for its own account. Values refresh on activity in a session or when you switch to it.

## Requirements

- herdr ≥ 0.9.0
- Claude Code with a statusline script (`statusLine.command` in `~/.claude/settings.json`) that reads stdin into `input=$(cat)`
- `jq`

## Install

```sh
herdr plugin install oszypczy/herdr-claude-usage   # or: herdr plugin link /path/to/herdr-claude-usage
herdr plugin action invoke setup --plugin oszypczy.claude-usage
```

`setup` is idempotent. It:

1. adds a marked `[ui.sidebar.agents.rows_by_agent]` block to herdr's `config.toml` and reloads it;
2. inserts one marked line after `input=$(cat)` in your statusline script.

If either step can't be done automatically (for example, you already have your own `rows_by_agent` table), it prints what to add by hand.

## Disable / uninstall

- `herdr plugin disable oszypczy.claude-usage` hides the bars. They come back with `enable`.
- `herdr plugin action invoke remove --plugin oszypczy.claude-usage` removes the config block and the statusline line. Run it before `herdr plugin uninstall oszypczy.claude-usage`.

The statusline hook is guarded, so a leftover line is a no-op once the plugin is gone.

## Customizing

- Thresholds: `line()` in `lib.sh` (50 / 80).
- Bar width: `bar()` in `lib.sh` (6 cells).
- Account label (off by default): for several Claude accounts (e.g. one `CLAUDE_CONFIG_DIR` each), add lines `<email domain> <label> <#rrggbb>` to `accounts` in the plugin config dir (`herdr plugin config-dir oszypczy.claude-usage`), then rerun `setup`. The domain is read from `.claude.json` in `$CLAUDE_CONFIG_DIR`, else `$HOME`; `$CLAUDE_USAGE_ACCOUNT` overrides the label.

  ```
  example work #40a02b
  gmail personal #89b4fa
  ```

- Colors and layout: the `claude-usage` block in herdr's `config.toml`. Tokens are `$cu_head`, `$cu_model`, `$cu_acct` and `$cu_{ctx,5h,7d}_{ok,warn,hot}`; only the token for the current level is set.

## Tests

```sh
sh tests/run.sh
```

Runs the scripts against a fake `herdr` (no real session is touched) and checks that only Claude panes are drawn on, that Codex and shell panes are never touched, and the locale, API-key, expired-window and disabled cases.

## License

MIT
