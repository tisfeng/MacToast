//
//  ToastBannerView.swift
//  MacToast
//

import SwiftUI

/// Compact translucent banner view used for transient toast messages.
public struct ToastBannerView: View {
    public nonisolated static let defaultLineLimit = 8

    private let message: String
    private let kind: ToastKind
    private let lineLimit: Int?

    public init(
        message: String,
        kind: ToastKind,
        lineLimit: Int? = ToastBannerView.defaultLineLimit
    ) {
        self.message = message
        self.kind = kind
        self.lineLimit = lineLimit.map { max(1, $0) }
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: kind.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(kind.tint)

            Text(message)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .lineLimit(lineLimit)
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

/// Visual size preset for ``ToastIconHUDView``.
public enum ToastIconHUDSize: Sendable, Hashable {
    /// Standard 40 × 40 pt icon HUD.
    case regular
    /// Compact 26 × 26 pt icon HUD for low-profile feedback near the cursor.
    case compact

    var dimension: CGFloat {
        switch self {
        case .regular: 40
        case .compact: 26
        }
    }

    var iconFont: Font {
        switch self {
        case .regular: .system(size: 18, weight: .bold)
        case .compact: .system(size: 12, weight: .semibold)
        }
    }

    var cornerRadius: CGFloat {
        switch self {
        case .regular: 10
        case .compact: 6
        }
    }

    var borderOpacity: Double {
        switch self {
        case .regular: 0.12
        case .compact: 0.08
        }
    }
}

/// Compact rounded square HUD view displaying a single SF Symbol icon.
public struct ToastIconHUDView: View {
    private let systemImage: String
    private let tint: Color
    private let size: ToastIconHUDSize

    public init(
        systemImage: String,
        tint: Color = .green,
        size: ToastIconHUDSize = .regular
    ) {
        self.systemImage = systemImage
        self.tint = tint
        self.size = size
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
        Image(systemName: systemImage)
            .font(size.iconFont)
            .foregroundStyle(tint)
            .frame(width: size.dimension, height: size.dimension)
            .background {
                shape.fill(.regularMaterial)
            }
            .overlay {
                shape.strokeBorder(Color.primary.opacity(size.borderOpacity), lineWidth: 0.5)
            }
            .clipShape(shape)
    }
}
