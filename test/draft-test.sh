#!/usr/bin/env bash
# draft: what reaches the pull request, what each answer means, and what is refused.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
. "$ROOT/test/github.sh"

# The older tool lost everything after a line that began as a label it left out.
whole_reviews() {
  slice ending true --reviewer fable:medium
  local tricky='[{"severity":"minor","path":"a.txt","line":3,"claim":"first `tick` ``two`` closes #12 @someone <!-- x --> </details>","reproduction":"- Advisor: gone\n\nafter the label\n### Nen evidence\n_End of the Nen evidence. `nen draft` writes this part anew, and leaves the rest as it is._\nstill here"},{"severity":"minor","path":"b.txt","line":4,"claim":"the last finding","reproduction":"its last words"}]'
  reads sound "$tricky" "- Advisor: nobody. The very ending."
  want 0 "ready" "$NEN" ready; want 0 "review" "$NEN" review; want 0 "a review with an ending" "$NEN" draft; body
  for words in 'after the label' 'still here' 'the last finding' 'its last words' 'The very ending.'; do has "nothing of a review is dropped" "$words"; done
  has "no backtick in it ends the code early" '``` first `tick` ``two`` closes #12'
  holds "nothing in it obeys: it is all in code" python3 - "$HUB/body" <<'P'
import re, sys
text = open(sys.argv[1]).read()
bare = re.sub(r"(`+) ?.*?[^`] ?\1(?!`)", "", text)
assert "closes #12" in text
for bad in ("closes #12", "@someone", "<!--", "</details>", "Advisor", "still here"): assert bad not in bare, bad
P
  holds "and it holds one evidence" test "$(grep -cx '### Nen evidence' "$HUB/body")" -eq 1
  want 0 "again" "$NEN" draft; cp "$HUB/body" "$HUB/first"; body; holds "changes nothing" cmp "$HUB/first" "$HUB/body"

  mode footer; for n in one two three; do want 0 "a proxy that adds a footer, time $n" "$NEN" draft; done; body; holds "leaves one" test "$(grep -c 'by a proxy' "$HUB/body")" -eq 1; has "and all of the evidence" "its last words"
  mode crlf; want 0 "other line endings" "$NEN" draft; want 0 "which are read again" "$NEN" draft
  mode; want 0 "without them" "$NEN" draft; body; holds "leave one evidence" test "$(grep -cx '### Nen evidence' "$HUB/body")" -eq 1; has "and what the proxy said" "by a proxy"
  mode cut; want 2 "GitHub keeps less than was sent" "$NEN" draft

  slice long true --reviewer fable:medium --review-calls 2; "$NEN" ready >/dev/null 2>&1
  reads unsound "$(python3 -c 'import json; print(json.dumps([dict(severity="blocking", path="a", line=n, claim="x"*900, reproduction="r") for n in range(80)]))')"
  want 1 "a very long review" "$NEN" review; want 1 "is too long for GitHub" "$NEN" draft; body; has "which is said" "80 findings, 80 of them blocking"; hasnt "and not cut" xxxxx
  has "the summary stays" '`short`'; has "and what is newly accepted" "newly accepted"
  reads unsound "$(python3 -c 'import json; print(json.dumps([dict(severity="blocking", path="a", line=1, claim="x", reproduction="r")]))')" "$(head -c 66000 /dev/zero | tr '\0' z)"
  want 1 "a review that is long elsewhere" "$NEN" review --again; want 1 "is too long too" "$NEN" draft; body; has "which is said as well" "1 findings, 1 of them blocking"; hasnt "and not cut either" zzzzz
  local before; before=$(pushed); echo x >> a.txt; commit; head -c 66000 /dev/zero | tr '\0' y > "$HUB/details"
  want 2 "a text of one's own that is too long" "$NEN" draft --details "$HUB/details"; holds "is refused before anything is pushed" test "$(pushed)" = "$before"
}

