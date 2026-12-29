# 0004 — Require model arrays in nen.toml

**Size** — slice: one PR
**Status** — draft
**Approved** — S1, 2026-12-29 03:21:25 UTC

## Why

`nen` currently carries built-in default model lists on its adapters (`claude/sonnet:medium`, `claude/fable:medium`, etc.), treats `nen.toml` as optional, and accepts space-separated strings for `reviewers` and `routing`.
Every repository using `nen` should explicitly declare its ordered fallback model lists as TOML string arrays in `nen.toml`, and `nen` must validate them strictly instead of falling back to built-in model defaults.

## What will be true afterwards

- `nen.toml` is required at the root of a repository and must declare two non-empty TOML string arrays:
  - `implement = ["provider/model:effort", ...]`
  - `review = ["provider/model:effort", ...]`
- `lib/nen/settings.agent` parses single-line TOML string arrays (`["...", "..."]`, supporting `"basic"` and `'literal'` elements, optional whitespace, and trailing comments) and refuses non-array values, empty arrays, empty or duplicate entries, unknown providers, or invalid `MODEL:EFFORT` specs with exit 2.
- The old `reviewers` and `routing` keys are removed and refused as unknown settings (exit 2).
- `Adapter.models` in `lib/nen/adapter.agent` and the `"default"` fallback in `lib/nen/route.agent` are removed. `nen` ships no built-in model defaults.
- `nen route [--step implement|review] [--json]` requires a valid `nen.toml` (refusing missing/invalid `nen.toml` or running outside a git repository with exit 2), preserves the configured array order in `options` for available providers, and reports entries whose provider CLI is missing in `unavailable`.
- `nen begin` without `--reviewer` probes installed adapter CLIs and selects the first available model from `review` in `nen.toml` (refusing with exit 2 if none of the configured `review` models have an available provider). Explicit `--reviewer` flags continue to override the selection.
- Strict repo validation: missing `nen.toml` or missing/invalid `implement`/`review` arrays fail with exit 2 in `doctor`, `route`, `begin`, `check`, `ready`, `review`, `draft`, and `spec new`. Outside a git repository, `nen hook` keeps its default context caps (`250000` / `325000`).
- `nen.toml` is committed at the root of this repository with:
  - `implement = ["agy/gemini-4-neon:high", "agy/gemini-4-neon:medium"]`
  - `review = ["agy/gemini-4-neon:medium", "agy/gemini-4-neon:high"]`
- `latent/0001-nen.md`, `README.md`, `skills/chart/SKILL.md`, and `skills/ship/SKILL.md` are updated in the same commit.
- `test/settings-test.sh` verifies required `nen.toml`, string-array parsing/validation, refusal of missing/empty/non-array/legacy keys across commands, and `nen begin` first-available fallback; `test/route-test.sh`, `test/nen_test.agent`, and the rest of `test/run.sh` pass.

## Non-goals

- Multi-line TOML arrays or tables in `nen.toml` (lines stay single-line `name = ...` assignments and comments).
- Runtime fallback across models *during* `nen review` execution (fallback selection happens at `nen route` and `nen begin`).
- Updating `verity/nen.toml` or `verity`'s `nen` pin (separate follow-up PRs in `verity`).

## Traps

- Changing `Settings` and `settings` invalidates Read Receipts (`@assumes`) on `approvalIn`, `readyProof`, and `reviewProof`; inspect those functions and refresh receipts with `bash test/receipts.sh`.
- Existing test fixtures across `test/*-test.sh` create throwaway git repos without `nen.toml` or with only `prepare`/`limit`/`specs`/`reviewers`; update test helpers and fixtures to include valid `implement` and `review` arrays.
- Keep `lib/nen/` free of top-level `const` declarations (per `CLAUDE.md`) and stay within `test/size-test.sh` limits (`code <= 4200`, `skills <= 24000`).
- On Linux `overlayfs` containers, `fs.holdAt` returns `EXDEV`; run `nen` commands and tests in a `tmpfs` clone (`/dev/shm/nen` with `TMPDIR=/dev/shm/tmp`).

## Done is

S1:

```sh
bash test/settings-test.sh
bash test/route-test.sh
bash test/run.sh
bash test/size-test.sh
```

## Slices

1. [ ] **S1 — Require `implement` and `review` string arrays in `nen.toml`, remove built-in model defaults, add first-available `begin` fallback, commit `nen.toml`, update docs/skills/tests.** One pull request.
