#!/usr/bin/env bash
# begin, check and ready: what each answer means and what a result is tied to.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

checkouts() { git worktree list --porcelain | grep -c '^worktree '; }

echo "  answers"
for op in check ready; do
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
  repo "slow-$op" 'sleep 30'
  printf 'limit = "1s"\n' > nen.toml && commit
  SECONDS=0; want 2 "$op, past its limit" "$NEN" $op; says "$op, past its limit" "limit"
  if [ "$SECONDS" -lt 15 ]; then pass; else fail "$op took $SECONDS s for a 1 s limit"; fi
  repo "stubborn-$op" "trap '' TERM; sleep 31.$$ & wait; sleep 31.$$"
  printf 'limit = "1s"\n' > nen.toml && commit
  SECONDS=0; want 2 "$op, ignores the stop signal" "$NEN" $op
  if [ "$SECONDS" -lt 20 ]; then pass; else fail "$op waited $SECONDS s for a command that ignores TERM"; fi
  if pgrep -f "^sleep 31.$$\$" >/dev/null; then fail "$op left a process behind"; pkill -f "^sleep 31.$$\$"; else pass; fi
done

echo "  the approval"
repo approval 'true'
want 0 "the approval is a commit" git log -1 --format=%B
says "the approval names the slice" "Nen-Slice: spec.md#S1"
says "the approval names the base" "Nen-Base: $(git rev-parse main)"
holds "the spec says it is approved" grep -q '^\*\*Approved\*\*.*S1' spec.md
holds "begin leaves the tree clean" test -z "$(git status --porcelain)"
rm -rf .git/nen; want 0 "the approval survives losing nen's own state" "$NEN" ready

git checkout -q -b other; want 2 "another branch has no approval" "$NEN" ready
git checkout -q --detach; want 2 "a detached HEAD has no branch to be approved" "$NEN" ready
git checkout -q work; git checkout -q main; git merge -q work; git checkout -q work
want 2 "an approval that is already on main is spent" "$NEN" ready

git clone -q --depth 1 -b work "file://$SCRATCH/approval" "$SCRATCH/shallow"; cd "$SCRATCH/shallow"
want 2 "a shallow clone that does not reach the approval's base" "$NEN" ready; says "a shallow clone" "--unshallow"

repo dirtyspec 'true'; echo >> spec.md
want 2 "begin refuses a spec with uncommitted changes" "$NEN" begin spec.md --slice S1
repo staged 'true'; echo mine > mine.txt; git add mine.txt
want 0 "begin commits only the spec" "$NEN" begin spec.md --slice S1
holds "what was staged stays staged" test "$(git diff --cached --name-only)" = mine.txt
touch other.txt; want 0 "check with something staged" "$NEN" check
holds "check does not touch the index" test "$(git diff --cached --name-only)" = mine.txt
repo forged 'true'
message=$(git log -1 --format=%B | sed 's/^Nen-Finish: .*/Nen-Finish: 0000/')
git commit -q --amend -m "$message"
want 2 "an approval that does not match its own commit" "$NEN" ready; says "it says so" "does not match"

git init -q -b main "$SCRATCH/crlf" && cd "$SCRATCH/crlf" && git config user.name t && git config user.email t@example.invalid
printf '# x\r\n\r\n## Done is\r\n\r\nS1:\r\n\r\n```sh\r\ntrue\r\n```\r\n' > spec.md; commit
want 0 "begin with Windows line endings" "$NEN" begin spec.md --slice S1
holds "keeps every other line as it was" test "$(git diff HEAD~1 --numstat | cut -f2)" = 0
want 0 "and its commands run" "$NEN" ready

echo "  the finish line"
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
want 0 "a second approval" "$NEN" begin spec.md --slice S1
want 0 "the newest approval counts" "$NEN" ready
says "a second approval is never silent" "2 approvals"
says "and shows what was dropped" "false"
repo label 'false'; sed -i.bak 's/^## Slices/S2:\n\n```sh\ntrue\n```\n\n## Slices/' spec.md && rm spec.md.bak && commit
"$NEN" begin spec.md --slice S2 >/dev/null; want 0 "another slice approved over a red one" "$NEN" ready
says "is not silent" "spec.md#S1: false"
repo copy 'false'; sed 's/^false$/true/' spec.md > spec2.md; commit; "$NEN" begin spec2.md --slice S1 >/dev/null
want 0 "a copy of the spec approved over a red one" "$NEN" ready; says "is not silent" "spec.md#S1: false"
repo rename 'false'; git checkout -q -b work-2; sed -i.bak 's/^false$/true/' spec.md && rm spec.md.bak; commit; "$NEN" begin spec.md --slice S1 >/dev/null
want 0 "the same on a new branch" "$NEN" ready; says "is not silent" "spec.md#S1: false"

