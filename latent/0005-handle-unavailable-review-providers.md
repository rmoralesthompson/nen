# 0005 — Handle unavailable review providers

**Size** — slice: one PR
**Status** — draft
**Approved** — S1, 2026-12-29 06:03:52 UTC

## Why

When `nen begin` omits `--reviewer` (and `--review-calls` is not `0`) on a machine where none of the providers listed in `nen.toml`'s `review` array are installed, `nen begin` exits `2` with a bare list of unavailable models and no guidance on what providers are available or what explicit choices the user has. Meanwhile, `skills/chart/SKILL.md` tells agents to "leave out ... the reviewer" when skipping review—which instead triggers the `nen.toml` lookup and fails—and this repository's own `nen.toml` lists only `agy` models, leaving `claude`-only machines with no configured options in `nen route`.

## What will be true afterwards

- `lib/nen/vow.agent` (`approve`) continues to refuse with exit `2` when `--reviewer` is omitted (`--review-calls` not `0`) and no model in `nen.toml`'s `review` array has an available provider, and its error message names:
  - the unavailable `nen.toml` review models,
  - the providers installed on this machine (or `none` if none are installed),
  - the explicit choices: pass `--reviewer <provider/model:effort>` for an available provider, add an option for an installed provider to `nen.toml`, or pass `--review-calls 0` to approve without review.
- Passing an explicit `--reviewer` whose provider CLI is missing on this machine remains allowed at `nen begin` time (supporting approval on one machine and review on another; `nen review` still exits `2` if missing).
- This repository's `nen.toml` includes Claude options alongside Antigravity options:
  - `implement = ["agy/gemini-4-neon:high", "agy/gemini-4-neon:medium", "claude/sonnet:medium"]`
  - `review = ["agy/gemini-4-neon:medium", "agy/gemini-4-neon:high", "claude/fable:medium"]`
- `skills/chart/SKILL.md` explicitly handles the case where `nen route --step review` returns `none` (surface available providers and offer `--reviewer <provider/model:effort>`, adding an option to `nen.toml`, or `--review-calls 0`), and clarifies in step 6 that omitting `--reviewer` uses `nen.toml` rather than skipping review, whereas skipping review requires `--review-calls 0`.
- `latent/0001-nen.md` and `README.md` are updated in the same commit to document the actionable exit-2 refusal, `--review-calls 0`, and multi-provider options in `nen.toml`.
- `test/settings-test.sh` adds `unavailable_review_provider` verifying exit `2` with installed-provider reporting and explicit-choice guidance (both when another provider is installed and when no provider is installed), explicit `--reviewer` with a missing provider still succeeding at `nen begin`, and `--review-calls 0` succeeding.

## Non-goals

- Adding a `--no-review` flag or silently skipping review when no configured provider is installed.
- Re-introducing built-in model defaults in `nen` adapters or `nen route`.
- Changing `nen review` execution semantics or validating explicit `--reviewer` provider availability during `nen begin`.

## Traps

- Keep `lib/nen/` free of top-level `const` declarations (per `CLAUDE.md`) and stay within `test/size-test.sh` limits (`code <= 4200`, `skills <= 24000`).
- `test/skills-test.sh` parses every `nen ...` command and flag in `skills/*/SKILL.md` and `README.md`; keep all cited commands and flags valid according to `nen commands`.
- `CLAUDE.md`: tests check behaviour and structure, not fragile wording; assert exit codes, installed-provider names, and key flags (`--reviewer`, `--review-calls 0`, `nen.toml`) rather than exact prose.

## Done is

S1:

```sh
bash test/settings-test.sh unavailable_review_provider
bash test/settings-test.sh
bash test/route-test.sh
bash test/run.sh
bash test/size-test.sh
```

## Slices

1. [ ] **S1 — Actionable unavailable-provider error in `nen begin`, Claude options in `nen.toml`, `skills/chart/SKILL.md` fix, docs, and tests.** One pull request.
