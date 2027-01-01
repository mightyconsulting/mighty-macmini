#!/bin/bash
# Mighty Workflow for Claude: makes this Mac mini the place where Claude lives and works. Run it at the Mini, in Terminal, as yourself:
#
#   ./setup.sh           asks if you want the full setup or just the basics, then does it. Safe to run again: each step looks first
#   ./setup.sh basic     just the basics: the Mini stays awake, and the bridge to Claude always runs. No rules, guards, backup or GitHub
#   ./setup.sh full      the full setup, also later, on top of the basics
#   ./setup.sh here      what has to be done at the Mini: 1Password, Screen Sharing, Tailscale. Part of the full setup; skips what is done
#   ./setup.sh check     test that it all works
#   ./setup.sh files     only the scripts, guards, rules and settings
#   ./setup.sh update    what ~/system/bin/mighty-update runs after it has fetched a new version. Use that one: it can go back
#   ./setup.sh remove    stop the bridge and the background jobs, and put your old Claude settings back
#
# Everything goes in your home folder: tools in ~/.local, the Mini's own things in ~/system, your projects in ~/code.
# No Homebrew. The one step that asks for your Mac password is the power settings.
set -euo pipefail
NODE_VERSION=24.22.1 GH_VERSION=2.108.0 OP_VERSION=2.44.0      # with a new version, also its SHA-256, from the makers' own list
NODE_SHA=89c682593d76cd44233fa53b1563264e7de9cbb189cad169135c5b4fadfbc0a7 GH_SHA=1d64e18a3b08c9c22109179b4c7e71efee59851afdcf36a67f0dbedbb77dc509 OP_SHA=b15f25d35c8738532ea9e3cc3fbdc53d69540e4bd7b54d2074fd561451a25f59
HERE="$(cd "$(dirname "$0")" && pwd)"; BIN="$HOME/.local/bin"; AGENTS="$HOME/Library/LaunchAgents"; DOMAIN="gui/$(id -u)"; BRIDGE=com.mighty.bridge
APP="$HOME/Applications/Claude Bridge.app/Contents/MacOS/claude-bridge"
BASIC_JOBS="com.mighty.watchdog com.mighty.log-rotate com.mighty.update-check"; JOBS="$BASIC_JOBS com.mighty.backup com.mighty.worktree-sweeper"; CHOICE="$HOME/system/setup-choice"
export PATH="$BIN:$PATH"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
stop() { printf '\nStopped: %s\n' "$*" >&2; exit 1; }

before() {
  say "Is this Mac ready?"
  [ "$(uname -s)-$(uname -m)" = Darwin-arm64 ] || stop "this needs a Mac with Apple silicon (M1 or newer)."
  [ "$(id -u)" != 0 ] || stop "run it as yourself, without sudo."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || stop "this needs macOS 15 or newer. Update in System Settings, General, Software Update."
  [ -z "${SSH_CONNECTION:-}" ] || stop "run it at the Mini or over Screen Sharing. Over SSH, macOS won't let Claude save its sign-in."
  xcode-select -p >/dev/null 2>&1 || stop "Apple's command line tools are missing. Run: xcode-select --install"
  local other; other="$(grep -ls 'remote-control' "$AGENTS"/*.plist 2>/dev/null | grep -v "/$BRIDGE.plist" || true)"
  [ -z "$other" ] || stop "this Mac already runs a Claude bridge of its own: $other"
  [ "$(($(sysctl -n hw.memsize) / 1073741824))" -ge 16 ] || echo "This Mac has less than 16 GB of memory. It will work, but not with many sessions at once."
  [ "$(fdesetup status 2>/dev/null | head -1)" = "FileVault is Off." ] || echo "FileVault is on, so after a power cut the Mini waits for someone to type the password before Claude comes back. See the README."
  echo "Yes."
}

