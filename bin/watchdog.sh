#!/usr/bin/env bash
# Watches the bridge (the always-on `claude remote-control`). It only looks and tells; it never restarts anything.
# It also tells the owner when something changed what Claude may do here (setup-watch).
# The one thing it does: once Tailscale is on the Mini, it turns on the sign-in page (signin-page auto), so its alert can have the link.
#
#   ~/system/bin/watchdog.sh          check now, print
#   ~/system/bin/watchdog.sh --quiet  for launchd, every 5 minutes: silent unless something is wrong
#   WATCHDOG_DRY_RUN=1 ...            print the alerts instead of sending them
#
# launchd already restarts a bridge that dies. What it can't fix is a login that ran out, which happens about every
# 4 weeks. Restarting on a false alarm would end live sessions, so that is left to a person.
# An alert is sent once, repeated now and then while the problem lasts, and followed by one "Resolved".

set -uo pipefail
QUIET=0; [ "${1:-}" = "--quiet" ] && QUIET=1
DRY=${WATCHDOG_DRY_RUN:-0}
ST=${WATCHDOG_STATE_DIR:-$HOME/.claude/mighty-watchdog}
LOG=${WATCHDOG_LOG:-$HOME/Library/Logs/mighty-watchdog.log}
NODE="$HOME/.local/node/current/bin/node"
ERRLOG="$HOME/Library/Logs/mighty-bridge.err.log"
LABEL=com.mighty.bridge
EXPIRY_WARN_DAYS=3
OPEN="At your MacMini or over Screen Sharing: press Command and Space, type Mighty Workflow, and press Return. It fixes this with you."
FIX="$OPEN"
RENEW="Renew from any session: say \"renew the login\". Claude runs ~/system/bin/renew-login.sh, you approve the link on your phone and paste the code back. No restart needed."
page="$(cat "$HOME/system/signin-url" 2>/dev/null || true)"
[ -z "$page" ] || FIX="Renew your sign-in on your phone: $page
If Claude isn't back 5 minutes later: $OPEN"
mkdir -p "$ST"
now=$(date +%s)

