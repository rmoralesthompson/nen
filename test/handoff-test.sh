#!/usr/bin/env bash
# handoff: what is written, what reads back, and which one the work goes on from. test/revisions/ holds a made-up
# one of the older kind, and what is to be printed for it.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
KITE=kite-light-wind--20261201T080000Z.md

# place <name>: a repository on branch work that ignores handoff/.
place() {
  git init -q -b work "$SCRATCH/$1" && cd "$SCRATCH/$1" || exit 1
  git config user.name t && git config user.email t@example.invalid
  echo /handoff/ > .gitignore; git add -A; git commit -q -m start
}
older() { mkdir -p handoff; cp "$ROOT/test/revisions/$KITE" "handoff/${1:-$KITE}"; }
h() { "$NEN" handoff "$@"; }
# made <title> [option...]: creates one and keeps its path in $file.
made() { local title=$1; shift; file=$(echo "details of $title" | h create --title "$title" --details - "$@") && [ -f "$file" ] || fail "create $title"; }
# edited <sed program> <name>: one of the older kind with that change.
edited() { mkdir -p handoff; sed "$1" "$ROOT/test/revisions/$KITE" > "handoff/$2"; }

create() {
  place create; printf 'Ask: a kite.\n\n- Handoff: Done\n# Title: no\n--- end of handoff ---\n\n' > "$SCRATCH/details"
  file=$(h create --title ' A Kite: 2 m/s ' --details "$SCRATCH/details" --next 'sew: the sail'); holds "create prints the path" test -f "$file"
  want 0 "a handoff reads back" h current "$file"; says "the title" "# A Kite: 2 m/s"; says "the branch" "- Branch: work"; says "the next step" "- Next: sew: the sail"
  h current "$file" > "$SCRATCH/view"; holds "current prints the file" cmp "$file" "$SCRATCH/view"
  holds "the details are kept to the byte" cmp "$SCRATCH/details" <(tail -c "$(wc -c < "$SCRATCH/details")" "$file")
  holds "git does not see it" test -z "$(git status --porcelain)"
  before=$(cksum "$file"); for n in 1 2 3; do made 'A Kite: 2 m/s'; done
  holds "the same title at the same time is another file" test "$(ls handoff | wc -l)" -eq 4 -a "$(cksum "$file")" != "$before"
  local s n; for s in 0 1 2 3 4 5 6 7 8; do n=$(date -u -d "+$s seconds" +%Y%m%dT%H%M%SZ)-full; touch "handoff/$n.md"; for n in "$n"-{2..99}.md; do : > "handoff/$n"; done; done
  want 2 "no name left" h create --title=Full --details="$SCRATCH/details"; rm handoff/*-full*; want 0 "a name left" h create --title=Full --details="$SCRATCH/details"
  mkdir sub; cd sub; echo x | h create --title Deep --details - >/dev/null; cd ..; holds "goes to the same folder" test -n "$(ls handoff/*-deep.md)"; want 0 "from a subdirectory" h current handoff/"$(basename "$file")"
  file=$(printf 'no newline' | h create --title x --details - --branch other/one); holds "another branch" grep -qx -- '- Branch: other/one' "$file"
  holds "a last line without an end gets one" test -z "$(tail -c1 "$file")"
}
create_refuses() {
  place refusals; no() { local name=$1; shift; want 2 "$name" h "$@"; holds "$name: nothing is written" test ! -e handoff; }
  echo text > text; printf ' \n\n' > blank; printf 'a\e[8mb\n' > hidden; head -c 16384 /dev/zero | tr '\0' x > long
  no "empty details" create --title a --details blank; no "hidden text" create --title a --details hidden
  no "details that a kickoff cannot carry" create --title a --details long; no "details that are not there" create --title a --details nowhere
  no "a title of two lines" create --title $'a\n- Branch: b' --details text; no "a next step of two lines" create --title a --details text --next $'a\n- Follows: b'
  no "no name for a branch" create --title a --details text --branch 'a b'; no "nor two lines" create --title a --details text --branch $'a\nb'
  git checkout -q --detach; no "a detached HEAD without --branch" create --title a --details text; git checkout -q work
  echo > .gitignore; no "a handoff that git would commit" create --title a --details text; says "it says what to do" ".gitignore"; echo /handoff/ > .gitignore
  mkdir "$SCRATCH/away"; ln -s "$SCRATCH/away" handoff; echo handoff > .gitignore
  want 2 "a handoff folder that is a link" h create --title a --details text; holds "nothing is written through it" test -z "$(ls -A "$SCRATCH/away")"
  local bad; for bad in "handoff" "handoff close" "handoff create" "handoff create --title a" "handoff create --details text" "handoff create a --title a --details text" "handoff resolve x" "handoff current --done" "handoff update a b" "handoff update --title b" "handoff update --details"; do want 64 "wrong usage: $bad" "$NEN" $bad; done
}

the_older_kind() {
  place kinds; older; cp "handoff/$KITE" "$SCRATCH/before"
  h current "handoff/$KITE" > "$SCRATCH/view"; holds "it reads back to the byte" cmp "$ROOT/test/revisions/kite.view" "$SCRATCH/view"
  holds "it is the one to resume" test "$(h resolve 2>/dev/null)" = "handoff/$KITE"
  want 0 "it is in progress" h resolve; says "which is said" "in progress"
  h kickoff > "$SCRATCH/kick" 2>/dev/null; holds "a kickoff carries it to the byte" cmp "$ROOT/test/revisions/kite.view" <(sed -n '/^--- handoff /,/^--- end of handoff /p' "$SCRATCH/kick" | sed '1d;$d')
  file=$(h update "handoff/$KITE" --next 'tie the tail'); holds "update writes a new file" test -f "$file" -a "$file" != "handoff/$KITE"
  want 0 "which reads" h current "$file"; says "its title is carried" "# Kite: light wind"; says "its branch" "- Branch: work"; says "its base" "- Base: $(printf 'a%.0s' {1..40})"; says "the new next step" "- Next: tie the tail"; says "it is open" "- Handoff: Open"
  holds "its details are carried to the byte" cmp <(sed -n '/^## Details:$/,$p' "$ROOT/test/revisions/kite.view" | sed '1d;$d' | head -c -1) <(sed '1,/^$/d' "$file" | sed '1,/^$/d')
  h current "handoff/$KITE" >/dev/null 2>&1; want 2 "a kickoff of what has a newer version" h kickoff "handoff/$KITE"; says "names the newer one" "$file"; want 2 "a second update of the same file" h update "handoff/$KITE"
  holds "the file is unchanged" cmp "$SCRATCH/before" "handoff/$KITE"; holds "and nothing else is beside it" test "$(ls -A handoff | wc -l)" -eq 2
  holds "the new one is the one to resume" test "$(h resolve)" = "$file"
  want 0 "the old one still reads" h current "handoff/$KITE"; says "with the newer one named" "$file"
  h update "handoff/$KITE" 2>/dev/null; place carried; older; file=$(h update); want 0 "its next phase" h current "$file"; says "is the next step" "- Next: Testing"
}
# Another program may go on with its own file after nen has followed it. Then neither may win in silence.
the_older_one_changes() {
  place moved; older; file=$(h update); sed -i.bak 's/light wind — 2/light wind — 3/' "handoff/$KITE"; rm handoff/*.bak
  want 0 "a file that changed since" h resolve; says "the open one comes first" "$file"
  want 0 "can be followed again" h update "handoff/$KITE"; want 2 "and then there are two" h resolve; says "it names one" "$file"
}

broken_files() {
  place broken; no() { want 2 "refused: $1" h current handoff/b--20261201T080000Z.md; says "it names the file" "b--20261201T080000Z.md"; }
  local n total; total=$(wc -l < "$ROOT/test/revisions/$KITE"); mkdir handoff
  for n in 0 1 3 4 12 24 25 28 $((total - 14)) $((total - 2)) $((total - 1)); do head -n "$n" "$ROOT/test/revisions/$KITE" > handoff/b--20261201T080000Z.md; no "cut after line $n of $total"; done
  head -c -1 "$ROOT/test/revisions/$KITE" > handoff/b--20261201T080000Z.md; no "cut by one byte"
  edit() { edited "$2" b--20261201T080000Z.md; if cmp -s handoff/b--20261201T080000Z.md "$ROOT/test/revisions/$KITE"; then fail "the edit changed nothing: $1"; fi; no "$1"; }
  edit "another status on top" '3s/In Progress/Open/'; edit "an unknown status" 's/In Progress/Paused/'; edit "another branch on top" '5s/work/play/'
  edit "another title on top" '1s/Kite/Boat/'; edit "another detail on top" '8s/2 m/9 m/'; edit "no details" 's/^## Details:$/## Detail/'; edit "what current prints of one" 's/^## Revision:$/## Revision: 3/'; edit "a field twice" '3p'; edit "an unknown field" '3s/Status/State/'
  edit "a revision that is gone" '/^### Revision 2$/d'; edit "a revision that is not listed" '/^- 2_/d'; edit "revisions out of order" 's/^### Revision 2$/### Revision 4/'; edit "a list out of order" 's/^- 2_/- 5_/'; edit "no list" '/^- [123]_/d'
  rm handoff/*; made Mine
  mine() { cp "$file" "$SCRATCH/good"; sed -i.bak "$2" "$file"; rm handoff/*.bak; if cmp -s "$file" "$SCRATCH/good"; then fail "the edit changed nothing: $1"; fi; want 2 "refused: $1" h current "$file"; cp "$SCRATCH/good" "$file"; }
  mine "no title" '1s/^# //'; mine "a status nen does not write" 's/Open/Paused/'; mine "no status" '/^- Handoff/d'; mine "no branch" '/^- Branch/d'; mine "an unknown field" 's/^- Branch/- Brunch/'; mine "a field twice" '/^- Branch/p'; mine "no line between" '2d'; mine "text for a line between" '/^- Branch/{n;s/^$/x/}'
  head -c -1 "$SCRATCH/good" > "$file"; want 2 "refused: cut by one byte" h current "$file"
  cp "$SCRATCH/good" "$file"; echo nonsense > handoff/kite--20261201T080001Z.md
  want 2 "one that does not read stops resolve" h resolve; says "and is named" "kite--20261201T080001Z.md"
  want 2 "and update" h update "$file"; want 0 "but not reading another by name" h current "$file"; says "which says what it could not tell" "could not tell"; want 2 "nor a kickoff, which could be out of date" h kickoff "$file"
  rm handoff/kite*; echo notes > handoff/README.md; want 0 "a file that is no handoff by its name is left alone" h resolve
  ln -s "$(basename "$file")" handoff/link--20261201T080002Z.md; want 2 "a link is not a handoff" h resolve
}

which_one() {
  place none; want 2 "none, without a folder" h resolve; holds "resolve makes none" test ! -e handoff
  made One; one=$file; holds "one" test "$(h resolve)" = "$one"; made Else --branch other; holds "one beside another branch's" test "$(h resolve)" = "$one"
  want 0 "current needs no name" h current; says "it is that one" "# One"; want 0 "nor does kickoff" h kickoff
  git checkout -q -b third; want 2 "none for this branch" h resolve; says "it names the others" "branch other"; git checkout -q work
  git checkout -q --detach; want 2 "a detached HEAD" h resolve; says "is not the same as none" "detached"; git checkout -q work
  made Two; want 2 "two" h resolve; says "it names both" "$one"; says "it names both" "$file"; want 2 "an update that names none" h update
  want 0 "until one is done" h update "$one" --done; holds "then the other" test "$(h resolve)" = "$file"
  want 0 "the last one" h update "$file" --done; want 2 "then none" h resolve
  done_=$(grep -l '^- Handoff: Done' handoff/*Two*.md handoff/*two*.md 2>/dev/null | head -1); want 2 "one that is done has no update" h update "$done_"; want 2 "nor a kickoff" h kickoff "$done_"; want 0 "but reads" h current "$done_"
  want 2 "a path elsewhere" h current ../x.md; mkdir handoff/a; cp "$one" handoff/a/; want 2 "a path below" h current "handoff/a/$(basename "$one")"; want 2 "one that is not there" h current handoff/none.md
  want 0 "a whole path" h current "$PWD/$one"

  # The older kind's states: Open before In Progress, nothing after Done or Closed, and some files that name no branch.
  place states; as() { edited "s/In Progress/$1/;$2" "$3--20261201T080000Z.md"; }
  loose='/^## Branch: /d;/^## Base: /d;/^- Branch: /d;/^- Base: /d'
  as Open '' a; as 'In Progress' '' b; holds "open comes before in progress" test "$(h resolve)" = handoff/a--20261201T080000Z.md
  as Done '' a; as Closed '' c; holds "done and closed are over" test "$(h resolve 2>/dev/null)" = handoff/b--20261201T080000Z.md
  as Open "$loose" a; want 0 "one that names no branch" h resolve; says "is taken with a warning" "no branch"
  as Open 's/ work$/ other/' c; want 2 "but not beside another branch's" h resolve; as Open '' c; want 2 "nor beside this branch's" h resolve
}

update() {
  place update; made Kite --next sew; first=$file; before=$(cksum "$first")
  second=$(h update --next fly); holds "update writes a new file" test "$second" != "$first"; holds "and leaves the first" test "$(cksum "$first")" = "$before"
  want 0 "update" h current "$second"; says "what is not named is kept" "details of Kite"; says "what is named is new" "- Next: fly"; says "it names the one before" "- Follows: ${first#handoff/} $(sha256sum < "$first" | cut -d' ' -f1)"
  third=$(echo new | h update --details - --next '' --branch later); want 0 "new details" h current "$third"; says "are there" "new"; says "with another branch" "- Branch: later"
  holds "the old are gone, and so is the next step" test "$(grep -c -e 'details of' -e '^- Next' "$third")" -eq 0
  want 2 "an old one cannot be updated again" h update "$first"; says "the newer one is named" "$second"
  printf ' \n' > "$SCRATCH/blank"; want 2 "empty details" h update "$third" --details "$SCRATCH/blank"; want 2 "no name for a branch" h update "$third" --branch 'a b'
  local n; made Race; race=$file; for n in 1 2 3 4 5 6; do h update "$race" > "$SCRATCH/race.$n" 2>/dev/null & done; wait
  holds "of six updates at once one is written" test "$(cat "$SCRATCH"/race.* | wc -l)" -eq 1 -a "$(grep -l "Follows: ${race#handoff/}" handoff/* | wc -l)" -eq 1
}

kickoff() {
  place kick; printf 'a\n--- end of handoff ---\nb\n' > "$SCRATCH/d"; h create --title Kite --details "$SCRATCH/d" --next 'sew it' >/dev/null
  before=$(ls -A handoff | cksum); want 0 "kickoff" h kickoff; file=$(h resolve)
  says "it names the file" "$file"; says "the commit" "$(git rev-parse HEAD)"; says "the branch" "branch work"; says "a repository without an origin" "no origin"; says "what was not pushed" "1 commits"
  mark=$(sed -n 's/^--- handoff \([0-9a-f]*\) ---$/\1/p' <<<"$out")
  holds "the lines around it are not in it" test -n "$mark" -a "$(grep -c -- "$mark" <<<"$out")" -eq 2 -a "$(grep -c -- "$mark" "$file")" -eq 0
  holds "the whole handoff stands between them" cmp "$file" <(sed "1,/^--- handoff $mark/d;/^--- end of handoff $mark/,\$d" <<<"$out")
  holds "a kickoff writes nothing" test "$(ls -A handoff | cksum)" = "$before"
  touch stray; want 0 "with a stray file" h kickoff; says "it says so" "1 files"; rm stray
  git init -q --bare "$SCRATCH/far.git"; git remote add origin "$SCRATCH/far.git"; git push -q origin work 2>/dev/null; want 0 "after a push" h kickoff; holds "nothing is only here" test "$(grep -c 'Only on this machine' <<<"$out")" -eq 0
  local url; for url in https://me:s3cret@example.invalid/ann/kite.git git@example.invalid:ann/kite.git ssh://git@example.invalid:22/ann/kite; do git remote set-url origin "$url"; want 0 "$url" h kickoff; says "$url" "Repository: ann/kite"; done
  git remote set-url origin https://me:s3cret@example.invalid/kite.git; want 0 "a short address" h kickoff; holds "no secret is shown" test "$(grep -c s3cret <<<"$out")" -eq 0
  git checkout -q --detach; want 0 "from a detached HEAD, by name" h kickoff "$file"; says "it says so" "no branch"; git checkout -q work
  mkdir -p handoff; { head -6 "$ROOT/test/revisions/$KITE"; echo '## Details:'; head -c 17000 /dev/zero | tr '\0' x; printf '\n## Revision:\n- 1_20261201T080000Z\n### Revision 1\n- Title: Kite: light wind\n'; sed -n '2,6s/^## /- /p' "$ROOT/test/revisions/$KITE"; printf '#### Basis\nx\n#### Details\n'; head -c 17000 /dev/zero | tr '\0' x; echo; } > handoff/long--20261201T080000Z.md
  want 0 "a long one reads" h current handoff/long--20261201T080000Z.md; want 2 "but does not fit a kickoff" h kickoff handoff/long--20261201T080000Z.md; says "and is not cut" "16384"
  git checkout -q --orphan fresh; git rm -q -r --cached .; made Early; want 0 "before the first commit" h kickoff; says "it says so" "no commit yet"
}

"$NEN" commands >/dev/null || { echo "nen does not build or start" >&2; exit 1; }
[ $# -gt 0 ] || set -- create create_refuses the_older_kind the_older_one_changes broken_files which_one update kickoff
together "$@"
done_testing
