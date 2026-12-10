//
//  ToastBannerView.swift
//  MacToast
//

import SwiftUI

/// Compact translucent banner view used for transient toast messages.
public struct ToastBannerView: View {
    private let message: String
    private let kind: ToastKind

    public init(message: String, kind: ToastKind) {
        self.message = message
        self.kind = kind
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: kind.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(kind.tint)
                .accessibilityHidden(true)

            Text(message)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .lineLimit(8)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.regularMaterial)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Compact rounded square HUD view displaying a single SF Symbol icon.
public struct ToastIconHUDView: View {
    private let systemImage: String
    private let tint: Color
    private let accessibilityLabelText: String?

    public init(
        systemImage: String,
        tint: Color = .green,
        accessibilityLabel: String? = nil
    ) {
        self.systemImage = systemImage
        self.tint = tint
        self.accessibilityLabelText = accessibilityLabel
    }

    public var body: some View {
        iconImage
            .frame(width: 40, height: 40)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.regularMaterial)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private var iconImage: some View {
        let base = Image(systemName: systemImage)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(tint)

        if let accessibilityLabelText {
            base.accessibilityLabel(Text(accessibilityLabelText))
        } else {
            base.accessibilityHidden(true)
        }
    }
}
