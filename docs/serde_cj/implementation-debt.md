# Serde CJ Implementation Debt

This document tracks hardcoded decisions, temporary shortcuts, and follow-up recommendations that were accepted to get things working. The goal is not to block current development, but to make sure these points aren't forgotten later.

## Current Items

### Generated code avoids generic dispatch (toolchain workaround)

- `@Serde` emits only concrete, statically-resolved calls: `value.serialize()` and `ConcreteType.deserialize(...)` (with `?T` normalized to `Option<T>`). It never routes values through the generic `field<T>` helper or a generic `T.deserialize`.
- Why: the generic path performs a runtime witness-table lookup for `Serializable<...>` that aborts with `funcTable is nullptr` for generic container types (`Array<T>`, `Option<T>`, `HashMap<K,V>`, `HashSet<T>`) when `stdx` is linked dynamically. This is a Cangjie toolchain limitation, not a serde bug.
- Impact: the workaround lives in the macro. If a future toolchain fixes cross-library generic dispatch, the macro could be simplified, but the concrete-call form is also perfectly correct and slightly faster, so there is no urgency.
- Verification: the full test suite passes under both static and dynamic `stdx` linkage.

### No runtime support layer; missing optional decodes to None

- The library exposes no support functions. Deserialization casts `DataModel` with an inline `match` and reads fields with the stdx `DataModelStruct.get(key)` accessor.
- Consequence: because `get` returns `DataModelNull` for an absent key (indistinguishable from a present `null` after JSON parsing), a missing optional (`?T`) field decodes to `None` rather than throwing. Missing required fields still error.
- Why: keeping the public surface to just the `@Serde` macro, and matching conventional serde semantics, was preferred over the earlier strict-missing behavior.
- Follow-up: if strict "missing optional must throw" is ever required, it needs a `getFields()` presence scan inlined into the generated `deserialize` (a small per-field cost) rather than a shared helper.

### Enum payload keys are positional

- The current enum plan encodes associated values using positional keys like `payload._0`, `payload._1`.
- Why: the Cangjie `Constructor` AST currently only exposes a stable list of parameter types, not field name semantics. Positional keys are the safest choice until stronger metadata is available.
- Impact: readability is limited, and this isn't fully consistent with a future "named payload fields" approach.
- Follow-up: if the translation pipeline or macro AST can reliably provide associated-value labels, upgrade to named object fields and keep a backward-compatible read strategy.

### Enum tag and payload field names are fixed

- The enum encoding hard-codes `tag` as the case name field and `payload` as the associated-value field.
- Why: locking the protocol down first avoids tying field configurability to enum's basic support in v1.
- Impact: custom tag field names are not possible for now, and direct alignment with some external protocols isn't available.
- Follow-up: once field-level configuration is stable, open up `tag` / `payload` as configurable options.

### Non-exhaustive enum is explicitly unsupported

- `@Serde` currently rejects enums with `...`.
- Why: the deserialization protocol for these enums requires a separate decision about how to handle unknown constructors. v1 doesn't try to guess.
- Impact: some standard-library-style or forward-compatible enums can't be directly derived.
- Follow-up: if there's a real need, introduce an `Unknown` catch-all branch or support one-directional serialization only.

### Generic constraint injection is additive and name-based

- The current generic constraint deduplication works by comparing type parameter name strings to check whether a constraint already exists.
- Why: simple to implement, sufficient for the initial targets like `Box<T>` and `Pair<T, U>`.
- Impact: if more complex generic constraint combinations appear later, the current deduplication logic may be too coarse.
- Follow-up: upgrade constraint comparison to AST-level comparison rather than string comparison.

### Constructor validation is signature-based and strict

- `class`/`struct` derivation currently requires a named-parameter constructor that matches the serialized fields exactly — same names, same order, same types.
- Why: this is the most stable and explainable deserialization construction path available right now.
- Impact: types with equivalent construction paths that don't satisfy this signature shape are currently rejected.
- Follow-up: extend to support no-arg construction followed by field assignment, factory methods, or an explicit metadata-specified construction path.

### Unsupported field/type diagnostics are still partial

- The macro now provides earlier diagnostics for "field has no explicit type" and "constructor doesn't match," but "field type doesn't satisfy `Serializable<T>`" still relies mainly on a later compiler error.
- Why: getting the main path working first was the priority; rewriting type system checks inside the macro was premature.
- Impact: some failure messages are still not focused enough and may not land at the most helpful error location.
- Follow-up: add dedicated type-serializability diagnostics and a clearer `unsupported type` classification.

### Non-string `HashMap` key remains a protocol-level rejection

- `HashMap<String, V>` is explicitly accepted; other key types are rejected.
- Why: JSON naturally favors string keys; introducing an unstable bridge was avoided.
- Impact: dictionary-like models have limited support.
- Follow-up: once enum and core object derivation are stable, add a bridge protocol using `[{ "key": ..., "value": ... }]` encoding.
