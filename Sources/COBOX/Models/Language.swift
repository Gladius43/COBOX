import Foundation

enum AppLanguage {
    static let locale: Locale = {
        #if COBOX_EXAMPLES
        return Locale(identifier: "en_US")
        #else
        return Locale(identifier: Bundle.main.preferredLocalizations.first == "uk" ? "uk_UA" : "en_US")
        #endif
    }()
}

func T(_ english: String) -> String {
    #if COBOX_EXAMPLES
    return english
    #else
    return Bundle.main.localizedString(forKey: english, value: english, table: "Localizable")
    #endif
}