mkdir "$SCRATCH/grammar" && cd "$SCRATCH/grammar" && git init -q -b main . && git config user.name t && git config user.email t@example.invalid
try() { printf '%s\n' "$2" > "$1.md"; git add -A; git commit -q -m "$1"; want 2 "begin refuses: $1" "$NEN" begin "$1.md" --slice S1; }
try no-section '# x'
try no-label $'## Done is\n\n```sh\ntrue\n```'
try prose $'## Done is\n\nS1: it works better'
try prose-between $'## Done is\n\nS1:\n\nand then\n\n```sh\ntrue\n```'
try empty $'## Done is\n\nS1:\n\n```sh\n\n```'
try only-comments $'## Done is\n\nS1:\n\n```sh\n# make check\n```'
try unclosed $'## Done is\n\nS1:\n\n```sh\ntrue'
try two-labels $'## Done is\n\nS1:\n\n```sh\ntrue\n```\n\nS1:\n\n```sh\nfalse\n```'
try two-sections $'## Done is\n\nS1:\n\n```sh\ntrue\n```\n\n## Done is\n\nS1:\n\n```sh\nfalse\n```'
try empty-second-section $'## Done is\n\nS1:\n\n```sh\ntrue\n```\n\n## Done is\n\nS1: see above'
try not-shell $'## Done is\n\nS1:\n\n```sh\necho "open\n```'
try continued $'## Done is\n\nS1:\n\n```sh\ntrue \\\n  false\n```'
printf '## Done is\n\n```sh\ntrue\n```\n' > one.md; git add -A; git commit -q -m one
want 0 "a spec with one block needs no slice" "$NEN" begin one.md

printf '## Done is\n\n```sh\n# first\ntrue\n```\n' > notitle.md; git add -A; git commit -q -m notitle
want 0 "a comment in the block is not taken for the title" "$NEN" begin notitle.md
want 2 "a slice label that is not there" "$NEN" begin one.md --slice S9

echo "  the base"
repo base 'test "$NEN_BRANCH" = work' 'test "$(git rev-parse "$NEN_BASE")" = "$(git rev-parse main)"' 'test -z "${GIT_DIR:-}"'
want 0 "commands get the branch and the base" "$NEN" ready
want 2 "begin refuses an unknown base" "$NEN" begin spec.md --slice S1 --base nowhere
git checkout -q --orphan alone && git commit -q -m alone && alone=$(git rev-parse HEAD) && git checkout -q -f work
want 2 "begin refuses a base this branch does not hold" "$NEN" begin spec.md --slice S1 --base "$alone"
holds "a refused begin approves nothing" test "$(git log --format=%s | grep -c '^nen: approve')" -eq 1
holds "git saying neither yes nor no is not a no" python3 -B - "$ROOT/lib" <<'P'
import sys; sys.path.insert(0, sys.argv[1])
from nen import CouldNot, repo
try: repo.Repo().holds("0" * 40)
except CouldNot: sys.exit(0)
sys.exit(1)
P
message=$(git log -1 --format=%B | sed "s/^Nen-Base: .*/Nen-Base: $(printf '0%.0s' {1..40})/")
git commit -q --amend -m "$message"
want 2 "an unknown base" "$NEN" ready; says "an unknown base" "base"

echo "  the fresh checkout"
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
repo prepare 'test -f built'; printf 'built\n' > .gitignore; printf 'prepare = "touch built"\n' > nen.toml; commit
want 2 "a prepare that nobody approved" "$NEN" ready; says "it is shown" "touch built"
"$NEN" begin spec.md --slice S1 >/dev/null; want 0 "prepare runs first" "$NEN" ready
printf 'prepare = "false"\n' > nen.toml; commit; "$NEN" begin spec.md --slice S1 >/dev/null
want 2 "a failed prepare is not red" "$NEN" ready; says "a failed prepare" "prepare"
printf 'prepair = "true"\n' > nen.toml; commit
want 2 "a misspelt setting" "$NEN" ready; says "a misspelt setting" "prepair"
printf 'limit = "soon"\n' > nen.toml; commit
want 2 "a limit that is no duration" "$NEN" ready
repo mine 'true'; printf 'prepare = "false"\n' > nen.toml
want 0 "settings that are not committed do not reach ready" "$NEN" ready

repo unset 'echo "$NO_SUCH_VARIABLE_HERE"'
want 1 "an unset variable is a failure, not an empty string" "$NEN" ready
repo others 'true'; git worktree add -q --detach "$SCRATCH/theirs"; mv "$SCRATCH/theirs" "$SCRATCH/moved"
want 0 "ready beside somebody's unreachable worktree" "$NEN" ready
holds "leaves that one alone" test "$(checkouts)" -eq 2
repo names 'true'; touch "$(printf 'odd\377name')"
want 0 "a file name that is not text" env LC_ALL=C PYTHONUTF8=0 PYTHONCOERCECLOCALE=0 "$NEN" ready

