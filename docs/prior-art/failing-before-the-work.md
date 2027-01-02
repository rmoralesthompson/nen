# Prior art: showing that a check failed before the work

Looked at on 2027-01-02, for [0007](../../latent/0007-show-that-the-finish-line-failed-before-the-work.md).

**Read** means that the source itself was read. **Search result only** means that nobody opened the page: what stands here is what a search engine's
summary said, and it may be wrong.

| Who | What they do | Seen |
| --- | --- | --- |
| [Project Architect](https://github.com/Druthulu/ProjectArchitect), `rules-seed/M4.md` at `10dbeda` | A rule in words for its agents: a check counts only after it was tried on a case whose answer is known. This is where the question came from. Its licence forbids passing on the software or changed versions, so nothing was copied. | Read |
| [SWE-bench Verified](https://openai.com/index/introducing-swe-bench-verified/) | Sorts tests into those that fail before a fix and pass after it, and those that pass both times. A patch needs both. | Search result only |
| [SWE-bench-Live](https://arxiv.org/pdf/2505.23419) | Takes a task only when at least one test goes from failing to passing, and repeats the runs against chance. | Search result only |
| [UTBoost](https://arxiv.org/html/2506.09289v1) | Reports wrong patches that passed such tests all the same: failing before does not make a test sufficient. | Search result only |
| [A DZone article on fixes by coding agents](https://dzone.com/articles/coding-agent-test-fixes) | Runs a PR's new tests against the old code in a git worktree. Warns that a test can fail there only because something it imports is missing. | Search result only |
| [Drupal's "test-only changes" job](https://gitlab-templates-3541397-c6bfc7.pages.drupalcode.org/jobs/test-only-changes) | Runs the changed tests without the fix. It is meant to fail, and shows that as a warning. | Search result only |
| [TDD Guard](https://github.com/nizos/tdd-guard) | Hooks for Claude Code that refuse an edit until a test fails, judged by a second model. | Search result only |

## What was taken from it

- Failing before and passing after is the usual proof, so Nen shows both.
- It is a note and no gate, as with Drupal: a refactoring starts green.
- The DZone warning holds here too. A line that names a new test file fails because the file is missing. Nen shows the reason, and 0007 says what that does not prove.

Nothing found runs an approved list of commands on the state that was approved and puts the result beside the later one on the PR. Three searches do not show that there is none.
