#!/usr/bin/env bash
# review: what each answer means, what it may spend, and what a record is tied to. No model is called: `claude` is a
# stand-in that prints what the real one prints.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

mkdir "$SCRATCH/bin" && cat > "$SCRATCH/bin/claude" <<'STUB' && chmod +x "$SCRATCH/bin/claude"
#!/usr/bin/env bash
# $STUB is a folder: `calls` counts, `act` is run, and `args`, `brief`, `cwd` and `env` keep what the last call got.
[ "$1" != --version ] || { echo "0.0 (stand-in)"; exit 0; }
while [ $# -gt 0 ]; do case $1 in --model) model=$2 ;; --effort) effort=$2 ;; esac; all+=("$1"); shift; done
echo "$model:$effort" >> "$STUB/calls"; printf '%s\n' "${all[@]}" > "$STUB/args"; cat > "$STUB/brief"; pwd > "$STUB/cwd"; env > "$STUB/env"
seen=claude-$model-5-2 verdict=sound accepts=nothing findings= error=false tokens=70
says() { printf '{"type":"assistant","message":{"model":"%s","content":[]},"parent_tool_use_id":null}\n' "${1-$seen}"; }
ends() {
  printf '{"type":"result","subtype":"success","is_error":%s,"result":"words","total_cost_usd":0.%s,"modelUsage":{"claude-%s-5-2":{}},"usage":{"input_tokens":%s,"output_tokens":0,"cache_creation_input_tokens":0,"cache_read_input_tokens":0},"structured_output":{"verdict":"%s","summary":"short","newly_accepts":"%s","findings":[%s]}}\n' "$error" "$tokens" "$model" "$tokens" "$verdict" "$accepts" "$findings"
}
finding() { printf '{"severity":"%s","path":"a.txt","line":3,"claim":"%s","reproduction":"run it"}' "$1" "${2:-it is wrong}"; }
echo '{"type":"system","subtype":"init","message":"text"}'
. "$STUB/act"
STUB
cat > "$SCRATCH/bin/agy" <<'AGYSTUB' && chmod +x "$SCRATCH/bin/agy"
#!/usr/bin/env bash
[ "$1" != --version ] || { echo "1.6.4 (stand-in)"; exit 0; }
while [ $# -gt 0 ]; do
  case $1 in
    --print|-p)
      if [ $# -lt 2 ] || [[ "$2" == -* ]]; then
        echo "Error: --print took \"${2:-}\" as its prompt" >&2; exit 2
      fi ;;
    --model) model=$2 ;;
    --effort) effort=$2 ;;
  esac
  all+=("$1"); shift
