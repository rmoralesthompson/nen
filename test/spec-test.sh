#!/usr/bin/env bash
# spec new: which number a spec gets, and what else can claim one.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

# plain <name> [spec file...]: a repository on main whose one commit holds these files.
plain() {
  local dir=$SCRATCH/$1 file; shift
  git init -q -b main "$dir" && cd "$dir" || exit 1
  git config user.name t && git config user.email t@example.invalid
  base_toml > nen.toml
  for file in "$@"; do mkdir -p "$(dirname "$file")" && echo x > "$file"; done
  git add -A && git commit -q --allow-empty -m start
}
# gives <name> <path> <title>: spec new prints that path and nothing else, and the file is there.
gives() {
  local got; got=$("$NEN" spec new "$3" 2>"$SCRATCH/said")
  if [ "$got" = "$2" ] && [ -s "$2" ]; then pass; else fail "$1: got ${got:-nothing}, wanted $2"; cat "$SCRATCH/said" >&2; fi
}
refuses() { local name=$1; shift; want 2 "$name" "$NEN" spec new Kite; holds "$name: nothing is written" test -z "$(git status --porcelain)"; }

the_next_number() {
  plain first; gives "the first spec" latent/0001-a-kite-that-flies-in-2-m-s.md "A kite: that FLIES (in 2 m/s)"
  holds "without a remote there is no fetch to speak of" test ! -s "$SCRATCH/said"
  gives "the next one" latent/0002-spec.md "凧"
  gives "a number is above the highest, not in a gap" latent/0003-kite.md Kite; rm latent/0002-spec.md; gives "nor in one that was left" latent/0004-kite.md Kite
  gives "eight is not octal" latent/0005-a.md a; mkdir latent/0008-folder; gives "a folder claims its number" latent/0009-b.md b
  touch latent/notes.md latent/98765-long.md latent/2026-12.md latent/12-short.md; gives "other names claim what they start with, or nothing" latent/2027-c.md c
  gives "a long title" "latent/2028-$(printf 'k%.0s' {1..60}).md" "$(printf 'k%.0s' {1..200})"
  mkdir sub && cd sub && want 0 "from a subdirectory" "$NEN" spec new Deep; cd ..; holds "it goes to the same folder" test -f latent/2029-deep.md
  plain full latent/9999-last.md; refuses "after 9999"
  plain titles; want 2 "a title of two lines" "$NEN" spec new $'a\nb'; want 2 "a title that hides something" "$NEN" spec new $'a\e[8mb'; want 2 "a blank title" "$NEN" spec new ' '; holds "and nothing is written" test ! -e latent
}

what_it_writes() {
  plain draft; gives "a spec" latent/0001-kite.md Kite; git checkout -q -b work; commit
  want 2 "a draft cannot be approved as it is" "$NEN" begin latent/0001-kite.md --slice S1 --review-calls 0; says "because it has no command" "no command"
  sed -i.bak 's/^# one command.*/true/' latent/0001-kite.md && rm latent/0001-kite.md.bak && commit
  want 0 "with a command it can" "$NEN" begin latent/0001-kite.md --slice S1 --review-calls 0
}

other_places() {
  plain places latent/0001-a.md
  git checkout -q -b far; mkdir -p latent; echo x > latent/0007-far.md; commit; git checkout -q main
  gives "a number on another branch" latent/0008-b.md b
  git worktree add -q -b side "$SCRATCH/side" main; mkdir -p "$SCRATCH/side/latent"; touch "$SCRATCH/side/latent/0011-c.md"
  gives "a number in another worktree, not committed" latent/0012-d.md d
  git worktree add -q -b unmounted "$SCRATCH/usb" main; mv "$SCRATCH/usb" "$SCRATCH/usb-away"; want 0 "a worktree that is out of reach" "$NEN" spec new z; says "is named" "$SCRATCH/usb"; rm latent/0013-z.md
  git clone -q "$SCRATCH/places" "$SCRATCH/clone"; git checkout -q -b pushed; echo x > latent/0020-later.md; commit; git checkout -q main; cd "$SCRATCH/clone"
  gives "a number pushed since the last fetch" latent/0021-e.md e
  git remote set-url origin "$SCRATCH/nowhere"; gives "without its remote" latent/0022-f.md f
  holds "it says what it could not see" grep -q fetch "$SCRATCH/said"
  cd "$SCRATCH/places"; chmod 000 "$SCRATCH/side/latent"
  if ls "$SCRATCH/side/latent" >/dev/null 2>&1; then echo "  not tried: a folder this user cannot read, because root reads everything"; else want 2 "a folder that cannot be read is not an empty one" "$NEN" spec new g; fi
  chmod 755 "$SCRATCH/side/latent"; rm -r "$SCRATCH/side/latent"; touch "$SCRATCH/side/latent"
  want 2 "nor is a file in its place" "$NEN" spec new h
  plain lost latent/0003-a.md; git checkout -q -b gone; echo x > latent/0009-b.md; commit
  local tree; tree=$(git rev-parse gone:latent); git checkout -q main; rm -f ".git/objects/${tree:0:2}/${tree:2}"
  refuses "a branch that cannot be read is not an empty one"
}