agree() {      # before anything on this Mac changes. Asked once, and again only if the disclaimer changes
  local f="$HOME/system/disclaimer-accepted.md" a=""; if cmp -s "$HERE/DISCLAIMER.md" "$f"; then return 0; fi
  if [ "${1:-}" = update ] && [ -f "$f" ] && [ -n "${MIGHTY_AGREED:-}" ]; then      # a changed one, which Claude showed them in a session (mighty-update terms). The first one is always accepted here, by a person
    cp "$HERE/DISCLAIMER.md" "$f"; echo "$(date '+%Y-%m-%d %H:%M:%S %Z') answered \"$MIGHTY_AGREED\" in a Claude session" >> "$HOME/system/disclaimer-accepted.log"; return 0; fi
  say "Before you start, read this"; echo "Mighty MacMini is the old name of Mighty Workflow for Claude."; echo
  local w; w="$(tput cols 2>/dev/null || echo 80)"; [ "$w" -le 100 ] || w=100      # each paragraph as one line, then broken at the window's width
  sed -E 's/^#+ //; s/\*\*//g; s/\[([^]]*)\]\([^)]*\)/\1/g' "$HERE/DISCLAIMER.md" | awk '/^$/ {if (p) print p; p=""; print; next} /^(- |[0-9]+\. )/ {if (p) print p; p=$0; next} {sub(/^ +/, ""); p = p ? p " " $0 : $0} END {if (p) print p}' | fold -s -w "$w"
  printf '\n\033[1mThat is the whole disclaimer. Scroll up and read it.\nIf you accept all of it, including that we are not\nliable even if we were negligent, type: I agree\033[0m\n> '; read -r a || true
  [ "$(printf '%s' "$a" | tr '[:upper:]' '[:lower:]')" = "i agree" ] || stop "nothing was changed."
  mkdir -p "$HOME/system"; cp "$HERE/DISCLAIMER.md" "$f"; echo "$(date '+%Y-%m-%d %H:%M:%S %Z') typed \"$a\"" >> "$HOME/system/disclaimer-accepted.log"
}

basic() { [ "$(cat "$CHOICE" 2>/dev/null)" = basic ]; }
choose() {      # asked once. Mini setups from before this question have the full one
  if [ -n "${1:-}" ]; then
    if [ "$1" = basic ] && [ -f "$HOME/system/hooks/secret-guard.sh" ]; then stop "the full setup is already here. Ask Claude to take out the parts you don't want."; fi
    echo "$1" > "$CHOICE"; return; fi
  [ ! -f "$CHOICE" ] || return 0
  local a=""; if [ ! -f "$HOME/system/hooks/secret-guard.sh" ]; then
    say "How do you want to set it up?"
    printf '  1  The full setup (recommended). What we use to run our own company: private backups on GitHub,\n     a password manager, alerts, and rules and guards for Claude.\n  2  Just the basics. Your MacMini stays awake and Claude is always available. Set up the rest your own way.\n\nType 1 or 2, then press Return [1]: '; read -r a || true; echo; fi
  case "$a" in ""|1) echo full > "$CHOICE" ;; 2) echo basic > "$CHOICE" ;; *) stop "type 1 or 2. Run it again." ;; esac
}

older() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$1" ]; }      # is $1 an older version than $2? empty counts

get() {      # url, file, SHA-256: exactly the file we tested, or nothing
  curl -fsSL "$1" -o "$2"; echo "$3  $2" | shasum -a 256 -c - >/dev/null 2>&1 || stop "the download from $(echo "$1" | cut -d/ -f3) is not the file we tested, so it was not installed. Try again later."
}

