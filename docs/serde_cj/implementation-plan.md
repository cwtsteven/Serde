# Serde CJ Implementation Plan

## Current State

当前仓颉侧工程已经具备第一版可运行基础：

- `src/macros/serde_macro.cj`：`@Serde` 可作用于 `class` 与 `struct`，自动追加 `Serializable<T>`，并生成 `serialize()` 与 `deserialize(dm: DataModel)`。
- `src/runtime/helpers.cj`：提供严格字段读取入口，`deserializeValue<T>(...)` 默认通过 `getRequired(...)` 防止缺失字段被静默吞掉。
- `src/runtime/reexport.cj`：通过 `public import` 重导出官方 `serialization.*` 与 `json.*`，让 `@Serde` 调用点通常只需 `import serde_cj.runtime.*`。
- `src/user_profile.cj`：已有 `UserProfile` fixture 通过 `@Serde` 派生。
- `src/main.cj`：提供 `type`、`global`、`fn` 三类 CLI envelope，供差分 harness 调用。
- `src/tests/`：已有基础 roundtrip、标量、嵌套对象、Option、`struct` 与容器测试。
- `src/tests/container_test.cj`：已覆盖 `Array`、`ArrayList<T>`、`HashSet<T>`、`HashMap<String, V>` 的正向 roundtrip，以及非字符串 key `HashMap` 的失败边界。
- `src/tests/enum_test.cj`：已覆盖无 payload enum、带 payload enum、同名不同 arity constructor，以及泛型 enum 的 roundtrip。
- `scripts/test-macro.sh`：仓颉 macro/runtime 单测流。
- `scripts/test-differential.sh`：Swift/Cangjie differential testing 流。
- `fixtures/differential/type/`：文件驱动的 differential fixture 目录，新增用例只需维护输入与期望输出文件。
- `implementation-debt.md`：记录当前硬编码协议、临时方案与后续改进建议。

已知约束：

- 反序列化依赖字段同名命名参数构造器。
- 字段必须显式声明类型；无显式类型字段当前会被跳过。
- 字段缺失当前统一视为错误，错误分类已经落到 `decode_error`。
- `HashMap` 官方序列化要求 key 为 `String`。
- `UInt64` 超过 `Int64.max`、高精度 `Float64`、特殊浮点值仍需桥接策略。
- enum 当前仅支持穷尽式定义；带 `...` 的 non-exhaustive enum 暂不支持。
- enum 关联值当前按位置编码为 `payload._0`、`payload._1` 等固定键。

## Status Snapshot

截至当前工程状态：

- Milestone 0 已基本完成：设计文档、Swift/Cangjie 差异文档、README 索引、测试流说明都已落库。
- Milestone 1 已完成核心闭环：`class` / `struct` 自动派生、字段顺序、基本 roundtrip、嵌套对象场景均已测试。
- Milestone 3 已完成第一阶段目标：缺失 optional 字段不再静默映射为 `None`，而是按 `decode_error` 进入失败路径。
- Differential harness 已经初步落地：Swift 与仓颉的 CLI 输出可以通过 fixture 做自动对比。
- Milestone 4 的第一轮容器覆盖已完成：`Array`、`ArrayList<T>`、`HashSet<T>`、`HashMap<String, V>` 已有宏派生回归测试，`HashMap<Int64, V>` 失败边界也已锁定。
- Milestone 6 已完成第一轮最小闭环：泛型 `class` / `enum` 已支持基础派生，`Box<T>`、`Pair<T, U>`、`Maybe<T>` 等场景已有回归测试。
- Milestone 7 已进入第一轮落地：无 payload enum、带 payload enum、同名不同 arity constructor 已支持，当前协议固定为 `tag` + `payload._N`。
- `public import` 方案已验证可用：当前测试与 `UserProfile` 等 `@Serde` 调用点不再需要直接 `import stdx.serialization.serialization.*` / `stdx.encoding.json.*`。
- 当前开发重心已调整为“功能补全优先、测试后置”：
  - 先补能决定可展开数据结构范围的宏能力缺口。
  - 再补 runtime 错误分类与桥接策略。
  - 最后再系统扩充 fixture、differential 输入输出与回归测试矩阵。

## Immediate Development Priority

目标：先保证大部分目标数据结构都能被正确展开和回填，再做大规模测试补强。

### Phase A: Existing Derive Hardening

优先级最高，先把当前 `class` / `struct` 派生从“能跑”补到“可依赖”。

- 对无显式类型字段给出宏诊断，禁止静默跳过字段。
- 明确并收紧构造器约束：
  - 第一阶段继续要求字段同名命名参数构造器。
  - 若宏系统允许，尽量在编译期给出诊断。
  - 若暂时做不到编译期诊断，至少生成明确、可分类的失败信息。
