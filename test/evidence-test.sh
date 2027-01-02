#!/usr/bin/env bash
# begin, check and ready: what each answer means and what a result is tied to.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

checkouts() { git worktree list --porcelain | grep -c '^worktree '; }

answers() {
  local op=$1 nap=$2.$$
  repo "pass-$op" 'test -f spec.md' 'true && echo fine | grep -q fine'
  want 0 "$op, a pass" "$NEN" $op; says "$op, a pass" "green"
  repo "fail-$op" 'false' 'echo second-command-ran'
  want 1 "$op, a failure" "$NEN" $op; says "$op goes on after a failure" "second-command-ran"
  repo "pipe-$op" 'false | cat'
  want 1 "$op, a failure inside a pipe" "$NEN" $op
  repo "missing-$op" 'no-such-program-here'
  want 2 "$op, a missing program" "$NEN" $op; says "$op, a missing program" "no-such-program-here"
  repo "both-$op" 'no-such-program-here' 'false'
  want 1 "$op, red outranks could not verify" "$NEN" $op
  repo "killed-$op" 'kill -9 $$'
  want 2 "$op, a command somebody killed" "$NEN" $op
  for sign in INT KILL TERM; do
    repo "inner-$sign-$op" "bash -c 'kill -$sign \$\$'; exit \$?"
    want 2 "$op, a program inside it ended by $sign" "$NEN" $op
  done
  repo "slowly-$op" "trap 'sleep 1.5; touch \"\$ENDED\"; exit' TERM; sleep $nap & wait"
  with_toml 'limit = "1s"' && commit
  want 2 "$op, needs time to end" env ENDED="$SCRATCH/ended" "$NEN" $op; holds "$op gives it that time" test -f "$SCRATCH/ended"
  repo "slow-$op" 'sleep 30'
  with_toml 'limit = "1s"' && commit
  SECONDS=0; want 2 "$op, past its limit" "$NEN" $op; says "$op, past its limit" "limit"
  if [ "$SECONDS" -lt 15 ]; then pass; else fail "$op took $SECONDS s for a 1 s limit"; fi
  repo "stubborn-$op" "trap '' TERM; sleep $nap & wait; sleep $nap"
  with_toml 'limit = "1s"' && commit
  SECONDS=0; want 2 "$op, ignores the stop signal" "$NEN" $op
  if [ "$SECONDS" -lt 20 ]; then pass; else fail "$op waited $SECONDS s for a command that ignores TERM"; fi
  if pgrep -f "^sleep $nap\$" >/dev/null; then fail "$op left a process behind"; pkill -f "^sleep $nap\$"; else pass; fi
}
answers_of_check() { answers check 31; }
answers_of_ready() { answers ready 34; }

the_approval() {
  repo approval 'true'
  want 0 "the approval is a commit" git log -1 --format=%B
  says "the approval names the slice" "Nen-Slice: spec.md#S1"
  says "the approval names the base" "Nen-Base: $(git rev-parse main)"
  holds "the spec says it is approved" grep -q '^\*\*Approved\*\*.*S1' spec.md
  holds "begin leaves the tree clean" test -z "$(git status --porcelain)"
  rm -rf .git/nen; want 0 "the approval survives losing nen's own state" "$NEN" ready

  git checkout -q -b other; want 2 "another branch has no approval" "$NEN" ready
  git checkout -q --detach; want 2 "a detached HEAD has no branch to be approved" "$NEN" ready; says "it says so" "detached"
  git checkout -q work; git checkout -q main; git merge -q work; git checkout -q work
  want 2 "an approval that is already on main is spent" "$NEN" ready

  git clone -q --depth 1 -b work "file://$SCRATCH/approval" "$SCRATCH/shallow"; cd "$SCRATCH/shallow"
  want 2 "a shallow clone that does not reach the approval's base" "$NEN" ready; says "a shallow clone" "--unshallow"

  repo dirtyspec 'true'; echo >> spec.md
  want 2 "begin refuses a spec with uncommitted changes" "$NEN" begin spec.md --slice S1 --review-calls 0
  repo staged 'true'; echo mine > mine.txt; git add mine.txt
  want 0 "begin commits only the spec" "$NEN" begin spec.md --slice=S1 --reviewer fable:medium --reviewer=opus:low --review-calls 3 --draft-pr
  out=$(git log -1 --format=%B); says "the approval names each reviewer" "Nen-Reviewer: fable:medium"; says "and the second" "Nen-Reviewer: opus:low"
  says "the approval names the calls" "Nen-Review-Calls: 3"; says "the approval names the draft PR" "Nen-Draft-PR: yes"
  holds "what was staged stays staged" test "$(git diff --cached --name-only)" = mine.txt
  touch other.txt; want 0 "check with something staged" "$NEN" check
  holds "check does not touch the index" test "$(git diff --cached --name-only)" = mine.txt
  repo refused 'true'; before=$(git rev-parse HEAD); printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-commit; chmod +x .git/hooks/pre-commit
  want 2 "an approval that git does not take" "$NEN" begin spec.md --slice S1 --review-calls 0
  holds "leaves the spec as it was" test -z "$(git status --porcelain)" -a "$(git rev-parse HEAD)" = "$before"
  repo helped 'true'; printf '#!/bin/sh\nsleep 3 &\n' > .git/hooks/post-commit; chmod +x .git/hooks/post-commit
  want 0 "a hook that leaves something running does not undo an approval" "$NEN" begin spec.md --slice S1 --review-calls 0
  holds "and the tree is clean" test -z "$(git status --porcelain)"
  repo badconfig 'true'; printf 'prepair = "x"\n' > nen.toml; commit; want 2 "begin refuses settings that do not read" "$NEN" begin spec.md --slice S1 --review-calls 0
  holds "and approves nothing" test "$(git log --format=%s | grep -c '^nen: approve')" -eq 1
  repo forged 'true'
  message=$(git log -1 --format=%B | sed 's/^Nen-Finish: .*/Nen-Finish: 0000/')
  git commit -q --amend -m "$message"
  want 2 "an approval that does not match its own commit" "$NEN" ready; says "it says so" "does not match"

  git init -q -b main "$SCRATCH/crlf" && cd "$SCRATCH/crlf" && git config user.name t && git config user.email t@example.invalid
  base_toml > nen.toml
  printf '# x\r\n\r\n## Done is\r\n\r\nS1:\r\n\r\n```sh\r\ntrue\r\n```\r\n' > spec.md; commit
  want 0 "begin with Windows line endings" "$NEN" begin spec.md --slice S1 --review-calls 0
  holds "keeps every other line as it was" test "$(git diff HEAD~1 --numstat | cut -f2)" = 0
  want 0 "and its commands run" "$NEN" ready
}

