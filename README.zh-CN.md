<div align="center">

# MacToast

面向 macOS 13+ 的轻量级零依赖 SwiftUI + 非激活 `NSPanel` 悬浮提示（Toast / HUD）组件库。

[![macOS](https://img.shields.io/badge/macOS-13%2B-blue?style=flat-square)](https://developer.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange?style=flat-square)](https://swift.org)
[![SPM](https://img.shields.io/badge/SPM-compatible-brightgreen?style=flat-square)](https://swift.org/package-manager/)
[![License](https://img.shields.io/badge/License-MIT-lightgrey?style=flat-square)](LICENSE)

[English](README.md) | 简体中文

<br />

<img src="docs/assets/demo.gif" width="760" alt="MacToast Demo" />

</div>

## 特性

- **非激活悬浮面板**：采用 `.borderless` + `.nonactivatingPanel`、`canBecomeKey = false`、`canBecomeMain = false`、`ignoresMouseEvents = true` 与 `orderFrontRegardless()`，前台应用不会丢失焦点，鼠标点击直接穿透。
- **支持全局与无窗口场景**：适用于菜单栏应用、全局快捷键和后台任务，即使宿主应用当前没有可见窗口也能正常弹出。
- **完整的屏幕定位能力**：支持 9 宫格屏幕位置（`.topLeft`、`.top`、`.topRight`、`.left`、`.center`、`.right`、`.bottomLeft`、`.bottom`、`.bottomRight`）以及 `.cursor`、`.near(point:)`，基于 `visibleFrame` 自动避开菜单栏、Dock 与刘海，并在屏幕配置变化时自动重排或收尾。
- **内置样式 + 自定义 `@ViewBuilder`**：提供语义化半透明横幅（`.info`、`.success`、`.warning`、`.error`）与紧凑图标 HUD（`ToastIconHUDView`），也支持任意自定义 SwiftUI 视图。
- **Swift 6 并发安全与减弱动态效果**：严格 `@MainActor` 隔离、基于 `ContinuousClock` 的绝对截止时间、去重合并（Coalescing）、防重入生命周期，并遵循系统 `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` 动画偏好。

## 系统要求

- macOS 13.0+
- Swift 6.0+ / Xcode 16+

## 安装

通过 Swift Package Manager 添加 `MacToast`：

```swift
dependencies: [
    .package(url: "https://github.com/tisfeng/MacToast.git", from: "0.3.0"),
]
```

> **版本提示**：若从 `0.1.0` 升级，请注意破坏性 API 变更（`ToastCenter` 已重命名为 `Toast`，并移除了 `ToastAnnouncement`、`announcement` 与 `accessibilityLabel`）。

## 使用方式

### 便捷指定位置（`at:`）

```swift
import MacToast

Toast.show("已复制到剪贴板", kind: .success)
Toast.show("已复制", kind: .success, at: .topRight)
Toast.show("导出完成", kind: .info, at: .bottomLeft, duration: .seconds(3))
Toast.show("已锁定", at: .center(screen: targetScreen))

Toast.show(at: .cursor, duration: .seconds(1)) {
    ToastIconHUDView(systemImage: "checkmark", tint: .green)
}
```

### 完整配置（`ToastOptions`）

```swift
import MacToast

Toast.show(
    "OCR 识别结果为空。\n请手动选择识别语言后重试。",
    kind: .warning,
    options: ToastOptions(
        placement: .topRight(screen: targetScreen),
        duration: .seconds(4),
        coalesceKey: "ocr.empty",
        maxWidth: 360,
        lineLimit: 4
    )
)

// 不限制固定宽度（按内容宽度自适应，仅受屏幕边界兜底）+ 严格单行省略：
Toast.show(
    "这是一条不限制固定宽度、按内容单行自适应展开的状态提示",
    kind: .info,
    options: ToastOptions(maxWidth: nil, lineLimit: 1)
)

Toast.show(
    options: ToastOptions(
        placement: .near(point: anchorPoint, screen: targetScreen),
        duration: .seconds(1)
    )
) {
    ToastIconHUDView(systemImage: "checkmark", tint: .green)
}
```

### 支持的位置枚举（`ToastPlacement`）

| 位置枚举 | 说明 |
|---|---|
| `.topLeft` / `.top` / `.topRight` | 屏幕左上角、顶部居中、右上角（避开菜单栏与刘海） |
| `.left` / `.center` / `.right` | 屏幕左侧居中、正中央、右侧居中 |
| `.bottomLeft` / `.bottom` / `.bottomRight` | 屏幕左下角、底部居中、右下角（避开 Dock） |
| `.cursor` | 紧邻当前鼠标光标位置 |
| `.near(point:screen:)` | 紧邻 AppKit 全局坐标中的指定 `CGPoint` |

所有屏幕区域位置均支持显式传入目标屏幕，例如 `.topRight(screen: targetScreen)`。

### 独立实例与手动关闭

```swift
import MacToast

@MainActor
final class FeatureController {
    private let toast = Toast()

    func run() {
        let handle = toast.show("处理中...", kind: .info, at: .bottomRight, duration: .seconds(10))
        // 需要提前关闭时：
        toast.dismiss(handle)
    }
}
```

### 运行时行为说明

- **宽度与行数控制**：`ToastOptions.maxWidth` 默认 `420pt`（受目标屏幕 `visibleFrame` 与边距兜底）；传 `nil` 可取消固定宽度上限，在屏幕可用宽度预算内按内容自然展开。`ToastOptions.lineLimit`（及 `ToastBannerView(lineLimit:)`）默认 `8` 行；传 `1` 表示严格单行尾部省略，传 `nil` 表示取消行数上限（仍受面板最大高度预算约束）。
- **时长限幅**：实际展示时长自动限制在 `[0.5s, 30s]` 范围内。`duration` 为 `nil` 时，字符串 `Toast.show` 对 `.info`/`.success` 默认 `2s`、对 `.warning`/`.error` 默认 `4s`；自定义视图 `Toast.show` 默认 `2s`。
- **去重合并（`coalesceKey`）**：在首次展示后的 `coalesceWindow` 时间窗内，相同 `coalesceKey`、同一屏幕与相同定位区域（锚点定位还需距离 `<= 4pt`）的重复调用会保留原有视图与句柄，仅顺延自动关闭截止时间。若当前或新展示任一方传入了 `onDismiss` 回调，则跳过合并。
- **无效输入处理**：空字符串/纯空白字符串、包含非有限数值的锚点坐标或无法解析有效屏幕时，会同步触发 `onDismiss?(.dismissed)` 并返回未绑定的 `ToastHandle`，且不会打断当前已展示的 Toast。
- **独立实例生命周期**：自行创建的 `Toast()` 实例在 Toast 展示期间需由调用方持有；若提前释放，`deinit` 会取消待执行定时器并关闭面板，且不再触发 `onDismiss`。

## 使用 Xcode 运行与调试

直接打开仓库根目录下的 `MacToast.xcodeproj`，选择 `MacToastDemo` scheme 并按下 `⌘R`，即可运行原生 macOS 示例应用、查看视图层级并直接在 `Sources/MacToast` 源码中打断点调试。

## Objective-C 互操作

`MacToast` 保持纯 Swift 实现，不暴露 `@objc` 符号以维持 API 简洁。若在 Swift / Objective-C 混编项目中使用，请在宿主 App Target 中编写一层轻量的 `@objc` 适配器，在 `@MainActor` 上转发调用至 `Toast`。

## 许可证

基于 MIT 许可证开源，详见 [LICENSE](LICENSE)。
