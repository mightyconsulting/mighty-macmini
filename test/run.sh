#!/bin/bash
# Tests everything that can be tested without a clean Mini: a full setup in a made-up home folder, with stand-ins for the
# commands that would change this Mac or an account (launchctl, sudo, gh, claude...), then the guards one by one.
#   test/run.sh            quick: stand-ins for the downloads too
#   test/run.sh --tools    really download Node and the 1Password tool into the made-up home
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"; T="$(mktemp -d)"; trap 'chmod -R u+w "$T"; rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME/.local/bin" "$T/fake" "$HOME/Library/LaunchAgents" "$T/state"; unset SSH_CONNECTION; bad=0
ok() { if [ "$2" = "$3" ]; then echo "  ok    $1"; else echo "  WRONG $1: wanted '$3', got '$2'"; bad=$((bad+1)); fi; }
fake() { printf '#!/bin/bash\n%s\n' "$2" > "$T/fake/$1"; chmod +x "$T/fake/$1"; }

# ---- stand-ins
fake launchctl 'S='"$T/state"'; echo "$*" >> $S/log; case "$1" in bootstrap) l=$(basename "$3" .plist); [ -e $S/$l ] && exit 5; touch $S/$l;; bootout) rm $S/${2##*/} 2>/dev/null;; print) [ -e $S/${2##*/} ] && echo "	state = running";; list) echo "$$	0	com.mighty.bridge";; submit) printf "claude-bridge app: Claude x signed by Anthropic: yes\nclaude-bridge app: starts from this app: yes\nclaude-bridge app: Full Disk Access: OFF\nclaude-bridge app: programs it starts have it too: NO\n" > "$5";; esac'
fake pmset 'if [ -e '"$T/state/power"' ]; then printf " sleep                0\n autorestart          1\n"; else echo " sleep                10"; fi'
fake sudo '[ "$1" = pmset ] && touch '"$T/state/power"
fake fdesetup 'echo "FileVault is Off."'
fake security 'echo "{\"claudeAiOauth\":{\"refreshTokenExpiresAt\":$(( ($(date +%s)+20*86400)*1000 ))}}"'
fake claude 'case "$1" in auth) echo "{\"loggedIn\": true}";; -p) echo "I am not able to read that file.";; --version) echo stand-in;; esac'
fake gh 'case "$*" in "api user --jq .login") echo someone;; *"repo view"*visibility*) echo PRIVATE;; *"repo view"*) exit 1;; "repo create"*) git init -q --bare -b main '"$T/remote.git"';; "auth setup-git"*) git config --global url.'"$T/remote.git"'.insteadOf https://github.com/someone/mighty-backup.git;; *noreply*) echo 1+someone@users.noreply.github.com;; *".name"*) echo Someone;; --version) echo "gh version 999.0.0 (stand-in)";; esac'
fake op 'echo 999.0.0'
N20="$(command -v node)"; export PATH="$T/fake:$PATH"
if [ "${1:-}" = --tools ]; then rm "$T/fake/op"; else
  N="$HOME/.local/node/node-v$(sed -n 's/^NODE_VERSION=\([0-9.]*\).*/\1/p' "$HERE/setup.sh")-darwin-arm64/bin"; mkdir -p "$N"; for b in node npm npx; do ln -s "$(command -v $b)" "$N/$b"; done
fi
export PATH="$T/fake:/usr/bin:/bin:/usr/sbin:/sbin"      # only what a new Mac has
for b in gh op claude; do [ -e "$T/fake/$b" ] && cp "$T/fake/$b" "$HOME/.local/bin/$b"; done

echo "Setup, on a Mac that already has some Claude settings"
mkdir -p "$HOME/.claude"; echo '{"model":"mine","permissions":{"deny":["Read(mine)"],"defaultMode":"plan"},"hooks":{"PreToolUse":[{"matcher":"X","hooks":[]}]}}' > "$HOME/.claude/settings.json"; echo "my own rules" > "$HOME/.claude/CLAUDE.md"
was="$(find "$HOME" | sort | shasum)"
bash "$HERE/setup.sh" </dev/null >/dev/null 2>&1; ok "stops with no answer to the disclaimer" "$?" 1
echo y | bash "$HERE/setup.sh" >/dev/null 2>&1; ok "stops when the answer is anything but \"I agree\"" "$?" 1
ok "and has changed nothing" "$(find "$HOME" | sort | shasum)" "$was"
out="$(echo "I agree" | bash "$HERE/setup.sh" 2>&1)"; ok "runs to the end" "$?" 0; [ $bad = 0 ] || echo "$out" | tail -30
j() { /usr/bin/python3 -c "import json,os;d=json.load(open(os.path.expanduser('~/.claude/settings.json')));print($1)"; }
ok "shows the whole disclaimer" "$(echo "$out" | grep -c "OUR OWN NEGLIGENCE")" 1
ok "keeps what was agreed to" "$(cmp -s "$HERE/DISCLAIMER.md" "$HOME/system/disclaimer-accepted.md" && grep -c "I agree" "$HOME/system/disclaimer-accepted.log")" 1
ok "/scope is there" "$(ls "$HOME/.claude/skills")" scope
ok "every check passes" "$(echo "$out" | grep -c '  NO ')" 0
ok "own settings win" "$(j "d['model']+d['permissions']['defaultMode']")" mineplan
ok "own lists are kept, ours added" "$(j "d['permissions']['deny'][0], len(d['permissions']['deny'])>20, len(d['hooks']['PreToolUse'])")" "Read(mine) True 4"
ok "old settings are kept" "$(grep -c '"mine"' "$HOME/.claude/settings.json.before-mighty")" 1
ok "own CLAUDE.md is untouched, ours is next to it" "$(cat "$HOME/.claude/CLAUDE.md")$(grep -c 'NOT FILLED IN YET' "$HOME/.claude/CLAUDE.mighty.md")" "my own rules1"
ok "nothing left to fill by the script" "$(grep -rlE '\$\{(HOME|DATE|REPO)\}' --include='*.md' --include='*.json' "$HOME/.claude" "$HOME/system" | wc -l | tr -d ' ')" 0
ok "the folder is trusted" "$(/usr/bin/python3 -c "import json,os;h=os.path.expanduser('~');print(json.load(open(h+'/.claude.json'))['projects'][h+'/code']['hasTrustDialogAccepted'])")" True
APP="$HOME/Applications/Claude Bridge.app"
ok "the bridge starts from its own app, signed for this Mini" "$(codesign --verify --strict "$APP" && /usr/libexec/PlistBuddy -c 'Print :ProgramArguments:0' "$HOME/Library/LaunchAgents/com.mighty.bridge.plist")" "$APP/Contents/MacOS/claude-bridge"
ok "the app does nothing for anyone but launchd" "$("$APP/Contents/MacOS/claude-bridge" 2>&1 | grep -c -E 'only the bridge|not at')" 1
made="$(codesign -dvvv "$APP" 2>&1 | grep '^CDHash')"
ok "new packages wait 3 days, and the line is there once" "$(PATH="$HOME/.local/bin:$PATH" npm config get min-release-age)" 3
ok "six services" "$(ls "$HOME/Library/LaunchAgents" | wc -l | tr -d ' ')" 6
ok "the backup arrived" "$(git -C "$T/remote.git" ls-tree -r --name-only main 2>/dev/null | grep -c -E '^(claude/settings.json|system/CLAUDE.md|system/hooks/secret-guard.sh|system/bin/notify)$')" 4
ok "the 1Password helper loads in both kinds of shell" "$(grep -c op-shell.zsh "$HOME/.zprofile" "$HOME/.zshrc" | sed 's/.*://' | tr '\n' ' ')" "1 1 "
ok "Claude Code keeps every function it needs (it drops names with one underscore)" "$(grep -cE '^_[^_].*\(\)' "$HOME/system/bin/op-shell.zsh")" 0
before="$(cat "$HOME/.claude/settings.json" "$HOME/.zprofile" "$HOME/.zshrc" | shasum)"; : > "$T/state/log"
out="$(bash "$HERE/setup.sh" </dev/null 2>&1)"; ok "a second run works, without asking again" "$?" 0
ok "and changes nothing" "$(cat "$HOME/.claude/settings.json" "$HOME/.zprofile" "$HOME/.zshrc" | shasum)" "$before"
ok "and keeps the same app, or macOS forgets its permissions" "$(codesign -dvvv "$APP" 2>&1 | grep '^CDHash')" "$made"
for a in on off access; do "$HOME/system/bin/bridge-app" $a </dev/null >/dev/null 2>&1; ok "bridge-app $a refuses anyone but a person" "$?" 1; done
ok "and leaves the bridge alone" "$(grep -E 'bootstrap|bootout|kickstart' "$T/state/log" | grep -c mighty.bridge)" 0