the_finish_line() {
  repo changed 'false'; sed -i.bak 's/^false$/true/' spec.md && rm spec.md.bak && commit
  want 1 "an easier finish line does not replace the approved one" "$NEN" ready
  says "both lists are shown, the approved" "approved: false"
  says "both lists are shown, the current" "now: true"
  repo changed2 'true'; sed -i.bak 's/^true$/true \&\& true/' spec.md && rm spec.md.bak
  want 2 "a changed finish line is never green in check" "$NEN" check
  commit; want 2 "a changed finish line is never green in ready" "$NEN" ready
  repo gone 'true'; git rm -q spec.md && git commit -q -m gone
  want 2 "a deleted spec is never green" "$NEN" ready
  repo again 'false'; sed -i.bak 's/^false$/true/' spec.md && rm spec.md.bak && commit
  want 0 "a second approval" "$NEN" begin spec.md --slice S1 --review-calls 0
  want 0 "the newest approval counts" "$NEN" ready
  says "a second approval is never silent" "2 approvals"
  says "and shows what was dropped" "false"
  repo label 'false'; sed -i.bak 's/^## Slices/S2:\n\n```sh\ntrue\n```\n\n## Slices/' spec.md && rm spec.md.bak && commit
  "$NEN" begin spec.md --slice S2 --review-calls 0 >/dev/null; want 0 "another slice approved over a red one" "$NEN" ready
  says "is not silent" "spec.md#S1: false"
  repo copy 'false'; sed 's/^false$/true/' spec.md > spec2.md; commit; "$NEN" begin spec2.md --slice S1 --review-calls 0 >/dev/null
  want 0 "a copy of the spec approved over a red one" "$NEN" ready; says "is not silent" "spec.md#S1: false"
  repo rename 'false'; git checkout -q -b work-2; sed -i.bak 's/^false$/true/' spec.md && rm spec.md.bak; commit; "$NEN" begin spec.md --slice S1 --review-calls 0 >/dev/null
  want 0 "the same on a new branch" "$NEN" ready; says "is not silent" "spec.md#S1: false"

  mkdir "$SCRATCH/grammar" && cd "$SCRATCH/grammar" && git init -q -b main . && git config user.name t && git config user.email t@example.invalid
  base_toml > nen.toml
  try() { printf '%s\n' "$2" > "$1.md"; git add -A; git commit -q -m "$1"; want 2 "begin refuses: $1" "$NEN" begin "$1.md" --slice S1 --review-calls 0; }
  try no-section '# x'
  try no-label $'## Done is\n\n```sh\ntrue\n```'
  try prose $'## Done is\n\nS1: it works better'
  try prose-between $'## Done is\n\nS1:\n\nand then\n\n```sh\ntrue\n```'
  try empty $'## Done is\n\nS1:\n\n```sh\n\n```'
  try only-comments $'## Done is\n\nS1:\n\n```sh\n# make check\n```'
  try unclosed $'## Done is\n\nS1:\n\n```sh\ntrue'
  try unclosed-later $'## Done is\n\nS1:\n\n```sh\ntrue\n```\n\n## Notes\n\n```sh\nfalse'
  try two-labels $'## Done is\n\nS1:\n\n```sh\ntrue\n```\n\nS1:\n\n```sh\nfalse\n```'
  try two-sections $'## Done is\n\nS1:\n\n```sh\ntrue\n```\n\n## Done is\n\nS1:\n\n```sh\nfalse\n```'
  try empty-second-section $'## Done is\n\nS1:\n\n```sh\ntrue\n```\n\n## Done is\n\nS1: see above'
  try not-shell $'## Done is\n\nS1:\n\n```sh\necho "open\n```'
  try hidden-after-cr $'## Done is\n\nS1:\n\n```sh\ntrue #\rfalse\n```'
  try hidden-after-u2028 $'## Done is\n\nS1:\n\n```sh\ntrue #\xe2\x80\xa8false\n```'
  try hidden-by-escape $'## Done is\n\nS1:\n\n```sh\ntrue \e[8m\n```'
  try continued $'## Done is\n\nS1:\n\n```sh\ntrue \\\n  false\n```'
  printf '## Done is\n\n```sh\ntrue\n```\n' > one.md; git add -A; git commit -q -m one
  want 0 "a spec with one block needs no slice" "$NEN" begin one.md --review-calls 0

  printf '## Done is\n\n```sh\n# first\ntrue\n```\n' > notitle.md; git add -A; git commit -q -m notitle
  want 0 "a comment in the block is not taken for the title" "$NEN" begin notitle.md --review-calls 0
  want 2 "a slice label that is not there" "$NEN" begin one.md --slice S9 --review-calls 0
}

