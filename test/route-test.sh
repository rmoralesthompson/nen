#!/usr/bin/env bash
# route: provider-aware model routing and repo routing table validation.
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
  if [ $# -gt 0 ]; then printf '%s\n' "$1" > nen.toml; fi
}

jcheck() {
  local label=$1 expr=$2
  holds "$label" python3 -I -c "import json, sys; d = json.loads(sys.argv[1]); assert ($expr), d" "$out"
}

defaults() {
  repo_with def
  want 0 "both providers available" env PATH="$BOTH" "$NEN" route --json
  jcheck "both providers true" "all(p['available'] for p in d['providers']) and len(d['providers']) == 2"
  jcheck "both steps default" "[s['step'] for s in d['steps']] == ['implement', 'review'] and all(s['source'] == 'default' for s in d['steps'])"
  jcheck "both providers in default options" "any(m.startswith('claude/') for m in d['steps'][0]['options']) and any(m.startswith('agy/') for m in d['steps'][0]['options'])"

  want 0 "claude only" env PATH="$CLAUDE_ONLY" "$NEN" route --json
  jcheck "claude available, agy missing" "{p['name']: p['available'] for p in d['providers']} == {'claude': True, 'agy': False}"
  jcheck "only claude models offered" "all(m.startswith('claude/') for m in d['steps'][0]['options']) and len(d['steps'][0]['options']) >= 2"

  want 0 "agy only" env PATH="$AGY_ONLY" "$NEN" route --json
  jcheck "agy available, claude missing" "{p['name']: p['available'] for p in d['providers']} == {'claude': False, 'agy': True}"
  jcheck "only agy models offered" "all(m.startswith('agy/') for m in d['steps'][0]['options']) and len(d['steps'][0]['options']) >= 2"

  want 0 "neither provider" env PATH="$NEITHER" "$NEN" route --json
  jcheck "no providers available" "not any(p['available'] for p in d['providers'])"
  jcheck "no options when no provider" "d['steps'][0]['options'] == [] and d['steps'][1]['options'] == []"

  want 0 "human output works" env PATH="$CLAUDE_ONLY" "$NEN" route
  says "lists claude provider" "claude"
  says "lists review step" "review"
}

repo_routing() {
  repo_with custom 'routing = "implement=claude/sonnet:medium,agy/gemini-4-neon:medium review=claude/fable:medium,agy/gemini-4-neon:high"'
  want 0 "custom routing with both providers" env PATH="$BOTH" "$NEN" route --json
  jcheck "implement from nen.toml" "d['steps'][0] == {'step': 'implement', 'source': 'nen.toml', 'options': ['claude/sonnet:medium', 'agy/gemini-4-neon:medium'], 'unavailable': []}"
  jcheck "review from nen.toml" "d['steps'][1] == {'step': 'review', 'source': 'nen.toml', 'options': ['claude/fable:medium', 'agy/gemini-4-neon:high'], 'unavailable': []}"

  want 0 "custom routing filtered to claude" env PATH="$CLAUDE_ONLY" "$NEN" route --json
  jcheck "claude kept, agy marked unavailable" "d['steps'][1]['options'] == ['claude/fable:medium'] and d['steps'][1]['unavailable'] == ['agy/gemini-4-neon:high']"

  want 0 "custom routing filtered to agy" env PATH="$AGY_ONLY" "$NEN" route --json
  jcheck "agy kept, claude marked unavailable" "d['steps'][0]['options'] == ['agy/gemini-4-neon:medium'] and d['steps'][0]['unavailable'] == ['claude/sonnet:medium']"

  want 0 "step filter review" env PATH="$BOTH" "$NEN" route --step review --json
  jcheck "only review step returned" "len(d['steps']) == 1 and d['steps'][0]['step'] == 'review'"

  want 64 "unknown step refused" env PATH="$BOTH" "$NEN" route --step deploy

  repo_with partial 'routing = "review=claude/fable:medium"'
  want 0 "partial routing falls back for unset step" env PATH="$BOTH" "$NEN" route --json
  jcheck "implement default, review nen.toml" "d['steps'][0]['source'] == 'default' and d['steps'][1]['source'] == 'nen.toml'"
}

bad_routing() {
  local n=0
  for bad in \
    'routing = "plan=fable:medium"' \
    'routing = "review=fable:medium review=opus:medium"' \
    'routing = "review"' \
    'routing = "review=fable:medium,"' \
    'routing = "review=other/foo:medium"' \
    'routing = "review=fable:ultra"' \
    'routing = "review=fable:medium,fable:medium"'
  do
    n=$((n + 1))
    repo_with "bad$n" "$bad"
    want 2 "refuses $bad" env PATH="$BOTH" "$NEN" route
  done
}

outside_repo() {
  mkdir -p "$SCRATCH/nogit" && cd "$SCRATCH/nogit" || exit 1
  want 0 "works outside git repo" env PATH="$BOTH" "$NEN" route --json
  jcheck "uses defaults outside repo" "d['steps'][0]['source'] == 'default'"
}

"$NEN" commands >/dev/null || { echo "nen does not build or start" >&2; exit 1; }
[ $# -gt 0 ] || set -- defaults repo_routing bad_routing outside_repo
together "$@"
done_testing