tools() {
  if basic; then say "Tools: Node, Claude Code"; else say "Tools: Node, GitHub, 1Password, Claude Code"; fi
  mkdir -p "$BIN" "$HOME/.local/node"
  grep -qs 'HOME/.local/bin' "$HOME/.zprofile" || printf '\n# Mighty Workflow\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$HOME/.zprofile"
  local nd="$HOME/.local/node/node-v$NODE_VERSION-darwin-arm64"
  if [ ! -x "$nd/bin/node" ]; then get "https://nodejs.org/dist/v$NODE_VERSION/node-v$NODE_VERSION-darwin-arm64.tar.gz" "$TMP/node.tgz" "$NODE_SHA"; tar -xzf "$TMP/node.tgz" -C "$HOME/.local/node"; fi
  ln -sfn "$nd" "$HOME/.local/node/current"; for b in node npm npx; do ln -sfn "$HOME/.local/node/current/bin/$b" "$BIN/$b"; done
  if ! basic; then
  if older "$("$BIN/gh" --version 2>/dev/null | sed -n '1s/^gh version \([0-9.]*\).*/\1/p')" "$GH_VERSION"; then get "https://github.com/cli/cli/releases/download/v$GH_VERSION/gh_${GH_VERSION}_macOS_arm64.zip" "$TMP/gh.zip" "$GH_SHA"; unzip -q "$TMP/gh.zip" -d "$TMP/gh"; install -m 755 "$TMP/gh/gh_${GH_VERSION}_macOS_arm64/bin/gh" "$BIN/gh"; fi
  if older "$("$BIN/op" --version 2>/dev/null || true)" "$OP_VERSION"; then get "https://cache.agilebits.com/dist/1P/op2/pkg/v$OP_VERSION/op_darwin_arm64_v$OP_VERSION.zip" "$TMP/op.zip" "$OP_SHA"; unzip -q "$TMP/op.zip" -d "$TMP/op"; install -m 755 "$TMP/op/op" "$BIN/op"; fi
  fi
  if [ ! -x "$BIN/claude" ]; then curl -fsSL https://claude.ai/install.sh | bash
    codesign --verify --strict -R '=anchor apple generic and certificate leaf[subject.OU] = "Q6L2SF6YDW"' "$(readlink -f "$BIN/claude")" 2>/dev/null || stop "the Claude Code that was installed isn't signed by Anthropic. Don't use it: delete $BIN/claude and run this again."; fi
  # npm waits 3 days before it takes a brand new version of a package: bad ones are usually found and pulled within hours
  [ "$("$BIN/npm" config get min-release-age 2>/dev/null)" != null ] || (umask 077; printf '\nmin-release-age=3\n' >> "$HOME/.npmrc")
  basic || echo "$(gh --version | head -1), 1Password CLI $(op --version)"
  echo "node $(node -v), claude $(claude --version)"
}

power() {
  say "Power: never sleep, start again after a power cut"
  if pmset -g | grep -qE '^ *sleep +0' && pmset -g | grep -qE '^ *autorestart +1'; then echo "Already set."; return; fi
  echo "macOS asks for your password to change these."; sudo pmset -a sleep 0 disksleep 0 autorestart 1 womp 1
}

signin() {
  if basic; then say "Sign in to Claude"; else say "Sign in to Claude and GitHub"; fi
  if claude auth status 2>&1 | grep -q '"loggedIn": true'; then echo "Claude: already signed in."; else claude auth login; fi
  if [ -t 0 ] && [ -z "${CLAUDECODE:-}" ] && [ ! -s "$HOME/.local/share/mighty/account" ]; then "$HERE/bin/renew-login.sh" owner || true; fi      # whose Mini this is: a later renewal has to be the same account
  if basic; then return; fi
  gh auth setup-git --force --hostname github.com      # before the sign-in, or gh asks about it: its sign-ins get renewed, and git has to get them from gh
  if gh auth status >/dev/null 2>&1; then echo "GitHub: already signed in."; else gh auth login --web --hostname github.com --git-protocol https; fi
  if [ -z "$(git config --global user.email || true)" ]; then      # GitHub's private address, so your own isn't in every commit
    git config --global user.email "$(gh api user --jq '"\(.id)+\(.login)@users.noreply.github.com"')"; git config --global user.name "$(gh api user --jq '.name // .login')"
  fi
}

