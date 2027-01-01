#!/bin/bash
# Hourly mirror of this Mini's Claude setup into a private GitHub repo (~/.mighty-backup).
# ALLOWLIST by construction (copy in, never gitignore out), and a scan before every push. The scan knows common kinds of
# secrets, not every one, so passwords and keys don't belong in notes, rules or settings to begin with.
# Backs up what exists nowhere else: global CLAUDE.md, settings, memory, ~/system docs and tooling.
# Projects in ~/code have their own GitHub repos.
set -euo pipefail
export GIT_TERMINAL_PROMPT=0      # a GitHub sign-in that ran out is a failure, not a question
REPO="$HOME/.mighty-backup"
C="$HOME/.claude"
[ -d "$REPO/.git" ] || { echo "backup: $REPO is not a git clone" >&2; exit 78; }
mkdir -p "$REPO/claude/memory" "$REPO/system/bin" "$REPO/system/hooks"

cp "$C/CLAUDE.md" "$REPO/claude/CLAUDE.md" 2>/dev/null || true
/usr/bin/python3 - "$C/settings.json" "$REPO/claude/settings.json" <<'PY'
import json, sys      # the names in "env", not the values: people keep keys there
d = json.load(open(sys.argv[1]))
if isinstance(d.get("env"), dict): d["env"] = {k: "(not in the backup)" for k in d["env"]}
open(sys.argv[2], "w").write(json.dumps(d, indent=2) + "\n")
PY
# Every project's auto-memory folder (~/.claude/projects/<dir>/memory).
for m in "$C"/projects/*/memory; do
  [ -d "$m" ] || continue
  n=$(basename "$(dirname "$m")"); mkdir -p "$REPO/claude/memory/$n"
  rsync -a --delete "$m/" "$REPO/claude/memory/$n/"
done
# Personal skills, if any. Not synced/: Claude downloads those from your account by itself.
rm -rf "$REPO/claude/skills/synced"
for k in "$HOME/.claude/skills" "$HOME/code/.claude/skills"; do [ -d "$k" ] || continue
  mkdir -p "$REPO/claude/skills"; rsync -a --exclude=/synced/ "$k/" "$REPO/claude/skills/"; done

# Workspace-root docs in ~/code (project index, routines): no project repo holds them.
mkdir -p "$REPO/code-root"; rsync -a --delete --include='*.md' --exclude='*' "$HOME/code/" "$REPO/code-root/"

# ~/system: docs and config (md, txt, conf) recursively, minus staging; every file in bin/.
rsync -a --delete --prune-empty-dirs --exclude='staging/' --exclude='bin/' --exclude='hooks/' --exclude='/notify.conf' \
  --include='*/' --include='*.md' --include='*.txt' --include='*.conf' --exclude='*' "$HOME/system/" "$REPO/system/"
rm -f "$REPO/system/notify.conf"      # the ntfy topic works like a password
rsync -a --delete "$HOME/system/bin/" "$REPO/system/bin/"; rsync -a --delete "$HOME/system/hooks/" "$REPO/system/hooks/"

# Safety floor: never commit a secret-shaped file even if one slipped into a source folder.
if find "$REPO" -path "$REPO/.git" -prune -o \( -name '*.pem' -o -name '*.key' -o -name '.env' -o -name '.env.*' \
     -o -name '*.env' -o -name '.credentials*' -o -name 'service-account*' \) -print | grep -q .; then
  echo "ABORT: secret-shaped file in the backup tree" >&2; exit 1
fi
"$HOME/system/bin/secret-scan.py" "$REPO" >&2 || { echo "ABORT: something in the backup looks like a secret (named above); nothing was pushed" >&2; exit 1; }

cd "$REPO"
git add -A
git diff --cached --quiet || git commit -q -m "backup: $(date '+%Y-%m-%d %H:%M:%S')"
# Always push, also with nothing new: an earlier push may have failed.
git push -q origin HEAD; touch .git/last-ok
echo "backed up + pushed."
