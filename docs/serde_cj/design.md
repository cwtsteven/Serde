# `@Serde` Macro Design

## Overview

`@Serde` is a Cangjie compile-time macro that automatically derives `Serializable<T>` implementations for user-defined types. It analyzes type declarations at compile time and injects the required `serialize()` and `deserialize()` methods, so users don't need to write them by hand.

The declaration kinds in Cangjie that can carry instance fields are `struct`, `class`, and `enum` — these three are the only valid targets for `@Serde` (to be confirmed). `interface` has no instance fields and cannot be derived; `extend` does not introduce a new type and is out of scope.

The serialization backend uses the official `stdx.serialization.serialization` package. The intermediate representation is `DataModel`, which the official JSON encoder can then render as a JSON string.

## Example

```cangjie
import serde_cj.macros.*
import serde_cj.runtime.*

@Serde
public struct Point {
    public var x: Float64 = 0.0
    public var y: Float64 = 0.0
    public init(x!: Float64, y!: Float64) { this.x = x; this.y = y }
}

@Serde
public class User {
    public var id: Int64 = 0
    public var name: String = ""
    public var email: ?String = None
    public init(id!: Int64, name!: String, email!: ?String) {
        this.id = id; this.name = name; this.email = email
    }
}

@Serde
public enum Status {
    | Active
    | Suspended(String)
}

// Usage — the derived methods plug directly into the stdx serialization/JSON API.
let u = User(id: 1, name: "Ada", email: "ada@example.com")
let json = u.serialize().toJson().toString()
// → {"id":1,"name":"Ada","email":"ada@example.com"}

let back = User.deserialize(DataModel.fromJson(JsonValue.fromStr(json)))
```

`@Serde` does not ship its own `toJsonString` / `fromJsonString` wrappers: the
generated `serialize()` returns a `DataModel` and the static `deserialize()`
consumes one, so the stdx `DataModel.toJson()` / `DataModel.fromJson(...)` pair is
the encode/decode entry point. `serde_cj.runtime` only re-exports the stdx
serialization and JSON packages for import convenience.

## Design Choice: `Serializable<T>` + `DataModel`

The macro generates code that operates on the `DataModel` intermediate representation rather than emitting JSON strings directly. Reasons:

- `DataModel` is the shared contract across the official serialization ecosystem. JSON, TOML, and other encoders all consume it. The macro only needs to generate one piece of logic; the output format is the encoder's responsibility.
- A structured `DataModel` is easier to diff, field-filter, and version-compare than raw JSON strings.
- User-defined types implementing `Serializable<T>` integrate seamlessly — macro-generated code and hand-written code are peers in the type system.

## Generated Code Strategy

The macro deliberately keeps its generated bodies self-contained: there is **no
`serde_cj` runtime support layer**. Every field read maps onto an API the stdx
serialization package already provides.

A derived `deserialize` looks like this:

```cangjie
public static func deserialize(dm: DataModel): User {
    let dms = match (dm) {
        case ds: DataModelStruct => ds
        case _ => throw DataModelException("expected DataModelStruct")
    }
    return User(
        id: Int64.deserialize(dms.get("id")),
        name: String.deserialize(dms.get("name")),
        email: Option<String>.deserialize(dms.get("email"))
    )
}
```

Two rules drive this shape:

1. **Concrete, statically-resolved calls only.** `serialize()` calls
   `value.serialize()` and `deserialize()` calls `ConcreteType.deserialize(...)`
   (with optional syntax `?T` normalized to `Option<T>` for the static call).
   The macro never routes values through the generic `field<T>` helper or a generic
   `T.deserialize`. Those generic paths perform a runtime witness-table lookup for
   `Serializable<...>` that aborts with `funcTable is nullptr` for generic container
   types (`Array<T>`, `Option<T>`, `HashMap<K,V>`, `HashSet<T>`) when `stdx` is
   linked dynamically. Concrete calls are resolved at compile time and sidestep it.

2. **Field access via stdx, inlined.** Casting `DataModel` to `DataModelStruct` is
   an inline `match` (the same idiom stdx's own built-in `deserialize`
   implementations use), and field lookup is `DataModelStruct.get(key)`. No
   per-type or per-call-site helper functions are generated.