done
echo "agy:$model:$effort" >> "$STUB/calls"; printf '%s\n' "${all[@]}" > "$STUB/args"; cat > "$STUB/brief"; pwd > "$STUB/cwd"; env > "$STUB/env"
seen=$model-$effort status=SUCCESS errtext= turns=1 verdict=sound accepts=nothing findings= tokens=70 out_tokens=12 cached=30 denied= with_model=1 with_structured=0
finding() { printf '{"severity":"%s","path":"a.txt","line":3,"claim":"%s","reproduction":"run it"}' "$1" "${2:-it is wrong}"; }
opinion() { printf '{"verdict":"%s","summary":"short","newly_accepts":"%s","findings":[%s]}' "$verdict" "$accepts" "$findings"; }
ends() {
  local resp model_field="" struct_field=""
  resp=$(printf '%s' "${1-$(opinion)}" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')
  if [ "$with_model" = 1 ]; then model_field=$(printf '"model":"%s",' "$seen"); fi
  if [ "$with_structured" = 1 ]; then struct_field=$(printf '"structured_output":%s,' "$(opinion)"); fi
  printf '{"conversation_id":"conv-1","status":"%s",%s%s"response":%s,"error":"%s","num_turns":%s,"usage":{"input_tokens":%s,"output_tokens":%s,"thinking_tokens":5,"cache_read_tokens":%s,"total_tokens":%s},"denied_actions":[%s]}\n' "$status" "$model_field" "$struct_field" "$resp" "$errtext" "$turns" "$tokens" "$out_tokens" "$cached" "$((tokens + out_tokens))" "$denied"
}
. "$STUB/act"
AGYSTUB
export PATH=$SCRATCH/bin:$PATH

# change <name> [begin's options...]: a repository with an approved change; the stand-in finds it sound.
change() {
  local dir=$SCRATCH/$1; shift
  git init -q -b main "$dir" && cd "$dir" || exit 1
  git config user.name t && git config user.email t@example.invalid
  spec true; seq 30 > base.txt; yes same | head -40 > same.txt; { base_toml; printf "${TOML:-}"; } > nen.toml; commit start; fetched; git checkout -q -b work
  "$NEN" begin spec.md --slice S1 "$@" >/dev/null || { echo "begin failed in $dir" >&2; exit 1; }
  echo the-change > a.txt; commit change
  export STUB=$dir.stub; mkdir "$STUB"; act 'says; ends'
}
fetched() { git update-ref refs/remotes/origin/main main; }
act() { printf '%s\n' "$1" > "$STUB/act"; }
calls() { if [ -f "$STUB/calls" ]; then wc -l < "$STUB/calls" | tr -d ' '; else echo 0; fi; }
spent() { holds "$1: $2 calls, and it made $(calls)" test "$(calls)" -eq "$2"; }
records() { find "$(git rev-parse --git-common-dir)/nen/reviews" -name '*.json' | wc -l | tr -d ' '; }

answers() {
  local n=0
  answer() { n=$((n + 1)); change "answer$n" --reviewer fable:medium; act "$3"; want "$1" "$2" "$NEN" review; }
  answer 0 "a sound change" 'says; ends'
  answer 0 "a minor finding does not block" 'findings=$(finding minor); says; ends'; says "but is shown" "a.txt:3"
  answer 1 "a blocking finding" 'verdict=unsound; findings=$(finding minor),$(finding blocking); says; ends'
  answer 1 "a blocking finding outranks the verdict" 'findings=$(finding blocking); says; ends'
  answer 1 "a verdict outranks a missing finding" 'verdict=unsound; says; ends'
  answer 1 "a finding of an unknown kind blocks" 'findings=$(finding serious); says; ends'
  answer 2 "no verdict" 'verdict=; says; ends'
  answer 2 "no word on what is newly accepted" 'accepts=; says; ends'
  answer 2 "no structured answer" 'says; ends | sed "s/,\"structured_output.*/}/"'
  answer 2 "no result" 'says'
  answer 2 "a result that was cut short" 'says; ends | head -c 200'
  answer 2 "two results" 'verdict=unsound; says; ends; verdict=sound; ends'
  answer 2 "a result that does not read, and one that does" 'says; echo "{\"type\":\"result\",\"is_error\":\"x\"}"; ends'
  answer 2 "a run that the program calls an error" 'says; ends | sed s/success/error_max_turns/'
  answer 2 "an error" 'error=true; says; ends'
  answer 2 "a program that fails after its answer" 'says; ends; exit 1'
  answer 2 "a program that fails after a red one" 'verdict=unsound; says; ends; exit 1'
  answer 2 "a program that somebody killed" 'says; ends; kill -9 $$'
  answer 0 "an escape in what it says" 'findings=$(finding minor "a\u001b[8mb\u009b8mc\nd"); says; ends'
  holds "does not reach the terminal" test -z "$(tr -d '\n\40-\176\200-\377' <<<"$out")"; holds "nor in its longer form" test "$(grep -c $'\xc2\x9b' <<<"$out")" -eq 0

  change nothing --reviewer fable:medium; git checkout -q main -- spec.md; git rm -q a.txt; commit; want 2 "no change at all" "$NEN" review; spent "no change" 0
  change large --reviewer fable:medium; head -c 600000 /dev/zero | tr '\0' x > large.txt; commit; want 2 "a change that is too large to read" "$NEN" review; spent "too large" 0
  echo '* -diff' > .git/info/attributes; want 2 "nor when git is told not to show it" "$NEN" review; spent "still too large" 0
  change huge --reviewer fable:medium; head -c 5000000 /dev/zero | tr '\0' x > huge.txt; commit; want 2 "a change longer than nen can hold" "$NEN" review; spent "too long" 0
  change hidden --reviewer fable:medium; echo '* -diff' > .gitattributes; commit; want 0 "a change that hides itself" "$NEN" review; holds "is shown whole" grep -qxF '+the-change' "$STUB/brief"
  change global --reviewer fable:medium; mkdir "$SCRATCH/home"; echo '* -diff' > "$SCRATCH/home/attributes"; printf '[core]\n\tattributesFile = %s\n' "$SCRATCH/home/attributes" > "$SCRATCH/home/.gitconfig"
  # What a machine sets for everyone cannot be set here, so git is asked whether it was told to leave that out.
  mkdir "$SCRATCH/git"; printf '#!/bin/sh\ncase " $* " in *" diff-tree "*) env > "%s/git.env" ;; esac\nexec "%s" "$@"\n' "$SCRATCH" "$(type -P git)" > "$SCRATCH/git/git"; chmod +x "$SCRATCH/git/git"
  want 0 "attributes for all of a person's repositories" env HOME="$SCRATCH/home" PATH="$SCRATCH/git:$PATH" "$NEN" review; holds "hide nothing" grep -qxF '+the-change' "$STUB/brief"
  holds "nor do those of the machine" grep -qxF GIT_ATTR_NOSYSTEM=1 "$SCRATCH/git.env"
}

the_model() {
  change model --reviewer fable:medium --review-calls 9
  act 'says claude-opus-5-6; ends'; want 2 "another model than asked" "$NEN" review; says "it is named" claude-opus-5-6
  act 'says; says claude-opus-5-6; ends'; want 2 "another model for a part of it" "$NEN" review; says "it is named" claude-opus-5-6
  act 'ends'; want 2 "nobody knows which model" "$NEN" review
  act 'says; says ""; ends'; want 2 "a model without a name for a part of it" "$NEN" review
  holds "every answer that was no answer is kept" test "$(cat .git/nen/reviews/*.json | grep -o '"at"' | wc -l)" -eq 4
  change exact --reviewer claude-fable-5:low --review-calls 2
  act 'says claude-fable-5-2; ends'; want 2 "a longer number is another model" "$NEN" review
  act 'says claude-fable-5-20260101; ends'; want 0 "a date is the same model" "$NEN" review
}

the_calls() {
  change calls --reviewer fable:medium --review-calls 2
  want 0 "the first call" "$NEN" review; want 0 "the same tree again" "$NEN" review; spent "a finished review is kept" 1
  want 0 "asked to read it again" "$NEN" review --again; spent "--again" 2
  want 2 "the call after the limit" "$NEN" review --again; spent "the limit" 2
  want 0 "what was read still counts" "$NEN" review
  echo more >> a.txt; commit; want 2 "a new change has no call left" "$NEN" review; spent "the limit holds for the whole slice" 2
  git commit -q --amend -m "other words"; git checkout -q main; echo x > x; commit; git checkout -q work; git rebase -q --force-rebase --reset-author-date main
  want 2 "a rebase brings no new calls" "$NEN" review; spent "a rebase" 2

  change anew --reviewer fable:medium; "$NEN" review >/dev/null 2>&1; echo more >> a.txt; commit; want 2 "one call and two changes" "$NEN" review
  git rebase -q --signoff main; want 2 "nor do other words in the approval" "$NEN" review; spent "a reworded approval" 1
  sleep 1; "$NEN" begin spec.md --slice S1 --reviewer fable:medium >/dev/null; want 0 "a new approval does" "$NEN" review; says "and is not silent" "2 approvals"; spent "a new approval" 2

  change quick --reviewer fable:medium; "$NEN" review >/dev/null 2>&1; local said=$(grep -m1 '^\*\*Approved' spec.md)
  # A second approval within the same second reads the same in the spec.
  "$NEN" begin spec.md --slice S1 --reviewer fable:medium >/dev/null; sed -i.bak "s/^\*\*Approved.*/$said/" spec.md; rm spec.md.bak; git add spec.md; git commit -q --amend --no-edit
  holds "two approvals read the same" test "$(grep '^\*\*Approved' spec.md | sort -u | wc -l)" -eq 1 -a "$(grep -c '^\*\*Approved' spec.md)" -eq 2
  want 0 "two approvals in one second" "$NEN" review --again; spent "have their own calls" 2

  change race --reviewer fable:medium --reviewer opus:low --review-calls 1; act 'sleep 1; says; ends'
  want 2 "two reviewers and one call" "$NEN" review; spent "two that race for one call" 1
  change default --reviewer fable:medium --reviewer opus:low; want 0 "without --review-calls there is one for each" "$NEN" review; spent "one for each" 2
  change none --reviewer fable:medium --review-calls 0; want 2 "no call is approved" "$NEN" review; spent "none" 0

  change red --reviewer fable:medium --review-calls 2; act 'verdict=unsound; says; ends'
  want 1 "a red review" "$NEN" review; want 1 "is not bought again" "$NEN" review; spent "a red one" 1
  act 'says; ends'; want 0 "a second opinion" "$NEN" review --again; says "does not hide the first" "was red before"
  change kept --reviewer fable:medium --review-calls 2; act 'verdict=unsound; says; ends'; "$NEN" review >/dev/null 2>&1; act 'exit 1'
  want 2 "a second call that comes to nothing" "$NEN" review --again; want 1 "leaves the finished review" "$NEN" review; says "and is not hidden" "was could not verify before"

  change cut --reviewer fable:medium --review-calls 2; "$NEN" review >/dev/null 2>&1; act 'touch "$STUB/started"; sleep 43.7'
  "$NEN" review --again >/dev/null 2>&1 & local pid=$!; for _ in $(seq 100); do [ -f "$STUB/started" ] && break; sleep 0.1; done; kill -TERM $pid; wait $pid
  want 2 "after a stopped second call" "$NEN" review --again; says "the last call is the stopped one" "stopped before"; holds "not the finished one" test "$(grep -c 'nothing blocking' <<<"$out")" -eq 0

  change failing --reviewer fable:medium; act 'error=true; tokens=0; says "<synthetic>"; ends; exit 1'
  want 2 "an error that cost nothing" "$NEN" review; act 'says; ends'; want 0 "leaves its call" "$NEN" review
  change costly --reviewer fable:medium; act 'error=true; says; ends; exit 1'
  want 2 "an error that cost something" "$NEN" review; act 'says; ends'; want 2 "does not" "$NEN" review; spent "a costly error" 1

  change unsaid --reviewer fable:medium; act 'says; echo "{\"type\":\"result\",\"subtype\":\"error_during_execution\",\"is_error\":true}"'
  want 2 "an error that does not say what it cost" "$NEN" review; act 'says; ends'; want 2 "counts" "$NEN" review; spent "an unsaid cost" 1

  change free --reviewer fable:medium; act 'says "<synthetic>"; echo "{\"type\":\"result\",\"subtype\":\"error_during_execution\",\"is_error\":true}"'
  want 2 "the program's own error without a cost" "$NEN" review; act 'says; ends'; want 2 "counts too" "$NEN" review; spent "a cost that is not stated" 1
  change mute --reviewer fable:medium; act 'error=true; tokens=0; ends; exit 1'
  want 2 "an error that nobody spoke" "$NEN" review; act 'says; ends'; want 2 "counts" "$NEN" review; spent "without a message" 1

  change missing --reviewer fable:medium; mkdir "$SCRATCH/few"; for tool in bash git env uname rm mkdir dirname sed; do ln -s "$(type -P $tool)" "$SCRATCH/few/$tool"; done
  want 2 "no claude here" env PATH="$SCRATCH/few" "$NEN" review; want 0 "takes no call" "$NEN" review
}

two_at_once() {
  change pair --reviewer fable:medium --reviewer opus:low
  # Each waits for the other, so neither can finish alone.
  act 'touch "$STUB/$model"; for _ in $(seq 100); do [ -e "$STUB/fable" ] && [ -e "$STUB/opus" ] && break; sleep 0.1; done; [ -e "$STUB/fable" ] && [ -e "$STUB/opus" ] || exit 3; [ $model = fable ] || verdict=unsound; says; ends'
  want 1 "two reviewers at once, one of them red" "$NEN" review; says "one" "fable:medium"; says "and the other" "opus:low"
  holds "both records are kept" test "$(records)" -eq 2
  want 0 "one of them alone" "$NEN" review --reviewer fable:medium; want 1 "and the other alone" "$NEN" review --reviewer opus:low; spent "both were kept" 2

  change runs --reviewer fable:medium --reviewer opus:low
  act "$(cat "$SCRATCH/pair.stub/act")"
  "$NEN" review --reviewer fable:medium >/dev/null 2>&1 & local one=$!
  want 1 "two runs at once" "$NEN" review --reviewer opus:low; wait $one; got=$?
  holds "each has its own answer (exit $got)" test "$got" -eq 0; holds "and both records are kept" test "$(records)" -eq 2

  change same --reviewer fable:medium --review-calls 2; act 'sleep 2; says; ends'
  "$NEN" review >/dev/null 2>&1 & one=$!; for _ in $(seq 100); do [ -f "$STUB/calls" ] && break; sleep 0.1; done
  want 2 "the same review twice at once" "$NEN" review; wait $one; spent "the same twice" 1
}

in_time() {
  TOML='review_limit = "1s"\n' change stubborn --reviewer fable:medium; with_toml 'review_limit = "20m"'; commit
  act 'says; trap "" TERM; sleep 41.$PPID & sleep 41.$PPID; sleep 41.$PPID'
  SECONDS=0; want 2 "a reviewer that ignores the stop signal" "$NEN" review
  holds "ends within its limit and 10 s, after $SECONDS s" test "$SECONDS" -le 11
  if pgrep -f '^sleep 41\.' >/dev/null; then fail "it left a process behind"; pkill -f '^sleep 41\.'; else pass; fi
  holds "and no checkout" test "$(git worktree list | wc -l)" -eq 1

  change stopped --reviewer fable:medium; act 'touch "$STUB/started"; sleep 42.7'
  "$NEN" review >/dev/null 2>&1 & local pid=$!; for _ in $(seq 100); do [ -f "$STUB/started" ] && break; sleep 0.1; done
  kill -TERM $pid; wait $pid; got=$?
  holds "a stopped review could not verify (exit $got)" test "$got" -eq 2
  holds "its call is on record" test "$(records)" -eq 1; act 'says; ends'; want 2 "and used" "$NEN" review; says "which is said" "stopped"; spent "a stopped one" 1
  holds "leaves no checkout" test "$(git worktree list | wc -l)" -eq 1; holds "leaves no files" test -z "$(ls -A "$TMPDIR")"
  if pgrep -f '^sleep 42\.7' >/dev/null; then fail "it left a process behind"; pkill -f '^sleep 42\.7'; else pass; fi
}

what_it_gets() {
  change gets --reviewer fable:medium --review-calls 9; echo mine > mine.txt; echo secret > .git/info/exclude
  want 0 "with something uncommitted" env CLAUDE_CODE_EFFORT_LEVEL=max GIT_DIR="$PWD/.git" "$NEN" review; says "it is named" mine.txt
  arg() { grep -qxF -- "$1" "$STUB/args"; }
  holds "the model that was approved" arg fable; holds "and its effort" arg medium
  holds "which nothing in the environment outranks" test "$(grep -c '^CLAUDE_CODE_EFFORT_LEVEL=' "$STUB/env")" -eq 0
  holds "git finds the checkout, not the caller's repository" test "$(grep -c '^GIT_DIR=' "$STUB/env")" -eq 0
  holds "it may only read" test "$(grep -A1 -xF -- --tools "$STUB/args" | tail -1)" = Read,Grep,Glob
  holds "nothing opens more than that" test "$(grep -ciE 'dangerous|bypass|add-dir|^--allowed' "$STUB/args")" -eq 0
  holds "only inside its folder" arg --restricted; holds "without the change's own hooks and instructions" arg --safe-mode; holds "or servers" arg --strict-mcp-config; holds "nobody is asked for more" arg dontAsk; holds "nothing is kept" arg --no-session-persistence; holds "no skill is at hand" arg --disable-slash-commands
  holds "it is asked what is newly accepted" grep -q '"required":\[[^]]*"newly_accepts"' "$STUB/args"
  holds "it gets the change" grep -qxF '+the-change' "$STUB/brief"; holds "and the finish line" grep -qx ' *true' "$STUB/brief"
  holds "it does not work in the person's folder" test "$(cat "$STUB/cwd")" != "$PWD"
  act 'echo x > new.txt; says; ends'; want 2 "a reviewer that writes" "$NEN" review --again; says "it is named" new.txt
  act 'echo x > secret; says; ends'; want 2 "even where git ignores it" "$NEN" review --again; says "it is named" secret
  TOML='review_tokens = "69"\n' change tokens --reviewer fable:medium; with_toml 'review_tokens = "999"'; commit
  want 0 "more tokens than the limit" "$NEN" review; says "is said" "over the limit of 69"
  echo mine > mine.txt; sleep 1; "$NEN" begin spec.md --slice S1 --reviewer fable:medium >/dev/null
  want 0 "as JSON" "$NEN" review --json; holds "it is one list" grep -q '^\[{.*"tokens":70.*\]$' <<<"$out"; says "it names the other approvals" "2 approvals"; says "and what is not committed" mine.txt
}

the_reviewers() {
  change named --reviewer fable:medium
  want 2 "one that was not approved" "$NEN" review --reviewer opus:max; spent "not approved" 0
  local bad; for bad in Opus:low "[1m]:low" :low claude-opus:low Claude-Opus-5-6:low opusplan:low default:low "best[1m]:low" $'fable\x01:low' fable fable: fable:huge "fable:low x" -x:low "a b:low"; do want 64 "begin refuses the reviewer $bad" "$NEN" begin spec.md --slice S1 --reviewer="$bad"; done
  want 64 "and one named twice" "$NEN" begin spec.md --slice S1 --reviewer opus:low --reviewer opus:low
  change nobody --review-calls 0; want 2 "nobody is approved" "$NEN" review
  printf 'implement = ["claude/sonnet:medium"]\nreview = ["claude/fable:medium", "claude/opus:low"]\n' > nen.toml; commit; "$NEN" begin spec.md --slice S1 >/dev/null
  want 0 "the first available that nen.toml names" "$NEN" review; spent "nen.toml" 1
  printf 'implement = ["claude/sonnet:medium"]\nreview = ["claude/sonnet:low"]\n' > nen.toml; commit; "$NEN" review >/dev/null 2>&1; holds "the approval counts, not a later nen.toml" test "$(grep -c sonnet "$STUB/calls")" -eq 0
  printf 'implement = ["claude/sonnet:medium"]\nreview = ["fable"]\n' > nen.toml; commit; want 2 "a reviewer in nen.toml that does not read" "$NEN" begin spec.md --slice S1
  want 2 "is refused even when another is named" "$NEN" begin spec.md --slice S1 --reviewer fable:medium
}

the_base() {
  local start
  change base --reviewer fable:medium --review-calls 5; start=$(git rev-parse main)
  want 0 "a review" "$NEN" review
  git checkout -q main; echo other > other.txt; sed -i.bak 's/^1$/one/' base.txt; rm base.txt.bak; commit; fetched; git checkout -q work; git merge -q -m merge main
  want 0 "the same change on a newer main" "$NEN" review; spent "only the base moved" 1; says "is not silent" "only the base moved"
  want 0 "read again" "$NEN" review --again; holds "what others did is not in it" test "$(grep -c '^+other' "$STUB/brief")" -eq 0
  sed -i.bak 's/^30$/thirty/' base.txt; rm base.txt.bak; commit; want 0 "a change of its own" "$NEN" review; spent "is read" 3
  holds "whole" grep -qxF '+the-change' "$STUB/brief"
  git checkout -q main; sed -i.bak '1i zero' base.txt; rm base.txt.bak; commit; fetched; git checkout -q work; git rebase -q main
  want 0 "a rebase" "$NEN" review; spent "a rebase that changes nothing" 3
  act 'verdict=unsound; says; ends'; sleep 1; want 1 "a red one" "$NEN" review --again
  git checkout -q main; echo other >> other.txt; commit; fetched; git checkout -q work; git rebase -q main; want 1 "is red on a newer base" "$NEN" review
  act 'says; ends'; sleep 1; want 0 "and read again there" "$NEN" review --again; says "is not hidden" "was red before"; want 0 "the newest counts" "$NEN" review

  change place --reviewer fable:medium --review-calls 2; sed -i.bak '5s/same/off/' same.txt; rm same.txt.bak; commit; "$NEN" review >/dev/null 2>&1
  git reset -q --hard HEAD~1; sed -i.bak '25s/same/off/' same.txt; rm same.txt.bak; commit; want 0 "the same words in another place" "$NEN" review; spent "are another change" 2
  git checkout -q main; echo x > x; commit; fetched; git checkout -q work; git rebase -q main; act 'exit 1'
  git reset -q --hard HEAD~1; sed -i.bak '15s/same/off/' same.txt; rm same.txt.bak; commit; want 2 "also on a newer base, where no call is left" "$NEN" review; says "it is named" "every approved call"

  change lost --reviewer fable:medium --review-calls 3; "$NEN" review >/dev/null 2>&1; git checkout -q main; echo x > x; commit; fetched; git checkout -q work; git rebase -q main
  want 0 "read again on a newer base" "$NEN" review --again; holds "no record says that a call came to nothing" test "$(cat .git/nen/reviews/*.json | grep -c 'could not verify')" -eq 0
  act 'exit 1'; want 2 "a call that comes to nothing on a newer base" "$NEN" review --again; says "the base is said to have moved" "the base moved"
  want 0 "leaves the finished review" "$NEN" review; says "and is not hidden" "was could not verify before"

  change back --reviewer fable:medium --review-calls 2; start=$(git rev-parse main)
  git checkout -q main; git commit -q --allow-empty -m empty; fetched; git checkout -q work; git rebase -q main; want 0 "from a newer base" "$NEN" review
  git branch -q -f main "$start"; fetched; want 0 "and from an older one" "$NEN" review; spent "the base only moves forward" 2
  git checkout -q -b lower main; echo lower > lower.txt; commit; git checkout -q -b upper; echo upper > upper.txt; commit
  "$NEN" begin spec.md --slice S1 --base lower --reviewer fable:medium >/dev/null; want 0 "a slice on another slice" "$NEN" review
  holds "is read from its approved base" test "$(grep -c '^+lower' "$STUB/brief")" -eq 0

  change inside --reviewer fable:medium --review-calls 3; echo later > later.txt; commit
  "$NEN" review >/dev/null 2>&1; holds "all of the slice is read, from the approved base" grep -qxF '+the-change' "$STUB/brief"
  change ahead --reviewer fable:medium; git update-ref -d refs/remotes/origin/main; echo later > later.txt; commit; "$NEN" begin spec.md --slice S1 --base main --reviewer fable:medium >/dev/null
  git branch -q -f main HEAD~1; want 0 "a local main on the slice's own commits" "$NEN" review; holds "hides none of them" grep -qxF '+the-change' "$STUB/brief"
  change alias --reviewer fable:medium; echo later > later.txt; commit; git branch -q origin/main HEAD~1; want 0 "a local branch named as the fetched main" "$NEN" review 2>/dev/null; holds "hides nothing either" grep -qxF '+the-change' "$STUB/brief"
  change onmain --reviewer fable:medium; git checkout -q main; git reset -q --hard "$(git rev-parse work)"
  "$NEN" begin spec.md --slice S1 --base HEAD~1 --reviewer fable:medium >/dev/null; git update-ref -d refs/remotes/origin/main; want 0 "a slice on the main branch itself" "$NEN" review; holds "is read from its approved base" grep -qxF '+the-change' "$STUB/brief"
}

agy_reviewer() {
  local n=0
  agy_answer() { n=$((n + 1)); change "agy$n" --reviewer gemini-4-neon:medium; act "$3"; want "$1" "$2" "$NEN" review; }
  agy_answer 0 "agy: a sound change" 'ends'
  holds "routed to agy, not claude" grep -qxF 'agy:gemini-4-neon:medium' "$STUB/calls"
  holds "tokens count input + output without double-counting thinking or cache" grep -q '82 tokens' <<<"$out"
  agy_arg() { grep -qxF -- "$1" "$STUB/args"; }
  holds "agy omits --print so stdin is the prompt" test "$(grep -cxF -- --print "$STUB/args")" -eq 0
  holds "agy reads prompt from stdin" agy_arg --input-format
  holds "agy emits json" agy_arg json
  holds "agy isolates server" agy_arg --no-server
  holds "agy uses plan mode" agy_arg plan
  holds "agy enables sandbox" agy_arg --sandbox
  holds "agy omits --disable-slash-commands in plan mode" test "$(grep -cxF -- --disable-slash-commands "$STUB/args")" -eq 0
  holds "agy denies shell and writes in --settings" grep -q '"write_file(\*)"' "$STUB/args"
  holds "agy gets --json-schema with newly_accepts" grep -q '"required":\[[^]]*"newly_accepts"' "$STUB/args"
  holds "agy gets the change on stdin" grep -qxF '+the-change' "$STUB/brief"

  agy_answer 0 "agy: structured_output preferred over prose in response" 'with_structured=1; ends "Let me check.\n{\"verdict\":\"sound\"}"'
  agy_answer 1 "agy: structured_output blocking finding" 'with_structured=1; verdict=unsound; findings=$(finding blocking); ends "prose before json"'
  agy_answer 2 "agy: incomplete structured_output refused" 'with_structured=1; accepts=; ends "prose"'
  agy_answer 0 "agy: minor finding does not block" 'findings=$(finding minor); ends'; says "shown" "a.txt:3"
  agy_answer 1 "agy: blocking finding" 'verdict=unsound; findings=$(finding blocking); ends'
  agy_answer 1 "agy: blocking finding outranks sound verdict" 'findings=$(finding blocking); ends'
  agy_answer 2 "agy: missing newly_accepts" 'accepts=; ends'
  agy_answer 2 "agy: non-JSON response" 'ends "plain prose, not json"'
  agy_answer 2 "agy: denied actions with empty response" 'denied="{\"action\":\"command\",\"display_name\":\"shell\"}"; ends ""'; says "names denial" "denying"
  agy_answer 2 "agy: status ERROR with exit 0" 'status=ERROR; errtext="quota exceeded"; ends ""'
  agy_answer 2 "agy: non-zero exit after SUCCESS JSON" 'ends; exit 1'
  agy_answer 2 "agy: truncated JSON" 'ends | head -c 100'
  agy_answer 2 "agy: two JSON objects" 'ends; ends'
  agy_answer 2 "agy: writes to checkout" 'echo x > new.txt; ends'; says "names file" new.txt

  change agy_model --reviewer gemini-4-neon:medium --review-calls 9
  act 'seen=gemini-4-neon; ends'; want 0 "agy: exact model id matches" "$NEN" review --again
  act 'seen=gemini-4-neon-medium; ends'; want 0 "agy: effort-suffixed model id matches" "$NEN" review --again
  act 'seen=gemini-4-neon-20261201; ends'; want 0 "agy: dated model id matches" "$NEN" review --again
  act 'seen=gemini-4-neon-low; ends'; want 2 "agy: wrong effort suffix refused" "$NEN" review --again; says "names it" gemini-4-neon-low
  act 'seen=gemini-helium-medium; ends'; want 2 "agy: wrong model refused" "$NEN" review --again; says "names it" gemini-helium-medium
  act 'seen=""; ends'; want 2 "agy: explicit empty model refused" "$NEN" review --again
  act 'with_model=0; ends'; want 0 "agy: omitted model field succeeds with note" "$NEN" review --again; says "notes omission" "did not report which model"

  change agy_free --reviewer gemini-4-neon:medium
  act 'status=ERROR; errtext="auth expired"; turns=0; tokens=0; out_tokens=0; cached=0; ends ""; exit 1'
  want 2 "agy: zero-turn zero-token error" "$NEN" review; act 'ends'; want 0 "leaves its call" "$NEN" review
  change agy_costly --reviewer gemini-4-neon:medium
  act 'status=ERROR; errtext="mid-turn"; turns=1; tokens=50; out_tokens=10; ends ""; exit 1'
  want 2 "agy: mid-turn error" "$NEN" review; act 'ends'; want 2 "spends its call" "$NEN" review; spent "costly agy error" 1

  change agy_prefix --reviewer agy/gemini-helium:low --reviewer claude/fable:medium
  act 'if [ -n "${with_model:-}" ]; then ends; else says; ends; fi'
  want 0 "explicit provider prefixes and mixed providers" "$NEN" review
  holds "agy ran helium" grep -qxF 'agy:gemini-helium:low' "$STUB/calls"
  holds "claude ran fable" grep -qxF 'fable:medium' "$STUB/calls"
  local bad; for bad in other/gemini-4-neon:low gemini:low gemini-:low Gemini-4-Neon:low agy/neon:low "agy/gemini-4-neon[1m]:low"; do
    want 64 "begin refuses invalid provider/model $bad" "$NEN" begin spec.md --slice S1 --reviewer="$bad"
  done

  change agy_only --reviewer gemini-4-neon:medium --review-calls 2; act 'ends'
  mkdir "$SCRATCH/agyonly"; for tool in bash cat git env uname rm mkdir dirname sed; do ln -s "$(type -P $tool)" "$SCRATCH/agyonly/$tool"; done
  ln -s /usr/bin/python3 "$SCRATCH/agyonly/python3"
  ln -s "$(type -P agy)" "$SCRATCH/agyonly/agy"
  want 0 "agy review runs with no claude on PATH" env PATH="$SCRATCH/agyonly" "$NEN" review
  want 0 "doctor is green when agy is present and claude is absent" env PATH="$SCRATCH/agyonly" "$NEN" doctor
  says "doctor reports agy ok" "agy ok:"
  says "doctor notes claude missing" "claude is missing"
  rm "$SCRATCH/agyonly/agy"
  want 2 "no agy on PATH refuses without spending a call" env PATH="$SCRATCH/agyonly" "$NEN" review --again
  want 0 "call was not spent when agy was missing" "$NEN" review --again
}

"$NEN" commands >/dev/null || { echo "nen does not build or start" >&2; exit 1; }
[ $# -gt 0 ] || set -- answers the_model the_calls two_at_once in_time what_it_gets the_reviewers the_base agy_reviewer
together "$@"
done_testing
