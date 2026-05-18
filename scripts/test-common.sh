#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SDKROOT_VALUE="${DEV_TEST_SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX13.3.sdk}"
CANGJIE_HOME_VALUE="${CANGJIE_HOME:-/Users/gloria/huawei/cangjie}"
DYLD_VALUE="${DYLD_LIBRARY_PATH:-${CANGJIE_HOME_VALUE}/runtime/lib/darwin_aarch64_cjnative:${CANGJIE_HOME_VALUE}/tools/lib:${CANGJIE_HOME_VALUE}/lib/darwin_aarch64_cjnative}"

json_field() {
  local field="$1"
  python3 -c 'import json,sys; obj=json.load(sys.stdin); print(json.dumps(obj[sys.argv[1]], sort_keys=True, separators=(",", ":")))' "$field"
}

json_status_error() {
  python3 -c 'import json,sys; obj=json.load(sys.stdin); print((obj.get("status") or "-") + " " + (obj.get("error") or "-"))'
}

json_expected_field() {
  local path="$1"
  local field="$2"
  python3 -c 'import json,sys; obj=json.load(open(sys.argv[1])); print(json.dumps(obj[sys.argv[2]], sort_keys=True, separators=(",", ":")))' "$path" "$field"
}

json_expected_status_error() {
  local path="$1"
  python3 -c 'import json,sys; obj=json.load(open(sys.argv[1])); print((obj.get("status") or "-") + " " + (obj.get("error") or "-"))' "$path"
}

run_json() {
  set +e
  local output
  output="$("$@")"
  set -e
  printf '%s' "${output}"
  return 0
}
