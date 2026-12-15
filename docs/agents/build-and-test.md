# 构建与测试

<a id="测试与验证原则"></a>

## 构建入口与工程边界

- [`Package.swift`](../../Package.swift) 是 `MacToast` 库目标与 `MacToastTests` 测试目标的唯一数据源，增删或移动 `Sources/MacToast/`、`Tests/MacToastTests/` 下的文件由 SwiftPM 自动管理。
- [`MacToast.xcodeproj`](../../MacToast.xcodeproj/project.pbxproj) 仅维护原生 macOS 应用 `MacToastDemo`，通过本地包引用消费根目录 `MacToast`；只有增删或移动 `Examples/MacToastDemo/` 源码时才需同步 `project.pbxproj`。
- `MacToastDemo` 保持默认本地 ad-hoc 签名（`CODE_SIGN_IDENTITY = "-"`），禁止向 `project.pbxproj` 提交个人 `DEVELOPMENT_TEAM`。

## 交付验证与门禁

### 必跑交付命令

与 [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml) 对齐的四项验证命令（在仓库根目录执行）：

```sh
swift build -Xswiftc -warnings-as-errors
swift test -Xswiftc -warnings-as-errors
swift build -c release
xcodebuild -project MacToast.xcodeproj -scheme MacToastDemo \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

### 风险匹配验证矩阵

| 变更范围 | 必跑验证 | 何时验证 Demo UI |
| --- | --- | --- |
| 库源码、测试 | `swift build -Xswiftc -warnings-as-errors` + 完整 `swift test -Xswiftc -warnings-as-errors`（排查期间可用 `--filter <SuiteOrTest>`） | 影响显示、定位、动画、焦点或屏幕适配时 |
| 公开 API | 上述全套库构建与单测 + `MacToastDemo` 构建 | 涉及用法或视觉行为变更时 |
| Demo 应用 | `xcodebuild ... -scheme MacToastDemo ... build` + 涉及库构建时跑 `swift test` | 每次 Demo 界面或交互改动均须启动核对 |
| `Package.swift`、工程配置、CI | 上述全部 4 项命令（含 `swift build -c release`） | 影响 Demo 启动或展示时 |
| 仅修改文档 | 免除构建与单测；检查相对链接、锚点及与公开 API 的示例一致性 | 无需 |

## 测试约定

- **测试框架与定位**：沿用 Swift Testing（`@Suite`、`@Test`、`@testable import MacToast`），按行为或模块组织，优先通过真实入口（含 `ToastPanelController` 与真实 `NSPanel`）验证核心契约。
- **测试服从生产设计**：测试是次要且应谨慎精简的；绝不为了保留旧测试而在生产代码中维持冗余抽象、协调层或过渡封装；重构精简生产设计时同步精简、改写或删除不再适用的旧测试。
- **长期测试准入与精简**：仅针对核心状态机、屏幕解析、边界布局钳制、并发/重入防护、截止时间与高风险回归（如面板复用状态恢复）新增或扩充长期用例（同时约束新建测试文件与向已有 `@Suite` 塞用例）。同类面板或配置项优先合并到既有生命周期用例中一并断言，避免按属性逐一复制整套模板测试；简单透传、默认参数胶水、UI 局部样式及仅测常量/琐碎 getter 的低价值测试一律不长期入库。
- **内部注入与测试替身边界**：仅允许复用 [`Toast.swift`](../../Sources/MacToast/Toast.swift) 既有的轻量内部注入（`ToastClock`、`ToastScreenResolving`、`ToastPresenting`、`NotificationCenter`），测试替身留在 `MacToastTests` 内。禁止为测试在生产代码中新增专用公开 API、测试 hook/分支或放宽访问权限，也禁止在单测中引入重型 mock/fake 基础设施、运行时方法替换或私有反射；新增内部注入须对应明确的系统边界与真实回归。
- **一次性临时测试与强制清理**：简单改动或 UI 边界确需自动核对时，优先使用一次性临时测试（仓库外验证，或接入测试目录时命名为 `*TempTests.swift` / `*TemporaryTests.swift` 或标注 `// TEMPORARY TEST`）；**无论通过、失败还是中止，验证结束即彻底删除**，交付前确认源码与测试目录零残留。

<a id="界面验证与截图"></a>

## 界面验证与截图

- 涉及用户可见界面、窗口层级、焦点保持、点击穿透、多屏适配或 Reduce Motion 改动时，运行本次构建的 [`MacToastDemo`](../../Examples/MacToastDemo/Sources/MacToastDemo/MacToastDemoApp.swift) 实测对应交互路径。
- 截图保存于仓库外目录（不提交进仓库），并在交付时注明实测环境、场景、输入与结果，同时明确区分本次实测、单测与未验证缺口（例如单屏机器无法实测外接屏热插拔）。
- 仅退出本任务启动的 Demo 测试实例，不干扰用户正在使用的其它调试会话。