### Missing vs. null fields

`DataModelStruct.get(key)` returns `DataModelNull` when a key is absent, and after
JSON parsing an absent key is indistinguishable from a present `null`. The decode
result therefore depends on the field type rather than on a separate presence scan:

- Required (non-optional) field absent → `Type.deserialize(DataModelNull)` rejects
  it and throws → decode error.
- Optional (`?T`) field absent, or present as `null` → `Option<T>.deserialize`
  yields `None`.

This matches conventional serde behavior. (Enforcing "a missing optional must throw"
would require a `getFields()` presence scan, i.e. a helper, and is intentionally not
done.)

## Implementation Boundary

**What the macro does**: reads the instance fields of the target type in declaration order; generates and injects `serialize()` and `deserialize()` methods; adds the target type to the `Serializable<T>` supertype list; appends `where T <: Serializable<T>` constraints for generic types; validates field types, constructor signatures, and enum structure at compile time.

**Out of scope by design** (not missing features — these are intentional boundaries):

- `interface` and polymorphic values: `interface` has no instance fields, so static derivation is impossible. Polymorphic deserialization requires a runtime type registry, which belongs in the runtime layer rather than the macro.
- Circular references, lazy-initialized fields, computed properties, fields with side effects: the macro only processes statically visible `var` fields; other state does not participate in serialization.
- JSON string generation: the macro is responsible only for the `DataModel` layer. JSON output is handled by the stdx `DataModel.toJson()` / `DataModel.fromJson(...)` API directly.

**Planned features, not yet implemented**:

- Field-level annotations: `@SerdeKey("json_name")` for renaming, `@SerdeSkip` to exclude a field, `@SerdeDefault` to supply a default on missing input.
- Optional field omission: `None` currently encodes as an explicit `null`. The goal is to support an omit-if-null option to match Swift Codable's default behavior.
- Non-exhaustive enum (`...`): currently rejected outright. The goal is to generate a catch-all case that preserves the unknown tag.

## Wire Contract

| Cangjie type | JSON representation | Notes |
|---|---|---|
| `Bool` | `true` / `false` | |
| `Int8`–`Int64`, `UInt8`–`UInt64` | number | Behavior is undefined for `UInt64` values exceeding `Int64.max` |
| `Float32`, `Float64` | number | `NaN` and `Infinity` are not guaranteed |
| `String` | string | |
| `?T` (Some) | `T`'s encoding | No extra wrapping layer |
| `?T` (None) | `null` | Encoded explicitly as `null`; on decode, an absent field also yields `None` |
| `Array<T>`, `ArrayList<T>` | array | Order matches declaration order |
| `HashMap<String, V>` | object | Non-string keys are not supported |
| `struct` / `class` | object | Field name = source identifier, order = declaration order |
| `enum` (no associated value) | `{"tag":"CaseName"}` | |
| `enum` (with associated values) | `{"tag":"CaseName","payload":{"_0":...}}` | Multiple values are indexed as `_0`, `_1`, … |

**Optional semantics note**: on encode, `None` is written as `null` and the field is not omitted. Swift Codable uses `encodeIfPresent` by default and omits nil fields entirely; this divergence must be reconciled before running differential tests. On decode, both an explicit `null` and an absent field yield `None` (a missing *required* field is still an error).

## Compile-time Diagnostics

The macro fails at compile time rather than panicking at runtime in the following cases:

- A field has no explicit type annotation
- A field's type does not satisfy `Serializable<T>`
- The type is missing a constructor whose signature matches the serialized fields
- A generic type parameter lacks a serializable constraint
- An enum declaration contains `...` (non-exhaustive)
- `@Serde` is applied to an `interface` or a function

## See Also

- `docs/serde_cj/implementation-plan.md`: current implementation status and next tasks.
- `docs/serde_cj/implementation-debt.md`: known protocol decisions, temporary constraints, and cleanup items.
- `docs/serde_cj/swift-cangjie-comparison.md`: field-by-field comparison of Swift Codable and this macro's wire format and semantics.