the_base() {
  repo base 'test "$NEN_BRANCH" = work' 'test "$(git rev-parse "$NEN_BASE")" = "$(git rev-parse main)"' 'test -z "${GIT_DIR:-}"'
  want 0 "commands get the branch and the base" "$NEN" ready
  want 2 "begin refuses an unknown base" "$NEN" begin spec.md --slice S1 --base nowhere
  git checkout -q --orphan alone && git commit -q -m alone && alone=$(git rev-parse HEAD) && git checkout -q -f work
  want 2 "begin refuses a base this branch does not hold" "$NEN" begin spec.md --slice S1 --base "$alone"
  holds "a refused begin approves nothing" test "$(git log --format=%s | grep -c '^nen: approve')" -eq 1
  want 0 "what only shows from inside" ags test --effects=env,exec --env "NEN_T_REPO=$PWD" "$ROOT/test/nen_test.agent"; says "and all of it ran" "8 passed, 0 failed"
  message=$(git log -1 --format=%B | sed "s/^Nen-Base: .*/Nen-Base: $(printf '0%.0s' {1..40})/")
  git commit -q --amend -m "$message"
  want 2 "an unknown base" "$NEN" ready; says "an unknown base" "base"
}

the_fresh_checkout() {
  repo local 'test -f tool'; printf 'tool\n' > .gitignore; commit; touch tool
  want 0 "a file only on this machine passes check" "$NEN" check
  want 1 "and fails ready" "$NEN" ready
  repo sparse 'test ! -e broken/marker'; mkdir broken; touch broken/marker; commit
  want 1 "red in the whole tree" "$NEN" ready
  git sparse-checkout set --no-cone '/*' '!/broken/' 2>/dev/null; holds "the working copy is sparse" test ! -e broken
  want 1 "a sparse working copy does not hide files from ready" "$NEN" ready --again
  holds "and stays sparse" test ! -e broken
  repo module 'test -f dep/f'; git init -q "$SCRATCH/dep" && (cd "$SCRATCH/dep" && touch f && git add f && git -c user.name=t -c user.email=t@e.invalid commit -q -m f)
  git -c protocol.file.allow=always submodule --quiet add "$SCRATCH/dep" dep; commit
  want 0 "a submodule in the working copy" "$NEN" check
  want 2 "a submodule missing from the fresh checkout is not red" "$NEN" ready; says "it names the submodule" "dep"
  repo untracked 'true'; touch stray.txt
  want 0 "ready with a stray file" "$NEN" ready; says "ready names what it did not test" "stray.txt"
  repo prepare 'test -f built'; printf 'built\n' > .gitignore; with_toml 'prepare = "touch built"'; commit
  want 2 "a prepare that nobody approved" "$NEN" ready; says "it is shown" "touch built"
  "$NEN" begin spec.md --slice S1 --review-calls 0 >/dev/null; want 0 "prepare runs first" "$NEN" ready
  with_toml 'prepare = "false"'; commit; "$NEN" begin spec.md --slice S1 --review-calls 0 >/dev/null
  want 2 "a failed prepare is not red" "$NEN" ready; says "a failed prepare" "prepare"
  with_toml 'prepair = "true"'; commit
  want 2 "a misspelt setting" "$NEN" ready; says "a misspelt setting" "prepair"
  with_toml 'limit = "soon"'; commit
  want 2 "a limit that is no duration" "$NEN" ready
  repo mine 'true'; with_toml 'prepare = "false"'
  want 0 "settings that are not committed do not reach ready" "$NEN" ready

  repo hooked 'test ! -e made-by-hook'; printf '#!/bin/sh\ntouch made-by-hook\nexit 1\n' > .git/hooks/post-checkout; chmod +x .git/hooks/post-checkout
  want 0 "the repository's hooks do not touch the checkout" "$NEN" ready
  repo unset 'echo "$NO_SUCH_VARIABLE_HERE"'
  want 1 "an unset variable is a failure, not an empty string" "$NEN" ready
  repo others 'true'; git worktree add -q --detach "$SCRATCH/theirs"; mv "$SCRATCH/theirs" "$SCRATCH/moved"
  want 0 "ready beside somebody's unreachable worktree" "$NEN" ready
  holds "leaves that one alone" test "$(checkouts)" -eq 2
  git worktree add -q -b work-b "$SCRATCH/linked"; mkdir "$TMPDIR/nen-ready-1"; touch "$TMPDIR/nen-ready-1/lock"; git worktree add -q --detach "$TMPDIR/nen-ready-1/linked" 2>/dev/null
  want 0 "ready after a killed run in another worktree" "$NEN" ready
  holds "clears that run's checkout, whatever its name" test "$(checkouts)" -eq 3
  git worktree add -q --detach "$TMPDIR/nen-ready-2/linked"; rm -rf "$TMPDIR/nen-ready-2"; want 0 "ready after one whose files are gone" "$NEN" ready --again
  holds "forgets that one too" test "$(checkouts)" -eq 3
  git worktree add -q --detach "$TMPDIR/nen-ready-for-review/app"; echo mine > "$TMPDIR/nen-ready-for-review/note"
  git worktree add -q --detach "$SCRATCH/place/app"; touch "$SCRATCH/place/lock"
  want 0 "ready beside a person's folder with such a name" "$NEN" ready --again
  holds "does not touch it" test -f "$TMPDIR/nen-ready-for-review/note" -a -f "$TMPDIR/nen-ready-for-review/app/spec.md"
  holds "nor another folder with a lock in it" test -f "$SCRATCH/place/lock" -a -f "$SCRATCH/place/app/spec.md"
  repo private-place 'ls -ld .. | grep "^drwx------"'; want 0 "nobody else can look into the checkout" "$NEN" ready
  repo uneven 'true'; printf 'a\r\n' > crlf.txt; commit; printf '* text\n' > .gitattributes; git add .gitattributes; git commit -q -m attributes
  want 2 "a checkout that is not what was committed" "$NEN" ready; says "it says so" "not what was committed"
  repo twobranches 'true'; git checkout -q -b work-2; with_toml 'prepare = "true"'; commit; "$NEN" begin spec.md --slice S1 --review-calls 0 >/dev/null
  want 0 "green on one branch" "$NEN" ready; git branch -f work; git checkout -q work
  want 2 "is not green on another that approved another prepare" "$NEN" ready; says "it says why" "prepare changed"
  repo names 'true'; touch "$(printf 'odd\377name')"
  want 0 "a file name that is not text" env LC_ALL=C PYTHONUTF8=0 PYTHONCOERCECLOCALE=0 "$NEN" ready
}

