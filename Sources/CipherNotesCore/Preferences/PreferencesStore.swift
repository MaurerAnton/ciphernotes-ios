// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Protocol for settings persistence, matching upstream Jetpack DataStore + `pinned_notes_prefs`.
public protocol PreferencesStoring: AnyObject {
    var useDynamicColors: Bool { get set }
    var isAppLockEnabled: Bool { get set }
    var appPin: String? { get set }
    var isBiometricEnabled: Bool { get set }
    var isWidgetContentVisible: Bool { get set }
    var selectedWidgetNoteIds: Set<String> { get set }
    var pinnedNoteIds: Set<String> { get set }
    func clearAllSettings()
}

/// Default UserDefaults-backed implementation for iOS.
public final class UserDefaultsPreferencesStore: PreferencesStoring {
    private enum Keys {
        static let useDynamicColors = "cipher_use_dynamic_colors"
        static let isAppLockEnabled = "cipher_app_lock_enabled"
        static let appPin = "cipher_app_pin"
        static let isBiometricEnabled = "cipher_biometric_enabled"
        static let isWidgetContentVisible = "cipher_widget_content_visible"
        static let selectedWidgetNoteIds = "cipher_selected_note_ids"
        static let pinnedNoteIds = "cipher_pinned_note_ids"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var useDynamicColors: Bool {
        get {
            if defaults.object(forKey: Keys.useDynamicColors) == nil { return true }
            return defaults.bool(forKey: Keys.useDynamicColors)
        }
        set { defaults.set(newValue, forKey: Keys.useDynamicColors) }
    }

    public var isAppLockEnabled: Bool {
        get { defaults.bool(forKey: Keys.isAppLockEnabled) }
        set { defaults.set(newValue, forKey: Keys.isAppLockEnabled) }
    }

    public var appPin: String? {
        get { defaults.string(forKey: Keys.appPin) }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Keys.appPin)
            } else {
                defaults.removeObject(forKey: Keys.appPin)
            }
        }
    }

    public var isBiometricEnabled: Bool {
        get {
            if defaults.object(forKey: Keys.isBiometricEnabled) == nil { return true }
            return defaults.bool(forKey: Keys.isBiometricEnabled)
        }
        set { defaults.set(newValue, forKey: Keys.isBiometricEnabled) }
    }

    public var isWidgetContentVisible: Bool {
        get { defaults.bool(forKey: Keys.isWidgetContentVisible) }
        set { defaults.set(newValue, forKey: Keys.isWidgetContentVisible) }
    }

    public var selectedWidgetNoteIds: Set<String> {
        get { Set(defaults.stringArray(forKey: Keys.selectedWidgetNoteIds) ?? []) }
        set { defaults.set(Array(newValue), forKey: Keys.selectedWidgetNoteIds) }
    }

    public var pinnedNoteIds: Set<String> {
        get { Set(defaults.stringArray(forKey: Keys.pinnedNoteIds) ?? []) }
        set { defaults.set(Array(newValue), forKey: Keys.pinnedNoteIds) }
    }

    public func clearAllSettings() {
        defaults.removeObject(forKey: Keys.useDynamicColors)
        defaults.removeObject(forKey: Keys.isAppLockEnabled)
        defaults.removeObject(forKey: Keys.appPin)
        defaults.removeObject(forKey: Keys.isBiometricEnabled)
        defaults.removeObject(forKey: Keys.isWidgetContentVisible)
        defaults.removeObject(forKey: Keys.selectedWidgetNoteIds)
        defaults.removeObject(forKey: Keys.pinnedNoteIds)
    }
}

/// Deterministic in-memory preferences store for unit tests.
public final class InMemoryPreferencesStore: PreferencesStoring {
    public var useDynamicColors: Bool
    public var isAppLockEnabled: Bool
    public var appPin: String?
    public var isBiometricEnabled: Bool
    public var isWidgetContentVisible: Bool
    public var selectedWidgetNoteIds: Set<String>
    public var pinnedNoteIds: Set<String>

    public init(
        useDynamicColors: Bool = true,
        isAppLockEnabled: Bool = false,
        appPin: String? = nil,
        isBiometricEnabled: Bool = true,
        isWidgetContentVisible: Bool = false,
        selectedWidgetNoteIds: Set<String> = [],
        pinnedNoteIds: Set<String> = []
    ) {
        self.useDynamicColors = useDynamicColors
        self.isAppLockEnabled = isAppLockEnabled
        self.appPin = appPin
        self.isBiometricEnabled = isBiometricEnabled
        self.isWidgetContentVisible = isWidgetContentVisible
        self.selectedWidgetNoteIds = selectedWidgetNoteIds
        self.pinnedNoteIds = pinnedNoteIds
    }

    public func clearAllSettings() {
        useDynamicColors = true
        isAppLockEnabled = false
        appPin = nil
        isBiometricEnabled = true
        isWidgetContentVisible = false
        selectedWidgetNoteIds = []
        pinnedNoteIds = []
    }
}
