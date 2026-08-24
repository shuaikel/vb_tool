# Flutter API Mapping Tool

`api_mapping_cli` 在开发期统一维护同玩后台风控隔离的三类 App 专属映射，简单来说通过本工具可以在项目开发的时候生成以下产物：

1、**三个项目代码文件**： `后台接口参数映射文件`、`神策属性文件（区分用户属性、事件属性和元事件`）、`同玩打点上报文件`。以上每个文件都包含了对应的映射常量，项目可直接使用

2、**三个后台配置表格**： `full_parameter_mapping.csv`、`full_sensor_mapping.xlsx`、`full_backend_track_mapping.xlsx`。直接导入到同玩后台即可生成对应的参数映射

## 快速接入

### 1. 引入工具

在 Flutter 项目的 `pubspec.yaml` 中添加开发依赖：

```yaml
dev_dependencies:
  api_mapping_cli:
    git:
      url: https://git.toponegames.cn/likangzhi/flutter_api_mapping_tool.git
      ref: develop
```
注意是在 dev_dependencies 中添加依赖

首次接入后执行一次依赖解析：

```bash
dart pub get
```

如果工具仓库的 `develop` 分支已经发布了新提交，需要使用 `upgrade` 刷新 `pubspec.lock` 中锁定的 Git commit，然后再同步：

```bash
dart pub upgrade api_mapping_cli
dart run api_mapping_cli sync
dart run api_mapping_cli check
```

Flutter 项目也可以将第一条命令替换为 `flutter pub upgrade api_mapping_cli`。不要只执行 `dart pub get` 来更新 Git 分支版本，因为它通常会继续使用 `pubspec.lock` 中已有的 `resolved-ref`。


### 2、项目初始化

在 Flutter 项目的 `pubspec.yaml` 加入开发依赖后执行（以AIListen为例）：

```bash
dart run api_mapping_cli init \
  --app ailisten \
  --version 1.1.0 \
  --dart-output lib/network/networkDefine.g.dart \
  --class-prefix LA \
  --class-suffix Interface \
  --mapped-name-member interfaceName
```

初始化命令参数说明：

| 参数 | 是否必填 | 示例或默认值 | 说明 |
| --- | --- | --- | --- |
| `--app` | 是 | `your_app_name` | 当前 App 的稳定标识，会写入配置和三类映射锁；同一项目初始化后不要修改。 |
| `--version` | 是 | `1.0.0` | 当前映射版本，写入新增映射的 `introducedIn`；后续新增接口参数、神策属性或后台埋点事件时应同步更新 `appVersion`。 |
| `--dart-output` | 是 | `lib/api_mapping/generated/endpoint_parameters.g.dart` | 自动生成接口映射的 Dart 文件的项目内输出路径，必须以 `.dart` 结尾（不同项目做差异化）。 |
| `--class-prefix` | 是 | `YourApp` | 接口参数类名前缀；必须是合法 Dart 标识符。 |
| `--class-suffix` | 是 | `Parameters` | 请求参数类名后缀，例如生成 `YourAppLoginParameters`；响应映射类在该后缀后追加 `Response`，若后缀含 `Request` 则替换为 `Response`。必须是合法 Dart 标识符。 |
| `--mapped-name-member` | 是 | `mappedName` | 接口参数类中保存映射后接口名称的静态成员名。必须是合法 Dart 标识符。 |
| `--template` | 否 | 内置接口参数空模板 | 导入已有接口参数 CSV 映射；相对路径按项目根目录解析。 |
| `--sensor-template` | 否 | 内置神策标准空表 | 导入已有神策属性 XLSX 映射；相对路径按项目根目录解析。 |
| `--backend-track-template` | 否 | 内置后台埋点标准空表 | 导入已有后台埋点 XLSX 映射；相对路径按项目根目录解析。 |
| `--seed` | 否 | 自动生成 | 本地命名的 HMAC 种子。通常不需要指定；初始化后必须保留且不得修改。 |
| `--project` | 否 | 当前工作目录 | Flutter 项目根目录。模板路径和所有生成路径都以该目录为基准。 |
| `--verbose` | 否 | `false` | 初始化失败时输出完整异常堆栈，便于排查工具内部错误。 |

`--template existing_full_mapping.csv` 可导入已有接口参数映射。以下两个参数也可分别导入已填写的工作簿；未提供时使用工具内置的标准空表：

```bash
--sensor-template existing_sensor_mapping.xlsx
--backend-track-template existing_backend_track_mapping.xlsx
```

执行以上命令后会项目中生成以下文件：

