# Sourced by the test scripts. Each check is counted; done_testing sets the exit code.
set -uo pipefail
# Git exports these into hooks, where they would point the scratch repositories at the real one.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd) || exit 1
NEN=$ROOT/bin/nen
SCRATCH=$(mktemp -d) || { echo "no scratch directory" >&2; exit 1; }
SCRATCH=$(cd "$SCRATCH" && pwd -P) || exit 1
export TMPDIR=$SCRATCH/tmp && mkdir "$TMPDIR" || exit 1
# A session that runs these tests must not hear of the handoffs they write.
unset CLAUDE_CODE_SESSION_ID; export XDG_STATE_HOME=$SCRATCH/state
trap 'rm -rf "$SCRATCH"' EXIT
checks=0 failures=0

pass() { checks=$((checks + 1)); }
fail() { checks=$((checks + 1)); failures=$((failures + 1)); echo "  FAIL: $1" >&2; }

# want <exit code> <name> <command...>: the output is kept in $out.
want() {
  local code=$1 name=$2 got; shift 2
  out=$("$@" 2>&1 </dev/null); got=$?
  if [ "$got" -eq "$code" ]; then pass; else fail "$name: exit $got, wanted $code"; sed 's/^/    /' <<<"$out" >&2; fi
}
# says <name> <text>: $out holds the text.
says() { if grep -qF -- "$2" <<<"$out"; then pass; else fail "$1: the output does not say: $2"; sed 's/^/    /' <<<"$out" >&2; fi; }
# holds <name> <command...>: the command succeeds.
holds() { local name=$1; shift; if "$@" >/dev/null 2>&1; then pass; else fail "$name"; fi; }

done_testing() {
  echo "  $checks checks, $failures failed"
  [ "$checks" -gt 0 ] && [ "$failures" -eq 0 ]
  exit
}

# together <section function...>: runs them at once, each with its own scratch and TMPDIR, and adds up their checks.
together() {
  local s c f all=$SCRATCH
  for s in "$@"; do
    mkdir -p "$all/$s/tmp" || exit 1
    (
      SCRATCH=$all/$s; export TMPDIR=$SCRATCH/tmp; checks=0 failures=0
      cd "$SCRATCH" && "$s"; echo "$checks $failures" > "$all/$s.count"
    ) > "$all/$s.out" 2>&1 &
  done
  wait
  for s in "$@"; do
    echo "  ${s//_/ }"; cat "$all/$s.out"
    if read -r c f < "$all/$s.count" && [ "$c" -gt 0 ]; then checks=$((checks + c)); failures=$((failures + f)); else fail "$s did not finish"; fi
  done
}

base_toml() {
  printf 'implement = ["agy/gemini-4-neon:high", "claude/sonnet:medium"]\nreview = ["agy/gemini-4-neon:medium", "claude/fable:medium"]\n'
}
with_toml() {
  { base_toml; printf '%b\n' "$@"; } > nen.toml
}
# repo <name> <finish-line command...>: a repository on branch `work`, one commit past main, spec approved.
repo() {
  local dir=$SCRATCH/$1; shift
  git init -q -b main "$dir" && cd "$dir" || exit 1
  git config user.name t && git config user.email t@example.invalid
  base_toml > nen.toml
  spec "$@"
  git add -A && git commit -q -m start && git checkout -q -b work
  "$NEN" begin spec.md --slice S1 --review-calls 0 >/dev/null || { echo "begin failed in $dir" >&2; exit 1; }
}
# spec <command...>: writes spec.md with that finish line for S1.
spec() {
  { printf '# A spec\n\n**Status** — draft\n\n## Done is\n\nS1:\n\n```sh\n'; printf '%s\n' "$@"; printf '```\n\n## Slices\n\nnone\n'; } > spec.md
}
commit() { git add -A && git commit -q -m "${1:-more}"; }
