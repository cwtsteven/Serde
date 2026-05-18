# Serde CJ Implementation Debt

本文档记录当前实现中为了先跑通功能而接受的硬编码、权宜方案和后续建议。目标不是阻止当前开发，而是避免这些点在后续被遗忘。

## Current Items

### Enum payload key is positional

- 当前第一版 enum 计划使用 `payload._0`、`payload._1` 这类位置键编码关联值。
- 原因：仓颉 `Constructor` AST 目前只稳定暴露了参数类型列表，没有字段名语义；在没有更强元数据前，用位置键最稳。
- 影响：可读性一般，和未来可能支持的“命名 payload 字段”方案不完全一致。
- 后续建议：若翻译链路或宏 AST 能稳定提供关联值标签，升级为对象字段命名编码，并保留向后兼容读取策略。

### Enum tag field name is fixed

- 当前 enum 编码固定使用 `tag` 作为 case 名字段，`payload` 作为关联值字段。
- 原因：先把协议固定下来，避免第一版就把字段配置能力和 enum 基础支持绑在一起。
- 影响：暂时无法映射自定义 tag 字段名，也无法直接对齐某些外部协议。
- 后续建议：等字段级配置能力稳定后，再开放 `tag` / `payload` 的可配置化。

### Non-exhaustive enum is explicitly unsupported

- 当前 `@Serde` 会拒绝带 `...` 的 non-exhaustive enum。
- 原因：这类 enum 的反序列化协议需要额外定义未知 constructor 的保留策略，第一版先不猜。
- 影响：部分标准库风格或前向兼容风格 enum 还不能直接派生。
- 后续建议：如果后续确实需要，可引入 `Unknown` 保留分支或仅支持单向序列化。

### Generic constraint injection is additive and name-based

- 当前泛型约束补全通过类型参数名字符串比对判断是否已存在约束。
- 原因：实现简单，足以支撑 `Box<T>` / `Pair<T, U>` 这类第一批目标类型。
- 影响：如果后续出现更复杂的泛型约束组合，当前去重逻辑可能过于粗糙。
- 后续建议：把泛型约束比较升级为 AST 级比较，而不是字符串比较。

### Constructor validation is signature-based and strict

- 当前 `class` / `struct` 派生要求存在一个与序列化字段“同名、同顺序、同类型”的命名参数构造器。
- 原因：这是当前最稳定、最容易解释的反序列化构造路径。
- 影响：对存在等价构造路径但不满足该签名形态的类型，当前会直接拒绝派生。
- 后续建议：后续可扩展为支持无参构造后赋值、工厂方法或显式 metadata 指定构造路径。

### Unsupported field/type diagnostics are still partial

- 当前对“字段无显式类型”和“构造器不匹配”已经给出更早诊断，但对“字段类型本身不满足 `Serializable<T>`”仍主要依赖编译器后续报错。
- 原因：先优先打通主路径，避免在宏里过早重写类型系统检查。
- 影响：部分失败信息还不够聚焦，不一定直接落在最友好的报错位置。
- 后续建议：补专门的类型可序列化诊断和更明确的 unsupported type 分类。

### Non-string `HashMap` key remains protocol-level rejection

- 当前仍显式接受 `HashMap<String, V>`，拒绝其他 key 类型。
- 原因：官方 JSON 表达天然偏向字符串 key；先避免引入不稳定桥接。
- 影响：字典类模型的支持范围仍有限。
- 后续建议：在 enum 和核心对象派生稳定后，补 `[{ "key": ..., "value": ... }]` 形式的桥接协议。