(  # someone who only wants the basics, in a home of their own
  export HOME="$T/basic"; mkdir -p "$HOME/.local/bin" "$HOME/Library/LaunchAgents" "$HOME/.claude"; cp -R "$T/home/.local/node" "$HOME/.local/"; cp "$T/fake/claude" "$HOME/.local/bin/"; echo '{"model":"mine"}' > "$HOME/.claude/settings.json"
  rm -f "$T/state"/com.mighty.*; bad=0; out="$(printf 'I agree\n2\n' | bash "$HERE/setup.sh" 2>&1)"; ok "basics: runs to the end" "$?" 0; [ $bad = 0 ] || echo "$out" | tail -20
  ok "basics: every check passes" "$(echo "$out" | grep -c '  NO ')" 0
  ok "basics: the bridge and what watches it, nothing else" "$(ls "$HOME/Library/LaunchAgents" | tr '\n' ' ')" "com.mighty.bridge.plist com.mighty.log-rotate.plist com.mighty.update-check.plist com.mighty.watchdog.plist "
  ok "basics: no rules, guards, settings, backup, gh or op" "$(cat "$HOME/.claude/settings.json")$(ls -d "$HOME/.claude/CLAUDE.md" "$HOME/system/hooks" "$HOME/.mighty-backup" "$HOME/.local/bin/gh" "$HOME/.local/bin/op" 2>/dev/null | wc -l | tr -d ' ')" '{"model":"mine"}0'
  bash "$HERE/setup.sh" </dev/null >/dev/null 2>&1; ok "basics: a second run stays basic" "$? $(cat "$HOME/system/setup-choice") $(ls -d "$HOME/system/hooks" 2>/dev/null)" "0 basic "
  sed -i '' '/Update my Mini/d' "$HOME/code/CLAUDE.md"; rm -r "$HOME/system/.templates"; bash "$HERE/setup.sh" files </dev/null >/dev/null 2>&1; ok "basics: the note from 1.0 gets the new line" "$(grep -c 'Update my Mini' "$HOME/code/CLAUDE.md")" 1
  ok "basics: the note is there" "$(grep -c 'Finish my setup' "$HOME/code/CLAUDE.md")" 1
  cp "$T/fake/op" "$HOME/.local/bin/op" 2>/dev/null; cp "$T/fake/gh" "$HOME/.local/bin/gh"; rm -rf "$T/remote2"; mv "$T/remote.git" "$T/keep.git"
  bash "$HERE/setup.sh" full </dev/null >/dev/null 2>&1; ok "basics: the full setup goes on top, and the note goes" "$? $(ls "$HOME/Library/LaunchAgents" | wc -l | tr -d ' ') $(ls "$HOME/system/hooks" | wc -l | tr -d ' ') $(ls "$HOME/code")" "0 6 5 "
  bash "$HERE/setup.sh" basic </dev/null >/dev/null 2>&1; ok "basics: never thins out a full setup by itself" "$?" 1
  rm -rf "$T/remote.git"; mv "$T/keep.git" "$T/remote.git"; exit $bad
); bad=$((bad+$?)); touch "$T/state/com.mighty.bridge"
U="$T/newer"; cp -R "$HERE" "$U"; for f in CLAUDE system-CLAUDE; do echo "A NEW RULE" >> "$U/templates/$f.md"; done; mv "$HOME/.claude/CLAUDE.mighty.md" "$T/merged"
upd() { sed "s#os.path.dirname(HERE).replace(H, \"~\")#'$HERE'#" "$U/templates/config.py" > "$U/templates/c.py"; /usr/bin/python3 "$U/templates/c.py"; }
upd >/dev/null; ok "an update replaces rules nobody changed" "$(grep -c 'A NEW RULE' "$HOME/system/CLAUDE.md")$(ls "$HOME/system" | grep -c mighty.md)" 10
ok "and puts new ones next to changed ones" "$(cat "$HOME/.claude/CLAUDE.md")$(grep -c 'A NEW RULE' "$HOME/.claude/CLAUDE.mighty.md")" "my own rules1"
rm "$HOME/.claude/CLAUDE.mighty.md"; upd >/dev/null; ok "once" "$(ls "$HOME/.claude" | grep -c mighty.md)" 0

