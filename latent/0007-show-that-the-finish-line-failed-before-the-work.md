# 0007 — Show that the finish line failed before the work

**Size** — slice: one PR
**Status** — draft

## Why

A finish line that passes before anything is built proves nothing. Only the chart skill asks for one that fails, and nobody checks. Tried on
2027-01-02: a spec whose one command was a script that prints "0 tests" and exits 0. `begin` took it, and `ready` was green with no work done.

## Afterwards

- `begin`, once the approval is committed, runs the approved commands in a fresh checkout of the approved base, one after another, and stops at the
  first that does not pass. So a finish line that starts with its new check costs only that check. A later approval of the same lines on the same
  base does not run them again.
- It says one of three things:
  - **it failed before the work**, with the command and why, and which commands before it already passed;
  - **every command already passed before the work**, so the finish line shows nothing new;
  - **nobody could tell**: `prepare` failed there, a time limit, something stopped it, or a submodule without a `prepare`.
- A command that is missing there (126 or 127) did not pass: that is how a test which the slice has yet to write looks. The reason is shown.
- It is a note and never an answer. `begin` still exits 0 and the approval stands, `ready` and `draft` keep their exit codes. A refactoring may
  rightly start green.
- It is evidence like the rest: kept in the clone, tied to the base, the commands, `prepare`, the machine and Nen's own code. `ready` makes it when it
  is not there, as in a new clone or after a `begin` that was stopped, and prints it. `draft` runs nothing: it shows the note on the PR, or that there is none.
- The chart skill says to put the new check first, and to tell the person when `begin` says that everything already passed.

## Left out

- Whether a test tests anything. A line that names a new test file fails on the base because the file is missing, however empty it is.
  Running the new tests against the old code would need to know which files are tests.
- Refusing a finish line that starts green, or an option to skip this.
- What the commands after the first failing one would have said.

## Traps

- The base and not HEAD: an approval given again halfway would otherwise run on half of the work.
- The base may have no `nen.toml`, or another. `prepare` and the time limit are those of the approval.
- `ready` then needs two checkouts in one run, and `clean` removes the whole folder of a run. Both have to be gone after a stop signal and after a KILL.
- A `begin` that is stopped while this runs has already committed the approval. It has to say so.
- `readyProof` and `approvalIn` carry Read Receipts. A record of this kind must never be taken for a `ready`, nor show up as an earlier answer of one.
- The tests call `begin` 68 times. Each now runs a finish line, and some count runs or leave files behind.

## Done is

S1:

```sh
bash test/evidence-test.sh before_the_work
bash test/draft-test.sh before_the_work
bash test/run.sh
bash test/size-test.sh
```

`before_the_work` is new in both scripts. In `evidence-test`: each of the three notes and its exit code; the commands after the first failing one do not
run; a second `begin` does not run them again; an approval given halfway still looks at the base; `ready` in a new clone makes the note; a stop and a KILL
leave no checkout. In `draft-test`: the PR shows each note, and its answer is the same with and without it.

By a person, and not part of auto: whether the three notes are clear to somebody who reads only the PR.

## Slices

1. [ ] **S1 — Before the work.** `begin`, `ready`, `draft`, their tests, the chart skill, and the same change in 0001 and `README.md`.

Prior art: [docs/prior-art/failing-before-the-work.md](../docs/prior-art/failing-before-the-work.md).
