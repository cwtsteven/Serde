# Serde CJ Implementation Plan

## Current State

The Cangjie-side project has a working first version:

- `src/macros/serde_macro.cj`: `@Serde` works on `class` and `struct`, automatically adds `Serializable<T>`, and generates `serialize()` and `deserialize(dm: DataModel)`.
- `src/runtime/helpers.cj`: strict field-read helpers; `deserializeValue<T>(...)` uses `getRequired(...)` by default so missing fields are never silently swallowed.
- `src/runtime/reexport.cj`: re-exports the official `serialization.*` and `json.*` via `public import`, so most `@Serde` call sites only need `import serde_cj.runtime.*`.
- `src/user_profile.cj`: `UserProfile` fixture already derived via `@Serde`.
- `src/main.cj`: `type`, `global`, and `fn` CLI envelopes for the differential harness.
- `src/tests/`: basic roundtrip, scalar, nested object, Option, `struct`, and container tests.
- `src/tests/container_test.cj`: covers `Array`, `ArrayList<T>`, `HashSet<T>`, and `HashMap<String, V>` happy-path roundtrips, plus the failure boundary for non-string-key `HashMap`.
- `src/tests/enum_test.cj`: covers no-payload enum, payload enum, same-name constructors with different arities, and generic enum roundtrips.
- `scripts/test-macro.sh`: Cangjie macro/runtime unit test runner.
- `scripts/test-differential.sh`: Swift/Cangjie differential testing runner.
- `fixtures/differential/type/`: file-driven differential fixture directory; adding a new case only requires adding input and expected-output files.
- `implementation-debt.md`: tracks hardcoded decisions, temporary shortcuts, and follow-up items.

Known constraints:

- Deserialization depends on a named-parameter constructor whose parameter names match the serialized fields.
- Fields must have explicit type annotations; fields without types are currently skipped.
- Missing fields are always treated as errors; error classification already lands in `decode_error`.
- `HashMap` serialization requires `String` keys per the official implementation.
- `UInt64` overflow, high-precision `Float64`, and special floating-point values still need a bridging strategy.
- Enums must be exhaustive; non-exhaustive enums with `...` are not yet supported.
- Enum associated values are positionally encoded as `payload._0`, `payload._1`, etc.

## Status Snapshot

As of the current state:

- Milestone 0 is essentially done: design docs, the Swift/Cangjie comparison doc, the README index, and the test-flow description are all committed.
- Milestone 1 core loop is done: `class`/`struct` auto-derive, field ordering, basic roundtrip, and nested object scenarios are all tested.
- Milestone 3 first-stage goal is done: a missing optional field no longer silently maps to `None` — it now goes through the `decode_error` failure path.
- Differential harness is initially in place: Swift and Cangjie CLI output can be automatically compared using fixtures.
- Milestone 4 first-round container coverage is done: `Array`, `ArrayList<T>`, `HashSet<T>`, and `HashMap<String, V>` all have macro-derived regression tests; the `HashMap<Int64, V>` failure boundary is locked.
- Milestone 6 first-round minimal loop is done: generic `class`/`enum` support basic derivation; `Box<T>`, `Pair<T, U>`, `Maybe<T>`, and similar cases have regression tests.
- Milestone 7 first-round is done: no-payload enum, payload enum, and same-name constructors with different arities are supported; the current protocol is fixed as `tag` + `payload._N`.
- The `public import` approach is verified: test files and `@Serde` call sites like `UserProfile` no longer need to import `stdx.serialization.serialization.*` or `stdx.encoding.json.*` directly.
- Current development priority has shifted to "fill feature gaps first, add tests later":
  - First: close macro capability gaps that determine which data structures can be expanded.
  - Then: improve runtime error classification and bridging strategy.
  - Finally: systematically expand fixtures, differential I/O, and the regression test matrix.

## Immediate Development Priority

Goal: make sure the majority of target data structures can be correctly serialized and deserialized before doing large-scale test work.

### Phase A: Existing Derive Hardening

Highest priority — bring `class`/`struct` derivation from "it works" to "it's reliable."

- Emit a macro diagnostic for fields without explicit types instead of silently skipping them.
- Tighten constructor constraints:
  - Continue requiring a named-parameter constructor matching the serialized fields in phase 1.
  - Emit a compile-time diagnostic if the macro system allows it.
  - If compile-time diagnostics aren't feasible, at least generate a clear, classifiable failure message.
