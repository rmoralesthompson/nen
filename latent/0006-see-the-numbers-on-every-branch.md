# 0006 — See the numbers on every branch

**Status** — draft
**Approved** — S1, 2027-01-02 03:56:20 UTC

## Why

`spec new` takes the number above every one it can see, and fetches first to see what others pushed. Two things defeat that:

- A clone made with `--depth` or `--single-branch` fetches the main branch alone, and cloud sessions often start from one. A number on another pushed branch is not seen, and nothing says so.
- A draft stays on the machine that wrote it until its slice is pushed, which can be hours. Until then no other clone can see its number.

## Afterwards

- `spec new` fetches every branch of every remote, whatever the clone was set up to fetch, and leaves that setting as it is. When a fetch fails it goes on and says so, as today.
- The chart skill puts the draft on its branch and pushes it as soon as the number is taken, and says so when the push fails.

## Left out

- A claim that only one clone can hold. Tried as `refs/nen/spec/0006` from a cloud session on 2027-01-02: refused with 403. So two clones that take a number within moments of each other can still get the same one, and 0001 goes on saying so.
- Claims on issues: assign the issue on GitHub.

## Traps

- `git fetch --all` takes no refspec. One can be added for a single call with `git -c remote.NAME.fetch=...`, which adds to the configured ones and is not stored.
- The fetch has 30 s. Measured on a shallow clone with 62 branches: 3.3 s the first time, 0.2 s after that, 14 MB more on disk.
- A pushed draft can be read by whoever can read the repository, before it is approved. The skill has to say so.

## Done is

S1:

```sh
bash test/spec-test.sh main_only
bash test/run.sh
bash test/size-test.sh
```

`main_only` is new. It shows, in a shallow clone of the main branch alone: a number on another pushed branch counts, also one pushed after the last fetch, also on a second remote; the clone's fetch setting is unchanged; a remote out of reach is said, and the number is still given.

By a person, and not part of auto: whether the new words in the chart skill are clear.

## Slices

1. [ ] **S1 — Every branch.** `spec new`, its tests, the chart skill, and the same change in 0001 and `README.md`.
