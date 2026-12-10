#!/bin/bash
#
# gemini-agent-state.sh: Report Gemini CLI state and session to herdr
#
# Usage: registered as a Gemini CLI command hook by bin/setup-herdr-integrations
#
# Description:
# herdr ships no Gemini CLI integration and does not detect Gemini from the
# screen here, so this hook does the integration's job. It reads the hook
# event as JSON on stdin and reports to the herdr pane it runs in:
#
#   SessionStart                     idle, plus the resume command
#   BeforeAgent, BeforeTool          working
#   Notification (ToolPermission)    blocked
#   AfterAgent                       idle
#   SessionEnd                       releases the pane
#
# Every report carries the session ID and `gemini --resume <id>`, so herdr
# can reopen the conversation after a server restart.
#
# Outside herdr, or on any error, it does nothing and exits 0: a hook must
# never block or break Gemini. It writes nothing to stdout, which Gemini
# would parse as hook output.
#
# Dependencies:
# - herdr 0.9.2+ (resume commands reported by the agent)
# - jq

set -uo pipefail

SOURCE="dotfiles:gemini"
AGENT="gemini"

[ "${HERDR_ENV:-}" = "1" ] || exit 0
[ -n "${HERDR_PANE_ID:-}" ] || exit 0
herdr_bin="${HERDR_BIN_PATH:-$(command -v herdr || true)}"
[ -n "$herdr_bin" ] && [ -x "$herdr_bin" ] || exit 0
command -v jq >/dev/null 2>&1 || exit 0

input=$(cat) || exit 0
event=$(jq -r '.hook_event_name // empty' <<<"$input" 2>/dev/null) || exit 0
session_id=$(jq -r '.session_id // empty' <<<"$input" 2>/dev/null) || exit 0
notification=$(jq -r '.notification_type // empty' <<<"$input" 2>/dev/null) || exit 0

# herdr rejects resume arguments with quotes or control characters.
[[ "$session_id" =~ ^[A-Za-z0-9._-]+$ ]] || exit 0

# herdr drops a report whose seq is not above the last one from this source,
# also across restarts, so use the clock rather than a counter.
seq=$(date +%s%N)

report() {
    timeout 3 "$herdr_bin" pane report-agent "$HERDR_PANE_ID" \
        --source "$SOURCE" --agent "$AGENT" --state "$1" --seq "$seq" \
        --agent-session-id "$session_id" \
        -- gemini --resume "$session_id" >/dev/null 2>&1
}

case "$event" in
    SessionStart | AfterAgent)
        report idle
        ;;
    BeforeAgent | BeforeTool)
        report working
        ;;
    Notification)
        [ "$notification" = "ToolPermission" ] && report blocked
        ;;
    SessionEnd)
        timeout 3 "$herdr_bin" pane release-agent "$HERDR_PANE_ID" \
            --source "$SOURCE" --agent "$AGENT" --seq "$seq" >/dev/null 2>&1
        ;;
esac

exit 0