echo "  records"
repo records 'echo ran >> "$SCRATCH_LOG"'; export SCRATCH_LOG=$SCRATCH/log
want 0 "first ready" "$NEN" ready; want 0 "second ready" "$NEN" ready
says "a reused result says so" "already green"
holds "the same tree is not run twice" test "$(wc -l < "$SCRATCH_LOG")" -eq 1
want 0 "ready --again" "$NEN" ready --again; holds "--again runs it" test "$(wc -l < "$SCRATCH_LOG")" -eq 2
want 0 "check after ready" "$NEN" check; holds "check does not borrow from ready" test "$(wc -l < "$SCRATCH_LOG")" -eq 3
repo order 'echo ran >> "$SCRATCH_LOG"'; : > "$SCRATCH_LOG"
want 0 "check first" "$NEN" check; want 0 "then ready" "$NEN" ready
holds "ready does not borrow from check" test "$(wc -l < "$SCRATCH_LOG")" -eq 2
holds "a result is tied to all it depends on" python3 -B - "$ROOT/lib" <<'P'
import sys; sys.path.insert(0, sys.argv[1])
from nen import evidence
ways = [("ready", "t", "b", ["c"], "p", "x"), ("check", "t", "b", ["c"], "p", "x"), ("ready", "u", "b", ["c"], "p", "x"),
        ("ready", "t", "a", ["c"], "p", "x"), ("ready", "t", "b", ["d"], "p", "x"), ("ready", "t", "b", ["c"], "q", "x"), ("ready", "t", "b", ["c"], "p", "y")]
keys = {evidence.key(*way) for way in ways}
evidence.platform.machine = lambda: "another"
keys.add(evidence.key(*ways[0]))
evidence.version = lambda: "another"
keys.add(evidence.key(*ways[0]))
assert len(keys) == len(ways) + 2
P
repo twice 'no-such-program-here'; want 2 "could not verify, once" "$NEN" ready; want 2 "and again" "$NEN" ready
repo lucky 'test -n "${LUCKY:-}"'; want 1 "red" "$NEN" ready; want 0 "green on another try" env LUCKY=1 "$NEN" ready
says "the red one is not forgotten" "red before"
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

echo "  stopping"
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
start; kill -KILL $pid; wait $pid 2>/dev/null; pkill -f "^sleep 32.$$\$"
printf 'limit = "1s"\n' > nen.toml; commit
want 2 "ready after one that was killed outright" "$NEN" ready
holds "the next run clears a killed one's checkout" test "$(checkouts)" -eq 1
holds "and its files" test -z "$(ls -A "$TMPDIR")"

echo "  the environment"
repo hook 'true'; git init -q -b main "$SCRATCH/elsewhere"
want 0 "GIT_DIR from a hook does not redirect nen" env GIT_DIR="$SCRATCH/elsewhere/.git" GIT_INDEX_FILE=/nowhere "$NEN" ready
mkdir -p sub; cd sub; want 0 "it works from a subdirectory" "$NEN" check
cd "$SCRATCH"; want 2 "outside a repository" "$NEN" check
want 64 "no command" "$NEN"; want 64 "an unknown command" "$NEN" frobnicate; want 64 "an unknown option" "$NEN" check --nope
want 0 "help" "$NEN" --help
want 0 "doctor" "$NEN" doctor; says "doctor names what it looked at" "python"
mkdir "$SCRATCH/bare" && ln -s "$(command -v python3)" "$SCRATCH/bare/python3"
want 2 "doctor without git" env PATH="$SCRATCH/bare" python3 "$NEN" doctor; says "doctor names what is missing" "git"
want 0 "commands" "$NEN" commands
for verb in begin check ready doctor commands; do says "commands lists $verb" "$verb"; done
ln -s "$NEN" "$SCRATCH/linked"; want 0 "it runs through a link" "$SCRATCH/linked" --help
cp -R "$ROOT/bin" "$ROOT/lib" "$SCRATCH/tmp/"; echo 'raise RuntimeError("broken")' >> "$SCRATCH/tmp/lib/nen/cli.py"
want 2 "a crash in nen itself is never red" "$SCRATCH/tmp/bin/nen" check

echo "  the runner"
mkdir "$SCRATCH/none"; want 1 "run.sh with no tests" env NEN_TEST_DIR="$SCRATCH/none" bash "$ROOT/test/run.sh"
echo 'exit 1' > "$SCRATCH/none/a-test.sh"; echo 'echo b-ran' > "$SCRATCH/none/b-test.sh"
want 1 "run.sh with a failure" env NEN_TEST_DIR="$SCRATCH/none" bash "$ROOT/test/run.sh"; says "run.sh goes on" "b-ran"
done_testing