```text
tool/api_mapping/
├── app_contract.yaml
├── parameter_template.csv
├── sensor_mapping_template.xlsx
├── backend_track_mapping_template.xlsx
├── parameter_alias.lock.yaml
├── sensor_mapping.lock.yaml
├── backend_track_mapping.lock.yaml
└── init_report.md
```

### 3、修改配置文件

修改`tool/api_mapping/app_contract.yaml` 项目配置文件（以AIListen为例），以下配置主要是输入一些必填参数以及差异化参数


```yaml
app: "ailisten"
appVersion: "1.1.0"

# 同一项目的应用 appKey；神策和后台埋点共用。
# init 后必须由开发者填写，不能为空。
appKey: "YQEMXWSNGXRBCERW"

namingSeed: "R2ysoAF01rXQwUgTAUyjetKm"
template: "tool/api_mapping/parameter_template.csv"
generation:
  dartOutput: "lib/network/networkDefine.g.dart"
  classPrefix: "LA"
  classSuffix: "Interface"
  mappedNameMember: "interfaceName"

sensorMapping:
# 自动生成的神策本地命名前缀，必须能组成合法 Dart 标识符。
  localNamePrefix: "LA"
# 神策常量类的生成文件位置，必须是项目内的 .dart 文件。
  dartOutput: "lib/sensor/sensorDefine.g.dart"
# 元事件对应的常量类名。
  eventClassName: "LASensorEvents"
# 事件属性对应的常量类名。
  eventPropertyClassName: "LASensorEventProperties"
# 用户属性对应的常量类名。
  userPropertyClassName: "LASensorUserProperties"

backendTrackMapping:
# 自动生成的后台埋点本地命名前缀，必须能组成合法 Dart 标识符。
  localNamePrefix: "LA"
# 后台埋点常量类的生成文件位置，必须是项目内的 .dart 文件。
  dartOutput: "lib/track/trackDefine.g.dart"
# 后台埋点事件对应的常量类名。
  eventClassName: "LABackendTrackEvents"
endpoints: 
  - contract: "getAppConfig.yaml"
    mappedName: "/config/fetchNew"
  - contract: "doCommonUserInfo.yaml"
    mappedName: "/user/fetchInfo"
legacySharedAliases: {}
```

YAML 字段说明：

| 字段 | 是否需要手动修改 | 说明 |
| --- | --- | --- |
| `schemaVersion` | 否 | 配置结构版本，当前固定为 `1`。 |
| `app` | 否 | 初始化时由 `--app` 写入的 App 稳定标识，必须与各 lock 文件中的 App 一致。 |
| `appVersion` | 后续新增映射时需要 | 当前映射版本。新增接口参数、神策属性或后台埋点事件前更新，新生成条目会记录该版本。 |
| `appKey` | 是 | 同一 App 的神策和后台埋点共用 key。初始化后为空，必须手动填写，否则 `sync` 和 `check` 会拒绝执行。 |
| `namingSeed` | 否 | 自动生成本地命名的种子。必须与 lock 文件保持一致，不应手动修改或在项目之间复用。 |
| `template` | 通常否 | 接口参数 CSV 模板路径，默认固定为 `tool/api_mapping/parameter_template.csv`。 |
| `generation.dartOutput` | 可选 | 后台接口参数 Dart 文件输出路径，必须是项目内 `.dart` 路径，且不能与另外两个 Dart 输出路径重复。 |
| `generation.classPrefix` | 可选 | 后台接口参数类名前缀。 |
| `generation.classSuffix` | 可选 | 后台接口请求参数类名后缀；响应参数映射类名由该后缀自动派生。 |
| `generation.mappedNameMember` | 可选 | 生成类中保存映射名称的静态成员名。 |
| `sensorMapping.localNamePrefix` | 可选 | 神策本地命名前缀，默认 `s_`；仅影响尚未进入 lock 的新映射。 |
| `sensorMapping.dartOutput` | 可选 | 神策 Dart 常量文件输出路径，必须是项目内 `.dart` 路径。 |
| `sensorMapping.eventClassName` | 可选 | 神策元事件常量类名。 |
| `sensorMapping.eventPropertyClassName` | 可选 | 神策事件属性常量类名。 |
| `sensorMapping.userPropertyClassName` | 可选 | 神策用户属性常量类名。 |
| `backendTrackMapping.localNamePrefix` | 可选 | 后台埋点本地命名前缀，默认 `t_`；与神策前缀独立，仅影响新映射。 |
| `backendTrackMapping.dartOutput` | 可选 | 后台埋点 Dart 常量文件输出路径，必须是项目内 `.dart` 路径。 |
| `backendTrackMapping.eventClassName` | 可选 | 后台埋点事件常量类名。 |
| `endpoints` | 是，按项目接口维护 | 需要生成映射的接口列表；空项目初始化为 `[]`。 |
| `endpoints[].contract` | 是 | 已验证接口契约文件的项目内路径。 |
| `endpoints[].mappedName` | 是 | 该接口在当前 App 中使用的映射后名称。 |
| `legacySharedAliases` | 通常否 | 旧项目迁移时显式审核的共享别名白名单；新项目保持 `{}`。 |

