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

J="$H/.claude/projects/-Users-me-site/$I.jsonl"  # Claude Code says « busy » as long as a task runs in the background
echo '{"type":"assistant","timestamp":"2026-01-01T10:00:08.000Z","message":{"id":"m1","role":"assistant","stop_reason":"end_turn","content":[{"type":"text","text":"All good."}]}}' >> "$J"
ok "the answer is there, a task goes on in the background: it is your turn" "$("$P" --list | cut -d'|' -f2)" " open "
echo '{"type":"assistant","isSidechain":true,"message":{"id":"m2","role":"assistant","stop_reason":"tool_use","content":[]}}' >> "$J"; ok "a subagent that works does not change that" "$("$P" --list | cut -d'|' -f2)" " open "
echo '{"type":"user","message":{"role":"user","content":"<task-notification>done</task-notification>"}}' >> "$J"; ok "the task comes back: Claude works again" "$("$P" --list | cut -d'|' -f2)" " busy "

printf '{"session_id":"%s"}' $I > "$H/me.json"; printf '{"session_id":"%s"}' $O > "$H/other.json"; printf '{"session_id":"%s","agent_id":"x"}' $I > "$H/sub.json"
unset PIAF CLAUDE_CODE_ENTRYPOINT
ok "hook: silent when there is nothing" "$(cat "$H/me.json" | bash hook/piaf-hook.sh tool)" ""
mkdir -p "$BOX"; printf 'Say "hi" & é' > "$BOX/1.000.txt"
ok "hook: a subagent does not take the message" "$(cat "$H/sub.json" | bash hook/piaf-hook.sh tool)" ""
ok "hook: silent in a run without a window" "$(cat "$H/me.json" | PIAF=1 bash hook/piaf-hook.sh tool)" ""
inside() { CLAUDE_CODE_ENTRYPOINT=claude-vscode /usr/bin/python3 -c 'import subprocess,sys; print(subprocess.run(["sh","-c","bash hook/piaf-hook.sh "+sys.argv[2]+"; :","claude"]+sys.argv[3:], stdin=open(sys.argv[1]), start_new_session=True, timeout=4, capture_output=True, text=True).stdout)' "$@" 2>&1 | tail -1; }
ok "hook: « claude -p » started by a session is not held" "$(inside "$H/other.json" wait -p "Say ok")" ""
ok "hook: nor does it take the message" "$(inside "$H/me.json" tool --print --model opus)" ""
has "hook: the window of an editor is still served" "$(inside "$H/other.json" wait --output-format stream-json --input-format stream-json)" "timed out"
ok "hook: another session does not take it" "$(cat "$H/other.json" | bash hook/piaf-hook.sh tool)" ""
has "hook: delivers while Claude works" "$(cat "$H/me.json" | bash hook/piaf-hook.sh tool | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"])')" 'Say "hi" & é'
ok "hook: delivered only once" "$(cat "$H/me.json" | bash hook/piaf-hook.sh tool)" ""
(sleep 2; printf 'Wake up' > "$BOX/2.000.txt") & OUT=$(cat "$H/me.json" | bash hook/piaf-hook.sh wait 2>&1); C=$?
ok "hook: wakes the session up (code 2)" "$C" 2; has "hook: with the message" "$OUT" "Wake up"
has "hook: asks for a copy of the message, since the window does not show it" "$OUT" "as a Markdown quote"
said() { printf '{"type":"assistant","timestamp":"2026-01-01T10:00:0%s.000Z","message":{"id":"q%s","role":"assistant","stop_reason":"end_turn","content":[{"type":"text","text":"%s"}]}}\n' "$1" "$1" "$2" >> "$J"; "$P" --read $I | tail -1 | tr -s ' '; }
cp "$J" "$H/before.jsonl"
ok "the bar leaves out the copy of your message" "$(said 8 '> Wake up\n\nI am up.')" "CLAUDE I am up."
ok "another quote stays" "$(said 9 '> The docs say so\n\nTrue.' | cut -c1-25)" "CLAUDE > The docs say so "
mv "$H/before.jsonl" "$J"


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
ok "settings: four hooks, even after two installs" "$(grep -c piaf-hook.sh "$H/.claude/settings.json" | tr -d ' ')" 4
has "settings: still listening after a turn that ended on the usage limit" "$(cat "$H/.claude/settings.json")" StopFailure
has "settings: other hooks stay" "$(cat "$H/.claude/settings.json")" other-app
osascript -l JavaScript hook/settings.js remove >/dev/null
ok "settings: back to the start after removal" "$(/usr/bin/python3 -c "import json;print(json.load(open('$H/.claude/settings.json'))==json.load(open('$H/first.json')))")" True
mv "$H/.claude/settings.json" "$H/dotfile.json"; ln -s "$H/dotfile.json" "$H/.claude/settings.json"
osascript -l JavaScript hook/settings.js add >/dev/null; osascript -l JavaScript hook/settings.js remove >/dev/null
ok "settings: a link to your dotfiles stays a link" "$([ -L "$H/.claude/settings.json" ] && echo yes)" yes
ok "settings: the copy is the file before Piaf" "$(grep -c piaf-hook.sh "$H/dotfile.json.before-piaf")" 0

ok "the bar never copies your text in place of sending it" "$(grep -c 'setString' Sources/Bar.swift)" 0
# the bar, with its code but without a window; the voice is a sound file, when this Mac can make one and has the engine of macOS 26
B="$H/bar"; mkdir "$B"; cp hook/settings.js hook/piaf-hook.sh "$B/"; rm -rf "$H/.claude/settings.json" "$H/.claude/sessions"/*; echo '{}' > "$H/.claude/settings.json"
say -o "$H/voice.aiff" "Fix the button of the login page, then look at the message that did not leave, and tell me what you changed in the project." 2>/dev/null || true
swiftc -swift-version 5 -parse-as-library $(ls Sources/*.swift | grep -v main.swift) tests/scenario.swift -o "$B/piaf-bar-test" && "$B/piaf-bar-test" $([ -s "$H/voice.aiff" ] && echo "$H/voice.aiff") || F=1
[ $F = 0 ] && echo "All good." ; exit $F
