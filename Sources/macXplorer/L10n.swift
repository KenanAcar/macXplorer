import AppKit

/// UI language. English is the default; the choice is stored in UserDefaults ("language")
/// and switched from the app menu; open windows update in place.
enum Language: String, CaseIterable {
    case en, tr

    static var current: Language {
        get { UserDefaults.standard.string(forKey: "language").flatMap(Language.init) ?? .en }
        set {
            guard newValue != current else { return }
            UserDefaults.standard.set(newValue.rawValue, forKey: "language")
            NotificationCenter.default.post(name: .languageDidChange, object: nil)
        }
    }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .tr: return "Türkçe"
        }
    }
}

extension Notification.Name {
    /// Posted after the UI language changes; observers re-apply their texts in place.
    static let languageDidChange = Notification.Name("macXplorer.languageDidChange")
}

/// Text resolved when shown, so it follows later language changes.
typealias LocalizedText = () -> String

/// Returns the English or Turkish text for the current language.
func L(_ en: String, _ tr: String) -> String {
    Language.current == .tr ? tr : en
}