- 明确 static / instance 字段边界，避免展开范围不透明。
- 将“不支持的字段类型”从运行时偶发失败，提升为更早的失败路径。

完成标准：

- 使用者能明确知道一个类型为什么不能派生。
- 不再出现字段被宏静默丢弃、但调用侧无感知的情况。

### Phase B: Generic Type Derive

第二优先级，原因是很多真实模型会依赖 `Box<T>`、`Pair<T, U>`、容器包裹泛型对象等形式。

- 读取并保留类型参数。
- 为派生结果追加必要的 `Serializable` 约束。
- 支持多泛型参数与嵌套泛型字段。
- 对不满足约束的泛型参数给出明确诊断。

完成标准：

- 泛型包装类型本身可被 `@Serde` 正常展开。
- 泛型对象与容器组合不会因为缺失约束而产生模糊错误。

### Phase C: Enum Support

第三优先级，等 `class` / `struct` 与泛型派生收紧后，再固定 enum wire contract。

- 先支持无关联值 enum。
- 再支持有关联值 enum。
- 固定 tag / payload 编码规则，避免后续快照震荡。
- 未知 tag、payload shape mismatch 走明确错误分支。

完成标准：

- enum 编码规则在第一版就稳定，不依赖后续 fixture 再反推协议。

### Phase D: Non-String Dictionary Key Strategy

第四优先级。它影响范围明确，但比前几项更适合作为协议扩展，而不是最先堵住主路径。

- 第一阶段保留“非字符串 key 显式拒绝”。
- 第二阶段若确有需求，再引入 `DataModelSeq` 桥接方案：
  - 每个元素固定为 `{ "key": ..., "value": ... }`
- 在桥接落地前，相关失败信息要明确为 unsupported，而不是泛化为 runtime error。

完成标准：

- 用户能区分“暂不支持”与“实现出错”。
- 若后续引入桥接，不影响既有 `HashMap<String, V>` 契约。

### Phase E: Tests and Differential Fixtures

测试和输入输出放到功能补全之后统一推进。

- 先补开发，再按最终支持矩阵回填测试。
- 单测优先覆盖新增功能的正向与失败边界。
- differential fixture 等支持矩阵基本稳定后再扩充，避免频繁重录快照。

完成标准：

- 测试矩阵反映最终能力边界，而不是临时开发过程中的中间状态。

## Milestone 0: Document and Contract Lockdown

目标：先固定第一版协议，不让后续实现反复改变快照格式。

### Tasks

- 整理设计文档，明确采用官方 `Serializable<T>` + `DataModel`。
- 新增 Swift/Cangjie 对比文档，记录默认 Codable 与仓颉 DataModel 的差异。
- 在 README 中补充文档索引，指向 design、plan、comparison。
- 定义第一版 wire contract：
  - 对象编码为 `DataModelStruct`。
  - 字段名默认等于属性名。
  - 字段顺序默认等于声明顺序。
  - `None` 显式编码为 `null`。
  - 缺失字段默认视为错误，后续由 `default` 注解放宽。
  - JSON 是便捷输出，不是核心协议。

### Acceptance Criteria

- 文档中能清楚说明为什么不直接生成 JSON。
- 任何新增测试快照都能追溯到一套明确规则。
- 对当前已知差异有跟踪条目，而不是散落在测试注释中。

## Milestone 1: Stabilize Existing `class`/`struct` Derive

目标：把当前宏从 playground 状态提升为可依赖的基础能力。

说明：这是当前第一优先级开发项，先于新增测试矩阵。

### Tasks

- 校验宏对 `class` 与 `struct` 的一致行为。
- 保留字段声明顺序，并补测试覆盖 `struct`。
- 对无显式类型字段给出宏诊断，而不是静默跳过。
- 对静态字段、常量字段、私有字段建立规则：
  - static 字段不参与实例序列化。
  - 非可变存储字段是否支持需要单独确认。
  - 私有字段第一阶段不自动派生，除非宏能安全访问。
- 明确构造路径：
  - 第一阶段要求存在与参与字段同名的命名参数构造器。
  - 缺失构造器时报编译期诊断；若宏系统限制无法诊断，则生成明确运行期错误。
- 将 `deserialize` 中的结构类型错误统一为可分类错误，便于 CLI envelope 映射。

### Tests

- `class` roundtrip。
- `struct` roundtrip。
- 嵌套 `class`/`struct` 混合 roundtrip。
- 字段顺序稳定。
- 字段类型缺失或不可序列化时失败。
- 构造器缺失时失败。