- Clarify the static vs. instance field boundary so the derive scope is transparent.
- Promote "unsupported field type" from an occasional runtime failure to an earlier, explicit failure path.

Done when:
- Users know exactly why a type cannot be derived.
- No field is ever silently dropped by the macro without the call site being aware.

### Phase B: Generic Type Derive

Second priority — many real-world models rely on `Box<T>`, `Pair<T, U>`, and container-wrapped generic objects.

- Read and preserve type parameters.
- Append the necessary `Serializable` constraints to derived results.
- Support multiple generic parameters and nested generic fields.
- Emit a clear diagnostic for generic parameters that don't satisfy the constraint.

Done when:
- Generic wrapper types can be annotated with `@Serde` and expanded correctly.
- Combining generic objects and containers doesn't produce vague errors from missing constraints.

### Phase C: Enum Support

Third priority — fix the `class`/`struct` and generic derive first, then lock in the enum wire contract.

- Start with no-associated-value enums.
- Then support associated-value enums.
- Lock in the tag/payload encoding rule early to avoid snapshot churn later.
- Route unknown tags and payload shape mismatches to clear error branches.

Done when:
- The enum encoding rule is stable from version 1, not something inferred retroactively from fixtures.

### Phase D: Non-String Dictionary Key Strategy

Fourth priority — the scope is well-defined, but it's more appropriate as a protocol extension than a blocker on the main path.

- Phase 1: keep explicit rejection for non-string keys.
- Phase 2: if there's real demand, introduce a `DataModelSeq` bridge — each element encoded as `{ "key": ..., "value": ... }`.
- Before the bridge lands, failure messages must say "unsupported" rather than a generic runtime error.

Done when:
- Users can distinguish "not yet supported" from "implementation bug."
- If the bridge is added later, it doesn't break the existing `HashMap<String, V>` contract.

### Phase E: Tests and Differential Fixtures

Tests come after features are complete.

- Write tests after development, against the final support matrix.
- Unit tests should cover new features' happy path and failure boundaries first.
- Expand differential fixtures only after the support matrix is reasonably stable, to avoid frequent snapshot re-recording.

Done when:
- The test matrix reflects the final capability boundary, not an intermediate state during development.

## Milestone 0: Document and Contract Lockdown

Goal: lock in the first-version protocol before implementation starts reverting snapshot formats.

### Tasks

- Write design docs, confirm use of official `Serializable<T>` + `DataModel`.
- Add Swift/Cangjie comparison doc covering differences between default Codable and Cangjie DataModel.
- Add a doc index to the README pointing to design, plan, and comparison.
- Define the first-version wire contract:
  - Objects encode as `DataModelStruct`.
  - Field names default to the property name.
  - Field order defaults to declaration order.
  - `None` encodes explicitly as `null`.
  - Missing fields are errors by default; a `default` annotation may relax this later.
  - JSON is a convenience output, not the core protocol.

### Acceptance Criteria

- Docs clearly explain why the macro doesn't generate JSON directly.
- Every new test snapshot can be traced to a specific rule.
- Known divergences are tracked, not scattered through test comments.

## Milestone 1: Stabilize Existing `class`/`struct` Derive

Goal: promote the current macro from playground state to a dependable baseline.

Note: this is the first development priority, ahead of expanding the test matrix.

### Tasks

- Verify the macro behaves consistently for both `class` and `struct`.
- Preserve field declaration order and add test coverage for `struct`.
- Emit a macro diagnostic for fields without explicit types instead of silently skipping.
- Establish rules for static, constant, and private fields:
  - Static fields do not participate in instance serialization.
  - Whether immutable stored fields are supported needs separate confirmation.
  - Private fields are not auto-derived in phase 1 unless the macro can safely access them.
- Clarify the constructor path:
  - Phase 1 requires a named-parameter constructor matching the participating fields.
  - Emit a compile-time diagnostic if the constructor is missing; if the macro system can't do that, generate a clear runtime error instead.
- Normalize structural type errors in `deserialize` into classifiable errors that the CLI envelope can map to.

### Tests

- `class` roundtrip.
- `struct` roundtrip.
- Nested `class`/`struct` mixed roundtrip.
- Field ordering is stable.
- Missing or non-serializable field type fails.
- Missing constructor fails.

## Milestone 2: Runtime Helpers and JSON Convenience Layer

