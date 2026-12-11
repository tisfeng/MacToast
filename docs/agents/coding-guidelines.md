# 编码规范

核心构建与测试门禁见 [`build-and-test.md`](build-and-test.md)；本文件约束代码设计、平台边界与公开 API 契约。

## 代码质量

- **极简优雅**：保持代码结构与 Demo UI 简洁克制，优先复用清晰抽象，不堆砌非必要的中间协调层、防御性分支或重复逻辑。
- **改动范围与复杂度**：仅针对明确需求或有现实触发依据的边界编写防护代码，不擅自扩大范围；确需引入复杂防护时先评估触发条件、维护成本与替代方案。
- **职责与状态**：解析、几何计算、生命周期调度、原生面板控制与 SwiftUI 展示清晰分离；避免顶层可变全局状态，优先使用受控的 `@MainActor` 状态与 `async/await`。
- **注释**：为公开 API 及非显而易见的约束、并发或生命周期原因补充简洁英文注释（不注释明显 accessor 或薄 wrapper），保留现有文件头。

## 模块职责与平台边界

- **模块分工**：
  - `Toast`：生命周期状态机、呈现代次防重入、回调交付、去重合并（coalescing）、`ContinuousClock` 截止时间、`deinit` 清理与屏幕参数变更响应。
  - `ScreenResolver`：目标屏幕解析（显式屏幕 → 半开命中 → 闭区间边缘 → 最近屏幕）与配置变更重定位。
  - `ToastLayoutCalculator`：9 宫格与锚点纯几何计算、尺寸上限与 `visibleFrame` 完整包含约束。
  - `ToastPanelController`：非激活浮动 `NSPanel` 渲染、`NSHostingController` 尺寸测量与分方向过渡动画。
  - `ToastBannerView` / `ToastIconHUDView`：内置 SwiftUI 语义横幅与紧凑图标 HUD。
- **平台与并发硬约束**：维持 macOS 13.0+、Swift 6.0 严格并发（`@MainActor`，不依赖 Swift 6.2 独占的 `isolated deinit`）、零第三方依赖与纯 Swift 实现（不引入 `@objc` 符号，由宿主 App 自行封装桥接层）。
- **窗口与交互契约**：保留 `.borderless` + `.nonactivatingPanel`、`canBecomeKey = false`、`canBecomeMain = false`、`ignoresMouseEvents = true` 与 `orderFrontRegardless()`；锚点采用有限的 AppKit 全局左下角坐标，布局严格限制在 `visibleFrame` 内。
- **无障碍边界**：保持对系统减弱动态效果偏好（`NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`）的遵循；**不在库内主动实现 VoiceOver 播报或无障碍标签逻辑**。

## Swift 组织与实践

- 每个 Swift 文件聚焦一个主要类型（紧密耦合的辅助类型或直接支持它的 `extension` 可同文件维护）；同一 `protocol` 的实现集中放置并使用 `// MARK: - <ProtocolName>` 标记。
- 常量使用最小作用域（优先局部或类型内 `static let`），不为一两个值新建顶层常量类型。
- 仅在有明确类型级共享契约（如 `Toast.shared` 与静态便捷入口）时使用 `static`。

## 公开 API、文档与文案

- 将 `Toast` 的静态与实例入口、`ToastOptions`、`ToastPlacement`、`ToastKind`、`ToastHandle`、`ToastDismissReason` 及其默认值、时长限幅（`[0.5s, 30s]`）、合并与关闭语义视为调用方契约；变更前评估兼容性，获准的破坏性改动须附迁移说明。
- 公开 API 或用户可见行为有变时，同步更新 [`README.md`](../../README.md)、[`README.zh-CN.md`](../../README.zh-CN.md)、[`MacToast.md`](../../Sources/MacToast/MacToast.docc/MacToast.md) 与 [`MacToastDemoApp.swift`](../../Examples/MacToastDemo/Sources/MacToastDemo/MacToastDemoApp.swift)。
- Toast 提示文案由宿主应用提供并负责本地化，库内不引入 `Localizable.xcstrings` 或内置语言资源。