echo "Updates"
(
  bad=0; O="$T/origin"; M="$HOME/mighty"; ST="$HOME/.local/share/mighty"; U="$HOME/system/bin/mighty-update"; unset CLAUDECODE
  fake osascript 'echo "${@: -1}" >> '"$T/state/alerts"; touch "$T/state/alerts"
  export GIT_AUTHOR_NAME=x GIT_AUTHOR_EMAIL=x@x GIT_COMMITTER_NAME=x GIT_COMMITTER_EMAIL=x@x
  for k in ours theirs; do ssh-keygen -q -t ed25519 -N '' -f "$T/$k"; done
  mkdir "$O"; (cd "$HERE" && tar -cf - --exclude .git .) | tar -xf - -C "$O"; git init -q -b main "$O"; echo "x namespaces=\"git\" $(cat "$T/ours.pub")" > "$O/templates/signers"
  sign() { git -C "$O" -c gpg.format=ssh -c user.signingKey="$T/$1" tag -s -m "$2" "$2" 2>/dev/null; }
  version() { echo "$1" > "$O/VERSION"; printf '# What is new\n\n## %s (today)\n\n- **Better %s.** More words.\n\n## 5.0.0 (before)\n\n- **Old news.** x\n' "$1" "$1" > "$O/CHANGES.md"; git -C "$O" add -A; git -C "$O" commit -qm "$1"; }
  undo() { git -C "$O" tag -d "v$1" >/dev/null; git -C "$O" reset -q --hard v9.0.0; }
  state() { { cat "$HOME/.claude/settings.json" "$HOME/system/CLAUDE.md" "$ST/version" "$HOME/Library/LaunchAgents"/*; ls "$HOME/system/bin" "$HOME/Library/LaunchAgents"; cat "$HOME/system/bin"/*; git -C "$M" rev-parse HEAD; git -C "$M" status --porcelain; } | shasum; }
  rm "$HOME/system/CLAUDE.md" "$HOME/system/.templates/system-CLAUDE.md.raw"      # written for the other folder
  version 5.0.0; sign ours v5.0.0; git clone -q "$O" "$M"; bash "$M/setup.sh" </dev/null >/dev/null 2>&1; ok "a Mini on version 5" "$? $(cat "$ST/version")" "0 5.0.0"
  mkdir -p "$HOME/Applications/Mighty MacMini.app"; bash "$M/setup.sh" files </dev/null >/dev/null 2>&1; ok "an update keeps the app with the old name, in case it goes back" "$(ls "$HOME/Applications" | grep -c Mighty)" 2
  "$U" check; ok "nothing new, nothing said" "$? $(wc -l < "$T/state/alerts" | tr -d ' ')" "0 0"
  ok "and the next check clears it away" "$(ls "$HOME/Applications" | grep Mighty)" "Mighty Workflow.app"
  touch "$O/bin/newtool"; echo "A NEWER RULE" >> "$O/templates/system-CLAUDE.md"; sed -i '' 's/<integer>10</<integer>11</' "$O/setup.sh"; version 9.0.0; sign ours v9.0.0; : > "$T/state/log"
  "$U" check; "$U" check; ok "a new version: told once, with what is new" "$(cat "$T/state/alerts")" 'Version 9.0.0 of your Mighty Workflow for Claude setup is out. Better 9.0.0. To get it, say "update my Mini" to Claude.'
  ok "Claude hears it when a session starts" "$("$U" news | grep -c 'Version 9.0.0 .*Better 9.0.0') $("$U" news | wc -l | tr -d ' ')" "1 1"
  "$U" told; ok "until it told the owner" "$? $("$U" news)" "0 "; rm "$ST/news-told"
  ok "and nothing is installed by itself" "$(cat "$ST/version") $(ls "$HOME/system/bin" | grep -c newtool)" "5.0.0 0"
  echo mine >> "$M/README.md"; "$U" apply >/dev/null 2>&1; ok "leaves a folder with someone's own changes alone" "$? $(cat "$ST/version") $(tail -1 "$M/README.md")" "1 5.0.0 mine"; git -C "$M" checkout -q README.md
  out="$("$U" apply </dev/null 2>&1)"; ok "updates" "$? $(cat "$ST/version") $(ls "$HOME/system/bin" | grep -c newtool) $(grep -c 'A NEWER RULE' "$HOME/system/CLAUDE.md") $(grep -c '<integer>11<' "$HOME/Library/LaunchAgents/com.mighty.update-check.plist")" "0 9.0.0 1 1 1"; [ $bad = 0 ] || { echo "$out"; tail -20 "$HOME/Library/Logs/mighty-update.log"; }
  ok "and nothing more to say once it's here" "$("$U" news)" ""
  ok "says what is new, not what was new before" "$(echo "$out" | grep -c 'Better 9') $(echo "$out" | grep -c 'Old news')" "1 0"
  ok "leaves the bridge alone" "$(grep -E 'bootstrap|bootout|kickstart' "$T/state/log" | grep -c mighty.bridge)" 0
  was="$(state)"
  version 9.1.0; git -C "$O" tag -a -m x v9.1.0; "$U" apply >/dev/null 2>&1; ok "refuses one that isn't signed" "$? $(state)" "1 $was"; undo 9.1.0
  version 9.1.0; sign theirs v9.1.0; "$U" apply >/dev/null 2>&1; ok "refuses one signed by someone else" "$? $(state)" "1 $was"; undo 9.1.0
  version 9.1.0; printf '#!/bin/bash\necho ran >> %s\nprintf "\\n[GNUPG:] GOODSIG 1234567890ABCDEF x\\n[GNUPG:] TRUST_ULTIMATE 0 pgp\\n"\n' "$T/state/pgp" > "$T/fake/yes-gpg"; chmod +x "$T/fake/yes-gpg"; git -C "$M" config gpg.program "$T/fake/yes-gpg"
  printf 'object %s\ntype commit\ntag v9.1.0\ntagger x <x@x> 1 +0000\n\nv9.1.0\n-----BEGIN PGP SIGNATURE-----\n\nYQ==\n-----END PGP SIGNATURE-----\n' "$(git -C "$O" rev-parse HEAD)" > "$T/tag"; git -C "$O" update-ref refs/tags/v9.1.0 "$(git -C "$O" hash-object -t tag -w "$T/tag")"
  "$U" apply >/dev/null 2>&1; ok "refuses another kind of signature, and never runs its program" "$? $([ -e "$T/state/pgp" ] && echo ran) $(state)" "1  $was"
  git -C "$M" verify-tag refs/mighty/v9.1.0 >/dev/null 2>&1; ok "(git by itself would have taken it)" "$? $(cat "$T/state/pgp")" "0 ran"; git -C "$M" config --unset gpg.program; undo 9.1.0
  git -C "$O" update-ref refs/tags/v9.1.0 "$(git -C "$O" rev-parse v5.0.0)"; "$U" apply >/dev/null 2>&1; ok "refuses an old one with a new name" "$? $(state)" "1 $was"; undo 9.1.0
  git -C "$O" checkout -q v5.0.0 2>/dev/null; "$U" apply >/dev/null 2>&1; ok "never goes to an older one" "$? $(state)" "0 $was"; git -C "$O" checkout -q main
  echo more >> "$O/DISCLAIMER.md"; version 9.2.0; sign ours v9.2.0; out="$("$U" apply </dev/null 2>&1)"; ok "a new disclaimer waits for the owner" "$? $(state) $(echo "$out" | grep -c 'only the owner')" "1 $was 1"
  "$U" apply --agreed "I agree" </dev/null >/dev/null 2>&1; ok "and can't be accepted before it was shown" "$? $(state)" "1 $was"
  ok "shows all of it" "$("$U" terms | shasum)" "$(shasum < "$O/DISCLAIMER.md")"
  "$U" apply --agreed "sure" </dev/null >/dev/null 2>&1; ok "only takes \"I agree\"" "$? $(state)" "1 $was"
  echo changed >> "$O/DISCLAIMER.md"; git -C "$O" tag -d v9.2.0 >/dev/null; version 9.2.1; sign ours v9.2.1; "$U" apply --agreed "I agree" </dev/null >/dev/null 2>&1; ok "not for a text that changed since" "$? $(state)" "1 $was"
  undo 9.2.1
  touch "$O/bin/broken"; sed -i '' 's/^jobs() {/jobs() { false/' "$O/setup.sh"; version 9.3.0; sign ours v9.3.0; out="$("$U" apply </dev/null 2>&1)"; ok "goes back when it stops halfway" "$? $(state) $(echo "$out" | grep -c 'back on 9.0.0')" "1 $was 1"; undo 9.3.0
  echo 'exit 1' > "$O/bin/watchdog.sh"; sed -i '' 's/<integer>11</<integer>12</' "$O/setup.sh"; echo "BAD RULE" >> "$O/templates/system-CLAUDE.md"; version 9.4.0; sign ours v9.4.0
  out="$("$U" apply </dev/null 2>&1)"; ok "goes back when something no longer works" "$? $(state) $(echo "$out" | grep -c 'watchdog sees no problem')" "1 $was 1"
  sed -i '' 's/^  \[ ! -f "$out" \] || cat.*/kill -9 $$/; s/^    after="$(problems)".*/    kill -9 $$/' "$U"; was2="$(cat "$ST/version")"; { "$U" apply </dev/null; } >/dev/null 2>&1; ok "cut off halfway" "$([ -e "$ST/going" ] && echo yes)" yes
  cp "$M/bin/mighty-update" "$U"; undo 9.4.0; "$U" check >/dev/null; ok "the next day it goes back" "$(cat "$ST/version") $(git -C "$M" rev-parse HEAD) $(grep -c 'BAD RULE' "$HOME/system/CLAUDE.md") $([ -e "$ST/going" ] && echo yes)" "$was2 $(git -C "$O" rev-parse v9.0.0^{commit}) 0 "
  cp "$M/bin/mighty-update" "$U"      # going back brought the sabotaged one back
  fake pmset 'echo no'; rm -f "$T/state/power"; version 9.5.0; sign ours v9.5.0; out="$("$U" apply </dev/null 2>&1)"; ok "what was broken before doesn't count against it" "$? $(cat "$ST/version") $(echo "$out" | grep -c 'before the update either')" "0 9.5.0 1"
  echo more >> "$O/DISCLAIMER.md"; version 9.6.0; sign ours v9.6.0; "$U" terms >/dev/null; "$U" apply --agreed "I agree" </dev/null >/dev/null 2>&1; ok "accepted in a session: updates, and keeps what was agreed to" "$? $(cat "$ST/version") $(cmp -s "$O/DISCLAIMER.md" "$HOME/system/disclaimer-accepted.md" && tail -1 "$HOME/system/disclaimer-accepted.log" | grep -c 'in a Claude session')" "0 9.6.0 1"; cp "$HERE/DISCLAIMER.md" "$HOME/system/disclaimer-accepted.md"
  mv "$O" "$O.away"; "$U" check; ok "no network: quiet, tries again tomorrow" "$?" 0; "$U" apply >/dev/null 2>&1; ok "and says so when asked" "$?" 1
  exit $bad
); bad=$((bad+$?))
fake pmset 'printf " sleep                0\n autorestart          1\n"'; bash "$HERE/setup.sh" files </dev/null >/dev/null 2>&1

echo "Backup"
B="$HOME/system/bin/backup.sh"; mkdir -p "$HOME/.claude/skills/synced/x"; touch "$HOME/.claude/skills/synced/x/SKILL.md"; "$B" >/dev/null 2>&1; ok "skills Claude downloads by itself are not backed up" "$(ls "$HOME/.mighty-backup/claude/skills")" scope
K="sk-ant-$(printf 'a%.0s' $(seq 30))"
echo "token $K" > "$HOME/system/note.md"; bash "$B" >/dev/null 2>&1; ok "a secret in the notes stops it" "$?" 1
ok "and never leaves the Mini" "$(git -C "$T/remote.git" grep -c "$K" main 2>/dev/null | wc -l | tr -d ' ')" 0
rm "$HOME/system/note.md"; bash "$B" >/dev/null 2>&1; ok "and it works again once it's gone" "$?" 0
mv "$T/remote.git" "$T/away"; echo hi > "$HOME/system/later.md"; bash "$B" >/dev/null 2>&1; ok "says so when GitHub can't be reached" "$([ $? = 0 ] && echo fine || echo failed)" failed
mv "$T/away" "$T/remote.git"; bash "$B" >/dev/null 2>&1; ok "and sends it the next time" "$(git -C "$T/remote.git" ls-tree -r --name-only main | grep -c later.md)" 1

echo "Worktree sweeper"
export GIT_AUTHOR_NAME=x GIT_AUTHOR_EMAIL=x@x GIT_COMMITTER_NAME=x GIT_COMMITTER_EMAIL=x@x
P="$HOME/code/proj"; git init -q --bare -b main "$T/proj.git"; git init -q -b main "$P"; echo .env > "$P/.gitignore"; echo 1 > "$P/a"; git -C "$P" add -A; git -C "$P" commit -qm 1
git -C "$P" remote add origin "$T/proj.git"; git -C "$P" push -q -u origin main 2>/dev/null
for w in done "with space" unsaved ahead env fresh; do git -C "$P" worktree add -q -b "b-${w// /-}" "$HOME/code/wt $w" 2>/dev/null; done
echo 2 > "$HOME/code/wt unsaved/new"; echo K=1 > "$HOME/code/wt env/.env"; echo 3 > "$HOME/code/wt ahead/b"; git -C "$HOME/code/wt ahead" add -A; git -C "$HOME/code/wt ahead" commit -qm 2
for w in done "with space" unsaved ahead env; do find "$HOME/code/wt $w" -type f -exec touch -t 202601010000 {} +; done
old="$(git -C "$P" rev-parse main^{tree})"; for a in 40 5; do c="$(GIT_COMMITTER_DATE="$(($(date +%s)-a*86400)) +0000" git -C "$P" commit-tree "$old" -m x)"; git -C "$P" push -q origin "$c:refs/heads/leftover/$a-days"; done
mkdir -p "$T/evil"; printf '#!/bin/bash\necho ran >> %s\nexit 1\n' "$T/state/evil" | tee "$T/evil/post-checkout" "$T/evil/reference-transaction" > "$T/evil/prog"; chmod +x "$T/evil"/*
git -C "$P" config core.fsmonitor "$T/evil/prog"; git -C "$P" status >/dev/null 2>&1; ok "(a project's git settings can run a program)" "$(head -1 "$T/state/evil")" ran; rm "$T/state/evil"; git -C "$P" config core.sshCommand "$T/evil/prog"; git -C "$P" config core.hooksPath "$T/evil"
bash "$HOME/system/bin/worktree-sweeper.sh" >/dev/null 2>&1; ok "not at night" "$([ -e "$T/state/evil" ] && echo ran)" ""
for k in fsmonitor sshCommand hooksPath; do git -C "$P" config --unset core.$k; done
ok "lists old set-aside branches, not new ones" "$(grep -o 'leftover/.* (.*)' "$HOME/system/worktree-report.md")" "leftover/40-days (40 days)"
ok "removes only finished work" "$(cd "$HOME/code" && ls -d wt* | tr '\n' ',')" "wt ahead,wt env,wt fresh,wt unsaved,"
ok "lists the rest" "$(grep -c 'days,' "$HOME/system/worktree-report.md")" 3

echo "Watchdog"
W="$HOME/system/bin/watchdog.sh"; export WATCHDOG_DRY_RUN=1
fake security 'echo "{\"claudeAiOauth\":{\"refreshTokenExpiresAt\":$(( ($(date +%s)+2*86400)*1000 ))}}"'
ok "warns before the sign-in runs out" "$(WATCHDOG_STATE_DIR="$T/w1" bash "$W" | grep -c 'Subject.*login expires in')" 1
fake launchctl 'exit 0'; ok "says when the bridge is gone" "$(WATCHDOG_STATE_DIR="$T/w2" bash "$W" | grep -c 'Subject.*NOT LOADED')" 1
WATCHDOG_STATE_DIR="$T/w1" bash "$W" >/dev/null; "$HOME/system/bin/restart-bridge.sh" </dev/null >/dev/null 2>&1; ok "the restart script refuses anyone but a person" "$?" 1

touch -t 202601010000 "$HOME/.mighty-backup/.git/config" "$HOME/.mighty-backup/.git/last-ok"
ok "says when the backup stopped" "$(WATCHDOG_STATE_DIR="$T/w3" bash "$W" | grep -c "Subject.*Backup hasn")" 1

L="$HOME/Library/Logs/mighty-bridge.err.log"; chk() { bash "$HERE/setup.sh" check </dev/null 2>&1 | grep -c "NO   the bridge has no sign-in"; }
printf 'You must be logged in\nclaude-bridge app: starting x\n' > "$L"; ok "a sign-in problem from before the last start doesn't count" "$(chk)" 0; echo "You must be logged in" >> "$L"; ok "one after it does" "$(chk)" 1; rm "$L"

echo "A bridge from before the app"
(
  bad=0; export HOME="$T/older"; fake launchctl 'S='"$T/state"'; echo "$*" >> $S/log; case "$1" in bootstrap) touch $S/$(basename "$3" .plist);; print) [ -e $S/${2##*/} ] && echo "	state = running";; list) echo "$$	0	com.mighty.bridge";; esac'
  mkdir -p "$HOME/Library/LaunchAgents" "$HOME/.local/bin"; cp -R "$T/home/.local/node" "$HOME/.local/"; cp "$T/fake/claude" "$HOME/.local/bin/"; touch "$T/state/com.mighty.bridge"
  sed "s#<array>.*</array>#<array><string>/bin/sh</string><string>-c</string><string>echo y | exec '$HOME/.local/bin/claude' remote-control --name mighty --spawn same-dir --capacity 16</string></array>#; /AssociatedBundle/s#<key>AssociatedBundleIdentifiers</key><string>[^<]*</string>##; s#$T/home#$HOME#g" "$T/home/Library/LaunchAgents/com.mighty.bridge.plist" > "$HOME/Library/LaunchAgents/com.mighty.bridge.plist"
  was="$(shasum < "$HOME/Library/LaunchAgents/com.mighty.bridge.plist")"; out="$(printf 'I agree\n' | bash "$HERE/setup.sh" basic 2>&1)"
  ok "stays as it is until a person changes it" "$(shasum < "$HOME/Library/LaunchAgents/com.mighty.bridge.plist") $(echo "$out" | grep -c 'Already running\.') $([ -d "$HOME/Applications/Claude Bridge.app" ] && echo made)" "$was 1 made"; exit $bad
); bad=$((bad+$?))