## Milestone 2: Runtime Helpers and JSON Convenience Layer

目标：保持 `DataModel` 为核心，同时提供差分 harness 易用入口。

说明：当前不作为第一优先级；待核心展开能力稳定后再补错误路径细化与 CLI 体验。

### Tasks

- 在 `src/runtime/` 增加便捷函数：
  - `toJsonString<T>(value: T): String where T <: Serializable<T>`
  - `fromJsonString<T>(text: String): T where T <: Serializable<T>`
  - `toDataModel<T>(value: T): DataModel`
- 引入规范化输出入口，至少支持：
  - 将 `DataModelStruct` 字段按协议顺序或排序策略输出。
  - 对错误路径返回字段路径，例如 `user.address.zip`。
- 调整 CLI `runType`，让错误分类区分：
  - JSON parse error。
  - DataModel shape error。
  - missing field。
  - unsupported type。

### Tests

- JSON 输入错误分类。
- 非对象输入反序列化对象时报 shape error。
- 便捷函数 roundtrip 与直接 `DataModel` roundtrip 一致。

## Milestone 3: Missing Field and Optional Semantics

目标：对齐差分测试需要，避免缺失字段被 `Option<T>` 静默吞掉。

### Tasks

- 增加严格字段读取 helper，例如 `getRequired(dms, key)`。
- 宏生成的 `deserialize` 默认改用严格读取。
- `?T` 字段策略：
  - 字段存在且为 `null` => `None`。
  - 字段存在且非 `null` => `Some(T)`。
  - 字段缺失 => 默认错误。
- 后续 `@Serde(default)` 可把缺失字段映射到默认值或 `None`。
- 将现有 `missing_optional_field_silently_becomes_none` 测试改为记录当前行为，随后切换为期望错误。

### Tests

- 可选字段显式 `null` roundtrip。
- 可选字段缺失报错。
- 非可选字段缺失报错。
- `default` 策略引入后，缺失字段按默认值恢复。

## Milestone 4: Container Coverage

目标：稳定支持差分测试高频数据结构。

说明：`Array<T>`、`ArrayList<T>`、`HashSet<T>`、`HashMap<String, V>` 的第一轮支持已完成；后续以非字符串 key 的协议扩展为主，不抢占泛型和 enum 的开发顺序。

### Tasks

- 复用官方 `Array<T>`、`ArrayList<T>`、`HashSet<T>`、`HashMap<K, V>` 实现。
- 为 `Array<T>`、`ArrayList<T>` 增加宏派生场景测试。
- 为 `HashMap<String, V>` 增加测试。
- 对非字符串 key 字典建立桥接策略：
  - 第一阶段拒绝派生或报错。
  - 后续可编码为 `DataModelSeq`，元素形如 `{ "key": ..., "value": ... }`。
- 对集合类型定义排序规则，否则 JSON 快照可能不稳定。

### Tests

- 数组/列表标量 roundtrip。
- 数组/列表嵌套对象 roundtrip。
- 字符串 key map roundtrip。
- 非字符串 key map 失败或进入桥接实现。
- 集合输出稳定性测试。

## Milestone 5: Field Attributes

目标：提供 Swift 到仓颉翻译中必须的细粒度控制。

### Tasks

- 调研仓颉宏系统对字段级注解和参数化注解的支持。
- 实现或模拟以下能力：
  - rename：改变 wire 字段名。
  - skip：字段不参与序列化和反序列化构造。
  - default：字段缺失时使用默认值。
  - tag：enum 或多态标签字段名。
- 如果字段级注解暂不可行，先设计生成器 metadata 格式，由翻译链路把字段配置传给宏或辅助生成器。

### Tests

- rename 后 wire 字段名变化，源码字段名不变。
- skip 字段不会出现在输出中，反序列化时走默认或构造策略。
- default 字段缺失可恢复。
- 注解冲突给出诊断，例如同字段同时 skip 和 required。

## Milestone 6: Generic Type Derive

目标：让 `Box<T>`、`Result<T, E>` 一类模型可用于差分测试。

说明：这是当前第二优先级开发项，高于新增 differential fixture。

### Tasks

- 扩展宏读取类型参数。
- 为生成类型追加 `where T <: Serializable<T>` 约束。
- 支持多个泛型参数。
- 处理嵌套泛型字段，例如 `ArrayList<Box<T>>`。
- 对不满足序列化约束的泛型参数给出诊断。

### Tests

- `Box<Int64>` roundtrip。
- `Box<UserProfile>` roundtrip。
- `Pair<T, U>` roundtrip。
- 嵌套泛型容器 roundtrip。
- 缺失泛型约束时失败。

