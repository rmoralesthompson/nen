# nen: working agreements

- `latent/0001-nen.md` is the design. A change to what a command does, prints or exits with updates it and `README.md` in the same commit.
- Three answers, never two: green 0, red 1, could not verify 2. A failure of nen itself is 2. Never let "could not tell" read as a pass or as "nothing found".
- Every guard has a test that was seen to fail without it.
- Small is a feature. `test/size-test.sh` holds the limits; cut before raising one.
- Tests check behaviour and structure, never wording.
- AgentScript for everything but `bin/nen`, which finds or builds the program, and the tests. No packages from elsewhere. No network in tests.
- `ags fmt -w` formats a file. The language: `docs/spec.md` and `docs/stdlib.md` in the agent-script repository.
- Build for Go, not native: there a failed write to standard output exits 1, which would read as red.
- Twelve functions that decide an answer carry Read Receipts (`@assumes`) of what they rely on in Nen. `E-STALE` means that such an interface changed: read the change and the function named, then run `bash test/receipts.sh`. Never run it only to get a build.
- A top-level `const` in `lib/nen/` checks but does not build (seen with agent-script `20860af`). Use a literal or a function.
- This repository is public: nothing about private repositories, people or machines goes in it.
- A person merges.