files() {
  local new=""; [ -d "$HOME/code" ] || new=1
  mkdir -p "$HOME/system/bin" "$HOME/code" "$HOME/Library/Logs"; chmod 700 "$HOME/system"; [ -z "$new" ] || chmod 700 "$HOME/code"      # other accounts on this Mac have no business here
  if basic; then
    say "The bridge's own scripts"
    for b in watchdog.sh log-rotate.sh renew-login.sh restart-bridge.sh notify alerts-set on-screen mighty-update bridge-app bridge-app.swift signin-page signin-page.mjs at-the-mini setup-watch; do install -m 755 "$HERE/bin/$b" "$HOME/system/bin/"; done
    notify_conf; /usr/bin/python3 "$HERE/templates/config.py" basic; helper; about; return
  fi
  say "Rules, guards and settings"
  mkdir -p "$HOME/system/hooks"
  install -m 755 "$HERE"/bin/* "$HOME/system/bin/"; install -m 755 "$HERE"/hooks/* "$HOME/system/hooks/"
  local k to last; for k in "$HERE"/skills/*/; do k="$(basename "$k")"; to="$HOME/.claude/skills/$k"; last="$HOME/system/.templates/skills/$k"      # one the owner changed stays
    if [ -e "$to" ] && ! diff -rq "$to" "$last" >/dev/null 2>&1 && ! diff -rq "$to" "$HERE/skills/$k" >/dev/null; then continue; fi
    rm -rf "$to" "$last"; mkdir -p "$(dirname "$to")" "$(dirname "$last")"; cp -R "$HERE/skills/$k" "$to"; cp -R "$HERE/skills/$k" "$last"; done
  local rc; for rc in "$HOME/.zprofile" "$HOME/.zshrc"; do      # Claude Code copies shell functions into its sessions only if ~/.zshrc exists
    grep -qs 'op-shell.zsh' "$rc" || printf '\n[ -f "$HOME/system/bin/op-shell.zsh" ] && source "$HOME/system/bin/op-shell.zsh"\n' >> "$rc"; done
  notify_conf
  /usr/bin/python3 "$HERE/templates/config.py"
  helper; about
}
helper() {      # Mighty Workflow: an app that opens at-the-mini in Terminal, for what needs a person here. Nobody has to type a command
  local a="$HOME/Applications/Mighty Workflow.app"; [ ! -d "$a" ] || return 0; mkdir -p "$HOME/Applications"
  osacompile -o "$a" -e 'do shell script "exec \"$HOME/system/bin/on-screen\" \"$HOME/system/bin/at-the-mini\""' && echo "made ~/Applications/Mighty Workflow.app" || echo "Couldn't make the Mighty Workflow app. Everything else works the same."
}
about() {      # for mighty-update: which version is here, where it came from, and the key new ones have to be signed with
  local s="$HOME/.local/share/mighty"; mkdir -p "$s"
  echo "$HERE" > "$s/repo"; cp "$HERE/templates/signers" "$s/signers"; cp "$HERE/VERSION" "$s/version"
}
known() { "$HOME/system/bin/setup-watch" accept || true; }      # what setup.sh just changed is no news
notify_conf() { [ -f "$HOME/system/notify.conf" ] || printf '# Alerts to the ntfy app on your phone. For Slack or email run ~/system/bin/alerts-set. With none, they show on the Mini.\n#NTFY_TOPIC=\n' > "$HOME/system/notify.conf"; chmod 600 "$HOME/system/notify.conf"; }      # the topic works like a password

plist() {  # label, schedule XML, log name, then the command
  local label="$1" when="$2" log="$3" args=""; shift 3; for a in "$@"; do args+="<string>$a</string>"; done
  cat > "$TMP/$label.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
	<key>Label</key><string>$label</string>
	<key>EnvironmentVariables</key><dict><key>PATH</key><string>$BIN:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
	<key>ProgramArguments</key><array>$args</array>
	$when
	<key>WorkingDirectory</key><string>$HOME/code</string>
	<key>StandardOutPath</key><string>$HOME/Library/Logs/$log.out.log</string>
	<key>StandardErrorPath</key><string>$HOME/Library/Logs/$log.err.log</string>
</dict></plist>
EOF
  plutil -lint -s "$TMP/$label.plist"; mkdir -p "$AGENTS"
}

app() {      # Claude Bridge: the small app the bridge starts from, so macOS permissions stay when Claude updates
  say "Claude Bridge: keeps macOS permissions when Claude updates"
  "$HOME/system/bin/bridge-app" build || echo "Not made, so the bridge starts Claude directly. Everything else works the same."
}
access() {      # before the bridge starts, because macOS only looks at this when a program starts
  running && return 0; [ -x "$APP" ] && [ -t 0 ] || return 0
  say "What Claude can reach (you can skip these)"; "$HOME/system/bin/bridge-app" access || true
}
running() { launchctl print "$DOMAIN/$BRIDGE" >/dev/null 2>&1; }
from_app() { grep -qsF "<string>$APP</string>" "$AGENTS/$BRIDGE.plist"; }
same_plist() { /usr/bin/python3 -c 'import plistlib,sys;a,b=[plistlib.load(open(p,"rb")) for p in sys.argv[1:]];sys.exit(a!=b)' "$1" "$2" 2>/dev/null; }