Goal: keep `DataModel` as the core, while exposing ergonomic entry points for the differential harness.

Note: not first priority; refine error paths and CLI experience after core derivation is stable.

### Tasks

- Add convenience functions to `src/runtime/`:
  - `toJsonString<T>(value: T): String where T <: Serializable<T>`
  - `fromJsonString<T>(text: String): T where T <: Serializable<T>`
  - `toDataModel<T>(value: T): DataModel`
- Introduce a normalized output entry point supporting at least:
  - Output `DataModelStruct` fields in protocol order or a sorted strategy.
  - Return field paths on error, e.g. `user.address.zip`.
- Update CLI `runType` so error classification distinguishes:
  - JSON parse error.
  - DataModel shape error.
  - Missing field.
  - Unsupported type.

### Tests

- JSON input error classification.
- Deserializing a non-object as an object reports a shape error.
- Convenience function roundtrip matches direct `DataModel` roundtrip.

## Milestone 3: Missing Field and Optional Semantics

Goal: align with differential testing requirements — prevent missing fields from being silently swallowed by `Option<T>`.

### Tasks

- Add a strict field-read helper, e.g. `getRequired(dms, key)`.
- Macro-generated `deserialize` defaults to strict reads.
- `?T` field strategy:
  - Field present, value is `null` → `None`.
  - Field present, value is non-null → `Some(T)`.
  - Field absent → error by default.
- A future `@Serde(default)` annotation may map a missing field to a default value or `None`.
- Update the existing `missing_optional_field_silently_becomes_none` test to record the current behavior, then flip it to expect an error.

### Tests

- Optional field with explicit `null` roundtrip.
- Missing optional field is an error.
- Missing non-optional field is an error.
- Once `default` is introduced, a missing field recovers using the default value.

## Milestone 4: Container Coverage

Goal: stable support for data structures commonly encountered in differential testing.

Note: first-round support for `Array<T>`, `ArrayList<T>`, `HashSet<T>`, and `HashMap<String, V>` is done. Next steps focus on the non-string-key protocol extension, not on blocking generic or enum work.

### Tasks

- Reuse the official implementations for `Array<T>`, `ArrayList<T>`, `HashSet<T>`, and `HashMap<K, V>`.
- Add macro-derive scenario tests for `Array<T>` and `ArrayList<T>`.
- Add tests for `HashMap<String, V>`.
- Define a bridging strategy for non-string-key dictionaries:
  - Phase 1: reject or error.
  - Later: encode as `DataModelSeq` with elements shaped `{ "key": ..., "value": ... }`.
- Define a sort rule for set types to prevent unstable JSON snapshots.

### Tests

- Array/list of scalars roundtrip.
- Array/list of nested objects roundtrip.
- String-key map roundtrip.
- Non-string-key map fails or uses the bridge implementation.
- Set output stability test.

## Milestone 5: Field Attributes

Goal: provide the fine-grained control needed when translating Swift to Cangjie.

### Tasks

- Investigate Cangjie macro system support for field-level and parameterized annotations.
- Implement or simulate the following:
  - rename: change the wire field name.
  - skip: exclude a field from serialization and deserialization.
  - default: use a default value when the field is missing.
  - tag: configure the enum or polymorphic tag field name.
- If field-level annotations aren't feasible, design a generator metadata format that lets the translation pipeline pass field configuration to the macro or an auxiliary generator.

### Tests

- After rename, the wire field name changes but the source field name doesn't.
- A skipped field doesn't appear in output; deserialization uses a default or constructor strategy.
- A field with `default` can be recovered when missing.
- Conflicting annotations produce a diagnostic, e.g. a field marked both `skip` and required.

## Milestone 6: Generic Type Derive

Goal: make types like `Box<T>` and `Result<T, E>` usable in differential tests.

Note: this is the second development priority, ahead of adding new differential fixtures.

### Tasks

- Extend the macro to read type parameters.
- Append the necessary `where T <: Serializable<T>` constraints to the derived output.
- Support multiple generic parameters.
- Handle nested generic fields, e.g. `ArrayList<Box<T>>`.
- Emit a diagnostic for generic parameters that don't satisfy the serializable constraint.

### Tests

- `Box<Int64>` roundtrip.
- `Box<UserProfile>` roundtrip.
- `Pair<T, U>` roundtrip.
- Nested generic container roundtrip.
- Missing generic constraint fails.