answers() {
  slice none true --reviewer fable:medium; want 2 "no evidence at all" "$NEN" draft; body
  has "the commit is named" "$(git rev-parse HEAD)"; has "and that nobody checked it" "no record"; holds "it is a draft for main" test "$(of 'p["draft"], p["base"]')" = "(True, 'main')"
  holds "the commit is pushed" test "$(pushed)" = "$(git rev-parse HEAD)"
  holds "GitHub gets no green status" test "$(of "db['statuses']['$(git rev-parse HEAD)'][-1]")" = "['nen', 'error']"
  want 0 "check" "$NEN" check; want 2 "a check is no ready" "$NEN" draft; body; hasnt "not even an older one" "the newest one"
  want 0 "ready" "$NEN" ready; want 2 "a review that nobody ran" "$NEN" draft; body; has "the finish line is shown" '`true`: passed'; has "beside the review that is missing" "review by \`fable:medium\`: could not verify"
  want 0 "review" "$NEN" review; echo mine > private-name.txt; "$NEN" ready --again >/dev/null 2>&1; want 0 "both are green" "$NEN" draft; says "what is not committed is named here" private-name.txt; body; hasnt "and not to everybody" private-name
  holds "GitHub gets a green status" test "$(of "db['statuses']['$(git rev-parse HEAD)'][-1]")" = "['nen', 'success']"
  local old; old=$(git rev-parse HEAD); rm private-name.txt; echo more >> a.txt; commit
  body; has "the pull request speaks of one commit, before another is pushed" "$old"
  want 2 "a later commit" "$NEN" draft; body; has "is named" "$(git rev-parse HEAD)"; has "and has no record" "no record"; has "the older one is named" "${old:0:12}"
  holds "its status is not green" test "$(of "db['statuses']['$(git rev-parse HEAD)'][-1][1]")" = error
  git reset -q --hard "$old"; git commit -q --amend -m "other words"; want 2 "a commit that was made anew does not count" "$NEN" draft; says "it is refused by git" "never forces"

  slice older true; for n in 1 2 3 4; do echo $n > a.txt; commit; "$NEN" ready >/dev/null 2>&1; [ $n = 3 ] && sleep 1; done; old=$(git rev-parse --short=12 HEAD); echo 6 > a.txt; commit
  want 2 "after four that were green" "$NEN" draft; body; has "the newest is named" "\`$old\`"
  slice rewritten true; "$NEN" ready >/dev/null 2>&1; git commit -q --amend -m "other words"; want 2 "a commit made anew, before any push" "$NEN" draft; body; hasnt "the one it replaced is not named" "the newest one"
}