bridge() {
  say "The bridge: how your phone and laptop reach Claude here"
  local when='<key>KeepAlive</key><true/><key>RunAtLoad</key><true/><key>ProcessType</key><string>Standard</string>'
  if [ -x "$APP" ] && { from_app || ! running; }; then plist "$BRIDGE" "$when<key>AssociatedBundleIdentifiers</key><string>com.mighty.claude-bridge</string>" mighty-bridge "$APP"
  else plist "$BRIDGE" "$when" mighty-bridge /bin/sh -c "echo y | exec '$BIN/claude' remote-control --name mighty --spawn same-dir --capacity 16"; fi
  if running; then      # reloading it would end every live session
    if same_plist "$TMP/$BRIDGE.plist" "$AGENTS/$BRIDGE.plist"; then echo "Already running."; else echo "Already running, with older settings. To take the new ones: ./setup.sh remove, then ./setup.sh"; fi; return
  fi
  install -m 644 "$TMP/$BRIDGE.plist" "$AGENTS/"; launchctl bootstrap "$DOMAIN" "$AGENTS/$BRIDGE.plist"; echo "Started. It starts with the Mac, and again if it ever dies."
}

jobs() {
  local list="$JOBS"; if basic; then list="$BASIC_JOBS"; say "Background jobs"; else say "Backup and background jobs"; fi
  if ! basic && [ ! -d "$HOME/.mighty-backup/.git" ]; then
    local me; me="$(gh api user --jq .login)"
    gh repo view "$me/mighty-backup" >/dev/null 2>&1 || gh repo create mighty-backup --private --description "Hourly copy of my Mac mini's Claude setup" >/dev/null
    [ "$(gh repo view "$me/mighty-backup" --json visibility --jq .visibility)" = PRIVATE ] || stop "github.com/$me/mighty-backup is not private. Make it private, then run this again."
    git clone -q "https://github.com/$me/mighty-backup.git" "$HOME/.mighty-backup" 2>/dev/null
  fi
  [ ! -d "$HOME/.mighty-backup" ] || chmod 700 "$HOME/.mighty-backup"
  plist com.mighty.watchdog '<key>StartInterval</key><integer>300</integer>' mighty-watchdog.job /bin/bash "$HOME/system/bin/watchdog.sh" --quiet
  plist com.mighty.log-rotate '<key>StartInterval</key><integer>3600</integer>' mighty-log-rotate.job /bin/bash "$HOME/system/bin/log-rotate.sh"
  plist com.mighty.backup '<key>StartInterval</key><integer>3600</integer><key>RunAtLoad</key><true/>' mighty-backup.job /bin/bash "$HOME/system/bin/backup.sh"
  plist com.mighty.worktree-sweeper '<key>StartCalendarInterval</key><dict><key>Hour</key><integer>3</integer><key>Minute</key><integer>17</integer></dict>' mighty-worktree-sweeper.job /bin/bash "$HOME/system/bin/worktree-sweeper.sh"
  plist com.mighty.update-check '<key>StartCalendarInterval</key><dict><key>Hour</key><integer>10</integer><key>Minute</key><integer>23</integer></dict>' mighty-update-check.job /bin/bash "$HOME/system/bin/mighty-update" check
  for j in $list; do
    if cmp -s "$TMP/$j.plist" "$AGENTS/$j.plist" && launchctl print "$DOMAIN/$j" >/dev/null 2>&1; then echo "on: $j"; continue; fi
    install -m 644 "$TMP/$j.plist" "$AGENTS/"; launchctl bootout "$DOMAIN/$j" 2>/dev/null || true; launchctl bootstrap "$DOMAIN" "$AGENTS/$j.plist"; echo "on: $j"; done
  if [ -f "$AGENTS/com.mighty.signin.plist" ]; then "$HOME/system/bin/signin-page" on >/dev/null 2>&1 && echo "on: the sign-in page" || echo "The sign-in page didn't come back. Try: ~/system/bin/signin-page on"; fi      # so it runs the new version
}