## Milestone 7: Enum Encoding

目标：固定 enum 编码，避免历史快照失效。

说明：这是当前第三优先级开发项，需在泛型派生稳定后推进。

### Encoding Rule

统一编码为 `DataModelStruct`：

```json
{ "tag": "caseName", "payload": { ... } }
```

无关联值 enum 可输出：

```json
{ "tag": "caseName" }
```

但是否省略 `payload` 必须全局固定。推荐第一版省略空 payload，规范化 diff 层把缺失 payload 视为无载荷。

### Tasks

- 支持无关联值 enum。
- 支持有关联值 enum：
  - 命名关联值编码为对象字段。
  - 非命名关联值使用稳定位置名，例如 `_0`、`_1`。
- 反序列化未知 tag 报错。
- enum tag 字段名默认为 `tag`，后续由 `@Serde(tag = "...")` 修改。

### Tests

- 无关联值 enum roundtrip。
- 单关联值 enum roundtrip。
- 多关联值 enum roundtrip。
- 未知 tag 失败。
- payload shape 不匹配失败。

## Milestone 8: Swift/Cangjie Bridge Rules

目标：将语言差异显式沉淀为桥接策略，而不是让宏隐式猜测。

### Tasks

- 为以下类型建立桥接规则表：
  - Optional / Option。
  - Int/UInt 宽度。
  - Float/Double 与特殊浮点值。
  - String 与 Unicode 规范化。
  - Date/Time。
  - Data/ByteArray。
  - Dictionary key。
  - Set 排序。
- 为每项规则明确：
  - Swift 侧编码。
  - 仓颉侧编码。
  - 是否可无损 roundtrip。
  - 差分比较时是否需要容差或规范化。
- 将规则接入测试 fixture 生成。

### Tests

- 每类桥接规则至少一个正向样例。
- 每类不可支持或有损场景至少一个失败样例。

## Milestone 9: Polymorphic Values

目标：支持 Swift protocol / 仓颉 interface 持有具体实现的测试场景。

### Tasks

- 定义多态 wire 格式：
  - `_type` 或配置化 tag 字段。
  - `payload` 保存具体对象。
- 建立白名单注册表：
  - 注册可反序列化类型。
  - 禁止从输入中任意解析类型名。
- 先支持序列化，再支持反序列化。
- 与 interface 直接 `@Serde` 做区分：interface 本身不派生字段序列化。

### Tests

- 接口变量持有实现类时可序列化。
- 白名单内类型可反序列化。
- 白名单外类型失败。
- 类型标记缺失失败。

## Milestone 10: Differential Harness Integration

目标：让仓颉侧 serde 成为 Swift/Cangjie 差分测试的稳定执行接口。

### Tasks

- 固化 CLI envelope schema：
  - `status`
  - `kind`
  - `out` 或 `return`
  - `error`
  - `msg`
  - `serde_schema_version`
- 增加结构 diff 输出：
  - 字段路径。
  - Swift 值。
  - Cangjie 值。
  - 差异类型。
- 支持 fixture manifest：
  - type roundtrip。
  - global value。
  - function return。
  - expected failure。
- 将 CJ build/test 命令写入手工验证文档。

### Tests

- CLI type/global/fn 成功路径。
- CLI 错误路径。
- Swift 与仓颉输出相同时 diff 为空。
- 字段值不同、字段缺失、类型不同分别给出清晰 diff。

## Suggested Execution Order

1. 先完成 Milestone 0 到 3，锁定协议和当前 class/struct 行为。
2. 再做 Milestone 4 和 5，补齐容器与字段控制能力。
3. 然后推进 Milestone 6 和 7，支持泛型与 enum。
4. 最后做 Milestone 8 到 10，将特殊桥接、多态和差分 harness 接入。

## Immediate Next Tasks

- 已完成：将 `DataModelStruct.get` 的缺失字段行为封装为严格 helper。
- 已完成：为 `struct` 增加测试，确认当前宏行为。
- 已完成：把 `Option` 缺失字段测试从“记录 divergence”转为计划中的修复测试。
- 已完成：补 README 文档索引。
- 已完成：补齐第一轮容器回归测试，并锁定非字符串 key `HashMap` 的失败边界。
- 下一步：在 `src/runtime/` 提供 `toJsonString<T>` / `fromJsonString<T>` / `toDataModel<T>`，把 CLI 与测试 helper 收敛到同一套 convenience API。
- 下一步：把 CLI 错误分类从字符串匹配收敛到更稳定的 shape/missing/unsupported 分层。
- 下一步：调研字段级注解或 metadata 通道，决定 `rename` / `skip` / `default` 的落地方式。
