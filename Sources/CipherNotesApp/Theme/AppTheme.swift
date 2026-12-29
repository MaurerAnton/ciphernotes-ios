// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import UIKit

/// Upstream: `dev.cipher.notes.ui.theme.CipherTheme` modifiers.
public struct CipherThemeModifier: ViewModifier {
    public let useDynamicColors: Bool
    public let colorScheme: ColorScheme

    public func body(content: Content) -> some View {
        content
            .tint(useDynamicColors ? Color(uiColor: .systemTeal) : CipherColors.accent)
            .background(CipherColors.voidBg.ignoresSafeArea())
            .preferredColorScheme(colorScheme)
            .onAppear {
                configureAppearance(useDynamicColors: useDynamicColors)
            }
            .onChange(of: useDynamicColors) { newValue in
                configureAppearance(useDynamicColors: newValue)
            }
    }

    private func configureAppearance(useDynamicColors: Bool) {
        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = CipherColors.uiVoidBg
        navAppearance.titleTextAttributes = [.foregroundColor: CipherColors.uiHeading]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: CipherColors.uiHeading]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = CipherColors.uiSurfaceBg
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance
    }
}

public extension View {
    func cipherTheme(useDynamicColors: Bool, colorScheme: ColorScheme = .dark) -> some View {
        modifier(CipherThemeModifier(useDynamicColors: useDynamicColors, colorScheme: colorScheme))
    }
}
