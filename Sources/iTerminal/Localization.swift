import Foundation

enum AppLanguage: String, CaseIterable {
    case automatic = "auto"
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    private static let preferenceKey = "appLanguage"

    static var selected: Self {
        get {
            UserDefaults.standard.string(forKey: preferenceKey).flatMap(Self.init(rawValue:)) ?? .automatic
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: preferenceKey)
        }
    }

    var resolvedCode: String {
        switch self {
        case .automatic:
            let preferredLanguage = Locale.preferredLanguages.first ?? "en"
            let language = Locale.Language(identifier: preferredLanguage).languageCode?.identifier
            return language == "zh" ? "zh-Hans" : "en"
        case .simplifiedChinese:
            return "zh-Hans"
        case .english:
            return "en"
        }
    }
}

enum L10n {
    private static let bundle: Bundle? = {
        let resources: Bundle
        #if SWIFT_PACKAGE
        resources = Bundle.main.bundleURL.pathExtension == "app" ? .main : .module
        #else
        resources = .main
        #endif

        let localization = AppLanguage.selected.resolvedCode
        guard let directory = resources.localizations.first(where: { $0.caseInsensitiveCompare(localization) == .orderedSame }),
              let url = resources.url(forResource: directory, withExtension: "lproj") else { return nil }
        return Bundle(url: url)
    }()

    static func text(_ key: String) -> String {
        bundle?.localizedString(forKey: key, value: nil, table: nil) ?? key
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: Locale.current, arguments: arguments)
    }
}