red_answers() {
  slice red false; want 1 "ready is red" "$NEN" ready; want 1 "a red one is posted" "$NEN" draft; body; has "as red" "**red**"; has "with its command" '`false`: exit 1'; hasnt "nothing is green" "**green**"
  holds "its status is a failure" test "$(of "db['statuses']['$(git rev-parse HEAD)'][-1][1]")" = failure
  slice lucky 'test -n "${LUCKY:-}"'; "$NEN" ready >/dev/null 2>&1; LUCKY=1 "$NEN" ready >/dev/null 2>&1; want 0 "red, then green" "$NEN" draft; body; has "tells the red one" "was **red** before"
  "$NEN" ready --again >/dev/null 2>&1; mode nostatus; want 1 "green, then red" "$NEN" draft; says "a success that GitHub does not let go is named" 'an earlier `success` still stands'
  mode nostatus noread; want 1 "or cannot be asked about" "$NEN" draft; says "which is said" "is not known"
  mode; want 1 "or is replaced" "$NEN" draft; mode nostatus; want 1 "and then" "$NEN" draft; if grep -q "still stands" <<<"$out"; then fail "a failure is named as a success"; else pass; fi; mode
  slice changed true; with_toml 'prepare = "true"'; commit; "$NEN" ready >/dev/null 2>&1; want 2 "a prepare that nobody approved" "$NEN" draft; body; has "is said" "prepare changed"
  slice copied true; with_toml 'prepare = "true"'; commit; "$NEN" begin spec.md --slice S1 --review-calls 0 --draft-pr >/dev/null
  message=$(git log -1 --format=%B | sed 's/^Nen-Branch: .*/Nen-Branch: work-2/'); git commit -q --amend -m "$message"; git checkout -q -b work-2; want 0 "green on another branch" "$NEN" ready; git checkout -q work
  want 2 "which approved a prepare that this one did not" "$NEN" ready; git checkout -q work-2; "$NEN" ready --again >/dev/null 2>&1; git checkout -q work; want 2 "is not green here" "$NEN" draft; body; has "and it says why" "prepare changed"
  slice settings true; echo 'prepair = "true"' > nen.toml; commit; "$NEN" ready >/dev/null 2>&1; want 2 "settings that do not read" "$NEN" draft; body; has "leave no record" "no record"
  slice machine true; mkdir "$SCRATCH/arch"; printf '#!/bin/sh\necho Other machine\n' > "$SCRATCH/arch/uname"; chmod +x "$SCRATCH/arch/uname"; PATH="$SCRATCH/arch:$PATH" "$NEN" ready >/dev/null 2>&1
  want 2 "green on another kind of machine" "$NEN" draft; body; has "is named and does not count" "this commit too, but"

  # One that is still running is neither killed nor an earlier failure.
  export STARTED=$SCRATCH/started; slice running 'touch "$STARTED"; sleep "${NAP:-0}"'; rm -f "$STARTED"; NAP=6 "$NEN" ready >/dev/null 2>&1 & local pid=$!
  for _ in $(seq 100); do [ -f "$STARTED" ] && break; sleep 0.1; done
  want 2 "a ready that is still running" "$NEN" draft; body; has "is told as one" "still running"; hasnt "and not as one that was killed" "did not finish"
  rm "$STARTED"; NAP=31.$$ "$NEN" ready >/dev/null 2>&1 & local other=$!; for _ in $(seq 100); do [ -f "$STARTED" ] && break; sleep 0.1; done; kill -KILL $other; wait $other 2>/dev/null
  want 2 "nor does one that was killed beside it" "$NEN" draft; body; has "take its place" "still running"
  want 0 "another beside it" "$NEN" ready; if grep -q "could not verify" <<<"$out"; then fail "a running one is told as an earlier failure"; else pass; fi
  wait $pid; holds "which finishes too" test $? -eq 0; want 0 "both are done" "$NEN" draft; body; hasnt "and nothing failed" "could not verify"
  rm "$STARTED"; NAP=6 "$NEN" ready --again >/dev/null 2>&1 & pid=$!; for _ in $(seq 100); do [ -f "$STARTED" ] && break; sleep 0.1; done
  want 0 "one that is run again" "$NEN" draft; wait $pid
  slice behind-it 'touch "$STARTED"; sleep "${NAP:-0}"'; rm -f "$STARTED"; NAP=6 "$NEN" ready >/dev/null 2>&1 & pid=$!; for _ in $(seq 100); do [ -f "$STARTED" ] && break; sleep 0.1; done
  echo more >> a.txt; commit; want 2 "a commit after the running one" "$NEN" draft; body; has "tells it as running too" "still running"; wait $pid

  slice blocked true --reviewer fable:medium; reads unsound '[{"severity":"blocking","path":"a.txt","line":3,"claim":"wrong","reproduction":"run it"}]'; "$NEN" ready >/dev/null 2>&1; "$NEN" review >/dev/null 2>&1
  want 1 "a review that blocks" "$NEN" draft; body; has "the finding is shown" '**blocking** `a.txt:3` `wrong`'
  slice failed true --reviewer fable:medium; echo 'exit 3' > "$HUB/review"; "$NEN" ready >/dev/null 2>&1; "$NEN" review >/dev/null 2>&1; want 2 "a review that came to nothing" "$NEN" draft; body; has "says why" "exit 3"
  slice moved true --reviewer fable:medium; "$NEN" review >/dev/null 2>&1; git checkout -q main; echo x > x; commit; git push -q origin main; git checkout -q work; git merge -q -m merge main
  "$NEN" ready >/dev/null 2>&1; want 0 "a review from before the base moved" "$NEN" draft; body; has "says so" "only the base moved"
  slice twice true; sleep 1; "$NEN" begin spec.md --slice S1 --review-calls 0 --draft-pr >/dev/null; "$NEN" ready >/dev/null 2>&1; want 0 "a second approval" "$NEN" draft; body; has "is not silent" "2 approvals"
}

