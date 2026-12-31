#!/bin/bash
# renew-login.sh: renew the bridge's claude.ai login FROM A SESSION, before it expires. No bridge restart.
# The login runs out about every 4 weeks, whatever you do. Renewing takes a minute from your phone.
#
#   renew-login.sh start          start the login; prints the claude.ai link for the owner to approve on their phone
#   renew-login.sh code '<code>'  feed the one-time code they paste back; verifies the keychain + new expiry
#   renew-login.sh status         login expiry + bridge PID (read-only)
#   renew-login.sh hours          whole hours left, 0 when it ran out or can't be read
#
# Once the login has ALREADY expired, no session can start: the owner renews it on the sign-in page,
# or opens Mighty MacMini at the Mini (or over Screen Sharing).
# Never prints token values: expiry DATES and keychain write times only.
set -uo pipefail
D="$HOME/.claude-renew"; FIFO="$D/in.fifo"; OUT="$D/out.log"
CLAUDE="$HOME/.local/bin/claude"
NODE="$HOME/.local/node/current/bin/node"
LABEL=com.mighty.bridge

mdat() { security find-generic-password -s "Claude Code-credentials" -a "$USER" 2>/dev/null | grep -o '"mdat"<timedate>=0x[0-9A-F]*  "[0-9Z]*' | sed 's/.*  "//'; }
expiry() { "$NODE" -e 'try{const o=JSON.parse(require("child_process").execFileSync("security",["find-generic-password","-s","Claude Code-credentials","-a",process.env.USER,"-w"],{timeout:10000,stdio:["ignore","pipe","ignore"]})).claudeAiOauth;console.log(new Date(o.refreshTokenExpiresAt).toLocaleString("en-US",{dateStyle:"medium",timeStyle:"short"}))}catch{console.log("unreadable")}'; }
bridge_pid() { launchctl list | awk -v l="$LABEL" '$3==l{print $1}'; }
cleanup() { pkill -f "$CLAUDE auth login" 2>/dev/null; [ -f "$D/holder.pid" ] && kill "$(cat "$D/holder.pid")" 2>/dev/null; rm -f "$D/holder.pid"; }

case "${1:-}" in
  start)
    cleanup; mkdir -p "$D"; chmod 700 "$D"; rm -f "$FIFO" "$OUT"; mkfifo "$FIFO"
    mdat > "$D/before-mdat"; expiry > "$D/before-expiry"
    sleep 1800 > "$FIFO" & echo $! > "$D/holder.pid"          # keeps the code channel open for 30 min
    # Must NOT run under `script` (exits silently). BROWSER=true stops it opening a browser on the Mini.
    BROWSER=/usr/bin/true nohup "$CLAUDE" auth login --claudeai < "$FIFO" > "$OUT" 2>&1 &
    for _ in 1 2 3 4 5 6 7 8 9 10; do sleep 1; grep -q 'oauth/authorize' "$OUT" 2>/dev/null && break; done
    url=$(sed $'s/\x1b\\[[0-9;?]*[A-Za-z]//g' "$OUT" | tr '\r' '\n' | grep -o 'https://claude.ai/oauth/authorize?[^ ]*' | head -1)
    [ -n "$url" ] || { echo "✗ no sign-in link appeared; see $OUT"; cleanup; exit 1; }
    echo "Current login expires: $(cat "$D/before-expiry")"
    echo "Approve on phone, then paste the code back: $url"
    ;;
  code)
    [ -p "$FIFO" ] && pgrep -f "$CLAUDE auth login" >/dev/null || { echo "✗ no login waiting: run: renew-login.sh start"; exit 1; }
    [ -n "${2:-}" ] || { echo "usage: renew-login.sh code '<code>'"; exit 64; }
    printf '%s\n' "$2" > "$FIFO"
    for _ in $(seq 1 15); do sleep 2; grep -q -i 'successful\|error\|invalid' "$OUT" && break; done
    result=$(sed $'s/\x1b\\[[0-9;?]*[A-Za-z]//g' "$OUT" | tr '\r' '\n' | grep -i 'successful\|error\|invalid' | tail -1)
    cleanup
    after=$(mdat)
    if ! echo "$result" | grep -qi successful || [ "$after" = "$(cat "$D/before-mdat")" ]; then
      echo "✗ Login did not complete (${result:-no result}). Keychain unchanged; bridge untouched. Start again."; exit 1
    fi
    [ -f "$HOME/.claude/.credentials.json" ] && echo "⚠ stray ~/.claude/.credentials.json present (fallback file); the bridge ignores it"
    echo "✓ Renewed. Login expires: $(expiry) (was $(cat "$D/before-expiry")). Bridge PID $(bridge_pid), not restarted."
    rm -rf "$D"
    ;;
  status)
    echo "login expires: $(expiry)"; echo "bridge pid:    $(bridge_pid)"
    ;;
  hours)
    "$NODE" -e 'try{const o=JSON.parse(require("child_process").execFileSync("security",["find-generic-password","-s","Claude Code-credentials","-a",process.env.USER,"-w"],{timeout:10000,stdio:["ignore","pipe","ignore"]})).claudeAiOauth;console.log(Math.max(0,Math.floor((o.refreshTokenExpiresAt-Date.now())/36e5))||0)}catch{console.log(0)}'
    ;;
  *) sed -n '2,13p' "$0"; exit 64 ;;
esac
