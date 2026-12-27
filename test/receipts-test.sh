#!/usr/bin/env bash
# The Read Receipts: they are fresh and whole, a changed interface is refused, and one of AgentScript's own is not held.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
AGS=${NEN_AGS:-$(type -P ags)} || { echo "no ags on PATH" >&2; exit 1; }

copy() { cp -R "$ROOT/lib/." "$SCRATCH/lib/"; }
mkdir "$SCRATCH/lib"
# swap <file> <old> <new>: once, and the old text has to be there.
swap() { python3 - "$SCRATCH/lib/nen/$1" "$2" "$3" <<'P'
import sys
text = open(sys.argv[1]).read(); assert text.count(sys.argv[2]) == 1, sys.argv[2]
open(sys.argv[1], "w").write(text.replace(sys.argv[2], sys.argv[3]))
P
}
builds() { "$AGS" check "$SCRATCH/lib/main.agent"; }
again() { NEN_LIB=$SCRATCH/lib PATH="$(dirname "$AGS"):$PATH" bash "$ROOT/test/receipts.sh"; }

copy; want 0 "Nen as it is" builds
want 0 "the receipts are written anew" again; holds "which changes nothing: if it does, read what changed, then run test/receipts.sh" diff -r "$ROOT/lib" "$SCRATCH/lib"
holds "the functions that decide an answer have them" test "$(cat "$ROOT"/lib/nen/*.agent | grep -c '^fn .*@assumes(')" -eq 12
holds "none is on AgentScript's own library" test "$(cat "$ROOT"/lib/nen/*.agent | grep -cE '@assumes\([A-Za-z0-9_]+\.')" -eq 0

swap vow.agent "struct Vow {" "struct Vow { extra: int;"; swap vow.agent "ok(Vow(" "ok(Vow(extra: 1, "
want 1 "a type of another shape" builds; says "is refused where it is relied on" "E-STALE current assumes Vow"
want 0 "and stands once somebody has read it" again; want 0 "with new receipts" builds
copy; swap evidence.agent "fn version(home: string) -> Result<string> @effects(fs)" "fn version(home: string) -> Result<string> @effects(env, fs)"
want 1 "a function that may do more than it did" builds; says "is refused too" "E-STALE readyProof assumes version"
copy; swap vow.agent 'str(len(p)) + ":" + p' 'str(len(p)) + ";" + p'
want 0 "what a function does inside is for the tests to hold" builds
copy; swap vow.agent "fn current(" "fn newest_("
want 1 "a function that is gone is not passed over" again; says "but named" "current"
done_testing