# A clone with --depth or --single-branch is set up to fetch its main branch alone.
main_only() {
  plain source latent/0001-a.md; git clone -q "$SCRATCH/source" "$SCRATCH/second"
  git checkout -q -b far; echo x > latent/0007-far.md; commit; git checkout -q main
  git clone -q --depth 1 "file://$SCRATCH/source" "$SCRATCH/clone"; cd "$SCRATCH/clone"; local set; set=$(git config --get-all remote.origin.fetch)
  holds "the clone fetches main alone" test "$set" = "+refs/heads/main:refs/remotes/origin/main"
  gives "a number on a branch that the clone does not fetch" latent/0008-b.md b
  cd "$SCRATCH/source"; git checkout -q -b later; echo x > latent/0020-later.md; commit; git checkout -q main; cd "$SCRATCH/clone"
  gives "one pushed there since the last fetch" latent/0021-c.md c
  cd "$SCRATCH/second"; git config user.name t; git config user.email t@example.invalid; git checkout -q -b side; echo x > latent/0030-side.md; commit; git checkout -q main; cd "$SCRATCH/clone"
  git remote add -t main second "file://$SCRATCH/second"; gives "one on a second remote" latent/0031-d.md d
  holds "nothing was said, because every fetch worked" test ! -s "$SCRATCH/said"
  holds "what the clone fetches by itself is as it was" test "$(git config --get-all remote.origin.fetch)" = "$set" -a "$(git config --get-all remote.second.fetch)" = "+refs/heads/main:refs/remotes/second/main"
  git remote set-url second "file://$SCRATCH/nowhere"; cd "$SCRATCH/source"; git checkout -q later; echo x > latent/0040-last.md; commit; cd "$SCRATCH/clone"
  gives "with one remote out of reach, the other still counts" latent/0041-e.md e
  holds "and it says what it could not see" grep -q fetch "$SCRATCH/said"
}

the_folders() {
  plain two latent/0002-a.md docs/done/0005-b.md; gives "only latent counts by itself" latent/0003-c.md c
  with_toml 'specs = "plans/open docs/done"'; gives "with others named, all of them count" plans/open/0006-d.md d
  git add -A; git commit -q -m more; git rm -q -r --cached docs; rm -r docs; git commit -q -m less; gives "and the new one goes to the first" plans/open/0007-e.md e
  git checkout -q -b old HEAD~1; git checkout -q main; mv plans/open/0006-d.md plans/open/x.md; gives "folders are read on branches too" plans/open/0008-f.md f
  local bad; for bad in '' ' ' '/etc' '../up' 'a/../../b' 'a//b' './a' 'a/' '-r'; do
    with_toml "specs = \"$bad\""; want 2 "a folder that is none: '$bad'" "$NEN" spec new g
  done
  holds "nothing is written outside" test ! -e "$SCRATCH/up" -a ! -e "$SCRATCH/b"
  plain linked; mkdir "$SCRATCH/target"; ln -s "$SCRATCH/target" latent; want 2 "a folder that is a link" "$NEN" spec new Kite
  with_toml 'specs = "latent/deep"'; want 2 "a folder below a link" "$NEN" spec new Kite
  holds "nothing is written through it" test -z "$(ls -A "$SCRATCH/target")"
  with_toml 'specs = "a/b/c"'; gives "a folder three deep" a/b/c/0001-kite.md Kite
}

at_once() {
  plain race; git worktree add -q -b other "$SCRATCH/race2"; local n
  for n in $(seq 6); do
    (cd "$SCRATCH/race" && "$NEN" spec new "a $n") >> "$SCRATCH/a.$n" 2>&1 &
    (cd "$SCRATCH/race2" && "$NEN" spec new "b $n") >> "$SCRATCH/b.$n" 2>&1 &
  done; wait
  holds "two worktrees reserving at once get twelve different numbers" test "$(cat "$SCRATCH"/[ab].* | sed -n 's|^latent/\([0-9]*\)-.*|\1|p' | sort -u | wc -l)" -eq 12
  holds "without a gap" test -e "$(ls "$SCRATCH"/race*/latent/0012-*.md)"
}

the_lock() {
  plain held; mkdir -p .git/nen
  python3 -c 'import fcntl,sys,time; f=open(sys.argv[1],"w"); fcntl.flock(f,fcntl.LOCK_EX); open(sys.argv[2],"w"); time.sleep(60)' .git/nen/lock "$SCRATCH/ready" & local pid=$!
  for _ in $(seq 100); do [ -e "$SCRATCH/ready" ] && break; sleep 0.1; done
  want 2 "a lock that is never given up" "$NEN" spec new Kite; holds "nothing is written" test ! -e latent
  kill $pid; wait $pid 2>/dev/null; gives "once it is" latent/0001-kite.md Kite
}

wrong_usage() {
  plain usage; local bad
  for bad in "spec" "spec old" "spec new" "spec new --json a" "spec new a b"; do want 64 "wrong usage: $bad" "$NEN" $bad; done
  want 64 "an empty title" "$NEN" spec new ''
  want 0 "help" "$NEN" spec new --help; says "help" "spec new"; want 0 "help for the group" "$NEN" spec --help; says "help for the group" "spec new"; holds "wrong usage writes nothing" test ! -e latent
}

"$NEN" commands >/dev/null || { echo "nen does not build or start" >&2; exit 1; }
[ $# -gt 0 ] || set -- the_next_number what_it_writes other_places main_only the_folders at_once the_lock wrong_usage
together "$@"
done_testing