**修改注意**

1、手动填写 `appKey`，也就是同玩后台创建应用的那个key，它是同一 App 神策和后台埋点共用的应用 key；空值时 `sync` 和 `check` 会拒绝执行。

2、其他基本是差异化参数，不同项目可以输入不同的文件路径、文件名称、类名前缀，类型后缀等，以实现不同项目的差异化

3、值得说明的是endpoints中需要填写的是需要接入的后台接口yaml文件（完整列表见[内置接口 contract 对照表](contracts/endpoints/ENDPOINT_CONTRACTS.md)），以及对应的接口映射名称，输入示例如下：
`contract` 是后台接口文件名，具体可以从[内置接口 contract 对照表](contracts/endpoints/ENDPOINT_CONTRACTS.md)获取，如果发现在对照表中找不到后台接口，可以反馈给仓库负责人对后台接口进行同步
`mappedName` 就是项目的接口映射名称，到时候在同玩后台添加接口映射的时候，也需要填写该名称。

内置接口契约使用 schema version 2：`parameters` 保存 Swagger 请求业务模型中递归可达的参数（包括对象或数组内的二级及更深层字段），`response.dartType` 保存响应根类型，`response.parameters` 保存 Swagger 响应模型中递归可达的参数。同名嵌套字段按标准字段名去重，请求和响应参数的 `required` 均固定为 `false`。同步时两类参数会共用同一份 App 参数映射锁，并共同写入 `full_parameter_mapping.csv`。


三个 Dart 输出路径必须是互不相同的项目内 `.dart` 路径。四个跟踪类名和两个前缀均可按项目调整；前缀必须能与自动后缀组合为合法 Dart 标识符。`namingSeed` 和所有 lock 文件应提交且不要手改。

### 4、同步、导入与审核

在 `endpoints` 填好已验证的接口契约后执行：

```bash
dart run api_mapping_cli sync
dart run api_mapping_cli check
```

- `sync` 根据配置、接口 contract、模板和现有 lock 计算结果，并原子写入全部生成物；执行失败时不会只更新其中一部分文件。
- `check` 不修改文件，只检查当前生成物是否与应生成内容一致。提交代码前和 CI 中都建议执行。
- 在非项目根目录执行时，可以显式传入 `--project`：

```bash
dart run api_mapping_cli sync --project /path/to/flutter_project
dart run api_mapping_cli check --project /path/to/flutter_project
```

`sync` 原子生成或更新：

```text
<generation.dartOutput>
<sensorMapping.dartOutput>
<backendTrackMapping.dartOutput>
tool/api_mapping/full_parameter_mapping.csv
tool/api_mapping/full_sensor_mapping.xlsx
tool/api_mapping/full_backend_track_mapping.xlsx
tool/api_mapping/generated_docs.md
tool/api_mapping/generated_sensor_docs.md
tool/api_mapping/generated_backend_track_docs.md
tool/api_mapping/change_report.md
tool/api_mapping/generated_output.lock.yaml
```

建议将配置、锁文件和生成文件一起提交到 Git，不要手工修改生成文件，也不要把 `tool/api_mapping` 加入 Flutter assets。

### 5. 同玩后台导入接口和参数映射表格

以下三个文件需要导入同玩后台：

| 生成文件 | 后台用途 | 注意事项 |
| --- | --- | --- |
| `full_parameter_mapping.csv` | 服务端标准接口个性化配置 | 只包含当前项目 `endpoints` 已接入接口的请求与响应参数，不是后台全部接口的全量参数。新建接口映射时，接口名必须与 `app_contract.yaml` 中的 `mappedName` 一一对应，再选择一键填充参数。 |
| `full_sensor_mapping.xlsx` | 神策打点上报映射关系配置 | 使用配置中的同一 `appKey`，不要手工修改本地命名。 |
| `full_backend_track_mapping.xlsx` | 同玩打点上报映射关系配置 | 使用配置中的同一 `appKey`，不要手工修改事件 ID。 |

