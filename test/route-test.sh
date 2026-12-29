#!/usr/bin/env bash
# route: provider-aware model routing from required implement/review string arrays in nen.toml.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

# Minimal PATH containing only the requested tool stubs + core tools (no real claude/agy).
make_path() {
  local dir=$SCRATCH/path-$1; shift
  mkdir -p "$dir"
  for tool in git bash env tr cat grep sed head dirname python3; do
    if [ "$tool" = python3 ]; then
      ln -sf "$(python3 -I -c 'import os, sys; print(os.path.realpath(sys.executable))')" "$dir/python3"
    else
      ln -sf "$(command -v "$tool")" "$dir/$tool"
    fi
  done
  for cli in "$@"; do
    printf '#!/bin/sh\necho "%s 1.0 (stub)"\n' "$cli" > "$dir/$cli"
    chmod +x "$dir/$cli"
  done
  echo "$dir"
}

BOTH=$(make_path both claude agy)
CLAUDE_ONLY=$(make_path claude claude)
AGY_ONLY=$(make_path agy agy)
NEITHER=$(make_path neither)

repo_with() {
  local dir=$SCRATCH/$1; shift
  git init -q -b main "$dir" && cd "$dir" || exit 1
  if [ $# -gt 0 ]; then printf '%b\n' "$1" > nen.toml; fi
}

jcheck() {
  local label=$1 expr=$2
  holds "$label" python3 -I -c "import json, sys; d = json.loads(sys.argv[1]); assert ($expr), d" "$out"
}

repo_routing() {
  repo_with custom 'implement = ["agy/gemini-4-neon:high", "claude/sonnet:medium"]\nreview = ["agy/gemini-4-neon:medium", "claude/fable:medium"]'

  want 0 "custom routing with both providers" env PATH="$BOTH" "$NEN" route --json
  jcheck "both providers true" "all(p['available'] for p in d['providers']) and len(d['providers']) == 2"
  jcheck "implement from nen.toml in order" "d['steps'][0] == {'step': 'implement', 'source': 'nen.toml', 'options': ['agy/gemini-4-neon:high', 'claude/sonnet:medium'], 'unavailable': []}"
  jcheck "review from nen.toml in order" "d['steps'][1] == {'step': 'review', 'source': 'nen.toml', 'options': ['agy/gemini-4-neon:medium', 'claude/fable:medium'], 'unavailable': []}"

  want 0 "custom routing filtered to claude" env PATH="$CLAUDE_ONLY" "$NEN" route --json
  jcheck "claude available, agy missing" "{p['name']: p['available'] for p in d['providers']} == {'claude': True, 'agy': False}"
  jcheck "claude kept, agy marked unavailable" "d['steps'][1]['options'] == ['claude/fable:medium'] and d['steps'][1]['unavailable'] == ['agy/gemini-4-neon:medium']"

  want 0 "custom routing filtered to agy" env PATH="$AGY_ONLY" "$NEN" route --json
  jcheck "agy available, claude missing" "{p['name']: p['available'] for p in d['providers']} == {'claude': False, 'agy': True}"
  jcheck "agy kept, claude marked unavailable" "d['steps'][0]['options'] == ['agy/gemini-4-neon:high'] and d['steps'][0]['unavailable'] == ['claude/sonnet:medium']"

  want 0 "neither provider" env PATH="$NEITHER" "$NEN" route --json
  jcheck "no options when no provider" "d['steps'][0]['options'] == [] and d['steps'][0]['unavailable'] == ['agy/gemini-4-neon:high', 'claude/sonnet:medium']"

  want 0 "human output works" env PATH="$AGY_ONLY" "$NEN" route
  says "lists agy provider" "agy"
  says "lists review step" "review"

  want 0 "step filter review" env PATH="$BOTH" "$NEN" route --step review --json
  jcheck "only review step returned" "len(d['steps']) == 1 and d['steps'][0]['step'] == 'review'"

  want 64 "unknown step refused" env PATH="$BOTH" "$NEN" route --step deploy
}

no_defaults() {
  repo_with missing
  want 2 "missing nen.toml refused by route" env PATH="$BOTH" "$NEN" route

  repo_with only_review 'review = ["agy/gemini-4-neon:medium"]'
  want 2 "missing implement refused by route" env PATH="$BOTH" "$NEN" route

  repo_with only_implement 'implement = ["agy/gemini-4-neon:high"]'
  want 2 "missing review refused by route" env PATH="$BOTH" "$NEN" route

  mkdir -p "$SCRATCH/nogit" && cd "$SCRATCH/nogit" || exit 1
  want 2 "refused outside git repo" env PATH="$BOTH" "$NEN" route
}

bad_routing() {
  local n=0
  for bad in \
    'implement = []\nreview = ["agy/gemini-4-neon:medium"]' \
    'implement = ["agy/gemini-4-neon:high"]\nreview = []' \
    'implement = "agy/gemini-4-neon:high"\nreview = ["agy/gemini-4-neon:medium"]' \
    'implement = ["agy/gemini-4-neon:high"]\nreview = "agy/gemini-4-neon:medium"' \
    'implement = ["other/foo:medium"]\nreview = ["agy/gemini-4-neon:medium"]' \
    'implement = ["agy/gemini-4-neon:high"]\nreview = ["agy/gemini-4-neon:ultra"]' \
    'implement = ["agy/gemini-4-neon:high", "agy/gemini-4-neon:high"]\nreview = ["agy/gemini-4-neon:medium"]' \
    'implement = ["agy/gemini-4-neon:high"]\nreview = ["agy/gemini-4-neon:medium"]\nrouting = "review=agy/gemini-4-neon:medium"' \
    'implement = ["agy/gemini-4-neon:high"]\nreview = ["agy/gemini-4-neon:medium"]\nreviewers = "fable:medium"'
  do
    n=$((n + 1))
    repo_with "bad$n" "$bad"
    want 2 "refuses $bad" env PATH="$BOTH" "$NEN" route
  done
}

"$NEN" commands >/dev/null || { echo "nen does not build or start" >&2; exit 1; }
[ $# -gt 0 ] || set -- repo_routing no_defaults bad_routing
together "$@"
done_testing
