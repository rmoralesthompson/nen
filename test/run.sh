#!/usr/bin/env bash
# Runs every test script, reports all failures, and fails when none ran.
# NEN_TEST_DIR names another directory, which is how this runner is tested itself.
set -uo pipefail
dir=${NEN_TEST_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
unset NEN_TEST_DIR
ran=0 failed=()
for script in "$dir"/*-test.sh; do
  [ -f "$script" ] || continue
  ran=$((ran + 1))
  echo "== $(basename "$script")"
  bash "$script" || failed+=("$(basename "$script")")
done
if [ "$ran" -eq 0 ]; then
  echo "run: no test script ran" >&2
  exit 1
fi
echo "run: $ran ran, ${#failed[@]} failed${failed[*]:+: ${failed[*]}}"
[ "${#failed[@]}" -eq 0 ]
