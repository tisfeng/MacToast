## 2026-12-11 | 任务：修复 ToastPanel 约束更新死循环崩溃

**Links:** None

### 执行上下文

- **Agent Name:** `Antigravity`
- **Model:** `Gemini 4`
- **Environment:** `macOS 27.2.1 (26B131) / Xcode 27.2 (27B52)`

### 用户请求

MacToastDemo 在展示/替换 Toast 时发生卡死并抛出 `NSGenericException`（`The window has been marked as needing another Update Constraints in Window pass`），需要定位根因、修复并验证。

### 变更

- 在 [`ToastPanelController.swift`](../../../Sources/MacToast/ToastPanelController.swift) 中不再把 `NSHostingController` 赋给 `panel.contentViewController`，改为在 `ToastPanel` 永久持有的普通 `NSView` 容器（`containerView`）内以自动伸缩子视图挂载 `hostingController.view`。
- 在同屏替换路径中先设置最终 `targetFrame` 再挂载并仅对 `alphaValue` 做淡入动画，消除宽高动画插值对 SwiftUI 视图树造成的尺寸震荡。
- 在 [`ToastTests.swift`](../../../Tests/MacToastTests/ToastTests.swift) 新增真实 `ToastPanelController` 快速跨尺寸替换回归测试，并刷新主 `RunLoop`。

### 设计意图

即使已设置 `hostingController.sizingOptions = []`，把 `NSHostingView` 作为 `NSPanel.contentViewController` 根视图仍会让 SwiftUI 在窗口显示周期内通过 `windowDidLayout -> updateAnimatedWindowSize -> _setFrameCommon` 与 `updateConstraints -> updateWindowContentSizeExtremaIfNecessary -> updateSize -> setNeedsUpdateConstraints:` 回写窗口尺寸；配合同屏替换时的宽高渐变动画，触发无限布局循环直到 AppKit 抛出异常。通过普通 `NSView` 隔离根视图并取消同屏替换时的宽高插值，同时保留 `sizeThatFits(in:)` 测量、非激活点击穿透特性以及入场/退场位移动画。

### 验证

- `swift build -Xswiftc -warnings-as-errors`：通过（0 警告）。
- `swift test -Xswiftc -warnings-as-errors`：4 个测试套件共 26 项测试全部通过。
- `swift build -c release`：通过。
- `xcodebuild -project MacToast.xcodeproj -scheme MacToastDemo -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build`：`BUILD SUCCEEDED`。
- 独立 AppKit 冒烟程序实测（`ReduceMotion: false`，连续 14 次快速切换 HUD / 两行 Warning / 短横幅及 `dismissAll` 重显）：运行正常完成，系统日志零 `Update Constraints` / `updateAnimatedWindowSize` / `NSGenericException` 记录。

### 受影响文件

- `Sources/MacToast/ToastPanelController.swift`
- `Tests/MacToastTests/ToastTests.swift`
- `docs/histories/2026-12/2026-12-11-fix-panel-layout-loop-crash.md`

### 后续事项

- None
