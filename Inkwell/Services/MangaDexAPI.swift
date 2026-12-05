import Foundation

enum APIError: LocalizedError {
    case badURL
    case badStatus(Int)

    var errorDescription: String? {
        switch self {
        case .badURL: "Invalid request."
        case .badStatus(429): "MangaDex is rate limiting requests. Try again in a moment."
        case .badStatus(let code): "MangaDex returned an error (HTTP \(code))."
        }
    }
}

/// MangaDex allows roughly 5 requests per second per client; space requests out.
actor RequestThrottle {
    private var next = Date.distantPast
    private let interval: TimeInterval

    init(interval: TimeInterval) { self.interval = interval }

    func wait() async {
        let now = Date()
        let slot = max(now, next)
        next = slot.addingTimeInterval(interval)
        let delay = slot.timeIntervalSince(now)
        if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
    }
}

final class MangaDexAPI {
    static let shared = MangaDexAPI()
    static let userAgent = "Inkwell/1.0 (iOS)"

    enum Sort: String, CaseIterable, Identifiable {
        case popular, latest, rating, newest

        var id: String { rawValue }

        var title: String {
            switch self {
            case .popular: "Popular"
            case .latest: "Latest updates"
            case .rating: "Top rated"
            case .newest: "Recently added"
            }
        }

        var queryItem: URLQueryItem {
            switch self {
            case .popular: URLQueryItem(name: "order[followedCount]", value: "desc")
            case .latest: URLQueryItem(name: "order[latestUploadedChapter]", value: "desc")
            case .rating: URLQueryItem(name: "order[rating]", value: "desc")
            case .newest: URLQueryItem(name: "order[createdAt]", value: "desc")
            }
        }
    }

    private let base = URL(string: "https://api.mangadex.org")!
    private let session: URLSession
    private let decoder: JSONDecoder
    private let throttle = RequestThrottle(interval: 0.25)

    init() {
        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = ["User-Agent": Self.userAgent]
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    // MARK: Endpoints

    func searchManga(title: String?, sort: Sort, offset: Int, limit: Int = 30) async throws -> MDList<Manga> {
        var query = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "hasAvailableChapters", value: "true"),
            URLQueryItem(name: "availableTranslatedLanguage[]", value: Prefs.language),
        ]
        query += mangaIncludes + ratingItems
        if let title, !title.isEmpty {
            query.append(URLQueryItem(name: "title", value: title))
            query.append(URLQueryItem(name: "order[relevance]", value: "desc"))
        } else {
            query.append(sort.queryItem)
        }
        return try await get("manga", query)
    }

    func manga(id: String) async throws -> Manga {
        let response: MDEntity<Manga> = try await get("manga/\(id)", mangaIncludes)
        return response.data
    }

    /// All readable chapters in the preferred language, oldest first.
    func chapters(mangaID: String) async throws -> [Chapter] {
        var all: [Chapter] = []
        var offset = 0
        while true {
            var query = [
                URLQueryItem(name: "limit", value: "500"),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "translatedLanguage[]", value: Prefs.language),
                URLQueryItem(name: "order[chapter]", value: "asc"),
                URLQueryItem(name: "includes[]", value: "scanlation_group"),
                URLQueryItem(name: "includeExternalUrl", value: "0"),
                URLQueryItem(name: "includeEmptyPages", value: "0"),
                URLQueryItem(name: "includeFuturePublishAt", value: "0"),
            ]
            query += ratingItems
            let page: MDList<Chapter> = try await get("manga/\(mangaID)/feed", query)
            all += page.data
            offset += page.data.count
            if page.data.isEmpty || offset >= page.total || offset >= 10_000 { break }
        }
        return all.sorted(by: Self.readingOrder)
    }

    func pages(chapterID: String) async throws -> AtHomeResponse {
        try await get("at-home/server/\(chapterID)")
    }

    /// Newest chapters across the given manga, newest first.
    /// `/chapter` only filters by a single manga, so first find which titles updated most
    /// recently (two batched lookups), then fetch recent chapters for just those.
    func latestChapters(mangaIDs: [String], titles: Int = 30, perTitle: Int = 5) async throws -> [Chapter] {
        var mangaForChapter: [String: String] = [:]
        for chunk in chunks(mangaIDs) {
            var query = chunk.map { URLQueryItem(name: "ids[]", value: $0) }
            query.append(URLQueryItem(name: "limit", value: "100"))
            query += allRatingItems
            let page: MDList<Manga> = try await get("manga", query)
            for manga in page.data {
                if let chapterID = manga.attributes.latestUploadedChapter { mangaForChapter[chapterID] = manga.id }
            }
        }

        var lastUpdate: [String: Date] = [:]
        for chunk in chunks(Array(mangaForChapter.keys)) {
            var query = chunk.map { URLQueryItem(name: "ids[]", value: $0) }
            query.append(URLQueryItem(name: "limit", value: "100"))
            query += allRatingItems
            let page: MDList<Chapter> = try await get("chapter", query)
            for chapter in page.data {
                if let mangaID = mangaForChapter[chapter.id], let date = chapter.date { lastUpdate[mangaID] = date }
            }
        }

        let recent = lastUpdate.sorted { $0.value > $1.value }.prefix(titles).map(\.key)
        var results: [Chapter] = []
        for mangaID in recent {
            var query = [
                URLQueryItem(name: "limit", value: String(perTitle)),
                URLQueryItem(name: "translatedLanguage[]", value: Prefs.language),
                URLQueryItem(name: "order[readableAt]", value: "desc"),
                URLQueryItem(name: "includes[]", value: "scanlation_group"),
                URLQueryItem(name: "includeExternalUrl", value: "0"),
                URLQueryItem(name: "includeEmptyPages", value: "0"),
                URLQueryItem(name: "includeFuturePublishAt", value: "0"),
            ]
            query += allRatingItems
            let page: MDList<Chapter> = try await get("manga/\(mangaID)/feed", query)
            results += page.data
        }
        return results.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    // MARK: Helpers

    static func readingOrder(_ a: Chapter, _ b: Chapter) -> Bool {
        let na = a.number ?? -1, nb = b.number ?? -1
        if na != nb { return na < nb }
        return (a.date ?? .distantPast) < (b.date ?? .distantPast)
    }

    private var mangaIncludes: [URLQueryItem] {
        ["cover_art", "author", "artist"].map { URLQueryItem(name: "includes[]", value: $0) }
    }

    private var ratingItems: [URLQueryItem] {
        Prefs.contentRatings.map { URLQueryItem(name: "contentRating[]", value: $0) }
    }

    /// For lookups of titles the user already saved, which shouldn't vanish if filters change.
    private var allRatingItems: [URLQueryItem] {
        ["safe", "suggestive", "erotica", "pornographic"].map { URLQueryItem(name: "contentRating[]", value: $0) }
    }

    private func chunks(_ ids: [String], size: Int = 100) -> [ArraySlice<String>] {
        stride(from: 0, to: ids.count, by: size).map { ids[$0..<min($0 + size, ids.count)] }
    }

    private func get<T: Decodable>(_ path: String, _ query: [URLQueryItem] = []) async throws -> T {
        guard var components = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw APIError.badURL
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw APIError.badURL }

        await throttle.wait()
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw APIError.badStatus(http.statusCode)
        }
        return try decoder.decode(T.self, from: data)
    }
}
