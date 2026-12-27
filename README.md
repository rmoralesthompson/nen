# nen

A vow, a check, one draft PR.

A coding agent says the work is done. Nen asks for more than its word: you approve a finish line made of commands that can
fail, and Nen runs it in a fresh checkout of the exact commit. In *Hunter × Hunter*, a stricter vow gives more power.

**State:** the first of five parts is here, the evidence. Specs and handoffs, review, the draft PR and the Claude Code plugin come
next. The design is [latent/0001-nen.md](latent/0001-nen.md).

## Install

Needs git and bash, and to build it the [AgentScript](https://github.com/rmoralesthompson/agent-script) compiler, `ags`, with the Go
toolchain that `ags` uses. No released compiler has what Nen needs yet: build `ags` from AgentScript's main branch. Tried on Linux
only; on macOS nobody has run it. From a clone, with `ags` and `~/.local/bin` on your `PATH`:

```sh
ln -s "$PWD/bin/nen" ~/.local/bin/nen && nen doctor
```

`bin/nen` builds Nen into `.build/` the first time, and again when its source or the compiler is newer than that build. `NEN_AGS` names
another compiler.

## Use

Write a spec with a finish line, one command per line, and commit it:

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
nen begin latent/0001-nen.md --slice S1   # approve it: Nen commits the approval
nen check                                 # run it on the work in progress
nen ready                                 # run it in a fresh checkout of the last commit
```

| Exit | Answer |
| --- | --- |
| 0 | green: every command passed |
| 1 | red: a command failed |
| 2 | could not verify: a time limit, a missing program, a failed `prepare`, an unknown base, a changed finish line |
| 64 | wrong usage |

Any other status is no answer: 141, for example, when the program reading Nen's output has gone.

`ready` is the one that counts. A file you forgot to commit passes `check` and fails `ready`.

- **The approval is a commit.** Editing the finish line or `prepare` afterwards cannot make a branch green. Approving again can, and
  every later result shows what the other approvals said.
- **A green result is kept for that exact commit** and not run again; `--again` runs it anyway. If the same commit was red before,
  the result says so.
- **Commands** run in `bash` with `-euo pipefail`, one after another, and get `NEN_BRANCH` and `NEN_BASE`. They also inherit your
  environment: a variable that skips slow tests skips them here too. Git's own, such as `GIT_DIR`, and those that make AgentScript record or
  replay a run are left out.
- **A stopped run cleans up after itself**, and a second Ctrl-C does not interrupt that. A stopped command has 5 seconds to end. After
  `kill -9` the command is ended too, and the next `nen ready` clears the checkout.
- **What a command leaves in the background ends with it.** A server that one line starts is gone in the next. The same
  goes for what a git hook starts when `begin` commits.
- **Submodules** are not in a fresh checkout. Fetch them in `prepare`.

An optional `nen.toml` at the root:

```toml
prepare = "make bootstrap"   # run first in the fresh checkout; part of what you approve
limit = "10m"                # for each command: s, m or h, up to 1h
```

Nen reads only this much TOML: one `name = "text"` or `name = 'text'` to a line, and comments. It refuses the rest instead of guessing.

What Nen cannot tell you is whether the finish line was worth approving, or whether its tests test anything. That is for you and a reviewer.

## Work on it

```sh
bash test/run.sh
```

Runs every test script, in under a minute. `bash test/evidence-test.sh records` runs one section. `size-test` holds the code to the limits in the design.
