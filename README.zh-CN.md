<div align="center">

# MacToast

轻量、零依赖的 macOS 悬浮提示（Toast / HUD）组件，不抢占应用焦点。

[![macOS](https://img.shields.io/badge/macOS-13%2B-blue?style=flat-square)](https://developer.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange?style=flat-square)](https://swift.org)
[![SPM](https://img.shields.io/badge/SPM-compatible-brightgreen?style=flat-square)](https://swift.org/package-manager/)
[![License](https://img.shields.io/badge/License-MIT-lightgrey?style=flat-square)](LICENSE)

[English](README.md) | 简体中文

<br />

<img src="docs/assets/demo.gif" width="760" alt="MacToast Demo" />

</div>

## 特性

- **不打扰当前操作**：弹出时不抢焦点，鼠标点击直接穿透。
- **无需可见窗口**：适用于菜单栏应用、全局快捷键与后台任务。
- **灵活定位**：支持屏幕九宫格、鼠标附近与自定义位置，自动避开菜单栏、Dock 与刘海。
- **开箱即用 & 可定制**：内置 4 种语义横幅与紧凑图标 HUD，也支持任意 SwiftUI 视图。

## 安装

系统要求：macOS 13+ · Swift 6.0+ · Xcode 16+。

在 `Package.swift` 中添加依赖：

```swift
dependencies: [
    .package(url: "https://github.com/tisfeng/MacToast.git", from: "0.3.0"),
]
```

也可以在 Xcode 中通过 **File → Add Package Dependencies…** 输入仓库地址直接添加。

## 使用方式

### 基础提示与样式

```swift
import MacToast

Toast.show("正在同步...")
Toast.show("已复制到剪贴板", kind: .success)
Toast.show("存储空间即将不足", kind: .warning)
Toast.show("网络连接失败", kind: .error)
```

请在 `@MainActor` 上调用。默认显示在屏幕顶部、自动关闭，新提示会替换当前正在展示的提示。

### 位置与时长

```swift
Toast.show("导出完成", kind: .success, at: .topRight, duration: .seconds(3))
```

可用位置：`.topLeft`、`.top`、`.topRight`、`.left`、`.center`、`.right`、`.bottomLeft`、`.bottom`、`.bottomRight`、`.cursor`、`.near(point:)`。

### 图标 HUD 与自定义视图

```swift
// 鼠标附近显示紧凑图标 HUD
Toast.show(at: .cursor, duration: .seconds(1)) {
    ToastIconHUDView(systemImage: "checkmark")
}

// 任意自定义 SwiftUI 视图
Toast.show(at: .bottom, duration: .seconds(2)) {
    Label("AirPods 已连接", systemImage: "airpodspro")
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
}
```

### 宽度与行数控制

```swift
Toast.show(
    "这是一条限制最大宽度和最大行数的较长提示文本。",
    kind: .info,
    options: ToastOptions(maxWidth: 360, lineLimit: 2)
)

// 不限制固定宽度（按内容宽度自适应），严格单行省略
Toast.show("单行状态提示", options: ToastOptions(maxWidth: nil, lineLimit: 1))
```

### 手动关闭

```swift
let handle = Toast.show("正在处理...", at: .bottom, duration: .seconds(10))

Toast.dismiss(handle) // 或 Toast.dismissAll()
```

如需多屏指定、重复提示合并（`coalesceKey`）、独立 `Toast()` 实例与运行时行为详情，请参阅 [进阶文档](Sources/MacToast/MacToast.docc/MacToast.md)。

## 示例与文档

- 打开 `MacToast.xcodeproj`，选择 `MacToastDemo` scheme 并按 `⌘R` 即可体验交互示例。
- 查看 [Sources/MacToast/MacToast.docc/MacToast.md](Sources/MacToast/MacToast.docc/MacToast.md) 获取高级配置、运行时契约与 Objective-C 桥接说明。

## 许可证

基于 MIT 许可证开源，详见 [LICENSE](LICENSE)。
