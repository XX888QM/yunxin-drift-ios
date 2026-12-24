import Foundation

enum L10n {
    static var isChinese: Bool { Bundle.main.preferredLocalizations.first == "zh-Hans" }

    static func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = NSLocalizedString(key, comment: "")
        return arguments.isEmpty ? format : String(format: format, locale: Locale.current, arguments: arguments)
    }
}
