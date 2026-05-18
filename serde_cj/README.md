# serde_cj

Cangjie-side executable and macro playground for the `@serde` implementation.

## Scope

- derive or hand-implement `Serializable<T>` behavior
- expose executable entrypoints for local verification and future bridge work
- host tests for serialization and deserialization semantics

## Current Maintenance Focus

When working on `serde_cj` as a standalone deliverable, keep these three items in sync:

1. the library and macro/runtime implementation itself
2. implementation-status and implementation-debt documents
3. README and usage guidance for library consumers

## Source Layout

- `src/main.cj`: CLI entry and dispatch
- `src/macros/`: macro implementation work
- `src/runtime/`: runtime helpers shared by generated code
- `src/tests/`: behavior-focused tests
- `src/default_profile.cj`, `src/display_name.cj`, `src/user_profile.cj`: current fixtures

## Design Docs

- `design_doc_draft.md`: serde macro design, centered on official `Serializable<T>` + `DataModel`.
- `implementation_plan.md`: staged implementation plan based on the current macro/runtime/test state.
- `implementation_debt.md`: current hardcoded decisions, shortcuts, and follow-up refactor notes.
- `swift_cangjie_serde_comparison.md`: Swift Codable and Cangjie Serializable/DataModel comparison notes.

## Related Docs

- `../docs/manual-verification.md`: build and verification runbook

## Test Flows

- `../scripts/test-macro.sh`: build and run Cangjie macro/runtime unit tests. This is the primary test flow for `serde_cj` work.
