# Serde

Cangjie `@Serde` macro and runtime library prototype, built on the official
`stdx.serialization.serialization` package.

## Repository Layout

This repo is a `cjpm` workspace with two members:

- `serde_cj/`: the library — the `@Serde` derive macro and tests.
  - `src/macros/`: the `@Serde` macro (`serde_cj.macros`).
  - `src/runtime/`: stdx re-exports only (`serde_cj.runtime`) — convenience so a
    single `import serde_cj.runtime.*` brings in the `stdx` serialization/JSON
    surface. The library exposes no support functions of its own.
  - `src/tests/`: macro unit tests (`serde_cj.tests`).
- `examples/`: a small executable that depends on `serde_cj` — a CLI envelope plus
  sample types (`UserProfile`, `defaultProfile`, `displayName`).
- `docs/`: design, plan, and verification notes.

## Documentation Map

- `docs/serde_cj/overview.md`: package scope, source layout, and maintenance focus.
- `docs/serde_cj/design.md`: serde design based on official `Serializable<T>` + `DataModel`.
- `docs/serde_cj/implementation-plan.md`: staged implementation plan and milestone list.
- `docs/serde_cj/implementation-debt.md`: hardcoded decisions and follow-up notes.
- `docs/serde_cj/swift-cangjie-comparison.md`: Swift Codable vs Cangjie comparison notes.
- `docs/serde_cj/manual-verification.md`: local build and test runbook.

## Current State

- `serde_cj` supports `class`, `struct`, `enum`, and generic derive.
- Tests cover primitives, option, nested objects, containers, generic derive, and enum derive.
- `@Serde` generates fully self-contained `serialize()` / `deserialize()` bodies.
  Deserialization reads fields with the stdx `DataModelStruct.get(...)` accessor and
  an inline `match` cast — there are **no runtime helper functions** to import or ship.
- The generated code calls concrete `value.serialize()` / `Type.deserialize(...)`
  (never the generic `field<T>` / generic `T.deserialize`), so container and optional
  fields no longer abort with `funcTable is nullptr` when `stdx` is dynamically linked.
- Field semantics: a missing **required** field is a decode error; a missing
  **optional** (`?T`) field decodes to `None`; an explicit `null` decodes to `None`.
- Build artifacts (`target/`) are ignored and should not be checked in.

## Prerequisites

- A Cangjie toolchain (`cjc` / `cjpm`), e.g. `CANGJIE_HOME=/usr/local/cangjie-sdk`.
- A prebuilt `stdx` matching the compiler version (cjc `1.1.0` → stdx `1.1.0.1`).
  Fetch it with the official downloader and point the `bin-dependencies`
  `path-option` in `serde_cj/cjpm.toml` and `examples/cjpm.toml` at its
  `.../dynamic/stdx` directory (this repo uses dynamic stdx for serde differential tests).

## Environment

```bash
export CANGJIE_HOME=/usr/local/cangjie-sdk
source "$CANGJIE_HOME/envsetup.sh"

# Match these to your local stdx prebuilt + SDK:
STDX=/path/to/stdx-1.1.0.1/darwin_aarch64_cjnative
export DYLD_LIBRARY_PATH="$CANGJIE_HOME/runtime/lib/darwin_aarch64_cjnative:$CANGJIE_HOME/lib/darwin_aarch64_cjnative:$STDX/dynamic/stdx:${DYLD_LIBRARY_PATH:-}"
export SDKROOT="$(xcrun --show-sdk-path)"
```

## Build, Test, Run

```bash
# from the repo root (builds all workspace members)
cjpm build

# run the library's macro/runtime unit tests
cjpm test

# run the example CLI (note the `--` to pass args through cjpm)
cd examples
cjpm run -- type   UserProfile '{"id":1,"name":"Ada","isActive":true}'
cjpm run -- global defaultProfile
cjpm run -- fn     displayName  '{"id":9,"name":"Bob","isActive":false}'
```
