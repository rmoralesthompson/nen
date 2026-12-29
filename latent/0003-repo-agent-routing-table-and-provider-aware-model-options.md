# 0003 — Repo agent routing table and provider-aware model options

**Size** — slice: one PR
**Status** — draft
**Approved** — S1, 2026-12-29 01:21:40 UTC

## Why

`skills/chart/SKILL.md` currently recommends a single hardcoded reviewer (`fable:medium`), regardless of which provider CLIs (`claude`, `agy`) are installed on the machine or which models a repository prefers for `implement` and `review`.
Repositories need a way to declare an agent routing table in `nen.toml`, and sessions need a single `nen` command to inspect available providers and present provider-filtered model options at every selection step.

## What will be true afterwards

- Each `Adapter` in `lib/nen/adapter.agent` carries its curated default `models: []string`:
  - `claude`: `claude/sonnet:medium`, `claude/fable:medium`, `claude/opus:medium`, `claude/haiku:low`
  - `agy`: `agy/gemini-4-neon:medium`, `agy/gemini-4-neon:high`
- `nen.toml` accepts an optional `routing = "..."` setting with space-separated `step=model:effort,...` entries (allowed steps: `implement`, `review`). Each model entry is validated with the same adapter/model/effort rules as `reviewers`. Unknown steps, duplicate steps, empty entries, unknown providers, or invalid `MODEL:EFFORT` values are refused (exit 2). Existing `reviewers = "..."` is unchanged.
- `nen route [--step implement|review] [--json]` probes all registered adapter CLIs on `PATH`, loads `nen.toml` when inside a repository (refusing an invalid `nen.toml` with exit 2), and reports:
  - available and missing provider CLIs,
  - for each step (`implement`, `review`, or the single `--step`; unknown `--step` is exit 64): its source (`nen.toml` or `default`), its provider-filtered `options`, and any repo-configured models whose provider CLI is missing (`unavailable`), never silently dropping them.
- `skills/chart/SKILL.md` and `skills/ship/SKILL.md` instruct the session to run `nen route` at every model selection step (`implement`, `review`) and present the available provider-filtered options instead of hardcoding `fable:medium`.
- `latent/0001-nen.md` and `README.md` document `routing` and `nen route` in the same commit.
- `test/route-test.sh` tests `routing` validation, provider filtering (claude-only, agy-only, both, neither), `--step`, `--json`, and unavailable-provider reporting.

## Non-goals

- Changing `nen review` execution semantics or adding a third provider CLI.
- Adding multi-line TOML tables to `nen.toml` (it stays `name = "text"` lines and comments).
- Changing `nen begin`'s approval commit trailer format or `nen hook`.

## Traps

- Adding `routing` to `Settings` changes the `Settings` and `settings` Read Receipts referenced by `approvalIn` in `lib/nen/vow.agent`; inspect `approvalIn` (which only reads `config.prepare`) and refresh receipts via `bash test/receipts.sh`.
- Keep `lib/nen/` free of top-level `const` declarations (per `CLAUDE.md`) and stay within `test/size-test.sh` limits (`code <= 4200`, `skills <= 24000`).
- This repository is public: keep all defaults, tests, and docs generic.

## Done is

S1:

```sh
bash test/route-test.sh
bash test/run.sh
bash test/size-test.sh
```

## Slices

1. [ ] **S1 — Repo `routing` setting, `Adapter.models`, `nen route` command, skill updates, tests, and docs.** One pull request.