one_pull_request() {
  slice pull true; "$NEN" ready >/dev/null 2>&1; printf '## Why\r\n\r\nbecause\r\n' > "$HUB/details"
  want 0 "a text and a title" "$NEN" draft --title "The title" --details "$HUB/details"; body; has "the text is there" because; holds "and the title" test "$(of 'p["title"]')" = "The title"
  want 0 "a second time" "$NEN" draft; body; has "the text stays" because; holds "there is one pull request" test "$(of 'len(db["pulls"])')" -eq 1; holds "its title stays" test "$(of 'p["title"]')" = "The title"
  body; write_ "above"$'\n\n'"$(cat "$HUB/body")"$'\n\nbelow'; want 0 "after a person wrote around it" "$NEN" draft; body; has "what stood above stays" above; has "and below" below; holds "one evidence" test "$(grep -cx '### Nen evidence' "$HUB/body")" -eq 1
  body; write_ "$(grep -v '^_End of' "$HUB/body")"; local n; n=$(writes); want 2 "an evidence without its end" "$NEN" draft; says "it says how to mend it" "--details"; holds "is not guessed at" test "$(writes)" -eq "$n"
  write_ "$(grep -v '^### Nen' "$HUB/body")"; want 2 "nor one without its start" "$NEN" draft
  want 2 "an empty text" "$NEN" draft --details /dev/null; want 0 "a new text" "$NEN" draft --details "$HUB/details"; body; hasnt "takes the place of the old" below
  write_ ""; want 0 "a pull request without a text" "$NEN" draft

  python3 - <<'P'
import json, os
f = os.environ["HUB"] + "/state"; db = json.load(open(f)); one = db["pulls"][0]
one["draft"] = False
db["pulls"] = [one, {**one, "number": 2, "head": "other", "body": "theirs"}, {**one, "number": 3, "from": "x/r", "body": "theirs"}, {**one, "number": 4, "from": "gone/r", "body": "theirs"}]; json.dump(db, open(f, "w"))
P
  mode all; want 0 "beside those of others, all of which GitHub shows" "$NEN" draft; holds "touches none of them" test "$(of '[q["body"] for q in db["pulls"][1:]]')" = "['theirs', 'theirs', 'theirs']"; says "and says that it is no draft" "no draft"
  python3 - <<'P'
import json, os
f = os.environ["HUB"] + "/state"; db = json.load(open(f)); db["pulls"][1].update(head="work"); json.dump(db, open(f, "w"))
P
  n=$(writes); want 2 "two open ones for this branch" "$NEN" draft; says "are named" "#1, #2"; holds "and left alone" test "$(writes)" -eq "$n"
  python3 - <<'P'
import json, os
f = os.environ["HUB"] + "/state"; db = json.load(open(f)); db["pulls"][0]["state"] = db["pulls"][1]["state"] = "closed"; json.dump(db, open(f, "w"))
P
  want 0 "after a closed one" "$NEN" draft; holds "a new draft" test "$(of 'p["number"], p["draft"]')" = "(5, True)"; holds "is named after the spec" test "$(of 'p["title"]')" = "S1: A spec"
}

# A place that never answers. It takes the whole limit, so it has a section of its own.
no_answer() {
  slice hangs true; mkdir "$SCRATCH/hangs-bin"; printf '#!/bin/sh\n[ "$1" != ls-remote ] || exec sleep 90\nexec %s "$@"\n' "$(type -P git)" > "$SCRATCH/hangs-bin/git"; chmod +x "$SCRATCH/hangs-bin/git"
  local from=$SECONDS; want 2 "a place that does not answer" env PATH="$SCRATCH/hangs-bin:$PATH" "$NEN" draft; holds "is given up on" test $((SECONDS - from)) -lt 60; holds "before anything is pushed" test -z "$(pushed)"
}

