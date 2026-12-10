#!/bin/zsh
# Nightly on the server (com.nicholai.stacks-backup): copies Stacks' books, covers and database into
# $STACKS_BACKUP_DIR (set in the repo's .env; e.g. a synced, off-site folder), keeping a dated history:
#   files/, covers/                 the books and covers as they are now
#   stacks.db                       the latest database
#   history/stacks-YYYY-MM-DD.db    that night's database; the newest $STACKS_BACKUP_KEEP (default 30) are kept
#   history/removed-YYYY-MM-DD/     book files and covers deleted or replaced that night; the newest $STACKS_BACKUP_KEEP
#                                   such nights are kept
# The database is copied with SQLite's backup command (a running server can't leave a half-written copy) and checked
# before it replaces the last one. A failed run exits non-zero and says "backup FAILED" in the log; when
# STACKS_HEARTBEAT is set (a command, e.g. a heartbeat script), it is run after every run as
# `$STACKS_HEARTBEAT stacks-backup <exit status> 24 [note]`, so a failure or a missed night shows up elsewhere.
set -euo pipefail
cd "${0:A:h}/.."
if [ -f .env ]; then set -a; . ./.env; set +a; fi
src="${STACKS_BACKUP_SRC:-$HOME/Stacks}"
db="${STACKS_BACKUP_DB:-$HOME/Library/Application Support/stacks/stacks.db}"
dest="${STACKS_BACKUP_DIR:-$HOME/StacksBackup}"
keep="${STACKS_BACKUP_KEEP:-30}"
day="${STACKS_BACKUP_DAY:-$(date '+%Y-%m-%d')}"
step="starting"

report() {
  local rc=$1 note=""
  if (( rc != 0 )); then
    note="failed while $step (exit $rc)"
    echo "$(date '+%Y-%m-%d %H:%M') backup FAILED: $note" >&2
  fi
  if [[ -n ${STACKS_HEARTBEAT:-} ]]; then
    ${=STACKS_HEARTBEAT} stacks-backup "$rc" 24 ${note:+"$note"} || echo "heartbeat not recorded" >&2
  fi
}
trap 'report $?' EXIT

[[ $keep == <1-> ]] || { echo "STACKS_BACKUP_KEEP must be a whole number above 0, not '$keep'" >&2; exit 2; }
[[ -f $db ]] || { step="finding the database"; echo "no database at $db" >&2; exit 1; }
mkdir -p "$dest/history"

# Mirrors $src/<dir> into $dest/<dir>, first moving any copy that is about to be deleted or replaced into that night's
# history. (macOS's rsync skips deletions when given --backup, so this is done by hand.) A missing source folder fails
# the run rather than emptying the backup.
mirror() {
  local dir=$1 from=$src/$1 to=$dest/$1 f rel
  [[ -d $from ]] || { echo "no folder at $from" >&2; return 1; }
  if [[ -d $to ]]; then
    for f in "$to"/**/*(ND.); do
      rel=${f#$to/}
      if [[ ! -f $from/$rel || $(stat -f '%z %m' "$from/$rel") != $(stat -f '%z %m' "$f") ]]; then
        local kept="$dest/history/removed-$day/$dir/$rel"
        # A second run the same night keeps both earlier copies.
        [[ -e $kept ]] && kept="$kept.$(date '+%H%M%S')"
        mkdir -p "${kept:h}" || return
        mv -f "$f" "$kept" || return
      fi
    done
  fi
  rsync -a --delete "$from/" "$to/"
}
# zsh skips the EXIT trap when a function fails under `set -e`, so each call exits by hand (and the function returns
# at its first failure, since `set -e` is off inside a call on the left of `||`).

step="copying book files"
mirror files || exit $?
step="copying covers"
mirror covers || exit $?

step="copying the database"
rm -f "$dest/stacks.db.tmp"
/usr/bin/sqlite3 "$db" ".backup '$dest/stacks.db.tmp'"
step="checking the copied database"
[[ $(/usr/bin/sqlite3 "$dest/stacks.db.tmp" 'PRAGMA integrity_check') == ok ]]
mv "$dest/stacks.db.tmp" "$dest/stacks.db"
cp "$dest/stacks.db" "$dest/history/stacks-$day.db"

step="pruning old history"
# Names sort by date, so everything after the newest $keep goes.
# The glob sorts and slices (no word splitting, so a path with spaces is safe).
rm -f -- "$dest"/history/stacks-<->-<->-<->.db(.NOn[$((keep + 1)),-1])
rm -rf -- "$dest"/history/removed-<->-<->-<->(/NOn[$((keep + 1)),-1])

echo "$(date '+%Y-%m-%d %H:%M') backed up $(ls "$dest/files" | wc -l | tr -d ' ') files; $(print -l "$dest"/history/stacks-*.db(N) | wc -l | tr -d ' ') dated databases kept"
