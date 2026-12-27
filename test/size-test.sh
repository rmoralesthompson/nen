#!/usr/bin/env bash
# The size limits in latent/0001-nen.md. CODE rises by a slice's own allowance when that slice starts.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
CODE=3600 SKILLS=24000

# Non-blank, non-comment lines under bin/ and lib/ of the tree named by $1. A comment is // in AgentScript, # elsewhere.
code() { { find "$1/bin" "$1/lib" -type f ! -name "*.agent" -exec cat {} + | grep -vE "^[[:space:]]*(#|$)"; find "$1/bin" "$1/lib" -type f -name "*.agent" -exec cat {} + | grep -vE "^[[:space:]]*(//|$)"; } | wc -l | tr -d " "; }
skills() { if [ -d "$1/skills" ]; then find "$1/skills" -type f -exec cat {} + | wc -c | tr -d ' '; else echo 0; fi; }

lines=$(code "$ROOT") bytes=$(skills "$ROOT")
echo "  code $lines of $CODE lines, skills $bytes of $SKILLS bytes"
holds "code is within its limit" test "$lines" -gt 0 -a "$lines" -le "$CODE"
holds "skills are within their limit" test "$bytes" -le "$SKILLS"
holds "the limit itself is within the arc's 5,000" test "$CODE" -le 5000
mkdir -p "$SCRATCH/t/bin" "$SCRATCH/t/lib" "$SCRATCH/t/skills/a"
printf '// note\n\n  // note\nx = 1;\ny = 2; // note\n# not a note here\n' > "$SCRATCH/t/lib/a.agent"; printf '#!/bin/sh\n  # note\nz\n// not a note here\n' > "$SCRATCH/t/bin/b"; printf '12345' > "$SCRATCH/t/skills/a/SKILL.md"
holds "comments and blanks are not counted" test "$(code "$SCRATCH/t")" -eq 5
holds "every skill byte is counted" test "$(skills "$SCRATCH/t")" -eq 5
done_testing
