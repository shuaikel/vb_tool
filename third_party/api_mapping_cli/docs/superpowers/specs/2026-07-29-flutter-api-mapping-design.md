# Flutter 多 App 接口参数映射工具设计

- 日期：2026-07-29
- 状态：已确认
- 目标版本：MVP v1

## 1. 背景

后台提供大量接口，并允许每个 App 为相同接口和标准参数配置独立映射名称。当前流程依赖一份包含 1700 多个标准参数的 CSV：

- App 开发者需要维护大量参数映射。
- 开发者编写参数时，需要在接口文档和 CSV 之间来回查找。
- 接口文档没有可靠标明必传、可选和类型。
- 映射参数容易分散在项目代码中硬编码。
- 新版本新增接口时，需要安全地保留所有历史映射，因为后台重复导入 CSV 会覆盖整张映射表。

对现有 `AI Listen` CSV 的检查结果为：

- 1707 个标准参数。
- 200 个非空映射，1507 个空映射。
- 标准参数名称没有完全重复。
- 存在两个不同标准参数共用同一映射名的历史情况。
- 存在 `appId`/`app_id`、`accessToken`/`access_token` 等近似名称；它们不能被工具擅自合并。

## 2. 已确认约束

1. 只能改造 Flutter/Dart App 侧和开发工具，不能修改后台。
2. 项目使用 Dio，但本工具不生成或执行 Dio 请求代码。
3. 接口映射名称由 App 开发者人工填写，工具不负责命名。
4. 参数映射在单个 App 内全局统一：
   - 同一个标准参数在多个接口中必须复用同一个映射名。
   - 参数映射的唯一作用域是“App + 标准参数名”。
5. 不同 App 的参数映射名应尽量不同，不要求可读。
6. 参数映射名同时作为生成后的 Dart 字段名，不再引入额外的本地 Dart 参数别名。
7. 标准参数名可以存在于公共契约、`tool/` 配置和生成代码的文档注释中，但不能作为运行时字符串或运行时标识映射参与编译。
8. 生成代码可以包含 Dart 文档注释；注释用于 IDE 提示，不进入编译产物。
9. 后台重复导入 CSV 时会覆盖完整映射表，因此每次必须生成包含全部历史映射的完整 CSV。
10. 方案需要轻量：优先采用共享 Dart 开发工具和 Git/私有 Pub 分发，不建设网站服务。

## 3. 目标

### 3.1 功能目标

- 只维护 App 实际接入的接口，不手工填写 1700 多个参数。
- 为新标准参数自动生成稳定、不可读、App 独立的映射名。
- 同一 App 的同一标准参数跨接口自动复用。
- 从公共接口契约生成带类型、必传约束和文档注释的 Dart 参数模型。
- 生成与后台现有导入格式兼容的完整累计 CSV。
- 支持从现有 CSV 无损初始化，保留所有已发布映射。
- 在 CI 中检查契约、锁定文件、生成代码和 CSV 是否一致。
- 让所有 Flutter App 通过相同的开发工具和契约格式接入。

### 3.2 非目标

- 不生成 Dio、Retrofit 或其他网络调用代码。
- 不修改后台接口、管理入口或 CSV 导入行为。
- 不为接口映射名称自动命名。
- 不把参数映射当作安全、鉴权或加密机制。
- MVP 不建设网站、数据库、账号体系或在线审批流程。
- MVP 不使用 AI 生成运行时字段名；AI 仅可在未来辅助起草公共接口契约。

## 4. 核心原则

### 4.1 构建期标准名称与运行时映射名称分离

构建期：

```text
appId
```

生成后：

```text
p_q7mce2nab4dk
```

生成器在构建期知道二者的关系，但 App 运行时代码只使用 `p_q7mce2nab4dk`。标准名 `appId` 只出现在：

- 公共接口契约。
- App 的 `tool/api_mapping` 配置和锁定文件。
- 生成 Dart 代码的文档注释。
- App 专属生成文档。

生成器不得在运行时建立 `appId -> p_q7mce2nab4dk` 的字符串映射表。

### 4.2 历史映射只追加、不删除、不重命名

一旦某个参数映射被发布或导入后台：

- 后续版本必须保留。
- 接口不再使用该参数时也不能从完整 CSV 删除。
- 重新接入时继续复用。
- 只有显式迁移流程才能修改历史映射。

### 4.3 公共事实只整理一次

参数类型、是否必传和说明属于“接口 + 标准参数”，由公共接口契约记录。首次整理并审核后，所有 App 共用，不再各自判断。

## 5. 总体架构

