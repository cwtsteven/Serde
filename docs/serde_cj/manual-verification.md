# Serde CJ Manual Verification

This document covers local build and verification for the `serde_cj` workspace.

## Verified Environment (2026-06-05)

| Item | Value |
|---|---|
| Compiler | `cjc 1.1.0 (cjnative)` |
| Project mgr | `cjpm 1.1.0` |
| Target | `aarch64-apple-darwin` |
| `CANGJIE_HOME` | `/usr/local/cangjie-sdk` |
| macOS SDK | via `xcrun --show-sdk-path` |
| stdx libs | `stdx-1.1.0.1` (`.../dynamic/stdx`, must match the cjc version) |

## Environment

```bash
export CANGJIE_HOME=/usr/local/cangjie-sdk
source "$CANGJIE_HOME/envsetup.sh"

STDX=/path/to/stdx-1.1.0.1/darwin_aarch64_cjnative
export DYLD_LIBRARY_PATH="$CANGJIE_HOME/runtime/lib/darwin_aarch64_cjnative:$CANGJIE_HOME/lib/darwin_aarch64_cjnative:$STDX/dynamic/stdx:${DYLD_LIBRARY_PATH:-}"
export SDKROOT="$(xcrun --show-sdk-path)"
```

Point the `bin-dependencies` `path-option` in both `serde_cj/cjpm.toml` and
`examples/cjpm.toml` at your local `$STDX/dynamic/stdx`.

## Recommended Flow

From the repo root:

```bash
cjpm build   # builds the serde_cj library + examples
cjpm test    # runs serde_cj.tests
```

To exercise the example CLI:

```bash
cd examples
cjpm run -- type   UserProfile '{"id":1,"name":"Ada","isActive":true}'
cjpm run -- global defaultProfile
cjpm run -- fn     displayName  '{"id":9,"name":"Bob","isActive":false}'
```

## Static vs dynamic stdx

The macro emits direct concrete `serialize()` / `deserialize()` calls, so the
suite passes under both a statically- and a dynamically-linked `stdx`. To
re-check the dynamic path (the configuration that previously aborted container
fields with `funcTable is nullptr`), point the `path-option` at `.../dynamic/stdx`
and rerun `cjpm build && cjpm test`.

## Covered Test Areas

- `class` derive
- `struct` derive
- primitive roundtrip
- `Option`
- nested object
- `Array`, `ArrayList`, `HashSet`, `HashMap<String, V>`
- generic derive
- enum derive

## Package Entry

- Workspace root: `cjpm.toml`
- Library: `serde_cj/cjpm.toml` (`src/macros/`, `src/runtime/`, `src/tests/`)
- Example app: `examples/cjpm.toml` (`src/`)