旧项目的 `parameter_template.csv` 不需要手动替换；如果映射锁中存在模板尚未包含的新请求或响应字段，`sync` 会自动将这些字段追加到 `full_parameter_mapping.csv`。


## Dart 使用示例

生成成员的标识符和值相同；业务代码不需要保存上报名或事件 ID 的运行时反查表：

```dart
track(LASensorEvents.LAfngtyyjm4gxa);
trackProperty(LASensorEventProperties.LA2szr6pnxfjaa, value);
setUserProperty(YourAppSensorUserProperties.LAbs25qkmtwfpv, value);
trackBackend(LABackendTrackEvents.LAstnzcxjz7ha7);
```

接口参数类继续使用配置的类名前缀/后缀和 `mappedNameMember`：

```dart
final parameters = LAConfigFetchNewDefine(/* generated mapped parameters */);
dio.post(LAConfigFetchNewDefine.apiName, data: parameters.toMappedMap());
```

每个 schema version 2 接口还会生成响应参数映射类。类中的静态常量标识符和值均为映射后的网络字段，可用于读取任意层级响应对象：

```dart
final status = responseJson[LAConfigFetchNewDefineResponse.p_status];
final message = responseJson[LAConfigFetchNewDefineResponse.p_msg];
```

具体类名和常量名以项目配置及实际生成文件为准；标准响应字段名只保留在生成注释和映射文档中。

## 后台契约维护

仓库维护者取得 Swagger v2 JSON 后，可重新生成全部接口契约、接口对照表和内置参数模板：

```bash
dart run tool/sync_swagger_contracts.dart \
  --swagger /path/to/v2-api-docs.json
```

CI 或提交前可使用只读检查确认产物没有漂移：

```bash
dart run tool/sync_swagger_contracts.dart \
  --swagger /path/to/v2-api-docs.json \
  --check
```

## 常见问题与解决方法

### 推送新版本后，业务项目仍然执行旧代码

现象通常是已经把工具修改推送到 `develop`，但业务项目仍出现旧版本的报错或生成结果没有变化。

先确认 `pubspec.yaml` 的 Git 依赖使用 `ref: develop`，然后执行：

```bash
dart pub upgrade api_mapping_cli
dart run api_mapping_cli sync
```

可在业务项目的 `pubspec.lock` 中检查 `api_mapping_cli` 对应的 `resolved-ref` 是否已经变成 `develop` 最新提交。`dart pub get` 会优先遵守现有 lock，通常不能用于刷新分支最新提交。

### `csv.locked_parameter.missing`

该错误来自旧版 CLI：项目中的 `parameter_template.csv` 没有新加入 lock 的请求或响应字段。新版 CLI 已兼容旧模板，会保留模板原有内容，并把缺少的 lock 字段自动追加到 `full_parameter_mapping.csv`。

处理方法：

```bash
dart pub upgrade api_mapping_cli
dart run api_mapping_cli sync
```

不需要删除 lock，也不需要手动替换 `parameter_template.csv`。如果升级后仍然出现该错误，检查 `pubspec.lock` 中的 `resolved-ref`，确认业务项目确实使用了包含修复的新提交。

### `app.app_key.empty` 或 `app.key.missing`

打开 `tool/api_mapping/app_contract.yaml`，将同玩后台为当前应用创建的 key 填入 `appKey`：

```yaml
appKey: "实际应用 appKey"
```

神策映射和后台埋点映射共用这个值，不能为空，也不要填写其他应用的 key。

### 找不到接口 contract，或者新增后台接口没有生成

先在[内置接口 contract 对照表](contracts/endpoints/ENDPOINT_CONTRACTS.md)中按接口路径或 operation ID 查找对应 YAML 文件，然后将它加入 `app_contract.yaml` 的 `endpoints`：

```yaml
endpoints:
  - contract: "exampleUsingPOST.yaml"
    mappedName: "/your/mapped/path"
```

如果对照表中不存在该后台接口，需要先由工具仓库维护者重新拉取 Swagger 并发布新版本，再在业务项目执行 `dart pub upgrade api_mapping_cli`。不要在业务项目中自行创建未经验证的 contract。

### `contract.parameter.required.must_be_false`

接口 contract 中请求和响应参数的 `required` 必须统一为 `false`。请使用仓库同步脚本从 Swagger 重新生成 contract，不要手工将字段改成 `true`。

### `mapping_contract.missing`、`mapping_contract.unverified` 或 `mapping_contract.parameter.unverified`

