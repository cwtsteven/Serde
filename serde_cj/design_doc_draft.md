# Serde Macro Design Draft

## Summary

本文档面向 Swift 源码到仓颉代码翻译场景下的差分测试需求，目标是在仓颉侧构建一套可扩展、可派生、可维护的序列化与反序列化机制。设计方案确定采用仓颉官方 `stdx.serialization.serialization`包。

## Goals

- 将仓颉值稳定映射为可比较的中间结构，支持与 Swift 侧结果做一致性验证。
- 支持第一阶段可落地的 `class`、`struct`、基础标量、可选值和嵌套对象。
- 为后续支持 `enum`、泛型类型、容器类型、多态值和特殊类型桥接预留扩展点。
- 在设计层面明确风险边界，避免宏能力扩大后产生不可控的类型语义偏差。

## Non-Goals

- 第一阶段不覆盖运行时反射、任意多态恢复或复杂对象图循环引用。
- 不把“生成 JSON 字符串”作为核心抽象；JSON 输出只作为 `DataModel` 的便捷后端。
- 不保证 Swift 与仓颉所有标准库类型天然一一映射；部分类型需要单独桥接策略。
- 不把自动序列化等同于完整语义等价验证；差分测试仍需要行为测试和 API 级断言。

## Design Choice

### Why `Serializable<T>` + `DataModel`

官方序列化机制通过 `Serializable<T>` 将对象先编码为 `DataModel`，再由 JSON、TOML 或其他编码器输出为具体格式。宏只需负责类型结构和字段语义，不必为每种输出格式重复生成逻辑。

该分层对差分测试尤其重要。差分测试需要稳定的中间表示，才能支持结构 diff、字段白名单、忽略瞬态字段、协议版本迁移和字段级错误定位。工程上应保留 `DataModel` 作为核心抽象，同时提供 `toJsonString()`、`fromJsonString()` 一类便捷包装函数给测试框架使用。

### Implementation Boundary

第一阶段直接对齐仓颉官方 `stdx.serialization.serialization` 接口：

- `public interface Serializable<T> { func serialize(): DataModel; static func deserialize(dm: DataModel): T }`
- `field<T>(name: String, data: T): Field where T <: Serializable<T>` 用于把字段名和值封装成 `DataModelStruct` 的字段项。
- 用户自定义类型通过实现 `Serializable<T>` 接入官方序列化体系。
- 宏只负责为可分析的 `class` 和 `struct` 生成等价的 `Serializable<T>` 实现。

本文档不规定宏展开后的完整源码形态。凡是无法仅根据官方 `stdx.serialization` 文档确认的宏生成细节，例如构造器选择、字段级注解语法、helper 名称、错误类型，都只作为实现约束描述，不写成展开代码。

第一阶段可确认的仓颉语法约束如下：

- 可选类型在源码层使用 `?T`，在泛型实参和运行时类型中按 `Option<T>` 处理。
- 泛型约束使用 `where T <: Serializable<T>`，不使用其他伪语法。
- `@Serde` 当前只作为类型注解使用，不在第一阶段承诺字段级参数化注解语法。

## Encoding Model

### Object Types

所有对象类型统一编码为 `DataModelStruct`。字段名默认使用源码属性名，字段顺序默认使用声明顺序。该策略与 Swift Codable 的默认编码风格接近，也便于测试快照稳定。

官方 `stdx.serialization` 只规定用户类型需要实现 `Serializable<T>`，不规定对象内部如何构造。因此文档只固定 wire contract，不固定宏展开代码：

- 序列化输出必须是 `DataModelStruct`。
- 字段通过 `field<T>(name, value)` 进入 `DataModelStruct`。
- 反序列化必须先确认输入是 `DataModelStruct`。
- 字段读取必须区分“字段缺失”和“字段值为 `DataModelNull`”。
- 对象构造路径属于宏实现细节，可以是命名参数构造器、无参构造后赋值，或后续生成器专用工厂；设计文档不写死展开形态。

### DataModel Selection

第一阶段不只抽象地说“使用 DataModel”，而是按场景固定到具体子类型：

- 对象：`DataModelStruct`
- 对象字段项：`Field`，通过 `field<T>(name, value)` 构造
- 数组、列表、集合：复用官方容器 `Serializable<T>`，底层使用 `DataModelSeq`
- 字符串 key 字典：复用官方 `HashMap<String, V>` 行为，JSON 表现为对象；非字符串 key 不进入默认派生
- `null` / 空可选值：`DataModelNull`
- 有符号整数和可安全映射的无符号整数：`DataModelInt`
- 浮点数：`DataModelFloat`
- 布尔：`DataModelBool`
- 字符串和 `Rune`：`DataModelString`

