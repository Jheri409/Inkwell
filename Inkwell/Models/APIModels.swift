import Foundation

// MARK: - Envelopes

struct MDList<T: Decodable>: Decodable {
    let data: [T]
    let limit: Int
    let offset: Int
    let total: Int
}

struct MDEntity<T: Decodable>: Decodable {
    let data: T
}

// MARK: - Shared types

/// MangaDex sends localized strings as `{"en": "..."}`, but sends `[]` when empty.
struct LocalizedString: Decodable, Hashable {
    let values: [String: String]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        values = (try? container.decode([String: String].self)) ?? [:]
    }

    func preferred(_ language: String = Prefs.language) -> String? {
        values[language] ?? values["en"] ?? values["ja-ro"] ?? values.values.first
    }
}

struct Relationship: Decodable, Hashable {
    let id: String
    let type: String
    let attributes: Attributes?

    struct Attributes: Decodable, Hashable {
        let fileName: String?     // cover_art
        let name: String?         // author, artist, scanlation_group
        let title: LocalizedString? // manga
    }
}

struct Tag: Decodable, Hashable {
    let id: String
    let attributes: Attributes

    struct Attributes: Decodable, Hashable {
        let name: LocalizedString
        let group: String?
    }

    var name: String { attributes.name.preferred("en") ?? "" }
}

// MARK: - Manga

struct Manga: Decodable, Identifiable, Hashable {
    let id: String
    let attributes: Attributes
    let relationships: [Relationship]

    struct Attributes: Decodable, Hashable {
        let title: LocalizedString
        let altTitles: [LocalizedString]?
        let description: LocalizedString?
        let status: String?
        let year: Int?
        let contentRating: String?
        let tags: [Tag]?
        let lastChapter: String?
        let originalLanguage: String?
        let latestUploadedChapter: String?
    }

    var displayTitle: String {
        let language = Prefs.language
        if let t = attributes.title.values[language] { return t }
        if let alt = attributes.altTitles?.lazy.compactMap({ $0.values[language] }).first { return alt }
        return attributes.title.preferred() ?? "Untitled"
    }

    var descriptionText: String? {
        guard let d = attributes.description?.preferred(), !d.isEmpty else { return nil }
        return d
    }

    var creators: [String] {
        var seen = Set<String>()
        return relationships
            .filter { $0.type == "author" || $0.type == "artist" }
            .compactMap { $0.attributes?.name }
            .filter { seen.insert($0).inserted }
    }

    func coverURL(size: Int = 256) -> URL? {
        guard let file = relationships.first(where: { $0.type == "cover_art" })?.attributes?.fileName else { return nil }
        return URL(string: "https://uploads.mangadex.org/covers/\(id)/\(file).\(size).jpg")
    }
}

// MARK: - Chapter

struct Chapter: Decodable, Identifiable, Hashable {
    let id: String
    let attributes: Attributes
    let relationships: [Relationship]

    struct Attributes: Decodable, Hashable {
        let volume: String?
        let chapter: String?
        let title: String?
        let translatedLanguage: String?
        let externalUrl: String?
        let publishAt: Date?
        let readableAt: Date?
        let pages: Int?
    }

    var label: String {
        var parts: [String] = []
        if let v = attributes.volume, !v.isEmpty { parts.append("Vol. \(v)") }
        if let c = attributes.chapter, !c.isEmpty { parts.append("Ch. \(c)") }
        return parts.isEmpty ? "Oneshot" : parts.joined(separator: " ")
    }

    var fullTitle: String {
        if let t = attributes.title, !t.isEmpty { return "\(label) – \(t)" }
        return label
    }

    var number: Double? { attributes.chapter.flatMap(Double.init) }

    var groupName: String? {
        relationships.first { $0.type == "scanlation_group" }?.attributes?.name
    }

    var mangaID: String? { relationships.first { $0.type == "manga" }?.id }

    var mangaTitle: String? {
        relationships.first { $0.type == "manga" }?.attributes?.title?.preferred()
    }

    var date: Date? { attributes.readableAt ?? attributes.publishAt }
}

// MARK: - At-Home (page delivery)

struct AtHomeResponse: Decodable {
    let baseUrl: String
    let chapter: Pages

    struct Pages: Decodable {
        let hash: String
        let data: [String]
        let dataSaver: [String]
    }

    func pageURLs(dataSaver: Bool) -> [URL] {
        let folder = dataSaver ? "data-saver" : "data"
        let files = dataSaver ? chapter.dataSaver : chapter.data
        return files.compactMap { URL(string: "\(baseUrl)/\(folder)/\(chapter.hash)/\($0)") }
    }
}
