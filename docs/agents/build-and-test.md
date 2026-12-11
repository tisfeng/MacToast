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

- **测试框架与定位**：沿用 Swift Testing（`@Suite`、`@Test`、`@testable import MacToast`），按行为或模块组织测试。核心回归优先覆盖屏幕解析、9 宫格及边界布局钳制、生命周期与重入防护、`ContinuousClock` 截止时间、`deinit` 清理及视图尺寸测量。
- **测试服从生产设计**：不为了保留旧测试而在生产代码中维持冗余抽象；避免仅测常量或琐碎 getter 的凑数测试。
- **内部注入边界**：允许复用 [`Toast.swift`](../../Sources/MacToast/Toast.swift) 既有的实例级内部注入（`ToastClock`、`ToastScreenResolving`、`ToastPresenting`、`NotificationCenter`），测试替身留在 `MacToastTests` 内；新增注入须对应明确的系统边界和真实回归，保持 `internal` 可见性。严禁新增测试专用公开 API、全局开关、运行时方法替换或私有反射。
- **临时测试清理**：确需临时测试核对局部边界时，无论通过、失败还是中止，验证结束即彻底删除，交付前确认源码与测试目录零残留。

<a id="界面验证与截图"></a>

## 界面验证与截图

- 涉及用户可见界面、窗口层级、焦点保持、点击穿透、多屏适配或 Reduce Motion 改动时，运行本次构建的 [`MacToastDemo`](../../Examples/MacToastDemo/Sources/MacToastDemo/MacToastDemoApp.swift) 实测对应交互路径。
- 截图保存于仓库外目录（不提交进仓库），并在交付时注明实测环境、场景、输入与结果，同时明确区分本次实测、单测与未验证缺口（例如单屏机器无法实测外接屏热插拔）。
- 仅退出本任务启动的 Demo 测试实例，不干扰用户正在使用的其它调试会话。
