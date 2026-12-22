#!/bin/sh
# Called from the Claude Code statusline with its JSON payload on stdin.
# Caches the numbers, then lets sync.sh draw them next to the focused agent.
#   state/ctx.<pane>  "context% tokens|- account-key", e.g. "13 52k example"
#   state/model.<pane> model display name
#   state/acct.<pane> account label, opt-in: $CLAUDE_USAGE_ACCOUNT, else the label that the
#                     "<domain> <label> [#rrggbb]" lines of ./accounts give the login's email domain
#   state/limits[.<key>]  "5h% 5h_reset 7d% 7d_reset" per account ($CLAUDE_USAGE_ACCOUNT or
#                     email domain), latest wins

[ -n "$HERDR_PANE_ID" ] || exit 0
state="$(dirname "$0")/state"
mkdir -p "$state"

# Percentages are rounded here: shell printf %.0f breaks on "12.5" under a comma-decimal locale.
input=$(cat)
set -- $(printf '%s' "$input" | jq -r 'def pct: if . == null then "-" else round | tostring end;
  def ts: if . == null then "-" else floor | tostring end;
  def tok: if . >= 1000000 then (. / 100000 | round / 10 | tostring) + "M" else (. / 1000 | round | tostring) + "k" end;
  .context_window as $c | [
  # used_percentage can be relative to a smaller window than context_window_size, so never derive tokens from it.
  ($c.used_percentage | pct) + (if $c.used_percentage != null and $c.total_input_tokens != null
    then ":" + ($c.total_input_tokens | tok) else "" end),
  (.rate_limits.five_hour.used_percentage | pct),
  (.rate_limits.five_hour.resets_at | ts),
  (.rate_limits.seven_day.used_percentage | pct),
  (.rate_limits.seven_day.resets_at | ts)
] | join(" ")' 2>/dev/null)
[ $# -eq 5 ] || exit 0

# Claude keeps .claude.json in $CLAUDE_CONFIG_DIR when set, else in $HOME.
key=${CLAUDE_USAGE_ACCOUNT:-$(jq -r '.oauthAccount.emailAddress // "" | split("@")[1] // "" | split(".")[0]' \
  "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" 2>/dev/null)}
key=$(printf '%s' "$key" | tr -cd 'A-Za-z0-9_-')
acct=${CLAUDE_USAGE_ACCOUNT:-$(awk -v a="$key" '$1 == a { print $2; exit }' "$(dirname "$0")/accounts" 2>/dev/null)}
acct=$(printf '%s' "$acct" | tr -cd 'A-Za-z0-9_-')

f=$(printf '%s' "$HERDR_PANE_ID" | tr ':/' '__')
case $1 in *:*) c=$1 ;; *) c="$1:-" ;; esac
printf '%s %s\n' "$c" "$key" | tr ':' ' ' > "$state/ctx.$f.tmp.$$" && mv "$state/ctx.$f.tmp.$$" "$state/ctx.$f"
printf '%s' "$input" | jq -r '.model.display_name // .model.id // ""' 2>/dev/null > "$state/model.$f.tmp.$$" && mv "$state/model.$f.tmp.$$" "$state/model.$f"
printf '%s\n' "$acct" > "$state/acct.$f.tmp.$$" && mv "$state/acct.$f.tmp.$$" "$state/acct.$f"
limits="$state/limits${key:+.$key}"
if [ "$2" != "-" ] || [ "$4" != "-" ]; then
  printf '%s %s %s %s\n' "$2" "$3" "$4" "$5" > "$limits.tmp.$$" && mv "$limits.tmp.$$" "$limits"
fi

# Redraw now so the focused session updates live.
real=$(readlink "$0" 2>/dev/null || echo "$0")
HERDR_PLUGIN_CONFIG_DIR="$(dirname "$0")" sh "$(dirname "$real")/sync.sh"
