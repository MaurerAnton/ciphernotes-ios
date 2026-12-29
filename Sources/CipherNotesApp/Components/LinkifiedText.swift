// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import UIKit
import CipherNotesCore

/// Upstream: `dev.cipher.notes.ui.components.LinkText` & `NoteCard.buildLinkifiedString`
public enum LinkifiedTextBuilder {
    public static let urlRegex = try! NSRegularExpression(
        pattern: "(?:https?://|www\\.)[a-zA-Z0-9.\\-_~%:/?#\\[\\]@!$&'()*+,;=]+",
        options: []
    )

    public static let todoUrlRegex = try! NSRegularExpression(
        pattern: "((https?://|www\\.)[\\w\\d.#@/?=&%+-]+|\\b[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,6}/?[\\w\\d.#@/?=&%+-]*)",
        options: [.caseInsensitive]
    )

    public static func extractURLs(from text: String, includeBareDomains: Bool = false) -> [(range: NSRange, display: String, fullURL: String)] {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        let regex = includeBareDomains ? todoUrlRegex : urlRegex
        return regex.matches(in: text, options: [], range: fullRange).compactMap { match in
            let display = nsText.substring(with: match.range)
            let normalized: String
            if display.hasPrefix("http://") || display.hasPrefix("https://") {
                normalized = display
            } else {
                normalized = "https://\(display)"
            }
            guard let url = URL(string: normalized) else { return nil }
            return (match.range, display, url.absoluteString)
        }
    }

    public static func buildAttributedString(text: String, linkColor: UIColor) -> NSAttributedString {
        let result = NSMutableAttributedString(string: text)
        for match in extractURLs(from: text, includeBareDomains: false) {
            result.addAttribute(.foregroundColor, value: linkColor, range: match.range)
            result.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: match.range)
            if let url = URL(string: match.fullURL) {
                result.addAttribute(.link, value: url, range: match.range)
            }
        }
        return result
    }
}

/// SwiftUI view rendering linkified text supporting clickable web URLs.
public struct LinkText: View {
    public let text: String
    public let linkColor: Color
    public let textColor: Color
    public let font: Font
    public let lineLimit: Int?

    public init(
        text: String,
        linkColor: Color = CipherColors.accent,
        textColor: Color = CipherColors.body,
        font: Font = .subheadline,
        lineLimit: Int? = nil
    ) {
        self.text = text
        self.linkColor = linkColor
        self.textColor = textColor
        self.font = font
        self.lineLimit = lineLimit
    }

    public var body: some View {
        if lineLimit != nil {
            styledText.lineLimit(lineLimit)
        } else {
            styledText
        }
    }

    private var styledText: Text {
        let ns = NSMutableAttributedString(
            string: text,
            attributes: [
                .foregroundColor: UIColor(textColor),
                .font: UIFont.preferredFont(forTextStyle: .subheadline)
            ]
        )
        let uiLink = UIColor(linkColor)
        for match in LinkifiedTextBuilder.extractURLs(from: text, includeBareDomains: false) {
            ns.addAttribute(.foregroundColor, value: uiLink, range: match.range)
            ns.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: match.range)
            if let url = URL(string: match.fullURL) {
                ns.addAttribute(.link, value: url, range: match.range)
            }
        }
        return Text(AttributedString(ns))
    }
}
