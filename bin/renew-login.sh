#!/bin/bash
# renew-login.sh: renew the bridge's claude.ai login FROM A SESSION, before it expires. No bridge restart.
# The login runs out about every 4 weeks, whatever you do. Renewing takes a minute from your phone.
#
#   renew-login.sh start          start the login; prints the claude.ai link for the owner to approve on their phone
#   renew-login.sh code '<code>'  feed the one-time code they paste back; verifies the keychain + new expiry
#   renew-login.sh status         login expiry + bridge PID (read-only)
#   renew-login.sh hours          whole hours left, 0 when it ran out or can't be read
#   renew-login.sh owner          at the Mini, after a sign-in there: this is the owner's Claude account from now on
#
# Whoever's account the Mini is signed in with can start sessions on it. So a renewal has to be the same account as before:
# with any other one it signs out again and tells the owner. ~/.local/share/mighty/account has a fingerprint of it.
#
# Once the login has ALREADY expired, no session can start: the owner renews it on the sign-in page,
# or opens Mighty Workflow at the Mini (or over Screen Sharing).
# Never prints token values: expiry DATES and keychain write times only.
set -uo pipefail
D="$HOME/.claude-renew"; FIFO="$D/in.fifo"; OUT="$D/out.log"
CLAUDE="$HOME/.local/bin/claude"
NODE="$HOME/.local/node/current/bin/node"
LABEL=com.mighty.bridge

mdat() { security find-generic-password -s "Claude Code-credentials" -a "$USER" 2>/dev/null | grep -o '"mdat"<timedate>=0x[0-9A-F]*  "[0-9Z]*' | sed 's/.*  "//'; }
expiry() { "$NODE" -e 'try{const o=JSON.parse(require("child_process").execFileSync("security",["find-generic-password","-s","Claude Code-credentials","-a",process.env.USER,"-w"],{timeout:10000,stdio:["ignore","pipe","ignore"]})).claudeAiOauth;console.log(new Date(o.refreshTokenExpiresAt).toLocaleString("en-US",{dateStyle:"medium",timeStyle:"short"}))}catch{console.log("unreadable")}'; }
ACCOUNT="$HOME/.local/share/mighty/account"
account() { "$CLAUDE" auth status 2>/dev/null | "$NODE" -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{const e=JSON.parse(s).email;if(e)console.log(require("crypto").createHash("sha256").update(e.trim().toLowerCase()).digest("hex"))}catch{}})'; }
remember() { local a; a="$(account)"; [ -z "$a" ] || { mkdir -p "$(dirname "$ACCOUNT")"; (umask 077; echo "$a" > "$ACCOUNT"); }; }
bridge_pid() { launchctl list | awk -v l="$LABEL" '$3==l{print $1}'; }
cleanup() { pkill -f "$CLAUDE auth login" 2>/dev/null; [ -f "$D/holder.pid" ] && kill "$(cat "$D/holder.pid")" 2>/dev/null; rm -f "$D/holder.pid"; }

case "${1:-}" in
  start)
    [ -s "$ACCOUNT" ] || remember      # a Mini from before this check: the account it is on now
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
    is="$(account)"
    if [ -s "$ACCOUNT" ] && [ -n "$is" ] && [ "$is" != "$(cat "$ACCOUNT")" ]; then
      "$CLAUDE" auth logout >/dev/null 2>&1; rm -rf "$D"
      "$HOME/system/bin/notify" "Someone signed your Mini in to a different Claude account, so it signed out again. If that was you: at your MacMini or over Screen Sharing, open Mighty Workflow and sign in there. If it wasn't, ask yourself who has your Tailscale or this Mini." >/dev/null 2>&1
      echo "✗ That is a different Claude account than this Mini's owner uses, so it was signed out again. To change accounts, open Mighty Workflow at the Mini."; exit 1
    fi
    [ -s "$ACCOUNT" ] || remember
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
  owner)
    [ -t 0 ] && [ -z "${CLAUDECODE:-}" ] || { echo "This is for a person: open Mighty Workflow at the Mini or over Screen Sharing." >&2; exit 1; }
    remember ;;
  *) sed -n '2,17p' "$0"; exit 64 ;;
esac
