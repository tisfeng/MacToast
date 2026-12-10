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
                .frame(minWidth: 380, minHeight: 280)
        }
    }
}

private struct DemoContentView: View {
    @State private var note = "Type here while a delayed toast triggers to verify non-activating focus..."

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MacToast Demo")
                .font(.headline)

            HStack(spacing: 8) {
                Button("Info") {
                    ToastCenter.shared.show("Auto Select Text: ON", kind: .info)
                }
                Button("Success") {
                    ToastCenter.shared.show("Saved to clipboard", kind: .success)
                }
                Button("Empty OCR (2-line)") {
                    ToastCenter.shared.show(
                        "OCR result is empty.\n⚠️ Please manually select language and try again.",
                        kind: .warning
                    )
                }
                Button("Error") {
                    ToastCenter.shared.show("Network request timed out.", kind: .error)
                }
            }

            HStack(spacing: 8) {
                Button("Cursor ✓ HUD") {
                    ToastCenter.shared.show(
                        options: ToastOptions(
                            placement: .cursor(),
                            duration: .seconds(1),
                            announcement: .text("Copied to clipboard")
                        )
                    ) {
                        ToastIconHUDView(
                            systemImage: "checkmark",
                            tint: .green,
                            accessibilityLabel: "Copied to clipboard"
                        )
                    }
                }

                Button("Delayed Banner (3s)") {
                    Task {
                        try? await Task.sleep(for: .seconds(3))
                        ToastCenter.shared.show(
                            "Triggered while another app or text field is focused.",
                            kind: .info
                        )
                    }
                }

                Button("Dismiss") {
                    ToastCenter.shared.dismissAll()
                }
            }

            TextEditor(text: $note)
                .font(.body)
                .border(Color.secondary.opacity(0.25))
        }
        .padding(16)
    }
}