## Milestone 7: Enum Encoding

Goal: lock in the enum encoding format early to prevent snapshot churn later.

Note: this is the third development priority, to be done after generic derivation is stable.

### Encoding Rule

All enums encode as `DataModelStruct`:

```json
{ "tag": "caseName", "payload": { ... } }
```

No-associated-value cases may omit `payload`:

```json
{ "tag": "caseName" }
```

Whether to omit an empty `payload` must be decided globally. The recommended default for v1 is to omit it; the diff layer should treat a missing `payload` as no associated value.

### Tasks

- Support no-associated-value enums.
- Support associated-value enums:
  - Named associated values encode as named object fields.
  - Positional associated values use stable index names, e.g. `_0`, `_1`.
- Deserializing an unknown tag is an error.
- The tag field name defaults to `tag`; a future `@Serde(tag = "...")` can change it.

### Tests

- No-associated-value enum roundtrip.
- Single associated value enum roundtrip.
- Multiple associated values enum roundtrip.
- Unknown tag fails.
- Payload shape mismatch fails.

## Milestone 8: Swift/Cangjie Bridge Rules

Goal: make language-level differences explicit bridging rules rather than leaving the macro to guess.

### Tasks

- Write a bridge rule table for the following types:
  - Optional / Option.
  - Int/UInt widths.
  - Float/Double and special floating-point values.
  - String and Unicode normalization.
  - Date/Time.
  - Data/ByteArray.
  - Dictionary keys.
  - Set ordering.
- For each rule, specify:
  - Swift-side encoding.
  - Cangjie-side encoding.
  - Whether lossless roundtrip is possible.
  - Whether tolerance or normalization is needed for differential comparison.
- Wire rules into fixture generation.

### Tests

- At least one positive case per bridge rule.
- At least one failure case per unsupported or lossy scenario.

## Milestone 9: Polymorphic Values

Goal: support test scenarios where a Swift protocol / Cangjie interface holds a concrete implementation.

### Tasks

- Define the polymorphic wire format:
  - `_type` or a configurable tag field.
  - `payload` holds the concrete object.
- Build a allowlist registry:
  - Register deserializable types.
  - Never deserialize a type by name from untrusted input.
- Support serialization first, then deserialization.
- Distinguish from annotating an `interface` directly with `@Serde`: the interface itself does not derive field serialization.

### Tests

- An interface variable holding a concrete implementation can be serialized.
- A allowlisted type can be deserialized.
- A non-allowlisted type fails.
- Missing type tag fails.

## Milestone 10: Differential Harness Integration

Goal: make the Cangjie-side serde a stable execution interface for Swift/Cangjie differential tests.

### Tasks

- Lock the CLI envelope schema:
  - `status`
  - `kind`
  - `out` or `return`
  - `error`
  - `msg`
  - `serde_schema_version`
- Add structured diff output:
  - Field path.
  - Swift value.
  - Cangjie value.
  - Diff type.
- Support a fixture manifest with:
  - Type roundtrip.
  - Global value.
  - Function return.
  - Expected failure.
- Add CJ build/test commands to the manual verification doc.

### Tests

- CLI type/global/fn success paths.
- CLI error paths.
- When Swift and Cangjie output match, the diff is empty.
- Differing field values, missing fields, and type mismatches each produce a clear diff.

## Suggested Execution Order

1. Complete Milestones 0–3 first: lock in the protocol and current `class`/`struct` behavior.
2. Then do Milestones 4 and 5: round out container support and field-level control.
3. Then Milestones 6 and 7: add generic and enum support.
4. Finally Milestones 8–10: special-type bridging, polymorphism, and differential harness integration.

## Immediate Next Tasks

- Done: wrapped `DataModelStruct.get` missing-field behavior in a strict helper.
- Done: added `struct` tests to confirm current macro behavior.
- Done: converted the `Option` missing-field test from "recording a divergence" to a planned fix test.
- Done: added README doc index.
- Done: completed the first round of container regression tests and locked the `HashMap<Int64, V>` failure boundary.
- Next: provide `toJsonString<T>` / `fromJsonString<T>` / `toDataModel<T>` in `src/runtime/` to converge CLI and test helpers onto a single convenience API.
- Next: replace string-matching CLI error classification with a stable shape/missing/unsupported layering.
- Next: investigate field-level annotations or a metadata channel and decide how `rename` / `skip` / `default` will land.
