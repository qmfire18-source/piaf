#!/bin/sh
# Checks, in a throwaway home folder: what the bar reads, how the hook delivers, and that settings.json keeps everything else.
cd "$(dirname "$0")/.."; H=$(mktemp -d); export PIAF_HOME="$H"; trap 'rm -rf "$H"' EXIT; F=0
ok() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "WRONG $1"; echo "      expected: $3"; echo "      got:      $2"; F=1; fi; }
has() { case "$2" in *"$3"*) echo "ok    $1";; *) echo "WRONG $1: « $3 » not found in: $2"; F=1;; esac; }
I=11111111-2222-3333-4444-555555555555; O=99999999-2222-3333-4444-555555555555; BOX="$H/Library/Application Support/Piaf/inbox/$I"
mkdir -p "$H/.claude/sessions" "$H/.claude/projects/-Users-me-site" build; [ -x "$P" ] || { P="$PWD/build/piaf-test"; swiftc -swift-version 5 Sources/*.swift -o "$P" || exit 1; }

cat > "$H/.claude/projects/-Users-me-site/$I.jsonl" <<'J'
{"type":"ai-title","aiTitle":"Fix the login page","cwd":"/Users/me/site","entrypoint":"claude-vscode"}
{"type":"user","uuid":"a","timestamp":"2026-01-01T10:00:00.000Z","message":{"role":"user","content":"Fix the button"}}
{"type":"user","uuid":"b","timestamp":"2026-01-01T10:00:01.000Z","message":{"role":"user","content":[{"type":"tool_result","content":"secret tool output"}]}}
{"type":"assistant","uuid":"c","timestamp":"2026-01-01T10:00:02.000Z","message":{"role":"assistant","content":[{"type":"thinking","thinking":"private thought"}]}}
{"type":"assistant","uuid":"d","timestamp":"2026-01-01T10:00:03.000Z","message":{"role":"assistant","content":[{"type":"text","text":"Done, tests pass."}]}}
{"type":"assistant","uuid":"e","isSidechain":true,"timestamp":"2026-01-01T10:00:04.000Z","message":{"role":"assistant","content":[{"type":"text","text":"subagent talk"}]}}
{"type":"attachment","uuid":"f","timestamp":"2026-01-01T10:00:05.000Z","attachment":{"type":"queued_command","prompt":[{"type":"text","text":"Ship it"}]}}
{"type":"user","uuid":"g","timestamp":"2026-01-01T10:00:06.000Z","message":{"role":"user","content":"<system-reminder>noise</system-reminder>"}}
J
echo '{"type":"ai-title","aiTitle":"A script","entrypoint":"sdk-cli"}' > "$H/.claude/projects/-Users-me-site/$O.jsonl"
echo "{\"pid\":$$,\"sessionId\":\"$I\",\"name\":\"Fix the login page\",\"status\":\"busy\",\"entrypoint\":\"claude-vscode\",\"cwd\":\"/Users/me/site\"}" > "$H/.claude/sessions/$$.json"
ok "lists the open session, not the ones started by a program" "$("$P" --list)" "$I | busy | VS Code | site | Fix the login page"
ok "reads what was said, and nothing else" "$("$P" --read $I | cut -c1-30 | tr -s ' ' | tr '\n' ';')" "ME Fix the button;CLAUDE Done, tests pass.;ME Ship it;"

printf '{"session_id":"%s"}' $I > "$H/me.json"; printf '{"session_id":"%s"}' $O > "$H/other.json"; printf '{"session_id":"%s","agent_id":"x"}' $I > "$H/sub.json"
unset PIAF CLAUDE_CODE_ENTRYPOINT
ok "hook: silent when there is nothing" "$(cat "$H/me.json" | sh hook/piaf-hook.sh tool)" ""
mkdir -p "$BOX"; printf 'Say "hi" & é' > "$BOX/1.000.txt"
ok "hook: a subagent does not take the message" "$(cat "$H/sub.json" | sh hook/piaf-hook.sh tool)" ""
ok "hook: silent in a run without a window" "$(cat "$H/me.json" | PIAF=1 sh hook/piaf-hook.sh tool)" ""
ok "hook: another session does not take it" "$(cat "$H/other.json" | sh hook/piaf-hook.sh tool)" ""
has "hook: delivers while Claude works" "$(cat "$H/me.json" | sh hook/piaf-hook.sh tool | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"])')" 'Say "hi" & é'
ok "hook: delivered only once" "$(cat "$H/me.json" | sh hook/piaf-hook.sh tool)" ""
(sleep 2; printf 'Wake up' > "$BOX/2.000.txt") & OUT=$(cat "$H/me.json" | sh hook/piaf-hook.sh wait 2>&1); C=$?
ok "hook: wakes the session up (code 2)" "$C" 2; has "hook: with the message" "$OUT" "Wake up"


cat > "$H/claude" <<'C'
#!/bin/sh
echo "$@ | $(cat) | $(pwd) | $PIAF" > "$PIAF_HOME/called"; echo '{"session_id":"11111111-2222-3333-4444-555555555555","is_error":false,"result":"ok"}'
C
chmod +x "$H/claude"; rm "$H/.claude/sessions/$$.json"; mkdir -p "$H/site"; sed -i '' "s|/Users/me/site|$H/site|" "$H/.claude/projects/-Users-me-site/$I.jsonl"
printf '{"type":"user","permissionMode":"bypassPermissions","entrypoint":"sdk-cli","timestamp":"2026-01-01T10:00:07.000Z","message":{"role":"user","content":"More"}}\n' >> "$H/.claude/projects/-Users-me-site/$I.jsonl"
ok "closed session: still listed after the bar continued it" "$("$P" --list | cut -d'|' -f2,3)" " closed | VS Code "
ok "closed session: answered without VS Code" "$(PIAF_CLAUDE="$H/claude" "$P" --send $I 'Hello, "you"')" "$I"
ok "closed session: same session, same folder, never bypassPermissions" "$(cat "$H/called")" "--print --output-format json --resume $I --permission-mode default | Hello, \"you\" | $(cd "$H/site" && pwd -P) | 1"

echo '{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"other-app"}]}]}}' > "$H/.claude/settings.json"; cp "$H/.claude/settings.json" "$H/first.json"
osascript -l JavaScript hook/settings.js add >/dev/null; osascript -l JavaScript hook/settings.js add >/dev/null
ok "settings: three hooks, even after two installs" "$(grep -c piaf-hook.sh "$H/.claude/settings.json" | tr -d ' ')" 3
has "settings: other hooks stay" "$(cat "$H/.claude/settings.json")" other-app
osascript -l JavaScript hook/settings.js remove >/dev/null
ok "settings: back to the start after removal" "$(/usr/bin/python3 -c "import json;print(json.load(open('$H/.claude/settings.json'))==json.load(open('$H/first.json')))")" True
mv "$H/.claude/settings.json" "$H/dotfile.json"; ln -s "$H/dotfile.json" "$H/.claude/settings.json"
osascript -l JavaScript hook/settings.js add >/dev/null; osascript -l JavaScript hook/settings.js remove >/dev/null
ok "settings: a link to your dotfiles stays a link" "$([ -L "$H/.claude/settings.json" ] && echo yes)" yes
ok "settings: the copy is the file before Piaf" "$(grep -c piaf-hook.sh "$H/dotfile.json.before-piaf")" 0
[ $F = 0 ] && echo "All good." ; exit $F
