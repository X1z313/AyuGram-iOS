import Foundation

public enum AyuDeletedMessageMarkerColor: Int, CaseIterable, Equatable {
    case red
    case orange
    case yellow
    case green
    case blue
    case purple
    case gray

    public var title: String {
        switch self {
        case .red: return "Red"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .blue: return "Blue"
        case .purple: return "Purple"
        case .gray: return "Gray"
        }
    }

    public var rgb: Int32 {
        switch self {
        case .red: return 0xe5484d
        case .orange: return 0xf08c00
        case .yellow: return 0xc49a00
        case .green: return 0x2f9e44
        case .blue: return 0x228be6
        case .purple: return 0x7950f2
        case .gray: return 0x868e96
        }
    }

    public var next: AyuDeletedMessageMarkerColor {
        let allCases = Self.allCases
        let currentIndex = allCases.firstIndex(of: self) ?? 0
        return allCases[(currentIndex + 1) % allCases.count]
    }
}

/// Shared preferences consumed by the network activity, presence, read-history,
/// and message-deletion handling paths.
public enum AyuGhostSettings {
    private enum Key {
        static let hideTyping = "ayu.ghost.hideTyping"
        static let hideOnline = "ayu.ghost.hideOnline"
        static let hideRead = "ayu.ghost.hideRead"
        static let showGhostModeButton = "ayu.ghost.showButton"
        static let saveDeleted = "ayu.antidelete.saveDeleted"
        static let deletedRetentionDays = "ayu.antidelete.retentionDays"
        static let deletedMarkerColor = "ayu.antidelete.markerColor"
    }

    private static let defaults = UserDefaults.standard
    public static let typingStatusDidChange = Notification.Name("AyuGhostSettingsTypingStatusDidChange")
    public static let onlineStatusDidChange = Notification.Name("AyuGhostSettingsOnlineStatusDidChange")
    public static let ghostModeButtonVisibilityDidChange = Notification.Name("AyuGhostSettingsGhostModeButtonVisibilityDidChange")

    /// Suppresses outgoing non-nil input activities in the managed activity path.
    public static var hideTyping: Bool {
        get { return defaults.bool(forKey: Key.hideTyping) }
        set {
            let previousValue = defaults.bool(forKey: Key.hideTyping)
            defaults.set(newValue, forKey: Key.hideTyping)
            if previousValue != newValue {
                NotificationCenter.default.post(name: typingStatusDidChange, object: nil)
            }
        }
    }

    /// Requests offline status in active account-presence updates.
    public static var hideOnline: Bool {
        get { return defaults.bool(forKey: Key.hideOnline) }
        set {
            let previousValue = defaults.bool(forKey: Key.hideOnline)
            defaults.set(newValue, forKey: Key.hideOnline)
            if previousValue != newValue {
                NotificationCenter.default.post(name: onlineStatusDidChange, object: nil)
            }
        }
    }

    /// Suppresses read acknowledgements on the wired message-history paths.
    public static var hideRead: Bool {
        get { return defaults.bool(forKey: Key.hideRead) }
        set { defaults.set(newValue, forKey: Key.hideRead) }
    }

    public static var showGhostModeButton: Bool {
        get {
            guard defaults.object(forKey: Key.showGhostModeButton) != nil else {
                return true
            }
            return defaults.bool(forKey: Key.showGhostModeButton)
        }
        set {
            let previousValue = showGhostModeButton
            defaults.set(newValue, forKey: Key.showGhostModeButton)
            if previousValue != newValue {
                NotificationCenter.default.post(name: ghostModeButtonVisibilityDidChange, object: nil)
            }
        }
    }

    /// Keeps locally cached messages and marks them when the server sends a deletion update.
    public static var saveDeleted: Bool {
        get { return defaults.bool(forKey: Key.saveDeleted) }
        set { defaults.set(newValue, forKey: Key.saveDeleted) }
    }

    /// Reserved preference; no automatic deletion-retention logic currently reads it.
    public static var deletedRetentionDays: Int {
        get { return defaults.integer(forKey: Key.deletedRetentionDays) }
        set { defaults.set(newValue, forKey: Key.deletedRetentionDays) }
    }

    public static var deletedMessageMarkerColor: AyuDeletedMessageMarkerColor {
        get {
            return AyuDeletedMessageMarkerColor(rawValue: defaults.integer(forKey: Key.deletedMarkerColor)) ?? .red
        }
        set { defaults.set(newValue.rawValue, forKey: Key.deletedMarkerColor) }
    }

    /// Convenience switch for the three Ghost Mode preferences.
    public static var ghostModeEnabled: Bool {
        get { return hideTyping && hideOnline && hideRead }
        set {
            hideTyping = newValue
            hideOnline = newValue
            hideRead = newValue
        }
    }
}
