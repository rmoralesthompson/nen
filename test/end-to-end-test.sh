#!/usr/bin/env bash
# One slice from a new spec to its draft pull request on a stand-in GitHub, through a gate that is red, one that is
# killed and one that is skipped. Each has to be seen where a person merges.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
. "$ROOT/test/github.sh"

# shows <answer> <exit> <status>: the pull request, the program and GitHub's own status say the same of the last commit.
shows() {
  want "$2" "the draft while it is $1" "$NEN" draft; body
  has "the whole is $1" "**$1** for commit $(git rev-parse HEAD)"
  holds "and GitHub's status is $3" test "$(of "db['statuses']['$(git rev-parse HEAD)'][-1][1]")" = "$3"
  holds "there is one pull request, a draft, for this very commit" test "$(of 'len(db["pulls"]), p["draft"], p["head"]') $(pushed)" = "(1, True, 'work') $(git rev-parse HEAD)"
}

one_slice() {
  hub "$SCRATCH/one"; echo start > README; echo /handoff/ > .gitignore; commit start; git push -q origin main; git checkout -q -b work
  # Chart: a number, a finish line that fails before the work is done, one approval.
  # The fetch cannot reach the stand-in, which `spec new` says and goes on from.
  want 0 "a spec gets its number" env GIT_ALLOW_PROTOCOL=file "$NEN" spec new "A greeting"; local spec=latent/0001-a-greeting.md; holds "and its file" test -f $spec
  export STARTED=$SCRATCH/started
  want 2 "without a finish line it cannot be approved" "$NEN" begin $spec --slice S1
  python3 - $spec <<'P'
import sys
text = open(sys.argv[1]).read(); old = "# one command per line, each of which can fail"
assert old in text
open(sys.argv[1], "w").write(text.replace(old, 'grep -q hello greeting\ntouch "$STARTED"; sleep "${NAP:-0}"'))
P
  commit "the spec"; want 0 "it is approved" "$NEN" begin $spec --slice S1 --reviewer fable:medium --review-calls 2 --draft-pr
  want 1 "the finish line fails before the work" "$NEN" check
  reads sound '[]'

  # A red gate: the file is there, and was not committed.
  echo hello > greeting; want 0 "the work in progress passes" "$NEN" check
  want 1 "what was committed does not" "$NEN" ready
  shows red 1 failure; has "the command that failed is named" '❌ `grep -q hello greeting`'; has "the review that nobody ran is named beside it" 'review by `fable:medium`: could not verify'

  # A killed gate.
  commit greeting; rm -f "$STARTED"; NAP=31.$$ "$NEN" ready >/dev/null 2>&1 & local pid=$! n
  for n in $(seq 100); do [ -f "$STARTED" ] && break; sleep 0.1; done; kill -KILL $pid; wait $pid 2>/dev/null
  shows "could not verify" 2 error; has "it is told from one that nobody started" "did not finish"; hasnt "and nothing is green" "✅"

  # A skipped gate: all else is green.
  want 0 "ready" "$NEN" ready
  shows "could not verify" 2 error; has "ready is green" '`nen ready`: green'; has "the killed one is not forgotten" "was **could not verify** before"; has "the review is missing" "there is no record of it for this commit"

  # Red by its review, mended, and green.
  reads unsound '[{"severity":"blocking","path":"greeting","line":1,"claim":"too short","reproduction":"read it"}]'
  want 1 "the review finds something" "$NEN" review; shows red 1 failure; has "which is shown" "too short"
  echo hello, world > greeting; commit mended; shows "could not verify" 2 error; has "a new commit starts from nothing" "there is no record of it for this commit"
  reads sound '[]'; want 0 "ready again" "$NEN" ready; want 0 "the second review" "$NEN" review
  shows green 0 success; has "in a fresh checkout" "in a fresh checkout"

  # What a fresh session goes on from, and that the approval was the only consent there is.
  want 0 "a handoff" "$NEN" handoff create --title "A greeting" --details README; want 0 "its kickoff" "$NEN" handoff kickoff; says "names the commit" "$(git rev-parse HEAD)"
  holds "main is as it was" test "$(git --git-dir "$HUB/origin.git" rev-parse main)" = "$(git rev-parse main)"
}

"$NEN" commands >/dev/null || { echo "nen does not build or start" >&2; exit 1; }
together one_slice
done_testing
