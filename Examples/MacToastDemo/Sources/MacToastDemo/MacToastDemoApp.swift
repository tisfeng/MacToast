//
//  MacToastDemoApp.swift
//  MacToastDemo
//

import AppKit
import MacToast
import SwiftUI

@main
struct MacToastDemoApp: App {
    var body: some Scene {
        WindowGroup("MacToast Demo") {
            DemoContentView()
                .frame(minWidth: 600, minHeight: 600)
        }
        .defaultSize(width: 660, height: 630)
    }
}

private enum DemoPlacement: String, CaseIterable, Identifiable {
    case topLeft = "Top Left"
    case top = "Top"
    case topRight = "Top Right"
    case left = "Left"
    case center = "Center"
    case right = "Right"
    case bottomLeft = "Bottom Left"
    case bottom = "Bottom"
    case bottomRight = "Bottom Right"

    var id: String { rawValue }

    var placement: ToastPlacement {
        switch self {
        case .topLeft: .topLeft
        case .top: .top
        case .topRight: .topRight
        case .left: .left
        case .center: .center
        case .right: .right
        case .bottomLeft: .bottomLeft
        case .bottom: .bottom
        case .bottomRight: .bottomRight
        }
    }
}

private enum DemoWidthMode: String, CaseIterable, Identifiable {
    case standard = "420pt"
    case narrow = "240pt"
    case unlimited = "Auto"

    var id: String { rawValue }

    var maxWidth: CGFloat? {
        switch self {
        case .standard: 420
        case .narrow: 240
        case .unlimited: nil
        }
    }
}

private enum DemoWindowLevel: String, CaseIterable, Identifiable {
    case normal = "Normal"
    case floating = "Floating"
    case modalPanel = "Modal Panel"
    case popUpMenu = "Pop Up Menu"

    var id: String { rawValue }

    var windowLevel: NSWindow.Level {
        switch self {
        case .normal: .normal
        case .floating: .floating
        case .modalPanel: .modalPanel
        case .popUpMenu: .popUpMenu
        }
    }

    var label: String {
        "\(rawValue) (\(windowLevel.rawValue))"
    }
}

private struct DemoContentView: View {
    @State private var selectedPlacement: DemoPlacement = .top
    @State private var selectedWindowLevel: DemoWindowLevel = .popUpMenu
    @State private var hasShadow = true
    @State private var widthMode: DemoWidthMode = .standard
    @State private var note = "Type here while a delayed toast triggers to verify non-activating focus..."
    @State private var remainingSeconds: Int?
    @State private var delayedTask: Task<(), Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerSection

            HStack(alignment: .top, spacing: 14) {
                placementCard
                    .frame(width: 244)

                actionsCard
                    .frame(maxWidth: .infinity)
            }