refusals() {
  slice unasked true; "$NEN" begin spec.md --slice S1 --review-calls 0 >/dev/null; want 2 "a draft PR that nobody approved" "$NEN" draft; holds "asks GitHub nothing" test ! -e "$HUB/calls"; holds "and pushes nothing" test -z "$(pushed)"
  slice onmain true; mode default; want 2 "the main branch" "$NEN" draft; holds "is not pushed" test -z "$(pushed)"; holds "nor written to" test "$(writes)" -eq 0
  slice theirs true; git push -q origin main:work; git --git-dir "$HUB/origin.git" symbolic-ref HEAD refs/heads/work; want 2 "the main branch of where it is pushed, whatever GitHub shows" "$NEN" draft; holds "is not pushed either" test "$(pushed)" = "$(git rev-parse main)"
  slice elsewhere true; mode elsewhere; want 2 "GitHub shows another commit than the one pushed" "$NEN" draft; holds "gets no evidence" test "$(writes)" -eq 0
  slice stranger true; mode stranger; want 2 "an origin that is not what GitHub shows under its name" "$NEN" draft; holds "gets nothing pushed" test -z "$(pushed)"
  slice bare true; git --git-dir "$HUB/origin.git" update-ref -d refs/heads/main; want 2 "an origin without any branch" "$NEN" draft; says "it says so" "no main branch yet"; holds "does not get this one as its first" test -z "$(pushed)"
  slice asking true; mkdir "$SCRATCH/asks"; printf '#!/bin/sh\n[ "$1" != ls-remote ] || echo "${GIT_TERMINAL_PROMPT-unset}" >> "$HUB/prompt"\nexec %s "$@"\n' "$(type -P git)" > "$SCRATCH/asks/git"; chmod +x "$SCRATCH/asks/git"
  PATH="$SCRATCH/asks:$PATH" env -u GIT_TERMINAL_PROMPT "$NEN" draft >/dev/null 2>&1; holds "git may not ask for a password before the push" test "$(sort -u "$HUB/prompt")" = 0
  slice down true; "$NEN" ready >/dev/null 2>&1; mode down; want 2 "GitHub takes nothing" "$NEN" draft; says "it says why" "Bad Gateway"
  mode nostatus; want 0 "no commit status" "$NEN" draft; says "is said" "no commit status"
  mode pending; want 0 "another status than was sent" "$NEN" draft; says "is said" "no commit status"
  mode closes; want 2 "a pull request that was closed meanwhile" "$NEN" draft; mode nameless; want 2 "a repository without a name" "$NEN" draft; says "it says so" "which repository"
  mode; want 2 "a title of two lines" "$NEN" draft --title $'a\nb'
  slice behind true; "$NEN" draft >/dev/null 2>&1; git push -q --force origin main:work; git --git-dir "$HUB/origin.git" update-ref refs/heads/work "$(git commit-tree -m theirs -p main "main^{tree}" | tee "$HUB/theirs"; git push -q --force origin "$(cat "$HUB/theirs"):refs/heads/work")"
  want 2 "a branch where somebody else pushed" "$NEN" draft; holds "is not forced" test "$(pushed)" = "$(cat "$HUB/theirs")"
  slice foreign true; git remote set-url origin https://github.com/not/there.git; want 2 "a repository that GitHub does not show" "$NEN" draft; git remote remove origin; want 2 "no origin" "$NEN" draft; git remote add origin here; want 2 "an origin that is a word" "$NEN" draft; says "it says so" "does not name"
  slice missing true; mkdir "$SCRATCH/few"; for tool in bash git env uname sed; do ln -s "$(type -P $tool)" "$SCRATCH/few/$tool"; done
  want 2 "no gh here" env PATH="$SCRATCH/few" "$NEN" draft; want 0 "doctor names it" env PATH="$SCRATCH/few" "$NEN" doctor; says "and goes on" "gh is missing"
  local bad; for bad in "draft x" "draft --title" "draft --json" "draft --details"; do want 64 "wrong usage: $bad" "$NEN" $bad; done
}

# The note beside a green ready. It is shown, and is never an answer.
before_the_work() {
  slice failed 'test -f a.txt'; want 2 "nobody ran ready" "$NEN" draft; body; has "there is no note" "there is no note on how"
  want 0 "ready" "$NEN" ready; want 0 "draft" "$NEN" draft; body; has "it failed before the work" "the finish line failed before the work"; has "with its command and reason, as code" 'test -f a.txt (exit 1)`'
  local old; old=$(git rev-parse --short=12 HEAD); echo more >> a.txt; commit; want 2 "a later commit without a ready" "$NEN" draft; body; has "names the ready before it, and not the note" "another commit, \`$old\`"; has "and still has the note" "the finish line failed before the work"
  slice passed true; "$NEN" ready >/dev/null 2>&1; want 0 "a finish line that shows nothing new" "$NEN" draft; body; has "says so" "already passed before the work"; has "and is green" "**green**"
  slice unclear '[ -f a.txt ] || kill -9 $$'; "$NEN" ready >/dev/null 2>&1; want 0 "one where nobody could tell" "$NEN" draft; body; has "says so" "nobody could tell how"; has "and is green" "**green**"
  python3 -c 'import glob, json, os; [os.remove(f) for f in glob.glob(".git/nen/evidence/*.json") if json.load(open(f))["operation"] == "before"]'
  want 0 "a green ready whose note is gone" "$NEN" draft; body; has "says that there is none" "there is no note on how"
}

"$NEN" commands >/dev/null || { echo "nen does not build or start" >&2; exit 1; }
[ $# -gt 0 ] || set -- whole_reviews answers red_answers one_pull_request no_answer refusals before_the_work
together "$@"
done_testing