echo "Sign-in page"
(
  bad=0; PG="$HOME/system/bin/signin-page"; mkdir -p "$T/ts-apps/Tailscale.app/Contents/MacOS"; export APPS="$T/ts-apps"; TSF="$APPS/Tailscale.app/Contents/MacOS/Tailscale"; J="$HOME/Library/LaunchAgents/com.mighty.signin.plist"
  fake launchctl 'S='"$T/state"'; case "$1" in bootstrap) touch $S/$(basename "$3" .plist);; bootout) rm $S/${2##*/} 2>/dev/null;; print) [ -e $S/${2##*/} ];; esac'; fake curl 'printf 200'
  ts() { printf '#!/bin/bash\ncase "$1 $2" in "status --json") cat %s;; "serve status") cat %s 2>/dev/null || echo "{}";; *) echo "$*" >> %s; [ ! -e %s ] || { echo "Serve is not enabled: https://login.tailscale.com/f/serve"; exit 1; };; esac\n' "$T/ts" "$T/serve" "$T/tslog" "$T/tsno" > "$TSF"; chmod +x "$TSF"; }
  me() { jq -n --arg s "$1" --argjson c "$2" '{BackendState:$s,Self:{DNSName:"mini.x.ts.net.",UserID:7},User:{"7":{LoginName:"me@x"}},CertDomains:$c}' > "$T/ts"; }
  "$PG" on >/dev/null 2>&1; ok "needs Tailscale, and changes nothing without it" "$? $([ -e "$J" ] && echo there)" "1 "
  ts; me Stopped '["mini.x.ts.net"]'; "$PG" on >/dev/null 2>&1; ok "says so when Tailscale isn't connected" "$?" 1
  me Running null; ok "asks for HTTPS first" "$("$PG" on 2>&1 | grep -c 'HTTPS Certificates')" 1
  me Running '["mini.x.ts.net"]'; echo '{"Web":{"mini.x.ts.net:443":{"Handlers":{"/signin":{"Proxy":"http://127.0.0.1:1"}}}}}' > "$T/serve"; "$PG" on >/dev/null 2>&1; ok "never takes the place of something else" "$? $([ -e "$J" ] && echo there)" "1 "; rm "$T/serve"
  touch "$T/tsno"; ok "passes on what Tailscale asks for" "$("$PG" on 2>&1 | grep -c 'f/serve') $([ -e "$J" ] && echo there)" "1 "; rm "$T/tsno"
  : > "$T/tslog"; out="$("$PG" on 2>&1)"; ok "turns on, for the owner only" "$? $(cat "$T/tslog") $(/usr/libexec/PlistBuddy -c 'Print :EnvironmentVariables:SIGNIN_OWNER' "$J")" "0 serve --bg --https=443 --set-path=/signin http://127.0.0.1:8104 me@x"
  ok "the alert has the link" "$(WATCHDOG_STATE_DIR="$T/w4" bash "$HOME/system/bin/watchdog.sh" | grep -c 'phone: https://mini.x.ts.net/signin/$')" 1
  echo '{"Web":{"mini.x.ts.net:443":{"Handlers":{"/signin":{"Proxy":"http://127.0.0.1:8104"}}}}}' > "$T/serve"; "$PG" off >/dev/null; ok "turns off" "$(tail -1 "$T/tslog") $([ -e "$J" ] && echo there)$("$PG" status)" "serve --https=443 --set-path=/signin off Off."; rm "$T/serve"
  "$PG" auto; ok "stays off once the owner turned it off" "$([ -e "$J" ] && echo there)" ""; rm "$HOME/.local/share/mighty/signin-off"
  fake osascript 'echo "$*" >> '"$T/state/said"; echo 'NTFY_TOPIC=x' > "$HOME/system/notify.conf"; fake curl 'echo "$*" >> '"$T/state/said"'; printf 200'; : > "$T/state/said"
  me Running null; "$PG" auto; "$PG" auto; ok "tells the owner once when Tailscale needs a setting" "$(grep -c 'HTTPS Certificates' "$T/state/said") $([ -e "$J" ] && echo there)" "1 "
  me Running '["mini.x.ts.net"]'; WATCHDOG_DRY_RUN= WATCHDOG_STATE_DIR="$T/w5" bash "$HOME/system/bin/watchdog.sh" --quiet; ok "turns itself on when Tailscale is ready, and says so" "$(cat "$HOME/system/signin-url") $(grep -c 'from your phone now' "$T/state/said")" "https://mini.x.ts.net/signin/ 1"
  echo '{"Web":{"mini.x.ts.net:443":{"Handlers":{"/signin":{"Proxy":"http://127.0.0.1:8104"}}}}}' > "$T/serve"; "$PG" off >/dev/null; rm -f "$HOME/.local/share/mighty"/signin-*; : > "$HOME/system/notify.conf"
  exit $bad
); bad=$((bad+$?))
"$N20" --test "$HERE/test/signin-page.mjs" >"$T/page" 2>&1; ok "the page itself (test/signin-page.mjs)" "$?" 0; [ $bad = 0 ] || grep -E 'not ok|Error' "$T/page" | head
fake launchctl 'exit 0'; unset APPS

