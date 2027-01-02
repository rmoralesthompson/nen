# nen

A vow, a check, one draft PR.

A coding agent says the work is done. Nen asks for more than its word: you approve a finish line made of commands that can
fail, and Nen runs it in a fresh checkout of the exact commit. In *Hunter × Hunter*, a stricter vow gives more power.

**State:** all five parts are here: the evidence, specs and handoffs, review, the draft PR, and the Claude Code plugin. No other repository uses it yet. The design is [latent/0001-nen.md](latent/0001-nen.md).

## Install

Needs git and bash, and to build it the [AgentScript](https://github.com/rmoralesthompson/agent-script) compiler, `ags`, with the Go
toolchain that `ags` uses. No released compiler has what Nen needs yet: build `ags` from AgentScript's main branch. Tried on Linux
only; on macOS nobody has run it. From a clone, with `ags` and `~/.local/bin` on your `PATH`:

```sh
ln -s "$PWD/bin/nen" ~/.local/bin/nen && nen doctor
```

`bin/nen` builds Nen into `.build/` the first time, and again when its source or the compiler is newer than that build. `NEN_AGS` names
another compiler.

In Claude Code, install it as a plugin instead. `ags` still has to be on your `PATH`:

```
/plugin marketplace add rmoralesthompson/nen
/plugin install nen@nen
```

## Use

`nen spec new "A short title"` starts a spec under the next free number and prints its path. Give it a finish line, one command per line, and
commit it:

````markdown
## Done is

S1:

```sh
bash test/run.sh
make lint
```
````

Then, on the branch for that slice:

```sh
nen begin latent/0001-nen.md --slice S1 --reviewer agy/gemini-4-neon:medium --draft-pr   # approve it: Nen commits the approval
nen check                                 # run it on the work in progress
nen ready                                 # run it in a fresh checkout of the last commit
nen review                                # have the approved reviewer read the change, once
nen draft                                 # push, and put the evidence on one draft PR
```

| Exit | Answer |
| --- | --- |
| 0 | green: every command passed, or no reviewer found anything blocking |
| 1 | red: a command failed, or a reviewer found something blocking |
| 2 | could not verify: a time limit, a missing program, a failed `prepare`, an unknown base, a changed finish line, a review without a whole answer |
| 64 | wrong usage |

Any other status is no answer: 141, for example, when the program reading Nen's output has gone.

`ready` is the one that counts. A file you forgot to commit passes `check` and fails `ready`.

- **The approval is a commit.** Editing the finish line or `prepare` afterwards cannot make a branch green. Approving again can, and
  every later result shows what the other approvals said.
- **A green result is kept for that exact commit** and not run again; `--again` runs it anyway. If the same commit was red before,
  the result says so.
- **A green `ready` also says whether the finish line failed before the work.** It runs the commands on the first approval commit of this finish line,
  up to the first that does not pass, and says that it failed, that everything already passed, or that nobody could tell. This is a note: it changes
  no answer, because a refactoring may rightly start green. It is kept, so later runs do not repeat it; `--again` does. A test that the slice has yet
  to write fails there because it is missing, which says nothing about how good it is.
- **Commands** run in `bash` with `-euo pipefail`, one after another, and get `NEN_BRANCH` and `NEN_BASE`. They also inherit your
  environment: a variable that skips slow tests skips them here too. Git's own, such as `GIT_DIR`, and those that make AgentScript record or
  replay a run are left out.
- **A stopped run cleans up after itself**, and a second Ctrl-C does not interrupt that. A stopped command has 5 seconds to end. After
  `kill -9` the command is ended too, the record says that it did not finish, and the next `nen ready` clears the checkout.
- **What a command leaves in the background ends with it.** A server that one line starts is gone in the next. The same
  goes for what a git hook starts when `begin` commits.
- **Submodules** are not in a fresh checkout. Fetch them in `prepare`.

### In Claude Code

The plugin brings three skills and puts `nen` on the path of Claude's commands.

- **`/chart`** turns an ask into a spec with a finish line, and asks for your approval once.
- **`/ship`** builds the approved slice, runs the commands above, and stops at the finished draft PR.
- **`/handoff`** writes a handoff, or goes on from one.

It also has hooks, which run `nen hook`:

- **A handoff comes with its kickoff.** When Claude wrote one and its reply does not show what to paste into a fresh session, Claude is asked for it once. After that you are told.
- **A long conversation is told so**, you and Claude, once at 250,000 tokens and once at 325,000. At the first, work goes on. At the second, Claude brings it to a safe point and
  writes a handoff. The number is that of the last answer, so it can lag a little.
- **When a hook cannot tell, it says so** and stops nothing. It keeps a small file for each session in `~/.local/state/nen`.

### Review

A reviewer is a model and an effort, such as `fable:medium` or `gemini-4-neon:medium` (or with an explicit provider prefix, `claude/fable:medium` or `agy/gemini-4-neon:medium`), that did not write the change. Unprefixed `gemini-*` models run through the Antigravity CLI (`agy`); other unprefixed models (`fable`, `opus`, `sonnet`, `haiku`, or a full model id) run through [Claude Code](https://code.claude.com/docs) (`claude`). `nen doctor` checks both CLIs as optional for `review`, so a machine with `agy` alone stays green. Reviews use your signed-in account, so what they may spend is part of what you approve:
`nen begin` takes `--reviewer` once for each, and `--review-calls` for all of them together. Without that number each gets one call.

- **Several read at once**, and each has its own record. `--reviewer` picks one of those that are approved.
- **It can only read**, in a fresh checkout. `claude` loads none of the hooks, settings or `CLAUDE.md` that the change may have written; `agy` runs in `--mode plan --sandbox` with a read-only `--settings` deny policy. Uncommitted work is not read, and is named.
- **It always says what the change newly accepts**, beside what it found. A blocking finding is red, a minor one is only shown.
- **No whole answer is no verdict:** a time limit, an error, a file it changed, or another model than the one asked for is 2.
- **A finished review is kept** for that change, also when your branch takes in newer commits of the main branch, as last fetched, and git puts the same change on them without a conflict.
  Nen says so, because nobody has read what came in. What the main branch holds is never part of a review. `--again` spends another call, and what earlier reviews said stays in view.
- **After the last call the answer is 2**, until a new `nen begin` approves more. A call is not counted when the program says that it failed before any model spoke and cost nothing. A stopped one is. The
  count is kept in the clone, so a new clone starts from zero.
- **Too many tokens** are reported and change no answer. A change of more than 500,000 bytes is not read: split it.

### The draft PR

`nen draft` needs `--draft-pr` in the approval, and [`gh`](https://cli.github.com) signed in. It pushes the last commit to `origin` and keeps one draft PR
for the branch, into the repository's default branch. It runs nothing: it shows what `ready` and `review` have on record, with the note
on whether the finish line failed before the work.

- **Good or bad, it is shown.** The evidence is a part of the PR's text, on top. A red answer, a step that nobody ran and a commit without
  any evidence are all there. Its exit code is the answer it shows: 0 only when `ready` and every approved review are green.
- **It is about one commit**, which it names, and it says that later ones are not verified. After another commit, run `ready`, `review` and `draft` again.
- **Your own text stays.** `--title` and `--details FILE` (`-` reads standard input) set the title and the text; without them both stay as they are, also when you edit
  them on GitHub. An evidence with only one end left is refused, not guessed at.
- **What a reviewer said is shown as code**, so nothing in it links, mentions anybody or closes an issue. Findings too long for GitHub are counted, and it says so.
- **Uncommitted files** are named on your terminal, never on the PR.
- **It never forces a push**, never pushes the default branch, or to a place whose main branch is missing or not the one GitHub shows, and never turns a PR that a person marked as ready back into a draft.
- **It also sets a commit status**, `nen`: `success` for green only. A rule on GitHub that requires it would refuse a merge without evidence, since a
  new commit has no status. Anybody who may write to the repository can set one too. Where GitHub does not take it, Nen says so, also when an earlier `success` still stands there, and the answer stays. Claude Code
  cloud sessions may not set one, and nobody has tried such a rule yet.

### Specs

A number is taken as soon as the file exists, in any worktree or branch of the clone. `spec new` first fetches every branch of every remote,
also in a clone that is set up to fetch only one, to see what others pushed. Two clones that take a number before either pushes can still take
the same one, so push a draft as soon as it has its number. Whoever can read the repository can read it then.

### Handoffs

For work that a fresh session should go on with. They are private notes in `handoff/`, so Nen writes them only where git ignores that folder.

```sh
nen handoff create --title "The parser" --details - < notes.md   # for the branch you are on, or --branch
nen handoff update --next "fix the last test"                    # writes a new file; the old one stays as it is
nen handoff current                                              # read it
nen handoff kickoff                                              # what to paste into a session elsewhere
nen handoff update --done                                        # nothing more to resume
```

Without a file name they use the one that `nen handoff resolve` prints: the one open handoff for this branch. If there is none, or more than one could be meant,
the answer is 2 and says which. A handoff is at most 16,384 bytes, so that a kickoff can carry all of it. Paths are from the top of the repository.

An older kind of handoff, one file with a `## Revision:` history, reads back exactly, and Nen can go on from it. It never changes that file.

### Settings

A required `nen.toml` at the repository root:

```toml
implement = ["agy/gemini-4-neon:high", "agy/gemini-4-neon:medium", "claude/sonnet:medium"]   # required: ordered model options for implementation
review = ["agy/gemini-4-neon:medium", "agy/gemini-4-neon:high", "claude/fable:medium"]       # required: ordered model options for review (`nen begin` picks the first available when --reviewer is omitted)
prepare = "make bootstrap"   # optional: run first in the fresh checkout; part of what you approve
limit = "10m"                # optional: for each command: s, m or h, up to 1h
review_limit = "20m"         # optional: for each review, as it was when you approved
review_tokens = "200000"     # optional: more than this is reported; also as you approved it
specs = "latent"             # optional: folders with numbered specs, with spaces between; new ones go to the first
context_soft = "250000"      # optional: tokens in a Claude Code conversation before the first notice
context_hard = "325000"      # optional: and before the second
```

`nen` ships no built-in model defaults. `nen route [--step implement|review] [--json]` requires a valid `nen.toml`, probes which adapter CLIs (`claude`, `agy`) are installed on this machine, filters `implement` and `review` to available providers in priority order, and lists any configured models whose provider is missing. When `nen begin` omits `--reviewer` (and `--review-calls` is not `0`) and no configured `review` provider is installed, it exits `2` naming the unavailable models, the installed providers, and the explicit choices (`--reviewer`, updating `nen.toml`, or `--review-calls 0`). Explicit `--reviewer` flags are still accepted at `nen begin` time when the provider CLI is missing on this machine.

Nen reads only this much TOML: single-line `name = "text"`, `name = 'text'`, and `name = ["a", "b"]` assignments, and comments. It refuses the rest instead of guessing.

What Nen cannot tell you is whether the finish line was worth approving, or whether its tests test anything. That is for you and a reviewer.

## Work on it

```sh
bash test/run.sh
```

Runs every test script, in about three minutes. `bash test/evidence-test.sh records` runs one section. `size-test` holds the code to the limits in the design.