```text
共享 Git/私有 Pub 包
  ├─ 公共接口契约
  ├─ 契约校验
  └─ Dart CLI 生成器
             │
             ▼
每个 Flutter App
  ├─ App 接口配置（人工维护）
  ├─ 参数映射锁（生成并提交）
  ├─ Dart 参数模型（生成）
  ├─ App 专属参数文档（生成）
  └─ 后台完整 CSV（生成）
```

共享工具作为 `dev_dependency` 使用，不成为 App 的运行时依赖。

## 6. 共享工具仓库

MVP 使用一个 Dart Package，内部保持核心逻辑和 CLI 边界，便于未来复用：

```text
flutter_api_mapping_tool/
├── bin/
│   └── api_mapping.dart
├── lib/
│   └── src/
│       ├── contract/
│       ├── mapping/
│       ├── generator/
│       └── validation/
├── contracts/
│   └── endpoints/
├── test/
└── pubspec.yaml
```

未来如需网站，可以让网站调用相同的核心库，不改变配置、锁定文件和生成规则。

## 7. 公共接口契约

每个标准接口对应一个 YAML：

```yaml
schemaVersion: 1
endpoint: interfaceA
description: 示例接口 A
verified: true
parameters:
  - standardName: appId
    dartType: String
    required: true
    description: 应用标识
    verified: true

  - standardName: userId
    dartType: String
    required: false
    description: 用户标识
    verified: true
```

规则：

- `endpoint` 是构建期公共契约标识，不作为 App 的运行时接口名。
- `standardName` 必须与后台标准字段完全一致，区分大小写和下划线。
- `dartType` MVP 支持 `String`、`int`、`double`、`bool`、由这些标量组成的 `List<T>`，以及 `Map<String, dynamic>`；MVP 不生成自定义类型导入。
- `required` 必须是 `true` 或 `false`；生产生成不允许 `unknown`。
- `verified` 为 `false` 时，`sync` 不允许生成正式结果。
- 公共契约不包含 Dio 方法、URL、请求头或请求执行逻辑。

## 8. 每个 App 的配置

```yaml
schemaVersion: 1
app: ai_listen
appVersion: 1.2.0
namingSeed: q7m-6d3148d2-7c45-47c0
template: tool/api_mapping/parameter_template.csv
endpoints:
  - contract: interfaceA
    mappedName: x7r2

  - contract: interfaceB
    mappedName: m8k4
```

规则：

- `mappedName` 由开发者人工填写。
- `namingSeed` 在 App 初始化时生成一次，保存在构建期配置中，不作为 Flutter Asset。
- 一旦锁定文件已有条目，`namingSeed` 不允许更换。
- 同一 App 中，`mappedName` 必须唯一。
- 类名从 `mappedName` 确定性转换为合法 Dart 类名并添加 `Parameters` 后缀。
- 转换后重名时直接报错，不自动猜测新名称。

## 9. 参数映射锁定文件

```yaml
schemaVersion: 1
app: ai_listen
seedFingerprint: sha256:3dd9...
parameters:
  appId:
    wireName: p_q7mce2nab4dk
    introducedIn: 1.0.0
    source: imported
    retained: true

  userId:
    wireName: p_q7mx7db2ef4a
    introducedIn: 1.0.0
    source: generated
    retained: true
```

规则：

- 文件由工具维护并提交 Git。
- 标准参数名作为 YAML 键是允许的，因为文件只参与构建期生成。
- 已有 `wireName` 不允许由普通 `sync` 修改。
- 参数不再被当前接口使用时仍保留，并继续进入完整 CSV。
- 不同标准参数默认不能共用同一个 `wireName`。
- 为兼容历史 CSV，可以在 App 配置中显式声明已审核的共享别名白名单；工具必须持续发出警告，但不能静默接受。

## 10. 映射名生成规则

新参数的默认映射名使用：

```text
p_ + lowerBase32(HMAC-SHA256(namingSeed, standardName))[0:12]
```

示例：

```text
App A: appId -> p_q7mce2nab4dk
App B: appId -> p_k3xwd4f2s7mq
```

特性：

- 同一 App、同一标准参数确定性得到同一候选名。
- 不同 App 使用不同 `namingSeed`，得到不同候选名。
- 默认输出只包含小写字母、数字和下划线，是合法 Dart 字段名。
- 生成后以锁定文件为最终事实，算法升级不能改变历史名称。
- 若截断后与当前 App 其他参数冲突，生成器每次增加 2 个摘要字符，直到唯一；仍无法唯一时终止并报错。
- 该算法用于降低不同 App 的命名相似性，不提供安全保证。