records() {
  repo records 'echo ran >> "$SCRATCH_LOG"'; export SCRATCH_LOG=$SCRATCH/log
  want 0 "first ready" "$NEN" ready; want 0 "second ready" "$NEN" ready
  says "a reused result says so" "already green"
  holds "the same tree is not run twice, past the one look before the work" test "$(wc -l < "$SCRATCH_LOG")" -eq 2
  want 0 "ready --again" "$NEN" ready --again; holds "--again runs it" test "$(wc -l < "$SCRATCH_LOG")" -eq 4
  want 0 "check after ready" "$NEN" check; holds "check does not borrow from ready" test "$(wc -l < "$SCRATCH_LOG")" -eq 5
  repo order 'echo ran >> "$SCRATCH_LOG"'; : > "$SCRATCH_LOG"
  want 0 "check first" "$NEN" check; want 0 "then ready" "$NEN" ready
  holds "ready does not borrow from check" test "$(wc -l < "$SCRATCH_LOG")" -eq 3
  mkdir "$SCRATCH/other"; cp -R "$ROOT/bin" "$ROOT/lib" "$ROOT/VERSION" "$SCRATCH/other/"; echo '// changed' >> "$SCRATCH/other/lib/nen/cli.agent"
  want 0 "ready by another nen" "$SCRATCH/other/bin/nen" ready; holds "a changed nen runs it itself" test "$(wc -l < "$SCRATCH_LOG")" -eq 5
  mkdir "$SCRATCH/arch"; printf '#!/bin/sh\necho Other machine\n' > "$SCRATCH/arch/uname"; chmod +x "$SCRATCH/arch/uname"
  mkdir "$SCRATCH/second"; cp -R "$ROOT/bin" "$ROOT/lib" "$ROOT/VERSION" "$SCRATCH/second/"
  want 0 "ready by a second install of the same nen" "$SCRATCH/second/bin/nen" ready; says "shares the evidence" "already green"
  want 0 "ready on another kind of machine" env PATH="$SCRATCH/arch:$PATH" "$NEN" ready; holds "another machine runs it itself" test "$(wc -l < "$SCRATCH_LOG")" -eq 7
  repo twice 'no-such-program-here'; want 2 "could not verify, once" "$NEN" ready; want 2 "and again" "$NEN" ready
  local record; for record in .git/nen/evidence/*.json; do printf '{"answer":"green","key":"another"}' > "$record"; done
  want 2 "a record of something else is not believed" "$NEN" ready
  for record in .git/nen/evidence/*.json; do echo '{' > "$record"; done; want 2 "nor one that does not read" "$NEN" ready
  repo lucky 'test -n "${LUCKY:-}"'; want 1 "red" "$NEN" ready; want 0 "green on another try" env LUCKY=1 "$NEN" ready
  says "the red one is not forgotten" "red before"
  repo beside 'n=$RUN; touch "$SCRATCH_LOG.$n"; sleep "$n"; [ "$n" != 3 ]'; RUN=3 "$NEN" ready >/dev/null 2>&1 & local pid=$!; for _ in $(seq 100); do [ -f "$SCRATCH_LOG.3" ] && break; sleep 0.1; done
  want 0 "green beside one that ends red first" env RUN=6 "$NEN" ready; says "the red one is told" "red before"; if grep -q "could not verify" <<<"$out"; then fail "a run counts itself or a running one as a failure"; else pass; fi; wait $pid
  repo burns 'rm -rf "$(dirname "$PWD")"'; "$NEN" ready >/dev/null 2>&1; holds "a run whose folder went is no earlier failure of itself" python3 -c 'import glob,json; [r]=[d for d in map(json.load, map(open, glob.glob(".git/nen/evidence/*.json"))) if d["operation"] == "ready"]; assert r["results"] and r["before"] == [] and r["run"] == "", r'
  cd "$SCRATCH/lucky" || exit 1
  want 0 "nor when it is reused" "$NEN" ready; says "the red one is still told" "red before"
  want 0 "nor when it runs once more" env LUCKY=1 "$NEN" ready --again; says "the red one is told for good" "red before"
  repo later 'a-tool-for-later'; want 2 "before the program is there" "$NEN" ready
  mkdir "$SCRATCH/later-bin"; ln -s "$(type -P true)" "$SCRATCH/later-bin/a-tool-for-later"
  want 0 "an answer of 2 is not kept" env PATH="$SCRATCH/later-bin:$PATH" "$NEN" ready
  repo message 'git log -1 --format=%s | grep -v WIP'; want 0 "green for a commit" "$NEN" ready
  git commit -q --allow-empty -m WIP; want 1 "another commit of the same tree is run itself" "$NEN" ready
  repo private 'true'; head -c 300000 /dev/urandom > secret.env; before=$(git count-objects | cut -d' ' -f1)
  want 0 "check with an untracked file" "$NEN" check
  holds "does not store it in the repository" test "$(git count-objects | cut -d' ' -f1)" -eq "$before"
  repo red 'false'; want 1 "red once" "$NEN" ready; want 1 "red is never reused as anything else" "$NEN" ready
  repo moving 'echo x >> data.txt'; want 2 "check, when files change under it" "$NEN" check; says "it names the file" "data.txt"
  want 0 "json" "$NEN" ready --json
  holds "json is one document with the tree" python3 -c 'import json,sys; d=json.loads(sys.argv[1].splitlines()[-1]); assert d["answer"]=="green" and len(d["tree"])==40 and d["commit"]' "$out"
}

stopping() {
  export SCRATCH_LOG=$SCRATCH/log
  repo stopped 'touch "$SCRATCH_LOG.started"; sleep '"32.$$"; rm -f "$SCRATCH_LOG.started"
  start() { rm -f "$SCRATCH_LOG.started"; "$NEN" ready >/dev/null 2>&1 & pid=$!; for _ in $(seq 100); do [ -f "$SCRATCH_LOG.started" ] && return; sleep 0.1; done; fail "ready did not start"; }
  for sign in TERM HUP QUIT; do
    start; kill -$sign $pid; wait $pid; got=$?
    holds "ready stopped by $sign could not verify (exit $got)" test "$got" -eq 2
    holds "ready stopped by $sign leaves no checkout" test "$(checkouts)" -eq 1
    holds "ready stopped by $sign leaves no files" test -z "$(ls -A "$TMPDIR")"
  done
  if pgrep -f "^sleep 32.$$\$" >/dev/null; then fail "a stopped ready left its command running"; pkill -f "^sleep 32.$$\$"; else pass; fi
  start; first=$pid; start
  holds "two runs do not clear each other's checkout" test "$(checkouts)" -eq 3
  kill -TERM $first $pid; wait $first $pid
  start; kill -KILL $pid; wait $pid 2>/dev/null; sleep 1
  holds "a killed ready is on record as one that did not finish" python3 -c 'import glob,json; d=[json.load(open(f)) for f in glob.glob(".git/nen/evidence/*.json")]; assert [(r["answer"], r["results"]) for r in d] == [("could not verify", [])]'
  if pgrep -f "^sleep 32.$$\$" >/dev/null; then fail "a killed ready left its command running"; pkill -f "^sleep 32.$$\$"; else pass; fi
  local both; both=$PWD; repo vanished 'rm -rf "$(dirname "$PWD")"; touch "$SCRATCH_LOG.started"; sleep '"32.$$"; start; kill -TERM $pid; wait $pid
  holds "a stopped run whose folder is gone leaves git nothing either" test "$(checkouts)" -eq 1; cd "$both"
  with_toml 'limit = "1s"'; commit
  mkdir "$TMPDIR/nen-ready-9"; touch "$TMPDIR/nen-ready-9/lock"; want 2 "ready after one that was killed outright" "$NEN" ready
  holds "the next run clears a killed one's checkout" test "$(checkouts)" -eq 1
  holds "and its files" test -z "$(ls -A "$TMPDIR")"
}

the_environment() {
  repo hook 'test -z "${GIT_DIR:-}${GIT_INDEX_FILE:-}"'; git init -q -b main "$SCRATCH/elsewhere"
  want 0 "GIT_DIR from a hook does not redirect nen" env GIT_DIR="$SCRATCH/elsewhere/.git" GIT_INDEX_FILE=/nowhere "$NEN" ready
  mkdir -p sub; cd sub; want 0 "it works from a subdirectory" "$NEN" check
  cd "$SCRATCH"; want 2 "outside a repository" "$NEN" check; says "outside a repository" "not a git working tree"
  cd "$SCRATCH/hook"; mkdir relative; want 64 "wrong usage comes first" env TMPDIR=relative "$NEN" frobnicate; want 0 "doctor needs no TMPDIR" env TMPDIR=relative "$NEN" doctor; want 2 "a TMPDIR that is no absolute path" env TMPDIR=relative "$NEN" check; says "it says so" "TMPDIR"; cd "$SCRATCH"
  want 64 "no command" "$NEN"; want 64 "an unknown command" "$NEN" frobnicate; want 64 "an unknown option" "$NEN" check --nope
  for bad in "begin" "begin a b" "begin a --slice" "begin a --review-calls some" "begin a --json" "check extra" "check --json=yes" "check --slice=x" "doctor --slice=x" "ready --draft-pr" "doctor --json"; do want 64 "wrong usage: $bad" "$NEN" $bad; done
  want 0 "help" "$NEN" --help; want 0 "help for one command" "$NEN" check --help; says "help for one command" "--again"
  want 0 "doctor" "$NEN" doctor; says "doctor names what it looked at" "git"
  mkdir "$SCRATCH/bare" && ln -s "$(type -P bash)" "$SCRATCH/bare/bash"
  want 2 "doctor without git" env PATH="$SCRATCH/bare" "$NEN" doctor; says "doctor names what is missing" "git is missing"
  want 0 "commands" "$NEN" commands
  for verb in begin check ready review draft doctor commands; do says "commands lists $verb" "$verb"; done
  ln -s "$NEN" "$SCRATCH/linked"; want 0 "it runs through a link" "$SCRATCH/linked" --help
  local broken=$SCRATCH/broken; mkdir "$broken"; cp -R "$ROOT/bin" "$ROOT/lib" "$ROOT/VERSION" "$broken/"
  sed -i.bak 's/const code = answer();/const code = answer(); const crash = sys.args()[len(sys.args())];/' "$broken/lib/main.agent"
  want 2 "a crash in nen itself is never red" "$broken/bin/nen" commands; says "it did crash" "out of range"
  touch -r "$broken/lib/nen/cli.agent" "$SCRATCH/date"; echo 'nonsense' >> "$broken/lib/nen/cli.agent"; touch -r "$SCRATCH/date" "$broken/lib/nen/cli.agent"
  want 2 "a nen that does not build is never red" "$broken/bin/nen" commands; says "it says so" "does not build"
  local bad=$SCRATCH/unrunnable; mkdir "$bad"; cp -R "$ROOT/bin" "$ROOT/lib" "$ROOT/VERSION" "$bad/"; "$bad/bin/nen" commands >/dev/null; echo '#!/nowhere/sh' > "$bad/.build/nen"; chmod +x "$bad/.build/nen"
  want 2 "a build that cannot be run is never red" "$bad/bin/nen" commands
  want 2 "nor one without a compiler" env NEN_AGS= PATH="$SCRATCH/bare" "$broken/bin/nen" commands; says "it names the compiler" "ags"
}

the_runner() {
  mkdir "$SCRATCH/none"; want 1 "run.sh with no tests" env NEN_TEST_DIR="$SCRATCH/none" bash "$ROOT/test/run.sh"
  echo 'exit 1' > "$SCRATCH/none/a-test.sh"; echo 'echo b-ran' > "$SCRATCH/none/b-test.sh"
  want 1 "run.sh with a failure" env NEN_TEST_DIR="$SCRATCH/none" bash "$ROOT/test/run.sh"; says "run.sh goes on" "b-ran"
}

# What the runtime does not do by itself: 0144, "After the arc".
gaps() {
  repo own 'true'
  want 0 "a red-looking refusal of the runtime is not nen's" env AGS_RECORD=/nowhere/x "$NEN" ready
  want 2 "nor is an answer it did not give" env AGS_DRYRUN=1 AGS_REPLAY=/dev/null "$NEN" begin nothing.md
  "$NEN" ready --again > /dev/full 2>&1; holds "a full disk under its output changes no answer" test $? -eq 0
  repo recorder 'test -z "${AGS_RECORD:-}"' 'test "$AGS_LLM" = kept'
  want 0 "commands get the other variables" env AGS_RECORD=/nowhere/x AGS_LLM=kept "$NEN" ready

  repo long 'true'; with_toml 'limit = "1h"'; commit; want 0 "an hour is a limit" "$NEN" ready
  with_toml 'limit = "2h"'; commit; want 2 "a longer one is refused" "$NEN" ready; says "it names the longest" "1h"

  # 1,500 files under 3,000 bytes of folders: every listing of them is longer than the runtime captures.
  repo big 'test "$(git ls-files | wc -l)" -ge 1500'
  local part deep blob; part=$(printf 'd%.0s' {1..249}); deep=$part; for _ in {1..11}; do deep=$deep/$part; done
  blob=$(git hash-object -w --stdin </dev/null)
  for n in $(seq 1500); do printf '100644 %s\t%s/%s\n' "$blob" "$deep" "$n"; done | git update-index --index-info
  git update-index --add --cacheinfo "160000,$(git rev-parse HEAD),zz-module"; git commit -q -m big
  holds "the tree is longer than 4 MiB" test "$(git ls-tree -r HEAD | wc -c)" -gt 4194304
  git reset -q --hard; mkdir -p zz-module
  want 2 "a submodule is found at the end of a long tree" "$NEN" ready; says "it names it" "zz-module"
  git rm -q --cached zz-module; git commit -q -m whole
  want 0 "ready on a long tree" "$NEN" ready
  git mv "${part}" moved 2>/dev/null; git reset -q
  want 0 "ready beside a long list of changes" "$NEN" ready --again; says "a list that was cut off says so" "more than nen can list"
  repo loud 'head -c 6000000 /dev/zero | tr "\0" "x"'; "$NEN" ready > /dev/null 2> "$SCRATCH/loud.txt"; holds "a command may print as much as it likes" test $? -eq 0
  holds "and all of it is shown" test "$(wc -c < "$SCRATCH/loud.txt")" -gt 6000000
}

# A second stop signal, however late, does not cut the clean-up short.
stopped_twice() {
  repo twice "trap 'sleep 2; exit' TERM; touch \"\$STARTED\"; sleep 33.$$ & wait"
  local delay pid
  for delay in 0.2 1.3 1.9; do
    export STARTED=$SCRATCH/started; rm -f "$STARTED"
    "$NEN" ready >/dev/null 2>&1 & pid=$!
    for _ in $(seq 100); do [ -f "$STARTED" ] && break; sleep 0.1; done
    kill -TERM $pid; sleep $delay; kill -HUP $pid; wait $pid; got=$?
    holds "stopped again after $delay s could not verify (exit $got)" test "$got" -eq 2
    holds "stopped again after $delay s leaves no checkout" test "$(checkouts)" -eq 1
    holds "stopped again after $delay s leaves no files" test -z "$(ls -A "$TMPDIR")"
  done
}

# Whether the finish line failed before the work: beside a green ready, on the first approval of this finish line.
before_the_work() {
  export LOG=$SCRATCH/log STARTED=$SCRATCH/started
  local failed="the finish line failed before the work" passed="already passed before the work" unclear="nobody could tell how" first pid got
  silent() { if grep -qF -- "$2" <<<"$out"; then fail "$1: the output says: $2"; sed 's/^/    /' <<<"$out" >&2; else pass; fi; }
  ran() { got=$(wc -l < "$LOG"); holds "$1 ($got lines ran)" test "$got" -eq "$2"; }
  # A new finish line, whose first approval this is.
  approved() { spec "$@"; commit; "$NEN" begin spec.md --slice S1 --review-calls 0 >/dev/null || fail "begin"; }

  repo work 'echo guard >> "$LOG"' 'echo new >> "$LOG"; test -f done.txt' 'echo late >> "$LOG"'; first=$(git rev-parse --short=12 HEAD); : > "$LOG"
  want 1 "ready without the work" "$NEN" ready; ran "a red ready runs nothing before the work" 3; silent "nor does it make a note" "before the work"
  touch done.txt; commit; : > "$LOG"
  want 0 "ready with the work" "$NEN" ready; says "it failed before" "$failed"; says "at the approval" "$first"; says "with the reason" "test -f done.txt (exit 1)"; says "and what passed even then" "what already passed then"
  ran "what comes after the first failure is not run there" 5
  want 0 "a ready that is on file" "$NEN" ready; says "has its note" "$failed"; ran "which is on file too" 5
  echo more > more.txt; commit; want 0 "another commit" "$NEN" ready; says "has the same note" "$failed"; ran "and runs only itself" 8
  want 0 "ready --again" "$NEN" ready --again; ran "runs both again" 13
  want 0 "json" "$NEN" ready --json; says "json has it" "$failed"
  want 0 "an approval given again when the work is there" "$NEN" begin spec.md --slice S1 --review-calls 0
  : > "$LOG"; want 0 "ready under it" "$NEN" ready; says "still looks at the first" "at its approval in $first"; says "where it failed" "$failed"; ran "and needs no second look" 3
  holds "no checkout is left" test "$(checkouts)" -eq 1 -a -z "$(ls -A "$TMPDIR")"

  repo hollow 'false'; echo 'echo 0 tests' > hollow.sh; approved 'bash hollow.sh'
  want 0 "a script that always passes, committed with the spec" "$NEN" ready; says "shows nothing new" "$passed"; silent "and did not fail" "$failed"
  repo absent 'bash new.sh'; echo true > new.sh; commit
  want 0 "a test that the slice wrote" "$NEN" ready; says "failed before, because it was missing" "$failed"; says "with its exit code" "exit 127"

  repo slow 'false'; with_toml 'limit = "2s"'; approved '[ -f done.txt ] || sleep "${NAP:-0}"; [ -f done.txt ]'; touch done.txt; commit
  want 0 "a time limit before the work" env NAP=30 "$NEN" ready; says "tells nothing" "$unclear"; says "and why" "its limit of 2 s"
  want 0 "the next ready" "$NEN" ready; says "tries again" "$failed"
  repo unprepared 'false'; with_toml 'prepare = "test -f done.txt"'; approved 'test -f done.txt'; touch done.txt; commit
  want 0 "a prepare that fails before the work" "$NEN" ready; says "tells nothing" "$unclear"; says "and why" "prepare failed"
  repo stale 'true'; first=$(git log -1 --format=%B); echo > nen.toml; git add nen.toml; git commit -q --amend -m "$first"; base_toml > nen.toml; commit
  want 0 "settings there that no longer read" "$NEN" ready; says "tell nothing" "$unclear"; says "and why" "nen.toml"

  # Stopped while the lines run there: the green answer stands, and nothing is left.
  repo halted '[ -f done.txt ] || { touch "$STARTED"; sleep "${NAP:-0}"; false; }'; touch done.txt; commit
  there() { rm -f "$STARTED"; NAP=35.$$ "$NEN" ready >"$SCRATCH/said" 2>/dev/null & pid=$!; for _ in $(seq 150); do [ -f "$STARTED" ] && return; sleep 0.1; done; fail "the lines did not run there"; }
  there; kill -TERM $pid; wait $pid; got=$?
  holds "ready that was stopped there could not verify (exit $got)" test "$got" -eq 2
  holds "and says nothing else" test ! -s "$SCRATCH/said"
  holds "and leaves nothing" test "$(checkouts)" -eq 1 -a -z "$(ls -A "$TMPDIR")"
  there; holds "one checkout at a time" test "$(checkouts)" -eq 2; kill -KILL $pid; wait $pid 2>/dev/null; sleep 1
  want 0 "ready after one that was killed there" "$NEN" ready; says "the green one stands" "already green"; says "and the note is made" "$failed"
  holds "nothing is left of the killed one" test "$(checkouts)" -eq 1 -a -z "$(ls -A "$TMPDIR")"
  if pgrep -f "^sleep 35.$$\$" >/dev/null; then fail "a command is left running"; pkill -f "^sleep 35.$$\$"; else pass; fi
}

"$NEN" commands >/dev/null || { echo "nen does not build or start" >&2; exit 1; }
# All sections, or only those named as arguments.
[ $# -gt 0 ] || set -- answers_of_check answers_of_ready the_approval the_finish_line the_base the_fresh_checkout records stopping the_environment the_runner gaps stopped_twice before_the_work
together "$@"
done_testing
