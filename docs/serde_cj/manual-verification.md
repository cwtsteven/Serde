# Serde CJ Manual Verification

This document covers local build and verification for the `serde_cj` library.

## Verified Environment (2026-05-18)

| Item | Value |
|---|---|
| Compiler | `cjc 1.1.0-beta.25 (cjnative)` |
| Project mgr | `cjpm 1.1.0-beta.25` |
| Target | `aarch64-apple-darwin` |
| `CANGJIE_HOME` | `/Users/gloria/huawei/cangjie` |
| macOS SDK | `MacOSX13.3.sdk` (Command Line Tools) |
| stdx libs | `/Users/gloria/huawei/cangjie/darwin_aarch64_cjnative/static/stdx` |

## Recommended Flow

For day-to-day `serde_cj` work, run:

```bash
cd /Users/gloria/huawei/serde-differential
./scripts/test-macro.sh
```

This script:

1. builds `serde_cj`
2. runs `cjpm test`
3. executes tests under `serde_cj/src/tests/`

## Manual Steps

If you want to run the same flow by hand:

```bash
cd /Users/gloria/huawei/serde-differential/serde_cj

# Step 1: build
SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX13.3.sdk cjpm build

# Step 2: run macro/runtime tests
SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX13.3.sdk \
DYLD_LIBRARY_PATH=/Users/gloria/huawei/cangjie/runtime/lib/darwin_aarch64_cjnative:/Users/gloria/huawei/cangjie/lib/darwin_aarch64_cjnative \
cjpm test
```

## Covered Test Areas

As of 2026-05-18, the `serde_cj` test suite covers:

- `class` derive
- `struct` derive
- primitive roundtrip
- `Option`
- nested object
- `Array`, `ArrayList`, `HashSet`, `HashMap<String, V>`
- generic derive
- enum derive

## Package Entry

The package root is:

- `serde_cj/cjpm.toml`

The main implementation areas are:

- `serde_cj/src/macros/`
- `serde_cj/src/runtime/`
- `serde_cj/src/tests/`
