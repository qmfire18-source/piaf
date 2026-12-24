#!/bin/sh
# Removes Piaf, its hooks and its messages.
#   curl -fsSL https://raw.githubusercontent.com/qmfire18-source/piaf/main/uninstall.sh | sh
A="$HOME/Applications/Piaf.app"; launchctl bootout "gui/$(id -u)/app.piaf.bar" 2>/dev/null
grep -q piaf-hook.sh "$HOME/.claude/settings.json" 2>/dev/null && osascript -l JavaScript "$A/Contents/Resources/settings.js" remove >/dev/null
rm -rf "$A" "$HOME/Library/Application Support/Piaf" "$HOME/Library/LaunchAgents/app.piaf.bar.plist"; defaults delete app.piaf.bar 2>/dev/null; echo "Piaf has flown away."
