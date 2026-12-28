# 0002 — Reviewer adapters and Antigravity (`agy`) support

**Size** — slice: one PR
**Status** — draft
**Approved** — S1, 2026-12-28 22:46:50 UTC

## Why

Nen's reviewer currently invokes `claude` directly inside `lib/nen/review.agent`, and `nen doctor` checks only `claude`.
A session running without `claude` — such as an Antigravity (`agy`) environment using Gemini/Neon models — cannot run `nen review` at all, and adding another CLI would duplicate invocation and parsing code across `review.agent` and `operate.agent`.

## What will be true afterwards

- Provider-specific review logic lives behind an `Adapter` contract and registry in `lib/nen/adapter.agent`, keeping `review.agent` and `operate.agent` decoupled from any single CLI.
- Two built-in adapters are registered: `claude` (existing behavior, unchanged) and `agy` (Antigravity CLI).
- A reviewer is `MODEL:EFFORT` or `PROVIDER/MODEL:EFFORT` (e.g. `fable:medium`, `gemini-4-neon:medium`, `agy/gemini-4-neon:medium`, `claude/fable:medium`). Unprefixed `gemini-*` models route to `agy`; other unprefixed models route to `claude`. Unknown providers are refused with exit 64.
- The `agy` adapter runs `agy --print --input-format text --output-format json --no-server --mode plan --sandbox --settings <readonly> --model <model> --effort <effort> --json-schema <schema>` in the fresh checkout, reads the single JSON envelope, checks `status == "SUCCESS"` and empty `error`, validates the reported `model` when present (allowing exact match, `<model>-<effort>`, or `<model>-YYYYMMDD`, refusing mismatches and empty `"model": ""` with exit 2, and noting when `agy` omits the `model` field), accounts for `input_tokens + output_tokens` and `cache_read_tokens`, and evaluates the structured `Opinion` with the same verdict rules as `claude`.
- A failed `agy` call with `num_turns == 0`, stated usage, and zero tokens does not spend an approved call.
- `nen doctor` probes every registered review adapter CLI (`claude`, `agy`) as optional for `review`, so `nen doctor` exits 0 when `agy` is present and `claude` is absent.
- `latent/0001-nen.md` and `README.md` are updated in the same commit to document the adapter contract and `agy` reviewer support.

## Done is

S1:

```sh
bash test/review-test.sh agy_reviewer
bash test/run.sh
bash test/size-test.sh
```

A live `agy` review requires an authenticated `agy` session and is verified separately by a person.

## Non-goals

- Removing or changing `claude` reviewer behavior.
- Adding a third provider CLI (the adapter registry makes future providers additive without touching `review.agent` or `operate.agent`).
- Changing `nen hook` or Claude Code plugin manifests.

## Slices

1. [ ] **S1 — Reviewer adapter registry and `agy` adapter.** One pull request: `lib/nen/adapter.agent`, `review.agent` and `operate.agent` wired through it, unit and stub tests in `test/nen_test.agent` and `test/review-test.sh`, and docs in `latent/0001-nen.md` and `README.md`.

## Traps

- On `agy` 1.6.x, combining `--mode plan` with `--disable-slash-commands` causes `agy` to ignore `--mode plan`, so the `agy` adapter omits `--disable-slash-commands` and enforces read-only permissions via `--mode plan --sandbox --settings`.
- `agy` can exit 0 while returning `"status": "ERROR"` in JSON; `status` decides, never the exit code alone.
- `agy` reports `thinking_tokens` inside `output_tokens` and excludes `cache_read_tokens` from `input_tokens`, so fresh tokens are `input_tokens + output_tokens` and `cache_read_tokens` is recorded as `cached`.
- `agy` 1.6.1 JSON envelopes omit `"model"`; when `"model"` is present it is validated strictly (exit 2 on mismatch or empty string), and when omitted Nen records a note rather than claiming a model was verified.
- Keep `lib/nen/` free of top-level `const` declarations (per `CLAUDE.md`).
