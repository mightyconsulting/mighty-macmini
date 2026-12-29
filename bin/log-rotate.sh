#!/bin/bash
# Truncate oversized Claude bridge logs in place.
#
# The bridge is a launchd agent whose stdout/stderr fds stay open for the life
# of the process, and it is never restarted for this (that ends every live
# session). So rotation cannot mv-and-recreate: the only safe operation on a
# held fd is truncate-to-zero, which works because launchd opens these O_APPEND.
# A tail is preserved to <log>.1 first so recent context survives.

MAX=209715200   # truncate above 200 MB
KEEP=5242880    # preserve last 5 MB
LOGDIR="$HOME/Library/Logs"
SELFLOG="$LOGDIR/mighty-log-rotate.log"

ts() { date "+%Y-%m-%d %H:%M:%S"; }

for f in "$LOGDIR"/mighty-bridge*.log; do
  [ -f "$f" ] || continue
  case "$f" in *.1|*.gz) continue ;; esac
  sz=$(stat -f%z "$f" 2>/dev/null) || continue
  [ "$sz" -gt "$MAX" ] || continue
  tail -c "$KEEP" "$f" > "$f.1" 2>/dev/null
  : > "$f"
  echo "$(ts) truncated $(basename "$f") from $sz bytes (kept last $KEEP in .1)" >> "$SELFLOG"
done

# keep this script's own log from becoming the problem it solves
slf=$(stat -f%z "$SELFLOG" 2>/dev/null || echo 0)
[ "$slf" -gt 1048576 ] && : > "$SELFLOG"
exit 0
