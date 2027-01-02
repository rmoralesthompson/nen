---
name: chart
description: Turn an ask into a spec with a finish line that can fail, and get it approved once. Use before building anything that will end in a pull request, or when the person asks to plan, chart or spec a change. Not for questions, spikes or work without a PR.
---

# Chart

The result is a committed spec whose finish line a machine can check, and one yes from the person that covers the work up to a finished
draft PR. If the ask needs no PR, say so in a line and just do it.

1. **Read first.** Look at the code, the project's rules and earlier specs, and run `nen route` to see which providers are installed and which ordered model arrays `nen.toml` configures for `implement` and `review` (both are required in `nen.toml`; `nen` has no built-in defaults). Ask the person only what those do not answer and what changes the result, all of it at once.
2. **Take a number:** `nen spec new "A short title"` prints the file's path. Never number one by hand. Then, before you write more, commit the file on a branch
   for the slice and push that branch: until then no other clone sees the number. Whoever can read the repository can read the draft, so keep
   out of it what they should not see. If the push fails, tell the person and go on. This is no approval, and opens no PR.
3. **Write it short:** why, what will be true afterwards, what is left out, the traps you found, and the slices. One slice is one PR. A
   small change is one slice.
4. **Write the finish line** of each slice under `## Done is`: its label, `S1:`, then a fenced block with one command per line.
   - Each line can fail, and does fail while the work is missing. Run it now and see. What passes already guards against damage and proves
     nothing new, so do not let it stand alone. Put the new check first: `nen ready` later shows on the PR whether the finish line failed at
     this approval, and runs it there only up to the first failure.
   - Name tests that do not exist yet if the slice is to write them.
   - It has to work in a fresh checkout. What that needs first is `prepare` in `nen.toml`.
   - What only a person can judge does not go in the block. Say so beside it.
5. **Ask once.** Show the person the slice, its finish line word for word, what is left out, the available provider-filtered model options from `nen route` for implementing and reviewing (noting any repo-configured options whose provider is missing; if `nen route --step review` has none, report the installed providers and offer an explicit `--reviewer <provider/model:effort>`, adding an option to `nen.toml`, or `--review-calls 0`), how many review calls they may make on the person's account, and that a draft PR will be pushed. Give your recommendation from the available options, then wait for the answer. An earlier "sounds good" to an idea is not this yes.
6. **After the yes,** be on the slice's branch, not on the main branch. Commit the spec, then run

   ```sh
   nen begin latent/0001-a-short-title.md --slice S1 --reviewer <provider/model:effort> --review-calls 1 --draft-pr
   ```

   with exactly what was approved: leave out `--draft-pr` if the person did. Omitting `--reviewer` selects the first available model from `review` in `nen.toml` (refusing with exit 2 if none is installed); to approve without review, pass `--review-calls 0` instead of omitting `--reviewer`. `nen begin` records the yes. It does not stand in for it.

Then go on with the ship skill, without another stop.

If the finish line turns out wrong later, say what is wrong with it, and ask again before a new `nen begin`. Never weaken it to get to green.
