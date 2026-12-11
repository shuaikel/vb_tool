# XWTool 项目约定

## 项目打包智能体

- 本项目专用智能体为 `打包`，定义文件：`.codex/agents/打包.toml`。仅对 XWTool 项目会话生效，不注册为全局角色。
- 用户要求实际打包、生成 Release 分发版或更新 App/ZIP 时，主会话将打包任务交给 `打包`，由它按下述流程执行并返回可下载的产物与验证证据。
- 仅创建、查询或验证智能体时不启动打包。该角色独立于可选四角色工作流，不自动调用 Product、Design、Developer、Tester。
- 当前会话若尚未刷新角色目录，可用原生通用子智能体加载该定义承担相同打包职责；如需原生角色名选择器更新，重新加载本项目会话。不要因此修改全局角色配置或项目信任。

## macOS 打包与分发

用户于 2026-10-13 确认：后续默认沿用本次验证成功的打包方式，除非用户明确要求变更。

- 交付 macOS Release `.app` 和 ZIP，不把 macOS 分发包称为 IPA。
- 自 2026-12-08 起，本项目固定使用 `/Applications/Xcode272.app/Contents/Developer`，每次通过 `DEVELOPER_DIR` 指定，无需重复确认，不更改全局 `xcode-select`。该路径不可用时停止并说明，不静默改用其他 Xcode。
- Flutter assemble 在 Xcode272 上若遇到 lipo 参数兼容问题，允许仅在该阶段通过临时 PATH 优先使用 Apple 原版 `/Library/Developer/CommandLineTools/usr/bin/lipo`。临时工具目录只链接该文件；其他编译工具和 SDK 仍来自 Xcode272。不得修改 Flutter SDK、替换系统工具或跳过最终架构核验。
- 从 2026-12-08 的 Build 202612081049 之后开始，仅交付 Apple Silicon (`arm64`)；不支持 Intel Mac，最低 macOS 12.0。对主程序、Flutter 框架及内嵌工具逐个检查：若含其他架构，仅在分发副本按 `arm64` 切片，保留文件权限，再由内向外签名；缺少 `arm64` 则停止。ZIP 解压版及安装版中每个 Mach-O 的 `lipo -archs` 都必须只有 `arm64`。
- 每次打包自动生成 Build Number，格式为北京时间 `yyyyMMddHHmm`（例如 `202611131105`）。通过构建参数覆盖 `FLUTTER_BUILD_NUMBER` 和 `CURRENT_PROJECT_VERSION`，不修改 `pubspec.yaml` 中的营销版本或工作区源码。
- 只使用 `ad-hoc` 临时签名（`codesign --sign - --timestamp=none`），不使用真实 Apple 开发者证书、签名团队或描述文件，不进行 Apple 公证。
- 使用独立构建输出目录，避免覆盖正在运行的 App。保留工作区已有修改，不为打包回退代码或修改原始证书及供应商资源。
- 将 Release App 复制到 `build/distribution/` 下的分发目录再处理签名。检查复制后的所有 Mach-O 文件；包括 Firebase `upload-symbols` 等内嵌工具，必要时仅对分发副本改为 ad-hoc 签名。按内部可执行文件、所在 Framework、主 App 的顺序重签；主 App 使用 `macos/Runner/Release.entitlements`。
- 用 `ditto -c -k --sequesterRsrc --keepParent` 生成 ZIP，保留 App 包结构、符号链接和文件权限。ZIP 名包含应用版本、打包日期、`macos-arm64-adhoc`，同时生成 SHA-256 校验文件。
- ZIP 内附简洁安装说明，说明系统与架构要求、临时签名及未公证状态、首次打开的系统确认步骤。参考 Apple 官方说明：<https://support.apple.com/zh-cn/102445>。不要关闭系统 Gatekeeper 或全局安全设置。
- 验证构建成功、`codesign --verify --deep --strict` 通过、签名显示 `Signature=adhoc` 且无真实签名 Authority。解压最终 ZIP 后再次验证签名完整性，并启动分发版确认首页及新增入口可见。
- ZIP 与分发副本验收通过后，将最新版安装到 `/Applications/XWTool.app` 并再次验证版本、Build Number、arm64 单架构和签名。只有新版本安装验证成功后，才将旧 `/Applications/XWTool.app` 及工作区 `build/`、桌面中的其他 XWTool `.app` 副本移动到废纸篓；最终本机只保留 `/Applications/XWTool.app` 这一份可发现 App，不清空废纸篓。
- 用户于 2026-11-20 确认：后续每次打包验收及安装成功后，自动清理旧打包资源。`build/distribution/` 最终仅保留本次已验收的最新 ZIP 和对应 SHA-256 文件；安装说明随 ZIP 内附，不另留解包目录、历史 ZIP、校验文件或验证报告。清理打包专用的 Xcode 派生数据、临时构建/签名/解压验证目录及构建日志；只清理已确认归属本项目打包流程且未被运行中任务使用的资源，不删除源码、依赖、原始资源、证书、用户配置或 `artifacts/` 分析产物。清理前后均验证最新 ZIP 的 SHA-256，报告保留路径及清理结果。构建、ZIP 验收或安装失败时保留上一份有效分发包和本次排错日志，不提前清理，也不以文件修改时间判定最新有效包。
- 分发包不得携带真实 API Key、私钥或用户凭据。验证国内 TTS 页面无需发起收费合成请求；真实收费调用需要用户明确授权。

### 已验证的构建命令

正式分发使用下面显式指定 `ARCHS=arm64` 的命令，不将未限定架构的 Flutter Release 产物直接交付。

打包前在本次独立派生目录创建 `tools/bin/lipo`，使其符号链接指向上述 Apple CLT 原版文件；准备 `tools/assemble.env`，仅当 `TARGET_NAME` 为 `Flutter Assemble` 时，把该 `tools/bin` 的绝对路径加到 PATH 开头。通过 **xcodebuild 构建设置**传入该文件的绝对路径（仅在外层进程设置 PATH 不可靠）。下例中的目录、Build Number 和环境文件路径均需替换为本次实际值：

```sh
DEVELOPER_DIR=/Applications/Xcode272.app/Contents/Developer \
  /usr/bin/xcodebuild \
  -workspace macos/Runner.xcworkspace \
  -scheme Runner -configuration Release \
  -derivedDataPath build/distribution-native-YYYYMMDD-HHMM \
  -destination 'generic/platform=macOS' \
  BASH_ENV="$PWD/build/distribution-native-YYYYMMDD-HHMM/tools/assemble.env" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
  FLUTTER_BUILD_NUMBER=YYYYMMDDHHMM CURRENT_PROJECT_VERSION=YYYYMMDDHHMM \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
  CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  ENABLE_DEBUG_DYLIB=NO COMPILER_INDEX_STORE_ENABLE=NO
```

此流程不需要修改全局 Xcode 选择、Flutter SDK 或系统 `lipo` 工具。
