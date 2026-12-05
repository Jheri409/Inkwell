import UIKit

/// Downloads, decodes and caches images (memory + disk via URLCache), de-duplicating concurrent requests.
actor ImagePipeline {
    static let shared = ImagePipeline()

    private let memory = NSCache<NSURL, UIImage>()
    private var inFlight: [URL: Task<UIImage, Error>] = [:]
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 32_000_000, diskCapacity: 512_000_000)
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.httpAdditionalHeaders = ["User-Agent": MangaDexAPI.userAgent]
        config.timeoutIntervalForRequest = 45
        session = URLSession(configuration: config)
        memory.totalCostLimit = 200_000_000
    }

    func image(for url: URL) async throws -> UIImage {
        if let cached = memory.object(forKey: url as NSURL) { return cached }
        if let existing = inFlight[url] { return try await existing.value }

        let session = self.session
        let task = Task.detached(priority: .userInitiated) { () throws -> UIImage in
            let (data, response) = try await session.data(from: url)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                throw APIError.badStatus(http.statusCode)
            }
            guard let image = UIImage(data: data) else { throw URLError(.cannotDecodeContentData) }
            return image.preparingForDisplay() ?? image
        }
        inFlight[url] = task
        defer { inFlight[url] = nil }

        let image = try await task.value
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        memory.setObject(image, forKey: url as NSURL, cost: cost)
        return image
    }

    func prefetch(_ urls: [URL]) {
        for url in urls where memory.object(forKey: url as NSURL) == nil && inFlight[url] == nil {
            Task { _ = try? await self.image(for: url) }
        }
    }

    func clear() {
        memory.removeAllObjects()
        session.configuration.urlCache?.removeAllCachedResponses()
    }
}
