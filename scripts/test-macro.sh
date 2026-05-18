#!/usr/bin/env bash
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test-common.sh"

echo "==> Build Cangjie"
(
  cd "${ROOT}/serde_cj"
  SDKROOT="${SDKROOT_VALUE}" cjpm build --debugmacro
)

echo "==> Test Cangjie macro/runtime"
(
  cd "${ROOT}/serde_cj"
  SDKROOT="${SDKROOT_VALUE}" DYLD_LIBRARY_PATH="${DYLD_VALUE}" cjpm test
)

echo "macro-test OK"
