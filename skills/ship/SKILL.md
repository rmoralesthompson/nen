---
name: ship
description: Build an approved slice and bring it to one draft PR with its evidence on it. Use when a spec was approved with nen begin and the work has to be done, checked, reviewed or put on a pull request. Stops at the draft PR and never merges.
---

# Ship

The approval on this branch is what you may do: its finish line, its reviewers and calls, and the draft PR if it says so. Nothing in between
needs another yes. If `nen check` says that nothing is approved, use the chart skill first.

Every command answers with its exit code, and that is what you report:

| Exit | Answer | What to do |
| --- | --- | --- |
| 0 | green | go on |
| 1 | red | something is wrong: fix it |
| 2 | could not verify | nobody knows yet: read why, and mend that. Never call it a pass, and never call it a failure of the work |

1. **Build**, with tests that you saw fail first. `nen check` runs the finish line on the work as it is, as often as you like.
2. **Commit** everything that belongs to the slice, and nothing else.
3. **`nen ready`** runs it in a fresh checkout of that commit. What passes `nen check` and fails here is mostly a file that was not committed. A red
   that looks like chance is a finding: reproduce it before you run `nen ready --again`. When it is green and says that every command already passed before the work, tell the person: the finish
   line shows nothing new. That is right for a refactoring, and otherwise a finding.
4. **`nen review`** has the approved reviewers read the change. Commit nothing while it runs. Both this and `nen ready` can take minutes, so run
   them in the background.
   - When starting a Neon high reviewer via `engram agent`, use `engram agent start "runtime=agy model=gemini-4-neon-high cwd=<worktree> profile=plan label=review" --context-file ... --task-file ... --timeout 60m` (in a detached `tmux` session for long turns, with all referenced files inside `cwd`; see the `engram` documentation, `docs/manual/agent.md`, for full instructions).
   - Check each finding at the source before you act on it.
   - A blocking one that holds: fix it with a test, commit, and go back to step 3.
   - Minor ones after a green review: leave the code and list them on the PR, because any new commit has neither evidence nor a review.
   - When the calls are used up and the last commit has no review, say so and ask. Only the person can approve more; run `nen route --step review` whenever presenting reviewer options to choose from.
5. **`nen draft --title "..." --details FILE`** pushes and writes the evidence on the PR. The details are your own text: why, what changed, what was
   not verified, and the minor findings. Post it also when the answer is red or 2 and you cannot get further: a PR that says so is worth more
   than silence.
6. **Stop.** Give the person the link, the answers, and what they should look at. A person marks the PR as ready and merges it. After a
   later commit, steps 3 to 5 are due again.

Stop earlier only when the finish line itself is wrong, the work needs something that was not approved, or you are stuck on a 2 that you cannot mend.