因此，宏本身只负责“对象字段如何组织为 `DataModelStruct`”；标量和容器内部的具体 `DataModel` 选择交给字段类型自身的 `Serializable<T>` 实现。这一分工与仓颉官方接口完全一致。

### Type Support Matrix

```mermaid
flowchart LR
    Cangjie["仓颉值"] --> Serializable["Serializable&lt;T&gt;"]
    Serializable --> DM["DataModel"]
    DM --> B["DataModelBool"]
    DM --> I["DataModelInt"]
    DM --> F["DataModelFloat"]
    DM --> S["DataModelString"]
    DM --> N["DataModelNull"]
    DM --> Q["DataModelSeq"]
    DM --> O["DataModelStruct"]
    O --> Field["Field(name, DataModel)"]
```

| 仓颉类型 | 官方 Serializable 支持 | 官方 DataModel 形态 | 设计结论 |
| --- | --- | --- | --- |
| `Bool` | 已支持 | `DataModelBool` | 第一阶段直接支持。 |
| `Int8` / `Int16` / `Int32` / `Int64` | 已支持 | `DataModelInt` | 第一阶段直接支持，比较层保留原始类型上下文。 |
| `UInt8` / `UInt16` / `UInt32` / `UInt64` | 已支持 | `DataModelInt` | 可直接 roundtrip；`UInt64` 超出 `Int64` 表达边界的场景必须作为特殊风险测试。 |
| `Float16` / `Float32` / `Float64` | 已支持 | `DataModelFloat`，反序列化也接受 `DataModelInt` | 支持有限值 roundtrip；`NaN`、`Infinity`、负零和精度容差由差分比较层处理。 |
| `String` | 已支持 | `DataModelString` | 第一阶段直接支持，按精确字符串比较。 |
| `Rune` | 已支持 | `DataModelString` | 第一阶段直接支持；与 Swift 字符/Unicode 标量桥接时单独验证。 |
| `Option<T>` / `?T` | `T <: Serializable<T>` 时已支持 | `Some(T)` 使用 `T` 的 `DataModel`，`None` 使用 `DataModelNull` | 第一阶段直接支持显式 `null`；字段缺失必须由严格字段读取逻辑判错。 |
| `Array<T>` | `T <: Serializable<T>` 时已支持 | `DataModelSeq` | 第一阶段直接支持，顺序参与比较。 |
| `ArrayList<T>` | `T <: Serializable<T>` 时已支持 | `DataModelSeq` | 第一阶段直接支持，顺序参与比较。 |
| `HashSet<T>` | `T <: Serializable<T> & Hashable & Equatable<T>` 时已支持 | `DataModelSeq` | 可支持，但快照和 diff 前必须规范化顺序。 |
| `HashMap<K, V>` | `K <: Serializable<K> & Hashable & Equatable<K>, V <: Serializable<V>` 时有官方实现 | 字符串 key 场景 JSON 表现为对象；非字符串 key 会抛 `DataModelException` | 第一阶段只允许 `HashMap<String, V>`，并增加 roundtrip 测试锁定行为；其他 key 类型走桥接或拒绝派生。 |
| `class` | 用户实现 `Serializable<T>` | `DataModelStruct` | 第一阶段支持纯数据对象自动派生。 |
| `struct` | 用户实现 `Serializable<T>` | `DataModelStruct` | 第一阶段支持纯数据结构自动派生。 |
| `enum` | 官方文档未提供自动 enum 策略 | 由项目规范定义 | 第二阶段支持，统一使用 `tag` / `payload` 对象编码。 |
| `interface` / 多态值 | 官方接口不提供类型恢复机制 | 由项目规范定义 | 第三阶段支持，必须使用白名单注册表和受控类型标记。 |

### `class`

`class` 是当前方案最自然的支持对象。对于纯数据类，字段清单容易由宏或生成器收集：序列化映射为 `DataModelStruct`，反序列化从字段集合恢复实例。

风险主要来自引用语义和对象生命周期。如果 `class` 包含共享引用、循环引用、懒加载字段、派生字段或运行时状态，简单字段展开会遗漏真实语义。差分测试第一阶段应限制在可观测状态明确的 DTO/模型类上，并将带副作用或外部资源的对象排除在自动派生之外。

