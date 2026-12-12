import Foundation

struct AppSettings {
    @UserDefault(key: "com.toxblh.mtmr.settings.showControlStrip", defaultValue: false)
    static var showControlStripState: Bool
    
    @UserDefault(key: "com.toxblh.mtmr.settings.hapticFeedback", defaultValue: true)
    static var hapticFeedbackState: Bool
    
    @UserDefault(key: "com.toxblh.mtmr.settings.multitouchGestures", defaultValue: true)
    static var multitouchGestures: Bool
    
    @UserDefault(key: "com.toxblh.mtmr.blackListedApps", defaultValue: [])
    static var blacklistedAppIds: [String]
    
    @UserDefault(key: "com.toxblh.mtmr.dock.persistent", defaultValue: [])
    static var dockPersistentAppIds: [String]

    /// Step aside for the app's own Touch Bar while a text input has focus (see TypingFocusWatcher).
    @UserDefault(key: "com.toxblh.mtmr.typing.nativeBar", defaultValue: false)
    static var nativeBarWhileTyping: Bool

    /// Apps where MTMR stays even while typing (editors, terminals).
    @UserDefault(key: "com.toxblh.mtmr.typing.keepApps", defaultValue: [])
    static var typingKeepAppIds: [String]

    /// App language: follow the system (default), English or Simplified Chinese. Stored under
    /// `L10n.languageDefaultsKey`; setting it also syncs `AppleLanguages` and refreshes the UI
    /// immediately (see Localization.swift).
    static var language: AppLanguage {
        get { L10n.language }
        set { L10n.setLanguage(newValue) }
    }
}

@propertyWrapper
struct UserDefault<T> {
    let key: String
    let defaultValue: T
    var wrappedValue: T {
        get {
            return UserDefaults.standard.object(forKey: key) as? T ?? defaultValue
        }
        set {
            UserDefaults.standard.set(newValue, forKey: key)
            UserDefaults.standard.synchronize()
        }
    }
}