# Each active alert: key, repeat-seconds, subject, body, joined by US (\x1f); bodies span lines.
alerts=(); infos=()
say() { [ $QUIET = 1 ] || echo "$1"; }
US=$'\x1f'
alert() { alerts+=("$1$US$2$US$3$US$4"); }
split() { key=${1%%"$US"*}; local r=${1#*"$US"}; rep=${r%%"$US"*}; r=${r#*"$US"}; subj=${r%%"$US"*}; body=${r#*"$US"}; }

# ── 1. Is the bridge loaded and running? ─────────────────────────────────────
line=$(launchctl list 2>/dev/null | awk -v l="$LABEL" '$3==l {print $1" "$2}')
if [ -z "$line" ]; then
  alert not-loaded 3600 "Bridge NOT LOADED" "launchd does not know about the bridge. No sessions can start.
$OPEN"
else
  pid=${line%% *}; status=${line##* }
  if [ "$pid" = "-" ]; then
    alert not-running 3600 "Bridge DOWN (exit $status)" "The bridge is loaded but not running (last exit $status). Usually a dead login; check: tail $ERRLOG
$FIX"
    echo 0 > "$ST/young_streak"
  else
    et=$(ps -o etime= -p "$pid" 2>/dev/null | tr -d ' ')
    secs=$(printf '%s' "$et" | awk -F'[-:]' '{ if (NF==4) print $1*86400+$2*3600+$3*60+$4; else if (NF==3) print $1*3600+$2*60+$3; else if (NF==2) print $1*60+$2; else print 999999 }')
    streak=$(cat "$ST/young_streak" 2>/dev/null || echo 0)
    if [ "${secs:-999999}" -lt 300 ]; then streak=$((streak+1)); else streak=0; fi
    echo $streak > "$ST/young_streak"
    # One restart is normal (a kickstart, an update). Up <5 min on two checks in a row = a loop.
    [ $streak -ge 2 ] && alert restart-loop 3600 "Bridge RESTART LOOP" "The bridge keeps restarting (up only $et on consecutive checks). Check: tail $ERRLOG
$FIX"
    say "  bridge: running (pid $pid, up $et)"
  fi
fi

# ── 2. New auth errors since the last check? ─────────────────────────────────
last=$(cat "$ST/last_check" 2>/dev/null || echo "$now")   # first run: baseline, don't replay history
size=$(stat -f %z "$ERRLOG" 2>/dev/null || echo 0)
prev=$(cat "$ST/errlog_size" 2>/dev/null || echo "$size")
[ "$size" -lt "$prev" ] && prev=0          # log was rotated/truncated
newerr=$(tail -c +"$((prev+1))" "$ERRLOG" 2>/dev/null | sed $'s/\x1b\\[[0-9;]*[A-Za-z]//g' | tr '\r' '\n')
echo "$size" > "$ST/errlog_size"
nauth=$(printf '%s' "$newerr" | grep -c 'must be logged in' || true)
nconn=$(printf '%s' "$newerr" | grep -cE 'ECONNREFUSED|ETIMEDOUT|ENOTFOUND' || true)

# Session transcripts: real API-error records only. The unescaped `"text":"…` shape can't match
# these phrases merely quoted inside a conversation (those are JSON-escaped).
touch -t "$(date -r "$last" +%Y%m%d%H%M.%S)" "$ST/.since"
nsess=$(find "$HOME/.claude/projects" -name '*.jsonl' -newer "$ST/.since" -print0 2>/dev/null \
  | xargs -0 grep -hE '"isApiErrorMessage":true' 2>/dev/null \
  | grep -E '"text":"(Failed to authenticate|Not logged in|Login expired)' \
  | sed -nE 's/.*"timestamp":"([^"]+)".*/\1/p' \
  | awk -v s="$(date -u -r "$last" +%Y-%m-%dT%H:%M:%S)" '$0 > s' | wc -l | tr -d ' ')
# ^ count only records stamped AFTER the last check: a transcript that is merely touched again
#   (an old session reopened) still holds its old errors, and those must not re-alert.
echo "$now" > "$ST/last_check"

if [ "${nauth:-0}" -gt 0 ] || [ "${nsess:-0}" -gt 0 ]; then
  alert auth-error 3600 "Bridge LOGIN FAILED" "Since the last check: ${nauth:-0} bridge start(s) refused (\"must be logged in\") and ${nsess:-0} session(s) failed to authenticate. The claude.ai login has expired or been revoked; sessions cannot start until it is renewed.
$FIX"
fi
[ "${nconn:-0}" -ge 20 ] && infos+=("$nconn connection errors in the last check window. Flaky uplink.")

# ── 3. When does the login expire?  (reads DATES only, never token values) ───
exp_ms=$("$NODE" -e '
  try {
    const raw = require("child_process").execFileSync("security",
      ["find-generic-password","-s","Claude Code-credentials","-a",process.env.USER,"-w"], {timeout:10000, stdio:["ignore","pipe","ignore"]});
    const o = JSON.parse(raw).claudeAiOauth || {};
    console.log(o.refreshTokenExpiresAt || "NONE");
  } catch { console.log("ERR"); }' 2>/dev/null)
case "$exp_ms" in
  ERR|NONE|"")
    alert keychain 21600 "Can't read bridge login" "The watchdog could not read the login's expiry from the keychain (result: ${exp_ms:-empty}). Locked keychain or missing login? See ~/system/CLAUDE.md." ;;
  *)
    exp_s=$((exp_ms/1000)); left=$(( (exp_s-now) / 3600 ))
    when=$(date -r "$exp_s" '+%a %b %-d, %-I:%M %p')
    if [ $exp_s -le $now ]; then
      alert login-expiry 72000 "Bridge login EXPIRED" "The claude.ai login expired $when. Sessions will fail as their access tokens run out.
$FIX"
    elif [ $left -le $((EXPIRY_WARN_DAYS*24)) ] && [ -n "$page" ]; then
      alert login-expiry 72000 "Your Claude sign-in runs out $when" "Renew it on your phone: $page
1. Tap Renew, then Open Claude, and approve.
2. Copy the code Claude shows you, go back to the page, paste it and tap Finish.
The page needs Tailscale on. If the sign-in runs out first, your Claude sessions stop."
    elif [ $left -le $((EXPIRY_WARN_DAYS*24)) ]; then
      alert login-expiry 72000 "Bridge login expires in ${left}h" "The claude.ai login the bridge uses expires $when. Renew before then, or every session stops.
$RENEW
If it lapses first: $FIX"
    fi
    say "  login expires: $when (${left}h)" ;;
esac

# ── 4. Is the backup still getting through? ──────────────────────────────────
B="$HOME/.mighty-backup/.git"
if [ -d "$B" ] && [ -z "$(find "$B" -maxdepth 1 -name last-ok -mmin -1440 2>/dev/null)" ] && [ -n "$(find "$B/config" -mmin +1440 2>/dev/null)" ]; then
  alert backup 86400 "Backup hasn't worked for a day" "The hourly copy of this Mini's setup is not reaching GitHub. Ask any session: \"why is the backup failing?\" It runs ~/system/bin/backup.sh, which says what is wrong."
fi

# ── 5. Version drift (info only, no alert) ────────────────────────────────
installed_v=$(basename "$(readlink "$HOME/.local/bin/claude" 2>/dev/null)")
for v in $(ps -eo comm 2>/dev/null | grep -oE 'versions/[0-9]+\.[0-9]+\.[0-9]+' | sed 's|versions/||' | sort -u); do
  [ "$v" = "$installed_v" ] || infos+=("sessions are executing $v but $installed_v is installed; restart the bridge when convenient to pick it up.")
done

# ── Notify: new / repeat / resolved ──────────────────────────────────────────
send() {  # subject body
  if [ "$DRY" = 1 ]; then printf '\n--- DRY RUN alert ---\nSubject: [Mini] %s\n%s\n' "$1" "$2"; return 0; fi
  "$HOME/system/bin/notify" "*$1*"$'\n'"$2" >/dev/null 2>>"$LOG"
}
active_keys=" "
for a in "${alerts[@]:-}"; do
  [ -z "$a" ] && continue
  split "$a"
  active_keys+="$key "
  sent=$(cat "$ST/sent_$key" 2>/dev/null || echo 0)
  if [ $((now - sent)) -ge "$rep" ]; then
    send "$subj" "$body" && echo "$now" > "$ST/sent_$key"
  fi
done
for f in "$ST"/sent_*; do
  [ -e "$f" ] || continue
  key=${f##*/sent_}
  case "$active_keys" in *" $key "*) continue ;; esac
  send "Resolved: $key" "The \"$key\" condition on the Mini's bridge has cleared." && rm -f "$f"
done

# ── Did something change what Claude may do here, or start running by itself? Told once, then it counts as known.
changed="$("$HOME/system/bin/setup-watch" check 2>>"$LOG")"
if [ -n "$changed" ]; then
  infos+=("setup changed: $(printf '%s' "$changed" | tr '\n' ' ')")
  send "Something changed in your Mini's setup" "$changed
If you or Claude did this on purpose, there's nothing to do. If you don't know what it is, ask Claude: \"what changed in my setup?\"" && [ "$DRY" != 1 ] && "$HOME/system/bin/setup-watch" accept
fi

if [ $QUIET = 1 ] && [ "$DRY" != 1 ] && [ -z "$page" ]; then "$HOME/system/bin/signin-page" auto >/dev/null 2>>"$LOG"; fi

# ── Log + exit ───────────────────────────────────────────────────────────────
{
  echo "=== $(date '+%Y-%m-%d %H:%M:%S') ==="
  for a in "${alerts[@]:-}"; do [ -n "$a" ] && { split "$a"; echo "ALERT $subj"; }; done
  for i in "${infos[@]:-}"; do [ -n "$i" ] && echo "info  $i"; done
  [ ${#alerts[@]} -eq 0 ] && [ ${#infos[@]} -eq 0 ] && echo "ok"
} >> "$LOG"
printf '%s\n' "${#alerts[@]} ${#infos[@]} $now" > "$ST/summary"

for i in "${infos[@]:-}"; do [ -n "$i" ] && say "  NOTE: $i"; done
if [ ${#alerts[@]} -gt 0 ]; then
  for a in "${alerts[@]}"; do split "$a"; say "  ⚠ ALERT: $subj"; done
  exit 2
fi
say "  no alerts."
exit 0
