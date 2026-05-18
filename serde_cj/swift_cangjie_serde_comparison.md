# Swift Codable and Cangjie Serializable Comparison

本文档记录 Swift 到仓颉差分测试中，Swift Codable 与仓颉 `Serializable<T>`/`DataModel` 之间需要显式处理的差异。它不是完整语言对照表，只覆盖 serde 设计会直接影响测试结果的部分。

## Core Model

| Topic | Swift Codable | Cangjie Serializable/DataModel | Differential Rule |
| --- | --- | --- | --- |
| 核心抽象 | `Encoder` / `Decoder`，常见后端是 JSONEncoder/JSONDecoder | `Serializable<T>` 映射到格式无关 `DataModel` | 仓颉侧以 `DataModel` 为核心，JSON 仅作为输出后端 |
| 对象表示 | keyed container | `DataModelStruct` | 对象统一比较结构，不直接比较原始 JSON 文本 |
| 字段名 | 默认属性名，可由 `CodingKeys` 改写 | 默认属性名，后续由 `@Serde(rename)` 改写 | 翻译器需要把 `CodingKeys` 映射到 serde metadata |
| 字段顺序 | JSON 文本顺序不应作为语义，但合成编码常较稳定 | `DataModelStruct` 按 add 顺序保存字段 | 快照可用声明顺序，结构 diff 可忽略顺序 |

## Optional and Missing Fields

| Case | Swift Side | Cangjie Side Today | Target Rule |
| --- | --- | --- | --- |
| value present | `String?` 解码为 `.some(value)` | `?String` 解码为 `Some(value)` | 一致 |
| explicit null | 通常解码为 `nil` | `DataModelNull` 解码为 `None` | 一致 |
| missing optional field | 行为取决于合成/自定义 Codable 策略，常见场景需要明确验证 | `DataModelStruct.get` 返回 `DataModelNull`，`Option.deserialize` 得到 `None` | 第一版要求字段必须出现；缺失字段报错，除非声明 default |
| missing non-optional field | 通常报 key not found 或 decode error | `DataModelNull` 传给非 Option 反序列化后报类型错误 | 使用严格 helper，把错误分类为 missing field |

## Integers

| Topic | Swift | Cangjie | Rule |
| --- | --- | --- | --- |
| signed integer width | `Int` 宽度依平台，`Int8/16/32/64` 明确 | `Int8/16/32/64` 明确，`DataModelInt` 基于 `Int64` | 翻译时优先使用明确宽度；比较层记录范围 |
| unsigned integer | `UInt*` 可表示完整无符号范围 | 官方 `UInt64.serialize()` 转为 `Int64`，超过 `Int64.max` 有风险 | `UInt64 > Int64.max` 进入桥接或 unsupported 列表 |
| JSON number | JSON 不区分整数宽度 | `DataModelInt` 保留为 `Int64` | 比较时使用类型上下文解释 |

## Floating Point

| Topic | Swift | Cangjie | Rule |
| --- | --- | --- | --- |
| normal values | `Float`/`Double` 可经 JSON 编码，但精度受文本影响 | `Float32`/`Float64` 到 `DataModelFloat` | 需要容差比较，不能只做字符串比较 |
| NaN/Infinity | JSONEncoder 默认不支持，需配置策略 | 需要确认 DataModel/JSON 后端行为 | 第一阶段列为特殊桥接，不走默认派生 |
| negative zero | Swift 可区分 `-0.0` | 需确认输出是否保留 | 若测试覆盖，使用专门断言 |

## Strings and Unicode

| Topic | Swift | Cangjie | Rule |
| --- | --- | --- | --- |
| Unicode 内容 | `String` 是 Unicode 字符串 | `String` 可序列化为 `DataModelString` | roundtrip 应保持内容一致 |
| escaping | JSON 后端可能选择不同转义形式 | JSON 后端可能选择不同转义形式 | 结构比较优先于 JSON 文本比较 |
| normalization | 不自动等价 NFC/NFD | 不自动等价 NFC/NFD | 是否规范化由桥接策略决定，默认按精确字符串比较 |

## Containers

| Topic | Swift | Cangjie | Rule |
| --- | --- | --- | --- |
| Array | 顺序稳定 | `Array<T>`/`ArrayList<T>` 序列化为 `DataModelSeq` | 直接按顺序比较 |
| Dictionary string key | JSON 对象天然支持字符串 key | `HashMap<K,V>` 官方实现实际要求 key 为 `String` | 第一阶段只支持字符串 key |
| Dictionary non-string key | Codable 可通过自定义策略或数组形式表示 | 官方 `HashMap` 不适合直接表达 | 编码为 key/value 数组或暂不支持 |
| Set | Swift Set 无语义顺序 | `HashSet<T>` 输出顺序不应依赖 | diff 前排序或禁止直接快照文本比较 |

## Enum

| Topic | Swift | Cangjie Target | Rule |
| --- | --- | --- | --- |
| no associated value | Codable 策略依实现而定 | `{ "tag": "caseName" }` | 不使用裸字符串作为长期协议 |
| associated value | Swift 合成策略较复杂，可能有 keyed/unkeyed/single value | `{ "tag": "...", "payload": { ... } }` | 统一 tag/payload，翻译器负责映射 |
| unknown case | 解码失败 | 反序列化未知 tag 失败 | 错误分类为 decode error |

## Classes, Structs, and Identity

| Topic | Swift | Cangjie | Rule |
| --- | --- | --- | --- |
| struct value semantics | 值语义，可能涉及 copy-on-write | struct 值语义需按翻译结果确认 | serde 只验证最终可观测字段 |
| class identity | 引用语义、共享引用、循环引用可能存在 | class 引用语义同样可能存在 | 自动派生不支持对象图身份和循环引用 |
| computed/lazy fields | Codable 默认只编码存储属性或自定义字段 | 宏默认只看可见字段 | 计算属性需要测试专用快照或显式字段 |

## Bridging Decision Table

| Type/Feature | First-Stage Decision |
| --- | --- |
| `String`, `Bool`, signed ints within range | 支持 |
| `Float32`, `Float64` normal finite values | 支持 roundtrip，比较层保留容差策略 |
| `UInt64 > Int64.max` | 暂列特殊桥接 |
| Optional explicit null | 支持 |
| Optional missing field | 默认报错 |
| Array/List | 支持 |
| Dictionary with `String` key | 支持 |
| Dictionary with non-string key | 暂不默认支持 |
| Set | 支持需规范化排序 |
| Enum | 第二阶段支持，统一 tag/payload |
| Protocol/interface polymorphism | 第三阶段支持，必须有白名单注册表 |
| Date/Data/bytes | 特殊桥接 |
| Closure/function/resource handle | 不参与自动序列化 |
