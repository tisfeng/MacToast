<div align="center">

# MacToast

轻量、零依赖的 macOS 悬浮提示（Toast / HUD）组件，不抢占应用焦点。

[![macOS](https://img.shields.io/badge/macOS-13%2B-blue?style=flat-square)](https://developer.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange?style=flat-square)](https://swift.org)
[![SPM](https://img.shields.io/badge/SPM-compatible-brightgreen?style=flat-square)](https://swift.org/package-manager/)
[![License](https://img.shields.io/badge/License-MIT-lightgrey?style=flat-square)](LICENSE)

简体中文 | [English](README.en.md)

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
    .package(url: "https://github.com/tisfeng/MacToast.git", from: "0.4.0"),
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
// 鼠标附近显示默认图标 HUD（40×40 pt）
Toast.show(at: .cursor, duration: .seconds(1)) {
    ToastIconHUDView(systemImage: "checkmark")
}

// 轻量无阴影紧凑 HUD（26×26 pt）
Toast.show(
    options: ToastOptions(placement: .cursor, duration: .seconds(1), hasShadow: false)
) {
    ToastIconHUDView(systemImage: "checkmark", size: .compact)
}

// 任意自定义 SwiftUI 视图
Toast.show(at: .bottom, duration: .seconds(2)) {
    Label("AirPods 已连接", systemImage: "airpodspro")
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
}
```

`ToastIconHUDView` 支持 `.regular`（默认 `40×40 pt`）与 `.compact`（`26×26 pt`）两种尺寸档位。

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

### 窗口层级

```swift
// 默认使用 .popUpMenu，可悬浮于常规浮动窗口与模态面板之上
Toast.show("已保存")

// 自定义窗口层级（如仅需使用 .floating）
Toast.show(
    "低层级提示",
    options: ToastOptions(windowLevel: .floating)
)
```

默认 `windowLevel` 为 `.popUpMenu`，不会改变非激活与鼠标点击穿透行为。触发合并（`coalesceKey`）时将保留原视图与句柄，并同步更新为最新请求的窗口层级；使用较低层级时可能被更高层级的窗口遮挡。

### 面板阴影

```swift
// 默认开启系统窗口阴影（hasShadow: true）
Toast.show("已保存")

// 关闭系统阴影（适合紧凑 HUD 或极简悬浮提示）
Toast.show(
    options: ToastOptions(placement: .cursor, duration: .seconds(1), hasShadow: false)
) {
    ToastIconHUDView(systemImage: "checkmark", size: .compact)
}
```

`hasShadow` 默认为 `true`。复用面板或触发合并（`coalesceKey`）时会自动同步并刷新最新请求的阴影状态。

### 手动关闭

```swift
let handle = Toast.show("正在处理...", at: .bottom, duration: .seconds(10))

Toast.dismiss(handle) // 或 Toast.dismissAll()
```

## 示例应用

打开 `MacToast.xcodeproj`，选择 `MacToastDemo` scheme 并按 `⌘R` 即可体验交互示例。

## 许可证

基于 MIT 许可证开源，详见 [LICENSE](LICENSE)。
