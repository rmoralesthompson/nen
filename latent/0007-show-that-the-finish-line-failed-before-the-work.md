# 0007 — Show that the finish line failed before the work

**Size** — slice: one PR
**Status** — draft
**Approved** — S1, 2027-01-02 06:38:34 UTC

## Why

A finish line that passes before anything is built proves nothing. Only the chart skill asks for one that fails, and nobody checks. Tried on
2027-01-02: a spec whose one command was a script that prints "0 tests" and exits 0. `begin` took it, and `ready` was green with no work done.

## Afterwards

- When `ready` is green, it also runs the approved commands on the state that was approved: a fresh checkout of the **first approval commit of this
  finish line** on this branch. One after another, and it stops at the first that does not pass. So a finish line that starts with its new check
  costs only that check. `begin` runs nothing and stays as it is.
- It says one of three things:
  - **it failed before the work**, with the command and why, and which commands before it already passed;
  - **every command already passed before the work**, so the finish line shows nothing new;
  - **nobody could tell**: `prepare` or the checkout failed there, a time limit, something stopped it, or a submodule without a `prepare`.
- A command that is missing there (126 or 127) counts as failed, and the exit code is shown: that is how a test which the slice has yet to write
  looks. A tool that this machine lacks looks the same, but then `ready` is not green and there is no note.
- It is a note and never an answer: `ready` and `draft` keep their exit codes. A refactoring may rightly start green.
- It is evidence like the rest: kept in the clone, tied to that approval commit, the commands, `prepare`, the machine and Nen's own code. The first two
  notes are used again, also by a `ready` that was already green. "Nobody could tell" is tried again by the next `ready`, and `--again` runs both.
- `draft` runs nothing: it shows the note on the PR, or that there is none.
- The chart skill says to put the new check first. The ship skill says to tell the person when everything already passed.
- The review brief asks one thing more: whether the change weakened, or made empty, a script or test that the finish line runs. Nen guards the text of
  the commands and not what they call.

## Left out

- Whether a test tests anything. A line that names a new test file fails before the work because the file is missing, however empty it is later. That
  is for the review.
- Telling the person at the approval. The chart skill already has the commands run before it asks.
- Refusing a finish line that starts green, or an option to skip this.
- What the commands after the first failing one would have said.

## Traps

- Not the approved base: a script that always passes, committed with the spec, is missing there and would read as "failed before".
- Not the newest approval: one given again halfway would run on half of the work. The first with the same spec, slice, branch and commands counts.
  New commands start anew, so for those the note tells of the state at their own approval.
- `prepare` and the time limit are those in `nen.toml` of that commit. One that no longer reads is "nobody could tell".
- Never two checkouts at once. `clean` removes the whole folder of a run, with its lock, so the first worktree goes alone and the second takes its
  place. One is left to clear after a stop signal or a KILL, as now.
- The green record is filed before this starts, so a stop here loses only the note.
- A record of this kind must never be taken for a `ready`, nor show up as an earlier answer of one. `readyProof` and others carry Read Receipts.
- Tests that count runs of `ready`, such as `records` in `evidence-test`, now see one more.

## Done is

S1:

```sh
bash test/evidence-test.sh before_the_work
bash test/draft-test.sh before_the_work
bash test/run.sh
bash test/size-test.sh
```

`before_the_work` is new in both scripts. In `evidence-test`: each of the three notes, with the exit code of `ready` unchanged; a script that always
passes and was committed with the spec reads "already passed"; a missing test file reads "failed", with its exit code; the commands after the first
failing one do not run; an approval given again halfway still looks at the first; a second `ready` uses the first two notes again and retries the third;
`--again` runs it again; a red `ready` makes no note; a stop and a KILL while it runs leave no checkout after the next `ready`, and the green stands.
In `draft-test`: the PR shows each note, and its answer is the same with and without it.

By a person, and not part of auto: whether the notes are clear to somebody who reads only the PR, and the new sentence in the review brief.

The limit of 4,200 code lines stays.

## Slices

1. [ ] **S1 — Before the work.** `ready`, `draft`, their tests, the review brief, the chart and ship skills, and the same change in 0001 and `README.md`.

Prior art: [docs/prior-art/failing-before-the-work.md](../docs/prior-art/failing-before-the-work.md).
