# Serde

Cangjie `@Serde` macro and runtime library prototype, built on the official
`stdx.serialization.serialization` package.

## Repository Layout

- `serde_cj/`: macro, runtime helpers, tests, and package-local docs.
- `scripts/`: local build and test entrypoints.
- `docs/`: verification notes for library development.

## Documentation Map

- `docs/manual-verification.md`: local build and test runbook for `serde_cj`.
- `serde_cj/README.md`: Cangjie package scope and source layout.
- `serde_cj/design_doc_draft.md`: Cangjie serde design based on official `Serializable<T>` + `DataModel`.
- `serde_cj/implementation_plan.md`: staged Cangjie serde implementation plan and current milestone list.
- `serde_cj/implementation_debt.md`: hardcoded protocol decisions, temporary shortcuts, and follow-up refactor notes.
- `serde_cj/swift_cangjie_serde_comparison.md`: retained comparison notes for future bridge work.

## Current State

- `serde_cj` already supports `class`, `struct`, `enum`, and generic derive.
- macro/runtime tests cover primitives, option, nested objects, containers,
  generic derive, and enum derive.
- build artifacts are ignored and should not be checked in.

## Automated Test Flows

Serde macro/runtime flow:

```bash
./scripts/test-macro.sh
```