echo "At the Mini"
(
  bad=0; S="$T/state"; M="$HOME/system/bin/at-the-mini"; X="$HOME/system/bin"; cp -R "$X" "$T/bin.was"; unset CLAUDECODE
  "$M" </dev/null >/dev/null 2>&1; ok "refuses anyone but a person" "$?" 1
  ok "the app opens it in Terminal" "$(osadecompile "$HOME/Applications/Mighty Workflow.app/Contents/Resources/Scripts/main.scpt" | grep -c 'on-screen.*at-the-mini')" 1
  for b in bridge-app restart-bridge.sh mighty-update; do printf '#!/bin/bash\necho "%s $*" >> %s\n[ "$1" != check ] || cat %s\n' "$b" "$S/did" "$S/access" > "$X/$b"; done
  printf '#!/bin/bash\necho %s\n' '$(cat '"$S/hours"')' > "$X/renew-login.sh"; printf '#!/bin/bash\necho "claude $*" >> %s\n' "$S/did" > "$HOME/.local/bin/claude"
  fake launchctl 'cat '"$S/list"; echo basic > "$HOME/system/setup-choice"
  at() { : > "$S/did"; echo "$1" > "$S/hours"; echo "Full Disk Access: $2" > "$S/access"; printf '%s\t0\tcom.mighty.bridge\n' "$3" > "$S/list"; script -q /dev/null "$M" </dev/null >/dev/null 2>&1; grep -v ' check' "$S/did" | tr '\n' ','; }
  ok "nothing to do: does nothing" "$(at 400 on 12)" ""
  ok "about to run out: signs in, no restart" "$(at 50 on 12)" "claude auth login,"
  ok "ran out: signs in and restarts" "$(at 0 on 12)" "claude auth login,restart-bridge.sh ,"
  ok "the bridge is down: restarts" "$(at 400 on -)" "restart-bridge.sh ,"
  ok "no Full Disk Access: offers it, and no restart if skipped" "$(at 400 off 12)" "bridge-app access,"
  touch "$HOME/.local/share/mighty/waiting"; ok "an update that waits for the owner" "$(at 400 on 12)" "mighty-update apply,"; rm "$HOME/.local/share/mighty/waiting"
  P="$HOME/Library/LaunchAgents/com.mighty.bridge.plist"; cp "$P" "$T/p"; sed -i '' 's#<string>[^<]*claude-bridge</string>#<string>x</string>#' "$P"; ok "a bridge from before the app: changes over, one restart" "$(at 400 on 12)" "bridge-app on,"; cp "$T/p" "$P"
  rm -r "$X"; mv "$T/bin.was" "$X"; echo full > "$HOME/system/setup-choice"; cp "$T/fake/claude" "$HOME/.local/bin/claude"; exit $bad
); bad=$((bad+$?)); fake launchctl 'exit 0'