从旧 CSV 导入的合法历史映射名原样保留，不重新生成。

## 11. 生成的 Dart 参数模型

接口映射名 `x7r2` 的生成结果：

```dart
/// App 接口映射：x7r2。
final class X7r2Parameters {
  const X7r2Parameters({
    required this.p_q7mce2nab4dk,
    this.p_q7mx7db2ef4a,
  });

  /// 标准参数：appId。
  ///
  /// 类型：String。必传。应用标识。
  final String p_q7mce2nab4dk;

  /// 标准参数：userId。
  ///
  /// 类型：String。可选。用户标识。
  final String? p_q7mx7db2ef4a;

  Map<String, dynamic> toMappedMap() => {
        'p_q7mce2nab4dk': p_q7mce2nab4dk,
        if (p_q7mx7db2ef4a != null)
          'p_q7mx7db2ef4a': p_q7mx7db2ef4a,
      };
}
```

规则：

- Dart 字段名等于后台参数映射名，不增加第二层本地别名。
- 必传参数使用 `required` 构造参数和非空类型。
- 可选参数使用可空类型，并在非空时加入 Map。
- 文档注释包含标准参数名、类型、必传性和说明。
- `toMappedMap()` 只负责参数序列化，不调用 Dio。
- 生成文件禁止人工编辑。
- 新生成的映射名必须是合法 Dart 标识符。
- 对于不符合 Dart 标识符规则的旧映射名，工具保留实际网络键，并生成确定性的兼容字段标识符，同时在报告中警告；新映射不允许进入该兼容路径。

## 12. CSV 生成

输入为后台提供的最新标准模板。生成器：

1. 保留模板的行顺序、标准字段和表头。
2. 读取参数映射锁定文件。
3. 将所有历史非空映射覆盖到对应标准字段行。
4. 当前未使用但历史已发布的映射仍写入。
5. 从未使用的标准参数保持空值。
6. 若锁定文件中的标准参数不在模板中，终止生成，防止覆盖导入后丢失历史映射。
7. 输出完整 CSV，而不是增量 CSV。

每次导入后台前，CSV 必须由当前配置和锁定文件重新生成。CSV 是可重复生成的产物，不是人工维护的数据源。

## 13. CLI

MVP 提供三个命令。

### 13.1 `init`

```text
dart run api_mapping_cli init --app ai_listen --template <existing.csv>
```

行为：

- 验证 CSV 表头。
- 生成 App 配置骨架和 `namingSeed`。
- 将所有已有非空映射导入锁定文件，标记为 `source: imported`。
- 识别重复映射名、非法 Dart 标识符和标准字段异常。
- 已存在配置时默认拒绝覆盖。

### 13.2 `sync`

```text
dart run api_mapping_cli sync
```

行为：

- 校验公共契约和 App 配置。
- 汇总当前接入接口的标准参数并去重。
- 复用历史锁定映射。
- 只为首次出现的参数生成新映射。
- 原子更新锁定文件。
- 生成 Dart 参数模型、App 专属文档、完整 CSV 和变更报告。
- 任一验证失败时不写入部分结果。

### 13.3 `check`

```text
dart run api_mapping_cli check
```

行为：

- 不修改文件。
- 在临时目录重新生成预期结果。
- 对比配置、锁定文件、Dart 文件和 CSV。
- 发现生成文件过期、锁定映射被修改、契约不完整或模板不兼容时返回非零退出码。

## 14. 版本演进

### V1

接口 A、B 使用：

```text
appId
userId
page
```

工具生成并锁定三个映射，输出完整 CSV。

### V2

新增接口 C，使用：

```text
appId
token
```

工具：

- 复用 `appId` 的历史映射。
- 为 `token` 生成一个新映射。
- 保留 `userId` 和 `page` 的历史映射。
- 重新输出包含四个非空映射的完整 CSV。

### V3

移除接口 A：

- 不删除 A 曾使用的历史参数映射。
- 旧版本 App 仍可继续工作。
- 如果后续接口重新引用这些参数，继续复用。

## 15. 共享与发布

共享工具通过 Git Tag 或私有 Pub 发布：

```yaml
dev_dependencies:
  api_mapping_cli:
    git:
      url: git@company.example:flutter-api-mapping.git
      ref: v1.2.0
```

规则：

- App 必须锁定工具版本，不直接跟踪主分支。
- 公共契约新增接口或兼容性修复发布次版本/补丁版本。
- 生成格式或锁定文件规则发生不兼容变化时发布主版本。
- App 只有在需要新接口或修复时才升级，不被公共仓库变化自动影响。