这些错误表示 `endpoints[].contract` 不存在、contract 没有通过验证，或存在不允许参与映射的参数。检查文件名是否与内置对照表完全一致，并升级到包含最新 contract 的工具版本。不要通过删除 lock 条目绕过校验。

### `app.endpoint.mapped_name.duplicate`

同一项目中两个接口不能配置相同的 `mappedName`。为每个 endpoint 设置唯一的映射接口名，并确保它与同玩后台创建的接口映射名称一致。

### `mapping_lock.app.mismatch`、`tracking_lock.app.mismatch` 或 `mapping_lock.seed.changed`

配置中的 `app`、`namingSeed` 与 lock 文件不一致，常见原因是复制了其他项目的配置或手工修改了种子。应从当前项目 Git 历史恢复以下文件的匹配版本：

```text
tool/api_mapping/app_contract.yaml
tool/api_mapping/parameter_alias.lock.yaml
tool/api_mapping/sensor_mapping.lock.yaml
tool/api_mapping/backend_track_mapping.lock.yaml
```

不要重新生成种子，也不要用另一个 App 的 lock 覆盖当前项目。

### `mapping_history.mutation` 或 `tracking_history.mutation`

已有字段的本地命名、上报名或事件 ID 被改写。映射历史只能追加，不能修改。请从 Git 恢复 lock 和完整导入表中对应条目的历史值，再重新执行 `sync`。

### `csv.header.standard_name.missing`、`csv.header.mapped_name.missing` 或 `csv.standard_name.duplicate`

`parameter_template.csv` 的标准名列或映射名列表头缺失，或者存在重复标准参数名。恢复初始化生成的表头，合并重复行；不要修改标准参数名的含义。旧模板只是缺少新字段时无需处理，CLI 会自动追加。

### `sensor_workbook.header.invalid` 或 `backend_track_workbook.header.invalid`

恢复标准工作簿表头：

- 神策表必须包含“应用appkey、数据类型、本地命名、上报命名”。
- 后台埋点表必须包含“应用appkey、事件id-本地命名、事件id-上报命名”。

不要改变列名、合并表头单元格或删除必需列。若模板损坏，可从项目 Git 历史恢复初始化时生成的模板。

### `tracking.app_key.mismatch`

导入的神策或后台埋点模板中含有与 `app_contract.yaml` 不同的 appKey。确认表格属于当前 App，并统一为当前项目的 `appKey`；不要混用其他 App 的映射表。

### `app.tracking.dart_output.duplicate`

API、神策和后台埋点的三个 Dart 输出路径必须互不相同，并且都位于业务项目内、以 `.dart` 结尾。分别修改：

```yaml
generation:
  dartOutput: "lib/network/network_define.g.dart"
sensorMapping:
  dartOutput: "lib/sensor/sensor_define.g.dart"
backendTrackMapping:
  dartOutput: "lib/track/track_define.g.dart"
```

### `generated_output_lock.target.unmanaged`

配置修改后，工具准备清理旧输出路径，但该文件不在 `generated_output.lock.yaml` 的管理记录中。工具不会自动删除可能属于业务代码的文件。请先确认文件归属：业务文件应移动到其他路径；工具生成文件则从 Git 恢复正确的输出 lock 后再同步。

### `check` 提示 `API mapping drift detected`

说明配置、contract、模板或 lock 已改变，但生成物尚未更新，或生成文件被手工修改。执行：

```bash
dart run api_mapping_cli sync
dart run api_mapping_cli check
```

如果第二条命令仍失败，检查 Git diff 中是否有人手工编辑生成文件，并使用 `--verbose` 获取内部异常堆栈：

```bash
dart run api_mapping_cli check --verbose
```

### 初始化时提示 `init.config.exists`

当前项目已经初始化过，CLI 会拒绝覆盖已有配置和映射历史。正常情况下直接修改已有 `app_contract.yaml` 并执行 `sync`。只有确定要创建全新 App 映射、且已备份旧配置与 lock 时，才应另行处理旧目录；不要为了重新初始化直接删除 lock。

## 项目提交建议

建议将以下内容一起提交 Git：

- `tool/api_mapping/app_contract.yaml`、三个模板和三个 lock 文件。
- 三个 Dart 生成文件、三个后台导入表、生成文档、变更报告及 `generated_output.lock.yaml`。
- 业务项目升级工具后发生变化的 `pubspec.lock`。

不要手工修改生成文件，不要删除或重建已有 lock，也不要把 `tool/api_mapping` 加入 Flutter assets。提交前建议依次执行：

```bash
dart run api_mapping_cli sync
dart run api_mapping_cli check
dart analyze
```
