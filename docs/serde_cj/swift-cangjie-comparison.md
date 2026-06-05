# Swift Codable and Cangjie Serializable Comparison

This document records differences between Swift Codable and Cangjie `Serializable<T>`/`DataModel` that require explicit handling during Swift-to-Cangjie differential testing. It is not a full language comparison — it only covers the parts where serde design directly affects test results.

## Core Model

| Topic | Swift Codable | Cangjie Serializable/DataModel | Differential Rule |
|---|---|---|---|
| Core abstraction | `Encoder` / `Decoder`; typical backends are `JSONEncoder`/`JSONDecoder` | `Serializable<T>` maps to a format-agnostic `DataModel` | Cangjie uses `DataModel` as the core; JSON is only an output backend |
| Object representation | Keyed container | `DataModelStruct` | Compare object structure, not raw JSON text |
| Field names | Default is property name; can be overridden via `CodingKeys` | Default is property name; later overridable via `@Serde(rename)` | The translator must map `CodingKeys` to serde metadata |
| Field ordering | JSON text order should not be treated as semantic, but synthesized encoding is often stable | `DataModelStruct` preserves fields in the order they were added | Snapshots can use declaration order; structural diffs can ignore ordering |

## Optional and Missing Fields

| Case | Swift Side | Cangjie Side Today | Target Rule |
|---|---|---|---|
| Value present | `String?` decodes to `.some(value)` | `?String` decodes to `Some(value)` | Consistent |
| Explicit null | Typically decodes to `nil` | `DataModelNull` decodes to `None` | Consistent |
| Missing optional field | Behavior depends on synthesized or custom Codable strategy; common cases need explicit verification | `DataModelStruct.get` returns `DataModelNull`; `Option.deserialize` yields `None` | Missing optional field decodes to `None` (conventional serde) |
| Missing non-optional field | Typically a key-not-found or decode error | Passing `DataModelNull` to a non-Option deserializer causes a type error | A missing required field is a decode error (no helper needed; the concrete deserializer rejects `DataModelNull`) |

## Integers

| Topic | Swift | Cangjie | Rule |
|---|---|---|---|
| Signed integer width | `Int` width is platform-dependent; `Int8/16/32/64` are explicit | `Int8/16/32/64` are explicit; `DataModelInt` is based on `Int64` | Prefer explicit widths during translation; record range context in the comparison layer |
| Unsigned integer | `UInt*` can represent the full unsigned range | Official `UInt64.serialize()` converts to `Int64`; values above `Int64.max` are at risk | `UInt64 > Int64.max` goes into the bridge or unsupported list |
| JSON number | JSON doesn't distinguish integer widths | `DataModelInt` is stored as `Int64` | Use type context to interpret values during comparison |

## Floating Point

| Topic | Swift | Cangjie | Rule |
|---|---|---|---|
| Normal values | `Float`/`Double` can be JSON-encoded, but precision is affected by text representation | `Float32`/`Float64` map to `DataModelFloat` | Use tolerance-based comparison, not string comparison |
| NaN/Infinity | `JSONEncoder` doesn't support these by default; requires a custom strategy | Behavior with the DataModel/JSON backend needs confirmation | Treat as a special bridge case in phase 1; do not use the default derive path |
| Negative zero | Swift can distinguish `-0.0` | Whether output preserves it needs confirmation | If covered by tests, use a dedicated assertion |

## Strings and Unicode

| Topic | Swift | Cangjie | Rule |
|---|---|---|---|
| Unicode content | `String` is a Unicode string | `String` serializes to `DataModelString` | Roundtrip should preserve content exactly |
| Escaping | JSON backend may choose different escape sequences | JSON backend may choose different escape sequences | Prefer structural comparison over JSON text comparison |
| Normalization | NFC/NFD are not automatically equivalent | NFC/NFD are not automatically equivalent | Whether to normalize is a bridging strategy decision; default is exact string comparison |

## Containers

| Topic | Swift | Cangjie | Rule |
|---|---|---|---|
| Array | Order is stable | `Array<T>`/`ArrayList<T>` serialize to `DataModelSeq` | Compare element-by-element in order |
| Dictionary with string key | Naturally supported as a JSON object | `HashMap<K,V>` official implementation effectively requires `String` keys | Phase 1 supports string keys only |
| Dictionary with non-string key | Codable can use a custom strategy or array representation | Official `HashMap` is not well-suited for this | Encode as a key/value array or mark as unsupported |
| Set | Swift `Set` has no semantic ordering | `HashSet<T>` output order should not be relied upon | Sort before diffing, or prohibit direct snapshot text comparison |

## Enum

| Topic | Swift | Cangjie Target | Rule |
|---|---|---|---|
| No associated value | Codable strategy depends on implementation | `{ "tag": "caseName" }` | Do not use a bare string as the long-term protocol |
| Associated values | Swift synthesis can be complex — keyed, unkeyed, or single-value containers | `{ "tag": "...", "payload": { ... } }` | Use unified tag/payload; translator is responsible for the mapping |
| Unknown case | Decoding fails | Deserializing an unknown tag fails | Classify as decode error |

## Classes, Structs, and Identity

| Topic | Swift | Cangjie | Rule |
|---|---|---|---|
| Struct value semantics | Value semantics; may involve copy-on-write | Struct value semantics depend on translation output | Serde only verifies the final observable fields |
| Class identity | Reference semantics; shared references and circular references are possible | Class reference semantics can behave the same way | Auto-derive does not support object graph identity or circular references |
| Computed/lazy fields | Codable by default only encodes stored properties or custom fields | Macro only sees visible `var` fields by default | Computed properties need test-specific snapshots or explicit field declarations |

## Bridging Decision Table

| Type/Feature | Phase 1 Decision |
|---|---|
| `String`, `Bool`, signed ints within range | Supported |
| `Float32`, `Float64` normal finite values | Roundtrip supported; comparison layer retains a tolerance strategy |
| `UInt64 > Int64.max` | Special bridge; not in default path |
| Optional with explicit null | Supported (decodes to `None`) |
| Optional with missing field | Decodes to `None` |
| Array/List | Supported |
| Dictionary with `String` key | Supported |
| Dictionary with non-string key | Not supported by default |
| Set | Supported with normalized ordering |
| Enum | Phase 2, with unified tag/payload format |
| Protocol/interface polymorphism | Phase 3, requires an allowlist registry |
| Date/Data/bytes | Special bridge |
| Closure/function/resource handle | Not part of automatic serialization |