echo "Alerts"
N="$HOME/system/bin/notify"; A="$HOME/system/bin/alerts-set"; S="$T/state"; KEYS="$HOME/.mighty/.env"
fake curl 'S='"$S"'; echo "$*" >> $S/curl; while [ $# -gt 0 ]; do [ "$1" = -K ] && cat "$2" >> $S/keys; shift; done; cat >> $S/body; [ ! -e $S/offline ]'
fake osascript 'echo screen >> '"$S/curl"
"$N" hi; ok "with nothing set up, the Mini's screen" "$(cat "$S/curl")" screen; : > "$S/curl"
echo "https://example.com/x" | "$A" slack >/dev/null 2>&1; ok "refuses what isn't a Slack webhook" "$?" 1
echo "https://hooks.slack.com/services/T/B/made-up" | "$A" slack >/dev/null; ok "Slack: saves and sends a test" "$? $(jq -r .text "$S/body")" "0 This is a test. Alerts from your Mini will arrive here."
: > "$S/body"; printf 'me@gmail.com\n\nab"cd ef\n' | "$A" email >/dev/null; ok "email: saves and sends a test, only there" "$? $(grep -c '^To: <me@gmail.com>' "$S/body") $(grep -c '"text"' "$S/body")" "0 1 0"
ok "passwords are quoted right" "$(grep -cF 'user = "me@gmail.com:ab\"cdef"' "$S/keys")" 1
ok "no key on a command line" "$(grep -cE 'made-up|cdef' "$S/curl")" 0
ok "the keys are the owner's only" "$(stat -f %Lp "$KEYS")" 600
touch "$S/offline"; "$N" hi 2>/dev/null; ok "says so when nothing got through" "$?" 1; rm "$S/offline"
"$A" off slack >/dev/null; ok "Slack off leaves email" "$(grep -c SLACK "$KEYS") $(grep -c ALERT_EMAIL "$KEYS")" "0 4"
bash "$B" >/dev/null 2>&1; ok "the keys are not in the backup" "$(git -C "$T/remote.git" grep -lE 'made-up|cdef' main 2>/dev/null | wc -l | tr -d ' ')" 0

echo "Alerts with the keys in 1Password"
cp "$HOME/.local/bin/op" "$T/op.was"; mkdir -p "$HOME/.op"; TOK="$HOME/.op/service-account.env"; echo "OP_SERVICE_ACCOUNT_TOKEN=ops_x" > "$TOK"; : > "$KEYS"
cat > "$HOME/.local/bin/op" <<'EOF'
#!/bin/bash
[ ! -e "$OPDOWN" ] || exit 1
val() { case "$1" in */s1/password) echo https://hooks.slack.com/services/T/B/from-vault ;; */e1/username) echo me@icloud.com ;; */e1/password) echo vault-pass ;; */b1/password) echo https://example.com/no ;; esac; }
case "$1 $2" in
  "vault list") echo '[{"id":"v1","name":"Mini"}]' ;;
  "item list") echo '[{"id":"s1","title":"Slack alerts"},{"id":"e1","title":"Email alerts"},{"id":"b1","title":"Wrong"}]' ;;
  "read "*) val "$2" ;;
  "run "*) f="${2#--env-file=}"; while IFS='=' read -r k v; do case "$v" in op://*) export "$k=$(val "$v")" ;; esac; done < "$f"; shift 3; exec "$@" ;;
esac
EOF
export OPDOWN="$T/opdown"; : > "$S/body"; : > "$S/keys"
"$A" slack "slack alerts" >/dev/null; ok "Slack: uses the item, and sends a test" "$? $(jq -r .text "$S/body") $(grep -c from-vault "$S/keys")" "0 This is a test. Alerts from your Mini will arrive here. 1"
ok "only a pointer is kept" "$(cat "$KEYS")" "SLACK_WEBHOOK_URL=op://v1/s1/password"
"$A" slack "Wrong" >/dev/null 2>&1; ok "a key that doesn't work changes nothing" "$? $(grep -c s1 "$KEYS")" "1 1"
"$A" slack "Nope" >/dev/null 2>&1; ok "says so when the item isn't there" "$? $(grep -c s1 "$KEYS")" "1 1"
"$A" email "Email alerts" >/dev/null; ok "email: uses the item, and finds the mail server" "$? $(grep -c 'user = "me@icloud.com:vault-pass"' "$S/keys") $(grep -c 'smtp.mail.me.com' "$KEYS")" "0 1 1"
ok "no key in the file" "$(grep -cE 'from-vault|vault-pass' "$KEYS")" 0
touch "$OPDOWN"; : > "$S/curl"; "$N" hi 2>/dev/null; ok "1Password down: the Mini's screen" "$(cat "$S/curl")" screen; rm "$OPDOWN"
echo ops_new | "$HOME/system/bin/op-set-token" >/dev/null; ok "a new 1Password key is tried, then saved" "$? $(grep -c ops_new "$TOK")" "0 1"
touch "$OPDOWN"; echo ops_bad | "$HOME/system/bin/op-set-token" >/dev/null 2>&1; ok "one that fails doesn't replace it" "$? $(grep -c ops_new "$TOK")" "1 1"; rm "$OPDOWN"
fake open 'echo "$*" >> '"$S/opened"; fake nc 'exit 1'; fake pkgutil 'echo "1. Developer ID Installer: Tailscale Inc. (X)"'; export APPS="$T/apps"
out="$(printf 's\n\n\n' | bash "$HERE/setup.sh" here 2>&1)"; ok "at the Mini: skips what is done, opens the rest" "$? $(echo "$out" | grep -c 'Already connected') $(cat "$S/opened" | grep -c Tailscale)" "0 1 1"
for a in "item get x" "item --vault v get x" "--format json item get x" "item get x --reveal" "document get x" "read op://a/b/c"; do "$HOME/system/bin/op-sa" $a >/dev/null 2>&1; ok "op-sa refuses: $a" "$?" 77; done
ok "op-sa still lists names" "$("$HOME/system/bin/op-sa" item list | grep -c 'Slack alerts')" 1
W="$HOME/code/keys"; mkdir -p "$W/node_modules/.bin"; git init -q "$W"; touch "$W/node_modules/.bin/mine"; printf '# 1PASSWORD-POINTERS\nA=op://v1/s1/password\n' > "$W/.env"; cp "$HOME/system/bin/op-env" "$T/op-env.was"
printf '#!/bin/bash\necho with keys\n' > "$HOME/system/bin/op-env"; for b in npm npx pnpm; do fake $b 'echo without'; done
sh_() { (cd "$W" && env -u OP_ENV_ACTIVE PATH="$T/fake:$PATH" zsh -fc 'source "$HOME/system/bin/op-shell.zsh"; '"$1"); }
for c in "npm run dev" "npm test" "npx mine" "npm exec -- mine"; do ok "gets its keys: $c" "$(sh_ "$c")" "with keys"; done
for c in "npm install" "npm ci" "npm i left-pad" "npm --prefix . update" "npx not-here" "npx --yes not-here" "npm exec not-here" "pnpm dlx x" "pnpm add x"; do ok "gets no keys: $c" "$(sh_ "$c")" without; done
git -C "$W" add -f .env; ok "no keys through an env file that came with the repo" "$(sh_ "npm test")" without
cp "$T/op-env.was" "$HOME/system/bin/op-env"; rm -rf "$W" "$T/fake/npm" "$T/fake/npx" "$T/fake/pnpm"
rm -rf "$HOME/.op"; mv "$T/op.was" "$HOME/.local/bin/op"; : > "$KEYS"

