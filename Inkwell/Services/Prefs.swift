import Foundation

/// UserDefaults keys shared by `@AppStorage` in views and by non-view code.
enum Prefs {
    static let languageKey = "language"
    static let dataSaverKey = "dataSaver"
    static let readerModeKey = "readerMode"
    static let suggestiveKey = "ratingSuggestive"
    static let eroticaKey = "ratingErotica"
    static let pornographicKey = "ratingPornographic"

    static var language: String {
        UserDefaults.standard.string(forKey: languageKey) ?? "en"
    }

    static var dataSaver: Bool {
        UserDefaults.standard.bool(forKey: dataSaverKey)
    }

    static var contentRatings: [String] {
        let d = UserDefaults.standard
        var ratings = ["safe"]
        if d.object(forKey: suggestiveKey) as? Bool ?? true { ratings.append("suggestive") }
        if d.bool(forKey: eroticaKey) { ratings.append("erotica") }
        if d.bool(forKey: pornographicKey) { ratings.append("pornographic") }
        return ratings
    }

    struct Language: Identifiable {
        let code: String
        let name: String
        var id: String { code }
    }

    static let languages: [Language] = [
        ("en", "English"), ("es-la", "Spanish (LatAm)"), ("es", "Spanish"),
        ("pt-br", "Portuguese (BR)"), ("fr", "French"), ("de", "German"),
        ("it", "Italian"), ("ru", "Russian"), ("pl", "Polish"), ("tr", "Turkish"),
        ("id", "Indonesian"), ("vi", "Vietnamese"), ("th", "Thai"), ("ar", "Arabic"),
        ("ja", "Japanese"), ("ko", "Korean"), ("zh", "Chinese (Simpl.)"), ("zh-hk", "Chinese (Trad.)"),
    ].map { Language(code: $0.0, name: $0.1) }
}

enum ReaderMode: String, CaseIterable, Identifiable {
    case vertical, pagedLTR, pagedRTL

    var id: String { rawValue }

    var title: String {
        switch self {
        case .vertical: "Vertical scroll"
        case .pagedLTR: "Paged (left to right)"
        case .pagedRTL: "Paged (right to left)"
        }
    }

    var icon: String {
        switch self {
        case .vertical: "arrow.up.and.down"
        case .pagedLTR: "arrow.right"
        case .pagedRTL: "arrow.left"
        }
    }
}
