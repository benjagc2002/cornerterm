import AppKit
import SwiftUI

enum CornertermTheme {
    // Surfaces (exact values from docs/maqueta.html)
    static let surfaceBlack = Color(hex: 0x000000)
    static let terminalBackground = Color(hex: 0x0B0D12)
    static let chipBackground = Color(hex: 0x15171E)
    static let chipSelectedBackground = Color(hex: 0x16243F)
    static let kbdBackground = Color(hex: 0x26262B)
    static let kbdBorder = Color(hex: 0x3A3A40)

    // Text
    static let textPrimary = Color(hex: 0xFFFFFF)
    static let textTerminal = Color(hex: 0xCFD6E4)
    static let textDim = Color(hex: 0x6B7487)
    static let textFooter = Color(hex: 0x7D8597)
    static let textKbd = Color(hex: 0xDDDDDD)

    // Semantic status colors
    static let statusGreen = Color(hex: 0x7EE2A0)
    static let statusBlue = Color(hex: 0x8FB4FF)
    static let statusRed = Color(hex: 0xFF7B72)
    static let accentYellow = Color(hex: 0xF5C26B)

    // Layout metrics (exact values from docs/maqueta.html)
    static let screenEdgeMargin: CGFloat = 18
    static let expandedWidth: CGFloat = 470
    static let expandedCornerRadius: CGFloat = 18
    static let terminalCornerRadius: CGFloat = 12
    static let terminalHeight: CGFloat = 216
    static let pillCornerRadius: CGFloat = 999
    static let shadowPadding: CGFloat = 18

    static func color(for tone: CommandRunState.Tone) -> Color {
        switch tone {
        case .green: statusGreen
        case .blue: statusBlue
        case .red: statusRed
        }
    }

    // NSColor counterparts for AppKit / SwiftTerm
    static let terminalBackgroundNS = NSColor(srgbRed: 0x0B / 255.0, green: 0x0D / 255.0, blue: 0x12 / 255.0, alpha: 1)
    static let terminalForegroundNS = NSColor(srgbRed: 0xCF / 255.0, green: 0xD6 / 255.0, blue: 0xE4 / 255.0, alpha: 1)
    static let terminalCursorNS = NSColor(srgbRed: 0xCF / 255.0, green: 0xD6 / 255.0, blue: 0xE4 / 255.0, alpha: 1)
    static let terminalSelectionNS = NSColor(srgbRed: 0x16 / 255.0, green: 0x24 / 255.0, blue: 0x3F / 255.0, alpha: 0.9)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
