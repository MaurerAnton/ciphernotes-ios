// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import UIKit

/// Upstream: `EditorScreen.kt` `renderMarkdown()` and `UrlVisualTransformation`.
/// Renders lightweight markdown (# Heading, **bold**, *italic*) plus clickable URLs.
public enum MarkdownRenderer {
    public static let headingRegex = try! NSRegularExpression(pattern: "(?m)^#\\s+(.*)$", options: [])
    public static let boldRegex = try! NSRegularExpression(pattern: "(?s)\\*\\*(.*?)\\*\\*", options: [])
    public static let italicRegex = try! NSRegularExpression(pattern: "(?s)(?<!\\*)\\*([^*\\n]+)\\*(?!\\*)", options: [])
    public static let urlRegex = try! NSRegularExpression(pattern: "(https?://|www\\.)[^\\s]+", options: [])

    public static func render(_ text: String, primaryColor: UIColor = CipherColors.uiAccent) -> AttributedString {
        let baseFont = UIFont.systemFont(ofSize: 16)
        let result = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: baseFont,
                .foregroundColor: UIColor(hex: 0xB8C8DC)
            ]
        )
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        for match in boldRegex.matches(in: text, options: [], range: fullRange) {
            let boldFont = UIFont.systemFont(ofSize: 16, weight: .bold)
            result.addAttribute(.font, value: boldFont, range: match.range)
            if match.numberOfRanges > 1 {
                let inner = match.range(at: 1)
                result.addAttribute(.font, value: boldFont, range: inner)
            }
        }

        for match in headingRegex.matches(in: text, options: [], range: fullRange) {
            let headingFont = UIFont.systemFont(ofSize: 22, weight: .bold)
            result.addAttributes([
                .font: headingFont,
                .foregroundColor: primaryColor
            ], range: match.range)
        }

        for match in italicRegex.matches(in: text, options: [], range: fullRange) {
            let italicDescriptor = baseFont.fontDescriptor.withSymbolicTraits(.traitItalic) ?? baseFont.fontDescriptor
            let italicFont = UIFont(descriptor: italicDescriptor, size: 16)
            result.addAttribute(.font, value: italicFont, range: match.range)
        }

        for match in urlRegex.matches(in: text, options: [], range: fullRange) {
            let rawUrl = nsText.substring(with: match.range)
            let fullUrl = rawUrl.hasPrefix("www.") ? "https://\(rawUrl)" : rawUrl
            result.addAttributes([
                .foregroundColor: primaryColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ], range: match.range)
            if let url = URL(string: fullUrl) {
                result.addAttribute(.link, value: url, range: match.range)
            }
        }

        return AttributedString(result)
    }
}
