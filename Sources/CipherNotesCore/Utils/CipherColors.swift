// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import UIKit

/// Upstream: `dev.cipher.notes.ui.theme.CipherTheme` color palette.
public enum CipherColors {
    public static let voidBg = Color(hex: 0x080A0E)
    public static let surfaceBg = Color(hex: 0x131820)
    public static let raisedBg = Color(hex: 0x1A2130)
    public static let borderColor = Color(hex: 0x232D3F)
    public static let borderHi = Color(hex: 0x2E3D55)
    public static let muted = Color(hex: 0x4A5A72)
    public static let subtle = Color(hex: 0x7A8FA8)
    public static let body = Color(hex: 0xB8C8DC)
    public static let heading = Color(hex: 0xE8F0FA)
    public static let white = Color(hex: 0xF4F8FF)
    public static let accent = Color(hex: 0x00E5A0)
    public static let danger = Color(hex: 0xFF4D6A)
    public static let warn = Color(hex: 0xFFB830)
    public static let info = Color(hex: 0x3B9EFF)

    public static let uiVoidBg = UIColor(hex: 0x080A0E)
    public static let uiSurfaceBg = UIColor(hex: 0x131820)
    public static let uiRaisedBg = UIColor(hex: 0x1A2130)
    public static let uiAccent = UIColor(hex: 0x00E5A0)
    public static let uiDanger = UIColor(hex: 0xFF4D6A)
    public static let uiSubtle = UIColor(hex: 0x7A8FA8)
    public static let uiHeading = UIColor(hex: 0xE8F0FA)
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

public extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}