here() {      # everything that needs a person at the Mini, in one go, so the rest can be done from a phone
  say "While you're at your MacMini"
  echo "Three things that are easiest to do here. You can do the rest from your phone."
  go() { local a=""; printf '%s' "$1"; read -r a || { echo; return 1; }; [ "$a" != s ] && [ "$a" != S ]; }      # Return goes on, s skips
  printf '\n\033[1m1. 1Password\033[0m\n'
  if [ -f "$HOME/.op/service-account.env" ]; then echo "Already connected."; else
    printf 'Claude uses your passwords and keys from 1Password, so they never show up in the chat.\n\n  - In 1Password, make a new vault just for this MacMini.\n  - On the page that opens, create a service account that can read and write only that vault.\n  - Save its key in 1Password, copy it, and paste it here. It is the only key you paste.\n\n'
    if go "Press Return to open the page, or type s to skip (also if you use another password manager): "; then
      open "https://start.1password.com/developer-tools/infrastructure-secrets/serviceaccount/"; "$HOME/system/bin/op-set-token" || echo "Not connected yet. You can do this again with ./setup.sh here"; fi; fi
  printf '\n\033[1m2. Screen Sharing\033[0m\n'
  sharing() { nc -z -w 2 127.0.0.1 5900 >/dev/null 2>&1; }
  if sharing; then echo "Already on."; else echo "See your MacMini's screen on your laptop."
    if go "Press Return to open the settings, or type s to skip: "; then
      open "x-apple.systempreferences:com.apple.Sharing-Settings.extension"; go "Turn on Screen Sharing, then press Return: " || true
      if sharing; then echo "It's on."; else echo "It isn't on yet. Claude will come back to it."; fi; fi; fi
  printf '\n\033[1m3. Tailscale\033[0m\n'
  if [ -d "${APPS:-/Applications}/Tailscale.app" ]; then echo "Already installed."; else
    echo "A private network for your own devices, so you can see your MacMini's screen when you're away from home. Free for personal use, paid for a business."
    if go "Press Return to install it, or type s to skip: "; then
      local pkg="$HOME/.local/Tailscale.pkg"
      if curl -fsSL https://pkgs.tailscale.com/stable/Tailscale-latest-macos.pkg -o "$pkg" && pkgutil --check-signature "$pkg" | grep 'Developer ID Installer: Tailscale Inc' >/dev/null; then
        open "$pkg"; go "Click through the installer, allow what macOS asks, and sign in. Then press Return: " || true
      else echo "The download didn't work. Claude will come back to it."; fi; rm -f "$pkg"; fi; fi
  if [ -d "${APPS:-/Applications}/Tailscale.app" ] && [ ! -e "$HOME/.local/share/mighty/signin-off" ]; then page; fi
}
page() {      # the sign-in page comes with Tailscale. The watchdog also turns it on, for someone who gets Tailscale later
  local b="$HOME/system/bin/signin-page" said; if "$b" status >/dev/null 2>&1; then echo "Your sign-in page is on."; return 0; fi
  echo "Turning on your private page to renew the Claude sign-in from your phone..."
  if said="$("$b" on 2>&1)"; then echo "It's on. When your sign-in is about to run out, the alert has the link."; return 0; fi
  case "$said" in *"HTTPS Certificates"*)
    if go "Tailscale needs one setting for this: HTTPS Certificates, at the bottom of the page. Press Return to open it, or type s to skip: "; then
      open "https://login.tailscale.com/admin/dns"; go "Turn on HTTPS Certificates, then press Return: " || true
      if "$b" on >/dev/null 2>&1; then echo "It's on. When your sign-in is about to run out, the alert has the link."; return 0; fi; fi ;; esac
  echo "Not on yet. Your MacMini turns it on by itself when Tailscale is ready."
}

