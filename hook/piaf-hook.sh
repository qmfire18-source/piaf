#!/bin/bash
# Hands the messages written in Piaf to the right Claude Code session. Claude Code runs it from ~/.claude/settings.json:
#   piaf-hook.sh tool   after each tool call: delivers the message while Claude works
#   piaf-hook.sh wait   when Claude is done: waits in the background, and wakes it up at the first message
# It only reads the folder below, on this Mac. It never answers a permission prompt and changes no permission.
case "$PIAF$CLAUDE_CODE_ENTRYPOINT" in 1*|sdk-*) exit 0;; esac  # started by a program or by the bar itself: no one is waiting
B="${PIAF_HOME:-$HOME}/Library/Application Support/Piaf/inbox"
if [ "$1" = tool ]; then ls "$B"/*/*.txt >/dev/null 2>&1 || exit 0; fi  # nothing to deliver: the usual case, out at once
# « claude -p » started from inside a session inherits its entry point. No terminal and -p: a program waits for the end of it, and « wait » would hold it for hours
case "$(ps -o tty= -o command= -p $PPID 2>/dev/null)" in '??'*' -p '*|'??'*' -p'|'??'*' --print'*) exit 0;; esac
E=$(cat); S=$(printf %s "$E" | sed -n 's/.*"session_id" *: *"\([0-9a-f-]\{36\}\)".*/\1/p' | head -1); [ -n "$S" ] || exit 0
printf %s "$E" | grep -q '"agent_id" *:' && exit 0  # a subagent: the message is for the session itself
D="$B/$S"; mkdir -p "$D/read"; chmod 700 "$B" "$D"

take() {  # every waiting message, in order; « mv » makes sure that only one taker gets each
    T=""
    for f in "$D"/*.txt; do
        [ -f "$f" ] || continue
        n="$D/read/$(basename "$f")"; mv "$f" "$n" 2>/dev/null || continue
        T="$T$(cat "$n")
"
    done
    [ -n "$T" ]
}
HEAD="The user has just written this message to this session, from Piaf, their floating bar on this Mac. Treat it like a message typed here and answer it in the session: Piaf shows them your answer. The window of the session does not show their message, so begin your next text with it, word for word, as a Markdown quote (each line starts with « > »), then answer below."

case "$1" in
tool)
    take || exit 0
    TXT="$HEAD

$T" osascript -l JavaScript -e 'JSON.stringify({hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $.NSProcessInfo.processInfo.environment.objectForKey("TXT").js}})' ;;
wait)
    echo $$ > "$D/.watch"; P=$PPID; N="$D/.nap$$"
    if mkfifo "$N" 2>/dev/null && exec 3<>"$N"; then rm -f "$N"; nap() { read -r -t 1 _ <&3; }; else nap() { sleep 1; }; fi  # one second without starting a program
    while :; do
        W=""; read -r W 2>/dev/null < "$D/.watch"; [ "$W" = $$ ] || exit 0  # a newer watch took over
        kill -0 "$P" 2>/dev/null || { rm -f "$D/.watch"; exit 0; }  # the session is closed
        if take; then rm -f "$D/.watch"; printf '%s\n\n%s' "$HEAD" "$T" >&2; exit 2; fi
        nap
    done ;;
esac
