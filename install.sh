#!/bin/sh
# Installs Piaf in ~/Applications and opens it now and at each login. No password, nothing outside your home folder.
#   curl -fsSL https://raw.githubusercontent.com/qmfire18-source/piaf/main/install.sh | sh     the last release
#   ./install.sh                                                                                  builds the code of this folder
set -e
main() {
  A="$HOME/Applications/Piaf.app"; L="$HOME/Library/LaunchAgents/app.piaf.bar.plist"; URL=https://github.com/qmfire18-source/piaf/releases/latest/download
  [ "$(uname)" = Darwin ] || { echo "Piaf is a Mac app."; exit 1; }
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || { echo "Piaf needs macOS 14 or later."; exit 1; }
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  case "$0" in
  *install.sh) D=$(cd "$(dirname "$0")" && pwd); sh "$D/build.sh" >/dev/null; mv "$D/build/Piaf.app" "$T/" ;;
  *)
    echo "Downloading Piaf…"; cd "$T"; curl -fsSLO "$URL/Piaf.zip"; curl -fsSLO "$URL/Piaf.zip.sha256"
    shasum -a 256 -c Piaf.zip.sha256 >/dev/null || { echo "The download is damaged: nothing was installed."; exit 1; }
    ditto -x -k Piaf.zip . ;;
  esac
  C=$(command -v claude || true); [ -x "$C" ] || C=""  # where your terminal finds Claude Code; Piaf also looks in the usual places
  mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"; launchctl bootout "gui/$(id -u)/app.piaf.bar" 2>/dev/null || true
  rm -rf "$A"; mv "$T/Piaf.app" "$A"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$A"
  cat > "$L" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>Label</key><string>app.piaf.bar</string><key>ProgramArguments</key><array><string>$A/Contents/MacOS/piaf</string></array>
<key>EnvironmentVariables</key><dict><key>PIAF_CLAUDE</key><string>$C</string></dict>
<key>RunAtLoad</key><true/><key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict><key>ProcessType</key><string>Interactive</string>
</dict></plist>
P
  for i in 1 2 3 4 5; do launchctl bootstrap "gui/$(id -u)" "$L" 2>/dev/null && break; [ $i = 5 ] && { echo "Piaf is installed, but macOS did not open it: open $A yourself."; exit 1; }; sleep 1; done
  echo "Piaf is here. Control-Option-C calls it from anywhere."
}
main
