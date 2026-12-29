#!/usr/bin/env bash
# settings: required nen.toml model arrays, strict validation across commands, and begin first-available fallback.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

make_path() {
  local dir=$SCRATCH/path-$1; shift
  mkdir -p "$dir"
  for tool in git bash env tr cat grep sed head dirname; do
    ln -sf "$(command -v "$tool")" "$dir/$tool"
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

init_repo() {
  local dir=$SCRATCH/$1
  git init -q -b main "$dir" && cd "$dir" || exit 1
  git config user.name t && git config user.email t@example.invalid
  spec true
}

missing_toml() {
  init_repo no_toml
  commit start
  want 2 "doctor refuses missing nen.toml in repo" env PATH="$BOTH" "$NEN" doctor
  want 2 "route refuses missing nen.toml" env PATH="$BOTH" "$NEN" route
  want 2 "spec new refuses missing nen.toml" "$NEN" spec new "Something"
  want 2 "begin refuses missing nen.toml" env PATH="$BOTH" "$NEN" begin spec.md --slice S1 --review-calls 0

  # Approve with valid nen.toml, then remove nen.toml and check/ready/review must refuse.
  repo dropped true
  rm nen.toml
  want 2 "check refuses missing nen.toml" "$NEN" check
  commit drop
  want 2 "ready refuses missing nen.toml" "$NEN" ready
  want 2 "review refuses missing nen.toml" "$NEN" review
}

legacy_and_non_array() {
  init_repo bad_kinds
  printf 'reviewers = "fable:medium"\n' > nen.toml
  commit legacy_reviewers
  want 2 "doctor refuses legacy reviewers key" env PATH="$BOTH" "$NEN" doctor
  want 2 "begin refuses legacy reviewers key" env PATH="$BOTH" "$NEN" begin spec.md --slice S1 --review-calls 0

  printf 'routing = "implement=agy/gemini-4-neon:high review=agy/gemini-4-neon:medium"\n' > nen.toml
  commit legacy_routing
  want 2 "doctor refuses legacy routing key" env PATH="$BOTH" "$NEN" doctor

  printf 'implement = "agy/gemini-4-neon:high"\nreview = ["agy/gemini-4-neon:medium"]\n' > nen.toml
  commit non_array_implement
  want 2 "begin refuses string implement" env PATH="$BOTH" "$NEN" begin spec.md --slice S1 --review-calls 0

  printf 'implement = ["agy/gemini-4-neon:high"]\nreview = "agy/gemini-4-neon:medium"\n' > nen.toml
  commit non_array_review
  want 2 "begin refuses string review" env PATH="$BOTH" "$NEN" begin spec.md --slice S1 --review-calls 0

  printf 'implement = []\nreview = ["agy/gemini-4-neon:medium"]\n' > nen.toml
  commit empty_implement
  want 2 "begin refuses empty implement array" env PATH="$BOTH" "$NEN" begin spec.md --slice S1 --review-calls 0

  printf 'implement = ["agy/gemini-4-neon:high"]\nreview = []\n' > nen.toml
  commit empty_review
  want 2 "begin refuses empty review array" env PATH="$BOTH" "$NEN" begin spec.md --slice S1 --review-calls 0
}

begin_fallback() {
  init_repo fallback
  printf 'implement = ["agy/gemini-4-neon:high", "claude/sonnet:medium"]\nreview = ["agy/gemini-4-neon:medium", "claude/fable:medium"]\n' > nen.toml
  commit start
  git checkout -q -b work

  want 0 "begin picks first available (agy) when both installed" env PATH="$BOTH" "$NEN" begin spec.md --slice S1
  says "picked agy first" "agy/gemini-4-neon:medium"
  holds "approval records only first available reviewer" test "$(git log -1 --format=%B | grep -c '^Nen-Reviewer: ')" -eq 1
  holds "recorded agy reviewer" bash -c "git log -1 --format=%B | grep -qxF 'Nen-Reviewer: agy/gemini-4-neon:medium'"

  want 0 "begin falls back to second (claude) when agy missing" env PATH="$CLAUDE_ONLY" "$NEN" begin spec.md --slice S1
  says "picked claude fallback" "claude/fable:medium"
  holds "recorded claude fallback" bash -c "git log -1 --format=%B | grep -qxF 'Nen-Reviewer: claude/fable:medium'"

  want 0 "begin picks agy when claude missing" env PATH="$AGY_ONLY" "$NEN" begin spec.md --slice S1
  holds "recorded agy when claude missing" bash -c "git log -1 --format=%B | grep -qxF 'Nen-Reviewer: agy/gemini-4-neon:medium'"

  want 2 "begin refuses when no configured review provider is available" env PATH="$NEITHER" "$NEN" begin spec.md --slice S1
  want 0 "begin still allows --review-calls 0 when no provider is available" env PATH="$NEITHER" "$NEN" begin spec.md --slice S1 --review-calls 0
}

unavailable_review_provider() {
  init_repo unavailable_review
  printf 'implement = ["agy/gemini-4-neon:high"]\nreview = ["agy/gemini-4-neon:medium", "agy/gemini-4-neon:high"]\n' > nen.toml
  commit start
  git checkout -q -b work

  want 2 "begin refuses when configured review provider is missing and claude is installed" env PATH="$CLAUDE_ONLY" "$NEN" begin spec.md --slice S1
  says "names unavailable model" "agy/gemini-4-neon:medium"
  says "names installed provider" "claude"
  says "names --reviewer option" "--reviewer"
  says "names nen.toml option" "nen.toml"
  says "names --review-calls 0 option" "--review-calls 0"

  want 2 "begin refuses when no provider is installed" env PATH="$NEITHER" "$NEN" begin spec.md --slice S1
  says "reports none installed" "none"
  says "names --reviewer option when none installed" "--reviewer"
  says "names --review-calls 0 option when none installed" "--review-calls 0"

  want 0 "explicit --reviewer with missing provider is still accepted at begin" env PATH="$CLAUDE_ONLY" "$NEN" begin spec.md --slice S1 --reviewer agy/gemini-4-neon:high
  holds "recorded explicit agy reviewer" bash -c "git log -1 --format=%B | grep -qxF 'Nen-Reviewer: agy/gemini-4-neon:high'"

  want 0 "explicit --reviewer on installed provider succeeds" env PATH="$CLAUDE_ONLY" "$NEN" begin spec.md --slice S1 --reviewer claude/fable:medium
  holds "recorded explicit claude reviewer" bash -c "git log -1 --format=%B | grep -qxF 'Nen-Reviewer: claude/fable:medium'"

  want 0 "--review-calls 0 approves without review when configured provider is missing" env PATH="$CLAUDE_ONLY" "$NEN" begin spec.md --slice S1 --review-calls 0
  holds "no reviewer trailer when --review-calls 0" test "$(git log -1 --format=%B | grep -c '^Nen-Reviewer: ')" -eq 0
  holds "recorded zero review calls" bash -c "git log -1 --format=%B | grep -qxF 'Nen-Review-Calls: 0'"
}

"$NEN" commands >/dev/null || { echo "nen does not build or start" >&2; exit 1; }
[ $# -gt 0 ] || set -- missing_toml legacy_and_non_array begin_fallback unavailable_review_provider
together "$@"
done_testing