            scratchpadCard
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .onDisappear {
            delayedTask?.cancel()
            delayedTask = nil
            remainingSeconds = nil
        }
    }

    private var headerSection: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.accentColor.opacity(0.14))
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text("MacToast")
                    .font(.title3.weight(.semibold))
                Text("Non-activating floating banners & HUDs")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                Toast.dismissAll()
            } label: {
                Label("Dismiss", systemImage: "xmark.circle")
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
        }
    }

    private var placementCard: some View {
        DemoCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Placement")
                        .font(.headline)

                    Spacer(minLength: 4)

                    Text(selectedPlacement.rawValue)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.accentColor.opacity(0.12))
                        )
                        .fixedSize()
                }

                ScreenPlacementGrid(selection: selectedPlacement) { chosen in
                    selectedPlacement = chosen
                    Toast.show(chosen.rawValue, kind: .info, options: options(for: chosen.placement))
                }

                Picker("Placement", selection: $selectedPlacement) {
                    ForEach(DemoPlacement.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var bannerOptions: ToastOptions {
        options(for: selectedPlacement.placement)
    }

    private func options(for placement: ToastPlacement) -> ToastOptions {
        ToastOptions(
            placement: placement,
            maxWidth: widthMode.maxWidth,
            windowLevel: selectedWindowLevel.windowLevel,
            hasShadow: hasShadow
        )
    }

    private var actionsCard: some View {
        DemoCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 8) {
                    Text("Banners")
                        .font(.headline)

                    Spacer(minLength: 8)

                    Picker("Max Width", selection: $widthMode) {
                        ForEach(DemoWidthMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .frame(width: 170)
                    .help("Banner maxWidth: 420pt default, 240pt narrow wrap, or Auto (nil)")
                }

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8),
                    ],
                    spacing: 8
                ) {
                    BannerStyleButton(
                        title: "Info",
                        subtitle: "Toggle notice",
                        symbol: "info.circle.fill",
                        tint: .blue
                    ) {
                        Toast.show("Auto Select Text: ON", kind: .info, options: bannerOptions)
                    }

                    BannerStyleButton(
                        title: "Success",
                        subtitle: "Clipboard action",
                        symbol: "checkmark.circle.fill",
                        tint: .green
                    ) {
                        Toast.show("Saved to clipboard", kind: .success, options: bannerOptions)
                    }

                    BannerStyleButton(
                        title: "Warning",
                        subtitle: "2-line OCR empty",
                        symbol: "exclamationmark.triangle.fill",
                        tint: .orange
                    ) {
                        Toast.show(
                            "OCR result is empty.\nPlease manually select a language and try again.",
                            kind: .warning,
                            options: bannerOptions
                        )
                    }

                    BannerStyleButton(
                        title: "Error",
                        subtitle: "Timeout alert",
                        symbol: "xmark.circle.fill",
                        tint: .red
                    ) {
                        Toast.show("Network request timed out.", kind: .error, options: bannerOptions)
                    }
                }

                Divider()

                HStack(spacing: 8) {
                    Text("Window Level")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Picker("Window Level", selection: $selectedWindowLevel) {
                        ForEach(DemoWindowLevel.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                    .help("Target NSWindow.Level (defaults to .popUpMenu)")
                }

                HStack(spacing: 8) {
                    Text("Panel Shadow")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Toggle("Panel Shadow", isOn: $hasShadow)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .help("Show system drop shadow around banners and regular HUDs (defaults to true)")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("HUD & Focus Test")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        Button {
                            Toast.show(
                                options: ToastOptions(
                                    placement: .cursor,
                                    duration: .seconds(1),
                                    windowLevel: selectedWindowLevel.windowLevel,
                                    hasShadow: hasShadow
                                )
                            ) {
                                ToastIconHUDView(systemImage: "checkmark", tint: .green)
                            }
                        } label: {
                            Label("Regular HUD", systemImage: "cursorarrow.click.2")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                        .help("40×40 pt regular icon HUD near cursor")

                        Button {
                            Toast.show(
                                options: ToastOptions(
                                    placement: .cursor,
                                    duration: .seconds(1),
                                    windowLevel: selectedWindowLevel.windowLevel,
                                    hasShadow: false
                                )
                            ) {
                                ToastIconHUDView(systemImage: "checkmark", tint: .green, size: .compact)
                            }
                        } label: {
                            Label("Compact HUD", systemImage: "checkmark.square")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                        .help("26×26 pt compact icon HUD near cursor with hasShadow: false")
                    }

                    Button {
                        triggerDelayedToast()
                    } label: {
                        Label(
                            remainingSeconds.map { "Firing in \($0)s…" } ?? "Delayed (3s)",
                            systemImage: "timer"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                }
            }
        }
    }

    private var scratchpadCard: some View {
        DemoCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Focus Verification")
                        .font(.headline)
                    Spacer()
                    Text("Type while Delayed (3s) triggers to confirm focus stays intact")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                TextEditor(text: $note)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(minHeight: 96, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
                    )
            }
        }
    }

    private func triggerDelayedToast() {
        delayedTask?.cancel()
        let options = bannerOptions
        delayedTask = Task { @MainActor in
            for secondsLeft in stride(from: 3, through: 1, by: -1) {
                remainingSeconds = secondsLeft
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else {
                    return
                }
            }
            remainingSeconds = nil
            Toast.show(
                "Triggered while another app or text field is focused.",
                kind: .info,
                options: options
            )
        }
    }
}

private struct DemoCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
    }
}

private struct BannerStyleButton: View {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isHovered ? Color.primary.opacity(0.06) : Color.primary.opacity(0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.primary.opacity(isHovered ? 0.14 : 0.07), lineWidth: 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

private struct ScreenPlacementGrid: View {
    let selection: DemoPlacement
    let onSelect: (DemoPlacement) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        VStack(spacing: 0) {
            // Subtle macOS menu bar indicator
            HStack(spacing: 4) {
                Circle().fill(Color.primary.opacity(0.22)).frame(width: 4, height: 4)
                Capsule().fill(Color.primary.opacity(0.16)).frame(width: 24, height: 3)
                Spacer()
                Capsule().fill(Color.primary.opacity(0.16)).frame(width: 14, height: 3)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.04))

            Divider()
                .opacity(0.5)

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(DemoPlacement.allCases) { item in
                    let isSelected = item == selection
                    Button {
                        onSelect(item)
                    } label: {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.07))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                                        lineWidth: 0.75
                                    )
                            )
                            .overlay {
                                Circle()
                                    .fill(isSelected ? Color.white : Color.secondary.opacity(0.45))
                                    .frame(width: 5, height: 5)
                            }
                            .frame(height: 28)
                            .help(item.rawValue)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)

            // Subtle macOS Dock indicator
            Capsule(style: .continuous)
                .fill(Color.primary.opacity(0.15))
                .frame(width: 54, height: 4)
                .padding(.bottom, 6)
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor).opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
