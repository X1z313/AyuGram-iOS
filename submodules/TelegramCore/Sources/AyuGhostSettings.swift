import Foundation

/// Shared preferences consumed by the network activity, presence, read-history,
/// and message-deletion handling paths.
public enum AyuGhostSettings {
    private enum Key {
        static let hideTyping = "ayu.ghost.hideTyping"
        static let hideOnline = "ayu.ghost.hideOnline"
        static let hideRead = "ayu.ghost.hideRead"
        static let saveDeleted = "ayu.antidelete.saveDeleted"
        static let deletedRetentionDays = "ayu.antidelete.retentionDays"
    }

    private static let defaults = UserDefaults.standard

    /// Suppresses outgoing non-nil input activities in the managed activity path.
    public static var hideTyping: Bool {
        get { return defaults.bool(forKey: Key.hideTyping) }
        set { defaults.set(newValue, forKey: Key.hideTyping) }
    }

    /// Requests offline status in active account-presence updates.
    public static var hideOnline: Bool {
        get { return defaults.bool(forKey: Key.hideOnline) }
        set { defaults.set(newValue, forKey: Key.hideOnline) }
    }

    /// Suppresses read acknowledgements on the wired message-history paths.
    public static var hideRead: Bool {
        get { return defaults.bool(forKey: Key.hideRead) }
        set { defaults.set(newValue, forKey: Key.hideRead) }
    }

    /// Whether applicable deletion updates are ignored for messages cached locally.
    public static var saveDeleted: Bool {
        get { return defaults.bool(forKey: Key.saveDeleted) }
        set { defaults.set(newValue, forKey: Key.saveDeleted) }
    }

    /// Reserved preference; no automatic deletion-retention logic currently reads it.
    public static var deletedRetentionDays: Int {
        get { return defaults.integer(forKey: Key.deletedRetentionDays) }
        set { defaults.set(newValue, forKey: Key.deletedRetentionDays) }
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
