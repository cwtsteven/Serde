# Serde CJ Overview

Cangjie `@Serde` macro + runtime library, with a separate example executable.

## Scope

- derive or hand-implement `Serializable<T>` behavior
- host tests for serialization and deserialization semantics
- ship a separate `examples/` executable for local verification and bridge work

## Current Maintenance Focus

When working on `serde_cj` as a standalone deliverable, keep these three items in sync:

1. the library and macro/runtime implementation itself
2. design, plan, and implementation-debt documents
3. README and usage guidance for library consumers

## Source Layout

- `serde_cj/src/macros/`: the `@Serde` macro (`serde_cj.macros`)
- `serde_cj/src/runtime/`: stdx serialization/JSON re-exports only (`serde_cj.runtime`); no support functions
- `serde_cj/src/tests/`: behavior-focused tests (`serde_cj.tests`)
- `examples/src/main.cj`: CLI entry and dispatch
- `examples/src/user_profile.cj`, `default_profile.cj`, `display_name.cj`: sample fixtures

## Design Docs

- `design.md`: serde macro design, centered on official `Serializable<T>` + `DataModel`.
- `implementation-plan.md`: staged implementation plan based on the current macro/runtime/test state.
- `implementation-debt.md`: current hardcoded decisions, shortcuts, and follow-up refactor notes.
- `swift-cangjie-comparison.md`: Swift Codable and Cangjie Serializable/DataModel comparison notes.

## Related Docs

- `manual-verification.md`: build and verification runbook

## Test Flows

- From the repo root, `cjpm build` then `cjpm test` (after exporting the env in
  `manual-verification.md`). This is the primary test flow for `serde_cj` work.