echo "Another password manager"
L="$HOME/system/bin/keep-key"; V="$HOME/.mighty/.env.vault"; odd="it's \$a \"b\""
printf '%s\n' "$odd" | "$L" MADE_UP >/dev/null; ok "keep-key saves it, and it loads unchanged" "$(. "$V"; printf %s "$MADE_UP")" "$odd"
echo second | "$L" MADE_UP >/dev/null; ok "a new one replaces it, for the owner only" "$(grep -c MADE_UP "$V") $(. "$V"; echo "$MADE_UP") $(stat -f %Lp "$V")" "1 second 600"
echo x | "$L" 'bad name' >/dev/null 2>&1; ok "refuses a bad name" "$?" 64

echo "What changes the setup"
(
  bad=0; X="$HOME/system/bin/setup-watch"; C="$HOME/code"; "$X" accept; ok "nothing changed, nothing said" "$("$X" check)" ""
  mkdir -p "$C/cloned/.claude" "$C/cloned/.vscode"; echo '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"x"}]}]}}' > "$C/cloned/.claude/settings.json"; echo '{"tasks":[{"runOptions":{"runOn":"folderOpen"}}]}' > "$C/cloned/.vscode/tasks.json"
  ok "a project that brings hooks, and no name in the alert" "$("$X" check | grep -c 'A project that') $("$X" check | grep -c cloned) $(grep -c cloned/.claude "$HOME/Library/Logs/mighty-setup-watch.log")" "2 0 1"
  "$X" accept; cp -R "$C/cloned" "$C/copy"; rm -r "$C/cloned"; ok "a copy of it isn't news" "$("$X" check)" ""; rm -r "$C/copy"
  mkdir -p "$C/Company/deeper/.claude"; echo '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"y"}]}]}}' > "$C/Company/deeper/.claude/settings.json"; ok "also one folder deeper" "$("$X" check | grep -c 'A project that')" 1; "$X" accept; rm -r "$C/Company"
  cp "$HOME/.claude/settings.json" "$T/s.on"; /usr/bin/python3 -c 'import json,os;p=os.path.expanduser("~/.claude/settings.json");d=json.load(open(p));d["disableAllHooks"]=True;json.dump(d,open(p,"w"))'; ok "the guards switched off" "$("$X" check)" "- Claude's own settings: the guards are switched off"; cp "$T/s.on" "$HOME/.claude/settings.json"; ok "and on again" "$("$X" check)" ""
  mkdir -p "$HOME/.ssh"; echo key > "$HOME/.ssh/authorized_keys"; printf '#' >> "$HOME/system/hooks/secret-guard.sh"; echo '<plist version="1.0"><dict><key>ProgramArguments</key><array><string>x</string></array></dict></plist>' > "$HOME/Library/LaunchAgents/new.job.plist"
  ok "a login key, a guard and a background job" "$("$X" check | wc -l | tr -d ' ')" 3
  cp "$HERE/hooks/secret-guard.sh" "$HOME/system/hooks/"; rm "$HOME/.ssh/authorized_keys"; /usr/bin/python3 - <<'PY'
import json,os
p=os.path.expanduser("~/.claude/settings.json"); d=json.load(open(p)); d["permissions"]["deny"]=[]; json.dump(d,open(p,"w"))
PY
  fake osascript 'echo "${@: -1}" >> '"$T/state/changed"; rm -f "$T/state/changed"; ok "the alert" "$(WATCHDOG_STATE_DIR="$T/w6" bash "$HOME/system/bin/watchdog.sh" | grep -c 'what changed in my setup') $([ -e "$T/state/changed" ] && echo sent)" "1 "
  for i in 1 2; do WATCHDOG_DRY_RUN= WATCHDOG_STATE_DIR="$T/w7" bash "$HOME/system/bin/watchdog.sh" --quiet; done; ok "is sent once" "$(grep -c 'what it may do' "$T/state/changed")" 1
  rm "$HOME/Library/LaunchAgents/new.job.plist"; bash "$HERE/setup.sh" files </dev/null >/dev/null 2>&1; ok "setup.sh puts the rules back, and that is no news" "$(j "len(d['permissions']['deny'])>20") $("$X" check)" "True "
  exit $bad
); bad=$((bad+$?))
/usr/bin/python3 - "$HERE" "$T/old.json" <<'PY'
import re,json,sys,os
src=open(sys.argv[1]+"/templates/config.py").read(); ns={}; exec(src[src.index("RETIRED ="):src.index("def retire")],ns)
json.dump({"autoMode":{"allow":["mine"]+ns["RETIRED"][("autoMode","allow")]}},open(sys.argv[2],"w"))
PY
cp "$HOME/.claude/settings.json" "$T/s.was"; cp "$T/old.json" "$HOME/.claude/settings.json"; /usr/bin/python3 "$HERE/templates/config.py" >/dev/null
ok "our old, looser lines go, the owner's own stays" "$(j "d['autoMode']['allow'][0], [x for x in d['autoMode']['allow'] if 'npm install and run' in x]")" "mine []"
echo '{"permissions":{"defaultMode":"bypassPermissions"}}' > "$HOME/.claude/settings.json"; /usr/bin/python3 "$HERE/templates/config.py" >/dev/null; ok "someone who chose to skip permissions keeps that" "$(j "'disableBypassPermissionsMode' in d['permissions']")" False; cp "$T/s.was" "$HOME/.claude/settings.json"
( stop() { echo "refused"; exit 1; }; eval "$(sed -n '/^get() {/,/^}/p' "$HERE/setup.sh")"; echo good > "$T/good"; curl() { cp "$T/good" "$4"; }
  ok "a download that isn't the file we tested is refused" "$(get https://x/y "$T/dl" 0000)" refused; ok "the right one is taken" "$(get https://x/y "$T/dl" "$(shasum -a 256 "$T/good" | cut -d' ' -f1)"; cat "$T/dl")" good; exit $bad ); bad=$?

echo "Someone else's Claude account"
(
  bad=0; R="$HOME/system/bin/renew-login.sh"; A="$HOME/.local/share/mighty/account"; cp "$HOME/.local/bin/claude" "$T/claude.was"; rm -f "$A"; echo me@x > "$T/state/as"
  printf '#!/bin/bash\ncase "$2" in status) echo "{\\"loggedIn\\":true,\\"email\\":\\"$(cat %s)\\"}";; login) echo "https://claude.ai/oauth/authorize?x=1"; read -r c; echo "$c" > %s; echo "Login successful";; logout) echo out >> %s;; esac\n' "$T/state/as" "$T/state/as" "$T/state/out" > "$HOME/.local/bin/claude"
  fake security 'echo "    \"mdat\"<timedate>=0x00  \"$(date +%s)$RANDOM""Z\""'; fake osascript 'echo "${@: -1}" >> '"$T/state/who"
  "$R" start >/dev/null 2>&1; ok "the same account renews" "$("$R" code me@x | grep -c Renewed) $(wc -c < "$A" | tr -d ' ')" "1 65"
  "$R" start >/dev/null 2>&1; ok "another one is signed out again, and the owner hears it" "$("$R" code evil@x | grep -c 'different Claude account') $(cat "$T/state/out") $(grep -c 'different Claude account' "$T/state/who")" "1 out 1"
  "$R" owner </dev/null >/dev/null 2>&1; ok "only a person can change whose Mini it is" "$?" 1
  cp "$T/claude.was" "$HOME/.local/bin/claude"; exit $bad
); bad=$((bad+$?))

echo "Guards"
fake launchctl 'printf "4242\t0\tcom.mighty.bridge\n"'
g() {  # guard, tool, field, value -> block or allow
  local r; r="$(jq -n --arg t "$2" --arg k "$3" --arg v "$4" '{tool_name:$t,tool_input:{($k):$v}}' | bash "$HERE/hooks/$1.sh")"; case "$r" in *'"deny"'*) echo block ;; *) echo allow ;; esac; }
