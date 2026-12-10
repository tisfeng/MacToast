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
                .frame(minWidth: 420, minHeight: 340)
        }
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

private struct DemoContentView: View {
    @State private var selectedPlacement: DemoPlacement = .top
    @State private var note = "Type here while a delayed toast triggers to verify non-activating focus..."

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("MacToast Demo")
                    .font(.headline)

                Spacer()

                Picker("Placement", selection: $selectedPlacement) {
                    ForEach(DemoPlacement.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 170)
            }

            HStack(spacing: 8) {
                Button("Info") {
                    Toast.show("Auto Select Text: ON", kind: .info, at: selectedPlacement.placement)
                }
                Button("Success") {
                    Toast.show("Saved to clipboard", kind: .success, at: selectedPlacement.placement)
                }
                Button("Empty OCR (2-line)") {
                    Toast.show(
                        "OCR result is empty.\nPlease manually select a language and try again.",
                        kind: .warning,
                        at: selectedPlacement.placement
                    )
                }
                Button("Error") {
                    Toast.show("Network request timed out.", kind: .error, at: selectedPlacement.placement)
                }
            }

            HStack(spacing: 8) {
                Button("Cursor ✓ HUD") {
                    Toast.show(at: .cursor, duration: .seconds(1)) {
                        ToastIconHUDView(systemImage: "checkmark", tint: .green)
                    }
                }

                Button("Delayed Banner (3s)") {
                    let placement = selectedPlacement.placement
                    Task {
                        try? await Task.sleep(for: .seconds(3))
                        Toast.show(
                            "Triggered while another app or text field is focused.",
                            kind: .info,
                            at: placement
                        )
                    }
                }

                Button("Dismiss") {
                    Toast.dismissAll()
                }
            }

            TextEditor(text: $note)
                .font(.body)
                .border(Color.secondary.opacity(0.25))
        }
        .padding(16)
    }
}
