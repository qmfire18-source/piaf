#!/bin/sh
# Removes Piaf, its hooks and its messages.
#   curl -fsSL https://raw.githubusercontent.com/qmfire18-source/piaf/main/uninstall.sh | sh
A="$HOME/Applications/Piaf.app"; S="$HOME/Library/Application Support/Piaf"; launchctl bootout "gui/$(id -u)/app.piaf.bar" 2>/dev/null
if grep -q piaf-hook.sh "$HOME/.claude/settings.json" 2>/dev/null; then
  for J in "$S/settings.js" "$A/Contents/Resources/settings.js"; do [ -f "$J" ] && osascript -l JavaScript "$J" remove >/dev/null && break; done
  grep -q piaf-hook.sh "$HOME/.claude/settings.json" && { echo "The Piaf hooks are still in ~/.claude/settings.json: remove the three « piaf-hook.sh » entries, then run this again."; exit 1; }
fi
rm -rf "$A" "$S" "$HOME/Library/LaunchAgents/app.piaf.bar.plist"; defaults delete app.piaf.bar 2>/dev/null; echo "Piaf has flown away."