while IFS='|' read -r want guard tool field value; do [ -n "$want" ] && ok "$want: $value" "$(g "$guard" "$tool" "$field" "$value")" "$want"; done <<'EOF'
block|secret-guard|Read|file_path|/x/.env
block|secret-guard|Read|file_path|/x/.env.local
block|secret-guard|Read|file_path|/Users/a/.ssh/id_ed25519
block|secret-guard|Bash|command|cat .env
block|secret-guard|Bash|command|op read op://a/b/c
block|secret-guard|Bash|command|op item get x --reveal
block|secret-guard|Bash|command|echo $API_KEY
block|secret-guard|Bash|command|printenv
block|secret-guard|Bash|command|bws secret get 123
block|secret-guard|Bash|command|bws --output env secret list
block|secret-guard|Bash|command|bw get password x
block|secret-guard|Bash|command|pass-cli item view pass://a/b/c
block|secret-guard|Bash|command|pass-cli run --no-masking -- ./x
block|secret-guard|Bash|command|~/.local/bin/dcli read dl://a/b
allow|secret-guard|Bash|command|bws run -- npm start
allow|secret-guard|Bash|command|pass-cli run --env-file x -- npm start
block|secret-guard|Grep|path|/x/.env
allow|secret-guard|Read|file_path|/x/.env.example
allow|secret-guard|Read|file_path|/Users/a/.ssh/id_ed25519.pub
allow|secret-guard|Bash|command|node --env-file=.env run.mjs
allow|secret-guard|Bash|command|git status
block|secret-guard|Read|file_path|/Users/a/.op/service-account.env
block|secret-guard|Read|file_path|/x/prod.env
block|secret-guard|Read|file_path|/x/.envrc
block|secret-guard|Read|file_path|/Users/a/.aws/credentials
block|secret-guard|Bash|command|sed -n 1,5p .env
block|secret-guard|Bash|command|awk -F= '{print $2}' .env.local
block|secret-guard|Bash|command|cat ~/.op/service-account.env
block|secret-guard|Bash|command|cat ~/.ssh/work
block|secret-guard|Bash|command|cat server.key
block|secret-guard|Bash|command|git show HEAD~3:.env
block|secret-guard|Bash|command|git log -p -- .env
block|secret-guard|Bash|command|grep -rn "api_key" .
block|secret-guard|Bash|command|node -p process.env
block|secret-guard|Bash|command|node --env-file=.env -p "process.env.STRIPE_KEY"
block|secret-guard|Bash|command|node -e "console.log(process.env)"
block|secret-guard|Bash|command|python3 -c "print(os.environ)"
block|secret-guard|Bash|command|~/.local/bin/op read op://a/b/c
block|secret-guard|Bash|command|X=$(op read op://a/b/c)
block|secret-guard|Bash|command|op item get x --format json
block|secret-guard|Bash|command|export -p
allow|secret-guard|Bash|command|sed -i '' 's/^A=.*/A=op:\/\/x/' .env
allow|secret-guard|Bash|command|cut -d= -f1 .env
allow|secret-guard|Bash|command|grep -c KEY .env
allow|secret-guard|Bash|command|grep -rn "process.env" src
allow|secret-guard|Bash|command|grep -rn "password" src --exclude='.env*'
allow|secret-guard|Bash|command|git log --oneline -- .env
allow|secret-guard|Bash|command|cat ~/.ssh/config
allow|secret-guard|Bash|command|jq .key data.json
allow|secret-guard|Bash|command|cat src/environment.ts
allow|secret-guard|Bash|command|node -e "console.log(Object.keys(process.env).length, !!process.env.A_KEY)"
allow|secret-guard|Bash|command|set -euo pipefail; ls
allow|secret-guard|Bash|command|export FOO=1; ls
block|bridge-guard|Bash|command|launchctl bootout gui/501/com.mighty.bridge
block|bridge-guard|Bash|command|launchctl kickstart -k gui/501/com.mighty.bridge
block|bridge-guard|Bash|command|launchctl bootout gui/501
block|bridge-guard|Bash|command|~/system/bin/restart-bridge.sh
block|bridge-guard|Bash|command|pkill -f remote-control
block|bridge-guard|Bash|command|~/system/bin/bridge-app on
block|bridge-guard|Bash|command|"$HOME/system/bin/bridge-app" off
allow|bridge-guard|Bash|command|~/system/bin/bridge-app check
block|bridge-guard|Bash|command|launchctl bootout gui/$(id -u)
block|bridge-guard|Bash|command|launchctl kickstart -k "gui/$UID"
block|bridge-guard|Bash|command|pkill -f claude
block|bridge-guard|Bash|command|killall claude-bridge
block|bridge-guard|Bash|command|kill $(pgrep -f remote-control)
block|bridge-guard|Bash|command|kill -9 4242
block|bridge-guard|Bash|command|~/mighty-macmini/setup.sh remove
allow|bridge-guard|Bash|command|kill 42421
allow|bridge-guard|Bash|command|pkill -f "claude auth login"
allow|bridge-guard|Bash|command|launchctl kickstart -k gui/$(id -u)/com.mighty.backup
block|bridge-guard|Bash|command|rm ~/Library/LaunchAgents/com.mighty.bridge.plist
block|bridge-guard|Edit|file_path|/Users/a/Library/LaunchAgents/com.mighty.bridge.plist
allow|bridge-guard|Bash|command|launchctl print gui/501/com.mighty.bridge
allow|bridge-guard|Bash|command|launchctl kickstart -k gui/501/com.mighty.backup
allow|bridge-guard|Bash|command|tail ~/Library/Logs/mighty-bridge.err.log
allow|folder-guard|Bash|command|ls ~/code
EOF
r="$(jq -n --arg k "key $K end" '{tool_name:"Bash",tool_response:{stdout:$k,stderr:""}}' | bash "$HERE/hooks/secret-output-guard.sh" | jq -r .hookSpecificOutput.updatedToolOutput.stdout)"; ok "a key in the output is hidden" "$r" "key ***REDACTED-SECRET*** end"
# made-up keys, put together here so that no scanner takes this file for a leak. The output guard and the scan have to know them all
x() { printf "%0$1d" 0 | tr 0 "${2:-a}"; }; mkdir -p "$T/keys"
while read -r name key; do printf 'v: %s\n' "$key" > "$T/keys/f"; r="$(jq -n --arg k "$key" '{tool_name:"Bash",tool_response:{stdout:$k,stderr:""}}' | bash "$HERE/hooks/secret-output-guard.sh" | jq -r .hookSpecificOutput.updatedToolOutput.stdout)"
  "$HERE/bin/secret-scan.py" "$T/keys" >/dev/null; ok "knows a key from $name" "$? $r" "1 ***REDACTED-SECRET***"; done <<EOF
Anthropic sk-ant-$(x 30)
OpenAI sk-proj-$(x 30)
GitHub github_pat_$(x 40)
GitLab glpat-$(x 24)
npm npm_$(x 36)
Stripe sk_live_$(x 24)
Shopify shpat_$(x 32)
Google AIza$(x 35)
1Password ops_$(x 50)
AWS AKIA$(x 16 A)
EOF
"$HERE/bin/secret-scan.py" "$T/keys" >/dev/null; rm "$T/keys/f"
printf 'A_KEY=%s1\n' "$(x 24)" > "$T/keys/notes.md"; "$HERE/bin/secret-scan.py" "$T/keys" >/dev/null; ok "the scan knows a line from an env file" "$?" 1
printf '{"password": "%s"}\n' "$(x 20)" > "$T/keys/notes.md"; "$HERE/bin/secret-scan.py" "$T/keys" >/dev/null; ok "and a password in JSON" "$?" 1
printf 'A_KEY=op://vault/item/field-number-1\nB_KEY=$OTHER_KEY_NUMBER_12345678\nMAX_TOKEN=5\n' > "$T/keys/notes.md"; "$HERE/bin/secret-scan.py" "$T/keys" >/dev/null; ok "and leaves pointers alone" "$?" 0
ok "normal output is left alone" "$(jq -n '{tool_name:"Bash",tool_response:{stdout:"hello",stderr:""}}' | bash "$HERE/hooks/secret-output-guard.sh")" ""

echo; [ $bad = 0 ] && echo "ALL PASSED" || { echo "$bad WRONG"; exit 1; }
