import Foundation
import SwiftData

/// A manga the user has saved to their library and/or read. One record per MangaDex title.
@Model
final class SavedManga {
    @Attribute(.unique) var mangaID: String
    var title: String
    var coverURLString: String?

    var inLibrary: Bool = false
    var addedAt: Date?

    var lastReadAt: Date?
    var lastChapterID: String?
    var lastChapterLabel: String?
    var lastPage: Int = 0
    var readChapterIDs: [String] = []

    init(mangaID: String, title: String, coverURL: URL?) {
        self.mangaID = mangaID
        self.title = title
        self.coverURLString = coverURL?.absoluteString
    }

    var coverURL: URL? { coverURLString.flatMap(URL.init(string:)) }

    func isRead(_ chapterID: String) -> Bool { readChapterIDs.contains(chapterID) }

    func setRead(_ chapterID: String, _ read: Bool) {
        if read {
            if !readChapterIDs.contains(chapterID) { readChapterIDs.append(chapterID) }
        } else {
            readChapterIDs.removeAll { $0 == chapterID }
        }
    }
}

extension ModelContext {
    func savedManga(id: String) -> SavedManga? {
        var descriptor = FetchDescriptor<SavedManga>(predicate: #Predicate<SavedManga> { $0.mangaID == id })
        descriptor.fetchLimit = 1
        return try? fetch(descriptor).first
    }

    func savedManga(id: String, title: String, coverURL: URL?) -> SavedManga {
        if let existing = savedManga(id: id) { return existing }
        let record = SavedManga(mangaID: id, title: title, coverURL: coverURL)
        insert(record)
        return record
    }
}
