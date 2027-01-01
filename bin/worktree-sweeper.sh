#!/bin/bash
# Every night: clean up the git worktrees that finished sessions leave behind in ~/code. A session that works next to another
# one makes its own copy of the project (a worktree) and should remove it when it's done, but sessions get closed early.
#
#   touched in the last 2 days, or in use           left alone
#   its work is in the main branch on GitHub,       removed, with its branch
#     and nothing in it is unsaved
#   anything else, once it's 14 days old            never removed; listed in ~/system/worktree-report.md, and an alert on Mondays
#
# It also lists old leftover/ branches: work a session set aside because it looked dead.
#
#   worktree-sweeper.sh            what runs at night
#   worktree-sweeper.sh --dry-run  only say what it would do
set -uo pipefail
REPORT="$HOME/system/worktree-report.md"; DRY=0; [ "${1:-}" = "--dry-run" ] && DRY=1
now=$(date +%s); removed=(); stale=()
# A project's own git settings can name programs to run. At night, in every folder, none of them should.
git() { command git -c core.sshCommand=ssh -c core.fsmonitor=false -c core.hooksPath=/dev/null "$@"; }

newest() {  # when a file in it last changed, not counting what tools generate
  find "$1" \( -name node_modules -o -name .next -o -name .git -o -name build -o -name dist \) -prune -o -type f -print0 2>/dev/null \
    | xargs -0 stat -f %m 2>/dev/null | sort -n | tail -1; }
in_use() { lsof -a -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | grep -qF "$1"; }
own_env() {  # git ignores .env files, so removing a worktree would lose one that is nowhere else
  local f; while IFS= read -r -d '' f; do cmp -s "$1/$f" "$2/$f" || return 0
  done < <(git -C "$1" ls-files -z --others --ignored --exclude-standard -- '.env*' '**/.env*' 2>/dev/null); return 1; }

for repo in "$HOME"/code/*/; do
  repo=${repo%/}; [ -d "$repo/.git" ] || continue      # a worktree has a .git file, not a folder: its main project handles it
  list=$(git -C "$repo" worktree list --porcelain | awk '/^worktree /{p=substr($0,10)} /^branch /{print substr($0,8) "\t" p} /^detached/{print "-\t" p}' | tail -n +2)
  [ -n "$list" ] || continue
  git -C "$repo" fetch -q origin 2>/dev/null || true
  def=$(git -C "$repo" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main)
  git -C "$repo" rev-parse -q --verify "$def" >/dev/null || continue
  while IFS=$'\t' read -r b p; do
    [ -d "$p" ] || continue
    br=""; [ "$b" = - ] || br=${b#refs/heads/}; [ "$br" = "${def#origin/}" ] && continue
    m=$(newest "$p"); m=${m:-$now}; name="$(basename "$repo"): $p"
    if [ $((now - m)) -lt 172800 ] || in_use "$p"; then continue; fi
    head=$(git -C "$p" rev-parse HEAD); ahead=$(git -C "$repo" rev-list --count "$def..$head"); merged=0
    if [ "$ahead" = 0 ]; then merged=1
    else      # merged as one squashed commit: merging it again would change nothing
      t=$(git -C "$repo" merge-tree --write-tree "$def" "$head" 2>/dev/null | head -1)
      [ -n "$t" ] && [ "$t" = "$(git -C "$repo" rev-parse "$def^{tree}")" ] && merged=1
    fi
    if [ $merged = 1 ] && [ -z "$(git -C "$p" status --porcelain 2>&1)" ] && ! own_env "$p" "$repo"; then
      if [ $DRY = 1 ]; then removed+=("$name")
      elif git -C "$repo" worktree remove "$p"; then removed+=("$name"); [ -z "$br" ] || git -C "$repo" branch -q -D "$br"; fi
    elif [ $((now - m)) -ge 1209600 ]; then stale+=("$name ($(((now - m) / 86400)) days, $ahead commits not in main)"); fi
  done <<< "$list"
done

# Work a session judged dead is saved on a leftover/ branch before it is cleared out. Listed after 30 days, deleted only with a yes.
old=()
for repo in "$HOME"/code/*/; do
  repo=${repo%/}; [ -d "$repo/.git" ] || continue
  git -C "$repo" fetch -q --prune origin '+refs/heads/leftover/*:refs/remotes/origin/leftover/*' 2>/dev/null || true
  while read -r t b; do
    if [ -n "$b" ] && [ $(((now - t) / 86400)) -ge 30 ]; then old+=("$(basename "$repo"): ${b#origin/} ($(((now - t) / 86400)) days)"); fi
  done < <(git -C "$repo" for-each-ref --format='%(committerdate:unix) %(refname:short)' refs/remotes/origin/leftover)
done

{ echo "# Leftover worktrees, $(date '+%Y-%m-%d %H:%M')"; echo; echo "Removed (merged, nothing unsaved): ${#removed[@]}"
  for r in ${removed[@]+"${removed[@]}"}; do echo "- $r"; done
  echo; echo "Need a decision (work that isn't in main, or isn't saved): ${#stale[@]}"
  for s in ${stale[@]+"${stale[@]}"}; do echo "- $s"; done
  echo; echo "Old work that was set aside on a branch, 30 days or more ago. Delete these on GitHub if the owner says yes: ${#old[@]}"
  for o in ${old[@]+"${old[@]}"}; do echo "- $o"; done; } > "$REPORT.new"
if [ $DRY = 1 ]; then cat "$REPORT.new"; rm "$REPORT.new"; exit 0; fi
mv "$REPORT.new" "$REPORT"
if [ "$(date +%u)" = 1 ] && [ $((${#stale[@]} + ${#old[@]})) -gt 0 ]; then      # no project names: alerts can be read by anyone with the topic
  "$HOME/system/bin/notify" "$((${#stale[@]} + ${#old[@]})) leftover piece(s) of unfinished work on your Mini. Ask any session: \"what is in the worktree report?\""
fi
exit 0