## 16. CI

每个 App 的 CI 至少执行：

```text
dart run api_mapping_cli check
dart analyze
dart test
```

`check` 验证：

- 生成文件没有过期或被人工修改。
- 锁定映射没有被删除、重命名或复用给其他标准参数。
- 完整 CSV 包含全部历史映射。
- 公共契约全部经过确认。
- App 配置引用的接口存在。
- `tool/api_mapping` 未被声明为 Flutter Asset。
- 共享生成器只作为 `dev_dependency` 使用。
- 运行时生成代码中不存在标准名到映射名的字符串字典。

## 17. 错误处理

以下情况必须终止且不产生部分输出：

- App 引用了不存在或未验证的接口契约。
- 参数的必传性、类型或说明缺失。
- 锁定文件中的历史映射被修改或删除。
- 两个不同标准参数生成相同映射名。
- 模板缺少已有历史参数。
- 手工接口映射名重复，或转换后的 Dart 类名重复。
- 新映射名不是合法 Dart 标识符。
- CSV 表头或编码不符合支持范围。
- 配置版本高于当前工具支持的 Schema 版本。

所有写入采用“临时目录生成、全部验证、再原子替换”的流程。

## 18. 现有 App 迁移

迁移顺序：

1. 使用当前已导入后台的 CSV 执行 `init`。
2. 导入所有非空历史映射，不改变任何现有名称。
3. 生成迁移报告。
4. 对不同标准参数共用同一映射名的情况逐项审核：
   - 可以安全拆分且不会破坏旧版本时，走显式迁移。
   - 必须保留时，加入兼容白名单并持续警告。
5. 为当前使用的接口建立公共契约。
6. 运行 `sync`，要求第一次生成的完整 CSV 与当前后台有效映射一致。
7. 接入 CI `check`。
8. 在第二个 App 复用工具，验证跨 App 分发和独立命名。

工具不能在迁移时自动修复历史名称，因为修改已发布映射可能导致旧版本 App 失效。

## 19. 测试策略

### 单元测试

- YAML Schema 和配置解析。
- 标准参数精确匹配与去重。
- HMAC 映射名生成、合法标识符和冲突扩展。
- 锁定文件追加、禁止修改和历史保留。
- 接口映射名到 Dart 类名的转换。
- 必传/可选 Dart 类型生成。
- CSV 行序、空值和完整覆盖行为。

### Golden 测试

- 固定输入生成固定 Dart 文件。
- 固定输入生成固定 Markdown 文档。
- 固定输入生成固定完整 CSV。
- 文档注释包含标准名，但运行时序列化代码不包含标准名映射字典。

### 集成测试

- 空 App 初始化。
- 从现有 CSV 初始化。
- V1 接入 A/B、V2 新增 C、V3 移除 A 的完整生命周期。
- 多个接口复用同一标准参数。
- `appId` 与 `app_id` 保持独立。
- 历史重复映射白名单。
- 非法旧映射名兼容。
- `check` 对人工修改生成文件返回失败。

### 验收测试

至少选择两个 Flutter App：

- 使用同一个工具版本和公共接口契约。
- 对同一标准参数生成不同映射名。
- 同一 App 跨接口复用同一映射名。
- 生成的 Dart 构造函数正确表达必传和可选。
- 生成的完整 CSV 可被现有后台入口导入。

## 20. 安全与边界

- 参数改名属于代码和网络层面的差异化，不是安全措施。
- 标准参数名仍存在于构建期契约、配置和源代码注释中。
- 文档注释不进入 Dart 编译产物，但源码访问者仍能阅读。
- `namingSeed` 无需作为生产密钥管理，因为其目的不是加密；但必须保持稳定。
- 真正的接口安全仍应依赖鉴权、签名、权限控制和传输安全，均不在本工具范围内。

## 21. MVP 验收标准

MVP 完成需要同时满足：

1. 能从现有两列 CSV 初始化 App 配置和映射锁。
2. 能读取至少两个公共接口契约。
3. 能为新参数生成稳定且合法的 App 独立映射名。
4. 能生成不包含标准运行时参数键的 Dart 参数模型。
5. 能在文档注释中显示标准参数、类型和必传性。
6. 能生成保留全部历史映射的完整 CSV。
7. 能在接口新增、移除和参数复用时保持映射稳定。
8. 能通过 `check` 检出配置漂移和生成文件被修改。
9. 能通过 Git/私有 Pub 作为 `dev_dependency` 被第二个 Flutter App 使用。
10. 能通过单元、Golden 和生命周期集成测试。