### `struct`

`struct` 在表示层面与 `class` 接近，同样适合编码为 `DataModelStruct`。第一阶段对 `struct` 采用与 `class` 相同的 wire contract：实例字段进入 `DataModelStruct`，字段名和声明顺序保持稳定，具体构造路径由宏实现决定。

需要额外关注值语义对测试结果的影响。Swift `struct` 翻译到仓颉后，可能因可变性、复制时机或默认构造规则变化而表现不同。序列化层只能验证最终可观测值，不能替代别名语义、copy-on-write 或生命周期测试。

### `enum`

`enum` 暂不进入第一阶段自动派生，但编码规范先固定。所有 enum 统一编码为对象结构：

- `tag`：case 名称。
- `payload`：关联值集合；无关联值时可省略或使用空结构，但需全局一致。

不把无关联值 enum 编码为裸字符串，也不把单关联值 case 编码为裸值。不同 enum 形态统一使用同一范式，避免后续协议变更导致历史快照失效。

### `interface` and Polymorphic Values

`interface` 本身不携带实例字段，不能像 `class` 或 `struct` 那样直接派生稳定序列化逻辑。实际需求通常是“以接口类型持有具体实现”的多态场景。

多态值支持应围绕具体实现类展开：为实现类派生 `Serializable<T>`，序列化时注入受控类型标记，例如 `_type` 或自定义 tag；反序列化时必须通过白名单注册表恢复，不能盲目信任输入中的类型名。

### Generic Types

泛型类型必须支持，因为 Swift 中大量业务模型、容器和结果类型都带泛型参数。宏层规则固定为：只有当所有类型参数满足 `where T <: Serializable<T>` 一类约束时才允许派生，否则给出诊断。

后续宏扩展到泛型类型时，生成代码必须保留仓颉原生 `where` 约束语法，例如：

```cangjie
public class Box<T> <: Serializable<Box<T>> where T <: Serializable<T> {
    public let value: T
    public init(value!: T) { this.value = value }
}
```

### Containers and Nested Composition

数组、列表、字典、集合、可选值以及它们的嵌套组合，是差分测试的高频结构。官方 `Serializable<T>` 已覆盖 `Option<T>`、`Array<T>`、`ArrayList<T>`、`HashSet<T>`、`HashMap<K, V>` 等类型，其中 `HashMap<K, V>` 的可用场景第一阶段限定为 `HashMap<String, V>`。

因此第一阶段的容器策略固定如下：

- `Array<T>`：直接复用官方实现，适合稳定有序序列。
- `ArrayList<T>`：直接复用官方实现，适合运行时可变列表。
- `HashSet<T>`：可序列化，但快照比较前必须做稳定化处理，不能依赖输出顺序。
- `HashMap<String, V>`：直接复用官方实现；官方示例 JSON 表现为对象，但需要项目测试锁定 roundtrip 行为。
- `HashMap<K, V>` 且 `K != String`：不默认支持，进入桥接设计。
- 嵌套容器：递归委托给字段类型自己的 `Serializable<T>` 实现。

### Optional Values

当前仓颉官方 `Option<T>` 会将 `None` 编码为 `DataModelNull()`，`Some(x)` 编码为 `x.serialize()`。同时，`DataModelStruct.get(key)` 在字段缺失时返回 `DataModelNull()`，因此如果直接调用 `Option<T>.deserialize(dms.get(key))`，缺失可选字段会被反序列化为 `None`。

这与 Swift Codable 默认行为存在差异：Swift 的可选属性是否允许缺失取决于合成或自定义 `init(from:)` 的具体策略。该差异必须在测试协议中显式化，因此第一阶段规则固定为“字段必须出现；`None` 显式编码为 `null`；缺失字段报错”。实现上必须先判断字段是否存在，再把字段值交给 `Option<T>.deserialize`，不能直接把 `DataModelStruct.get(key)` 的缺省 `DataModelNull` 当作真实 `null`。

### Special Types

以下类型通常需要单独桥接，不应默认走通用字段派生：

- 时间与日期：统一时区、精度和格式化规则。
- 二进制数据：定义为字节数组、Base64 文本或十六进制文本。
- 浮点数：处理 `NaN`、`Infinity`、负零和精度误差。
- `UInt64`：官方 `DataModelInt` 基于 `Int64`，超出 `Int64.max` 的值存在风险。
- 闭包、函数、迭代器、文件句柄、线程对象：通常不参与可序列化模型。
- 带运行时资源句柄的对象：排除自动派生或只序列化稳定标识。

