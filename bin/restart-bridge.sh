#!/bin/bash
# Restart the bridge. For a person in Terminal, at the Mini or over Screen Sharing: it ends every live session, so Claude
# is blocked from running it. Mighty Workflow runs it when it is needed. Needed only after the login ran out, or to pick up a new Claude Code version sooner.
[ -t 0 ] || { echo "Run this yourself in Terminal; it ends every live session." >&2; exit 1; }
L=com.mighty.bridge; D="gui/$(id -u)"
printf 'This ends every live Claude session on this Mini. Go ahead? [y/N] '; read -r a; [ "$a" = y ] || [ "$a" = Y ] || exit 1
if launchctl print "$D/$L" >/dev/null 2>&1; then launchctl kickstart -k "$D/$L"; else launchctl bootstrap "$D" "$HOME/Library/LaunchAgents/$L.plist"; fi
sleep 5; "$HOME/system/bin/watchdog.sh"