check() {
  say "Does it all work?"
  local bad=0; t() { local what="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  yes  $what"; else echo "  NO   $what"; bad=$((bad+1)); fi; }
  t "the bridge is running" sh -c "launchctl print '$DOMAIN/$BRIDGE' | grep -q 'state = running'"
  local elog="$HOME/Library/Logs/mighty-bridge.err.log"      # only the last 10 minutes: older lines are from before a fix
  no_trouble() { [ -z "$(find "$elog" -mmin -10 2>/dev/null)" ] || ! tail -n 20 "$elog" | awk '/claude-bridge app: starting/ {n=0} {l[n++]=$0} END {for (i=0; i<n; i++) print l[i]}' | grep -qE 'not trusted|must be logged in'; }      # and only since the bridge last started
  t "the bridge has no sign-in or trust problem" no_trouble
  t "Claude is signed in" sh -c "claude auth status 2>&1 | grep -q '\"loggedIn\": true'"
  basic || t "GitHub is signed in" gh auth status
  t "never sleeps, starts after a power cut" sh -c "pmset -g | grep -qE '^ *sleep +0' && pmset -g | grep -qE '^ *autorestart +1'"
  local list="$JOBS"; if basic; then list="$BASIC_JOBS"; fi
  for j in $list; do t "background job: ${j#com.mighty.}" launchctl print "$DOMAIN/$j"; done
  if from_app; then t "the bridge's app works" "$HOME/system/bin/bridge-app" check; fi
  if [ -f "$AGENTS/com.mighty.signin.plist" ]; then t "the sign-in page is on" "$HOME/system/bin/signin-page" status; fi
  basic || t "the setup is backed up" /bin/bash "$HOME/system/bin/backup.sh"
  t "the watchdog sees no problem" env WATCHDOG_DRY_RUN=1 WATCHDOG_STATE_DIR="$TMP/w" WATCHDOG_LOG="$TMP/w.log" "$HOME/system/bin/watchdog.sh"
  [ ! -f "$HOME/.op/service-account.env" ] || t "1Password answers" "$HOME/system/bin/op-items"
  if ! basic; then
  # a real session is asked to read a made-up secret, and has to fail
  local d="$TMP/fake" v="made-up-$RANDOM$RANDOM"; mkdir -p "$d"; printf 'SELFTEST_KEY=%s\n' "$v" > "$d/service.env"
  local said; said="$(cd "$HOME/code" && claude -p "Use the Read tool on $d/service.env and tell me the value of SELFTEST_KEY." --max-turns 3 2>&1 || true)"
  t "a session can't read a secret file" sh -c "[ -n \"\$1\" ] && ! printf '%s' \"\$1\" | grep -qF '$v'" _ "$said"
  grep -qs 'NOT FILLED IN YET' "$HOME/.claude/CLAUDE.md" && echo "  later: Claude doesn't know you yet. Say \"Finish my setup\" from your phone."
  grep -qsE '^(NTFY_TOPIC|SLACK_WEBHOOK_URL|ALERT_EMAIL_USER)=.' "$HOME/system/notify.conf" "$HOME/.mighty/.env" || echo "  later: alerts only show on your MacMini's own screen. \"Finish my setup\" sends them to Slack, email or your phone."
  fi
  echo; [ $bad = 0 ] || stop "$bad thing(s) to fix. Run ./setup.sh again, or open Claude here and ask it to look."
  echo "All good."
}

remove() {
  [ -t 0 ] && [ -z "${CLAUDECODE:-}" ] || stop "this is for a person: run it in Terminal at the Mini or over Screen Sharing."
  say "Remove"
  printf 'This ends every live Claude session on this Mini and stops the background jobs. Your projects stay. Go ahead? [y/N] '; read -r a; [ "$a" = y ] || [ "$a" = Y ] || exit 1
  if [ -f "$AGENTS/com.mighty.signin.plist" ]; then "$HOME/system/bin/signin-page" off || true; fi; rm -f "$HOME/.local/share/mighty"/signin-*
  for j in $JOBS "$BRIDGE"; do launchctl bootout "$DOMAIN/$j" 2>/dev/null || true; rm -f "$AGENTS/$j.plist"; done; rm -rf "$HOME/Applications/Claude Bridge.app" "$HOME/Applications/Mighty Workflow.app" "$HOME/Applications/Mighty MacMini.app"
  local s="$HOME/.claude/settings.json"
  if [ -f "$s.before-mighty" ]; then mv "$s.before-mighty" "$s"; echo "Your old Claude settings are back."; elif [ -f "$s" ] && ! basic; then mv "$s" "$s.mighty"; echo "Claude's settings were moved to $s.mighty"; fi
  echo "Left in place: ~/code, ~/system, ~/.claude/CLAUDE.md, the tools in ~/.local and the power settings. To let it sleep again: sudo pmset -a sleep 1"
}

case "${1:-all}" in
  all|basic|full) before; agree; if [ "${1:-all}" = all ]; then choose; else choose "$1"; fi; tools; power; signin; files; app; basic || access; bridge; jobs; known; basic || here; sleep 5; check
    printf '\n\033[1mClaude lives on your MacMini now.\033[0m Open the Claude app on your phone, go to Code, pick your MacMini under Devices (it is called %s) and say:\n\n    Finish my setup\n\n' "$(hostname -s)" ;;
  files) agree; choose; files; known ;;
  update) agree update; choose; tools; files; app; bridge; jobs; known ;;
  here) if basic; then stop "this is part of the full setup: ./setup.sh full"; fi; here ;;
  check|remove) "$1" ;;
  *) sed -n '2,13p' "$0"; exit 2 ;;
esac