## Recommended Wire Rules

为了让快照、回归测试和工具链长期稳定，第一阶段固定以下规则：

1. 所有对象类型统一编码为 `DataModelStruct`。
2. 字段名默认与源码属性名一致；重命名只能通过翻译器 metadata 或后续明确落地的字段配置能力控制。
3. 字段顺序默认使用声明顺序；规范化 diff 可在 `DataModel` 层排序。
4. 所有 `enum` 使用对象编码，至少包含 `tag` 字段。
5. 可选值统一为显式 `null`；缺失字段默认视为错误，除非字段声明了默认策略。
6. 浮点数序列化必须定义精度、异常值和容差策略。
7. 字典第一阶段只支持字符串 key；非字符串 key 进入桥接设计。
8. 多态对象统一注入类型标记，并限制允许反序列化的实现集合。
9. 协议版本通过 `serde_schema_version` 或测试元数据记录。

## Macro API Design

### Attributes

第一阶段只承诺一种已经在参考代码和当前仓库中可落地的注解形式：

- `@Serde`：类型级宏注解，作用于 `class` 或 `struct`，生成 `Serializable<T>` 基础实现。

下列能力属于后续功能需求，但当前文档不再把字段级注解语法写死为仓颉源码形态：

- rename
- skip
- default
- tag
- typeinfo

这些能力在第二阶段前统一通过“翻译器 metadata / 生成器配置表”表达，不在第一阶段承诺 `@Serde(rename = "...")`、`@Serde(skip)` 之类字段注解一定可直接采用。等仓颉宏系统的字段级注解方案在项目里验证通过后，再单独定稿语法。

### Diagnostics

宏应优先编译期失败，而不是运行期兜底。以下情况应给出明确诊断：

- 字段类型不满足 `Serializable<T>`。
- enum case 结构不受当前版本支持。
- 目标类型缺失宏实现所需的可用构造路径。
- interface 被直接标记为可序列化，但没有多态策略。
- 泛型参数没有满足可序列化约束。
- 字段缺失、重名、跳过后无法恢复对象。

## Differential Testing Perspective

差分测试目标不是证明 Swift 与仓颉源码文本结构一致，而是在相同输入下验证两侧可观测行为是否一致。序列化设计应围绕“可观测值抽取”展开。

测试对象分为三层：

1. 纯值类型和数据模型：优先使用 `@Serde` 自动派生。
2. 含 enum、泛型和容器的组合模型：使用固定规范化编码。
3. 带多态、状态机、副作用或外部资源的对象：使用测试专用快照接口，不完全依赖自动派生。

## Risks

### Protocol Stability

如果宏展开格式频繁变化，历史快照、基线数据和测试工件会失去兼容性。需要将编码规范版本化，并在必要时提供迁移脚本或兼容读取策略。

### Semantic Gaps

自动字段派生只覆盖静态可见状态。Swift 类型的计算属性、懒初始化、副作用、引用共享和协议见证行为不一定体现在字段里。序列化一致不代表完整语义一致。

### Polymorphic Recovery

支持 interface/protocol 对应的多态对象后，反序列化会面临类型恢复和安全边界问题。测试环境也应使用白名单注册表。

### Special Values

浮点数、日期、时区、编码、Unicode 规范化等问题会让 Swift 与仓颉即使业务逻辑一致也产生表面差异。这些类型应进入桥接策略清单，而不是混进通用宏逻辑。

## Staged Roadmap

### Stage 1: Stabilize Object Derive

- 稳定 `class` 与 `struct` 的 `@Serde` 派生。
- 继续使用官方 `Serializable<T>` 和 `DataModel`。
- 提供统一 JSON 便捷包装，但内部仍以 `DataModel` 为核心。
- 支持基础标量、嵌套对象、可选值和字符串 key 字典。
- 固定字段命名、字段顺序、缺失字段和错误处理规范。

### Stage 2: Expand Type Coverage

- 支持无关联值与有关联值 enum。
- 支持泛型模型和嵌套容器。
- 引入字段跳过、重命名、默认值等注解能力。
- 建立规范化输出，降低 JSON 文本噪声对 diff 的影响。

### Stage 3: Differential Integration

- 设计多态值序列化和受控反序列化注册表。
- 为时间、浮点、二进制等特殊类型建立桥接模块。
- 将序列化协议版本化并纳入测试工件管理。
- 结合 differential testing 框架生成结构 diff 报告，而不仅是文本比较。
