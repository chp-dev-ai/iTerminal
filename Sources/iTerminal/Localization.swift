import Foundation

enum L10n {
    private static let bundle: Bundle? = {
        let resources: Bundle
        #if SWIFT_PACKAGE
        resources = Bundle.main.bundleURL.pathExtension == "app" ? .main : .module
        #else
        resources = .main
        #endif

        let preferredLanguage = Locale.preferredLanguages.first ?? "en"
        let language = Locale.Language(identifier: preferredLanguage).languageCode?.identifier
        let localization = language == "zh" ? "zh-Hans" : "en"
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
