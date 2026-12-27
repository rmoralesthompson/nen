#!/usr/bin/env bash
# Writes the Read Receipts (`@assumes`) anew: what these functions rely on that Nen declares itself. Read what changed
# there first, because a new receipt says that somebody did. A changed interface of AgentScript's own library is left
# to the compiler and the tests, so that a newer `ags` does not stop Nen from building.
# NEN_LIB names another copy of lib/, which is how this is tested itself.
set -euo pipefail
lib=${NEN_LIB:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../lib" && pwd)}
# Those that decide an answer, or what an approval covers.
functions="worst codeOf keyOf recall unapproved readyProof reviewProof mark current approvalIn standing carried"

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cp -R "$lib" "$work/lib"
# Away with the old ones first: a stale one in one file stops the others from being read.
sed -i.old -E 's/ @assumes\([^)]*\)//g' "$work"/lib/nen/*.agent; rm "$work"/lib/nen/*.old
for name in $functions; do
  file=$(grep -lE "^fn $name\(" "$work"/lib/nen/*.agent) || { echo "receipts: no function $name" >&2; exit 1; }
  ags digest --freeze "$file" "$name" > "$work/said" 2>&1 || { cat "$work/said" >&2; exit 1; }
done
python3 - "$lib" "$work"/lib/nen/*.agent <<'P'
import os, re, sys
texts = {path: open(path).read() for path in sys.argv[2:]}
own = {name for text in texts.values() for name in re.findall(r"^(?:fn|struct|enum) (\w+)", text, re.M)}
for path, text in texts.items():
    new = re.sub(r' @assumes\(([\w.]+), "[^"]*"\)', lambda m: m[0] if m[1] in own else "", text)
    target = os.path.join(sys.argv[1], "nen", os.path.basename(path))
    if open(target).read() != new: open(target, "w").write(new); print("written:", os.path.basename(path))
P
