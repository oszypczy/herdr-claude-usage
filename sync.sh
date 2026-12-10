#!/bin/sh
# Draws the usage bars next to the focused Claude agent and hides them everywhere else,
# and keeps every Claude agent's head token ($cu_head: icon + workspace) tagged with its state.
# Run by herdr on focus / agent-status events and at startup, and by report.sh after
# each statusline update.

root=$(cd "$(dirname "$0")" && pwd)
. "$root/lib.sh"
state="${HERDR_PLUGIN_CONFIG_DIR:-$HOME/.config/herdr/plugins/config/$plugin_id}/state"
plugins_json="$(dirname "${HERDR_SOCKET_PATH:-$HOME/.config/herdr/herdr.sock}")/plugins.json"

# One sync at a time: focus events and statusline updates arrive in bursts, and an
# older run finishing last would draw the bars on a pane that lost focus.
mkdir -p "$state"
lock="$state/sync.lock" i=0
until mkdir "$lock" 2>/dev/null; do
  i=$((i + 1)); [ "$i" -gt 30 ] && { rmdir "$lock" 2>/dev/null; continue; }   # stale lock
  sleep 0.1
done
trap 'rmdir "$lock" 2>/dev/null' EXIT

list=$("$herdr" pane list 2>/dev/null) || exit 0

# Head token: Claude icon + invisible state tag + workspace name, one token so herdr
# puts no " · " after the icon; config.toml colors it through `rules`. Plus $cu_acct
# (account label) and $cu_model from the last statusline. Only changed ones are sent.
ws=$("$herdr" workspace list 2>/dev/null | jq -c '[.result.workspaces[] | {key: .workspace_id, value: .label}] | from_entries') || ws='{}'
# {"<pane file key>": {"acct": "...", "model": "..."}} from the statusline cache.
info=$(for a in "$state"/acct.* "$state"/model.*; do
    [ -f "$a" ] && n=${a##*/} && printf '%s\t%s\t%s\n' "${n#*.}" "${n%%.*}" "$(cat "$a")"
  done | jq -Rn 'reduce (inputs | split("\t")) as [$k, $f, $v] ({}; .[$k][$f] = $v)')
printf '%s' "$list" | jq -r --argjson ws "$ws" --argjson info "${info:-{\}}" '.result.panes[] | select(.agent == "claude")
    | ($info[.pane_id | gsub("[:/]"; "_")] // {}) as $i
    | [.pane_id, ("\u2733" + ({working: "\u2061", done: "\u2060", blocked: "\u2062"}[.agent_status] // "")
        + " " + ($ws[.workspace_id] // .workspace_id)), ($i.acct // ""), ($i.model // "")]
    as [$id, $head, $acct, $model]
    | select([$head, $acct, $model] != [.tokens.cu_head // "", .tokens.cu_acct // "", .tokens.cu_model // ""])
    | [$id, $head, $acct, $model] | join("\u001f")' |
  while IFS=$(printf '\037') read -r p head a m; do   # not tab: whitespace IFS merges empty fields
    set -- pane report-metadata "$p" --source claude-usage.icon --token "cu_head=$head"
    if [ -n "$a" ]; then set -- "$@" --token "cu_acct=$a"; else set -- "$@" --clear-token cu_acct; fi
    if [ -n "$m" ]; then set -- "$@" --token "cu_model=$m"; else set -- "$@" --clear-token cu_model; fi
    "$herdr" "$@" >/dev/null 2>&1
  done

focus=""
enabled=$(jq -r --arg id "$plugin_id" '[.[] | select(.plugin_id == $id) | .enabled] | first // false' "$plugins_json" 2>/dev/null)
if [ "$enabled" = true ]; then
  focus=$(printf '%s' "$list" | jq -r '[.result.panes[] | select(.focused and .agent == "claude") | .pane_id] | first // ""')
fi
ctx="" size="" key=""
if [ -n "$focus" ]; then
  read -r ctx size key 2>/dev/null < "$state/ctx.$(printf '%s' "$focus" | tr ':/' '__')"
  [ -n "$ctx" ] || focus=""   # no statusline data yet
fi

# Hide bars on every other pane that still has them.
for p in $(printf '%s' "$list" | jq -r --arg f "$focus" '.result.panes[]
    | select(.pane_id != $f and ((.tokens // {}) | keys | any(startswith("cu_") and . != "cu_head"))) | .pane_id'); do
  hide "$p"
done

[ -n "$focus" ] || exit 0
# shellcheck disable=SC2046 # limits is four space-separated fields
render "$focus" "$ctx" "${size:--}" $(cat "$state/limits${key:+.$key}" 2>/dev/null)
