import SwiftUI
import SwiftData

struct MangaDetailView: View {
    let mangaID: String
    let fallbackTitle: String
    let fallbackCover: URL?

    @Environment(\.modelContext) private var context
    @Query private var saved: [SavedManga]

    @State private var manga: Manga?
    @State private var chapters: [Chapter] = []
    @State private var loading = false
    @State private var error: String?
    @State private var newestFirst = true
    @State private var showFullDescription = false
    @State private var reader: ReaderTarget?

    init(mangaID: String, title: String, coverURL: URL?) {
        self.mangaID = mangaID
        self.fallbackTitle = title
        self.fallbackCover = coverURL
        _saved = Query(filter: #Predicate<SavedManga> { $0.mangaID == mangaID })
    }

    init(manga: Manga) {
        self.init(mangaID: manga.id, title: manga.displayTitle, coverURL: manga.coverURL())
        _manga = State(initialValue: manga)
    }

    private var record: SavedManga? { saved.first }
    private var title: String { manga?.displayTitle ?? fallbackTitle }
    private var coverURL: URL? { manga?.coverURL() ?? fallbackCover }
    private var displayedChapters: [Chapter] { newestFirst ? chapters.reversed() : chapters }

    var body: some View {
        List {
            Section { header }
                .listRowSeparator(.hidden)

            Section {
                if loading && chapters.isEmpty {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if let error, chapters.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(error).foregroundStyle(.secondary)
                        Button("Try again") { Task { await load() } }
                    }
                } else if chapters.isEmpty {
                    Text("No chapters available in your language.")
                        .foregroundStyle(.secondary)
                }
                ForEach(displayedChapters) { chapter in
                    chapterRow(chapter)
                }
            } header: {
                HStack {
                    Text("\(chapters.count) chapters")
                    Spacer()
                    Button {
                        newestFirst.toggle()
                    } label: {
                        Label(newestFirst ? "Newest first" : "Oldest first", systemImage: "arrow.up.arrow.down")
                            .font(.caption)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: URL(string: "https://mangadex.org/title/\(mangaID)")!)
            }
        }
        .refreshable { await load() }
        .task { if chapters.isEmpty { await load() } }
        .fullScreenCover(item: $reader) { target in
            ReaderView(target: target)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                CoverView(url: manga?.coverURL(size: 512) ?? coverURL)
                    .frame(width: 120)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.title3.bold())
                    if let manga {
                        if !manga.creators.isEmpty {
                            Text(manga.creators.joined(separator: ", "))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Text(metaLine(manga)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    toggleLibrary()
                } label: {
                    Label(record?.inLibrary == true ? "In Library" : "Add to Library",
                          systemImage: record?.inLibrary == true ? "heart.fill" : "heart")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    continueReading()
                } label: {
                    Label(continueLabel, systemImage: "book")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(chapters.isEmpty)
            }

            if let text = manga?.descriptionText {
                VStack(alignment: .leading, spacing: 4) {
                    Text(markdown(text))
                        .font(.subheadline)
                        .lineLimit(showFullDescription ? nil : 4)
                    Button(showFullDescription ? "Less" : "More") { showFullDescription.toggle() }
                        .font(.caption.bold())
                }
            }

            if let tags = manga?.attributes.tags, !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(tags, id: \.id) { tag in
                            Text(tag.name)
                                .font(.caption)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(Capsule().fill(Color(.secondarySystemBackground)))
                        }
                    }
                }
            }
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 4)
    }

    private func chapterRow(_ chapter: Chapter) -> some View {
        let read = record?.isRead(chapter.id) == true
        return Button {
            open(chapter, page: record?.lastChapterID == chapter.id ? record?.lastPage ?? 0 : 0)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(chapter.fullTitle)
                        .font(.subheadline)
                        .foregroundStyle(read ? Color.secondary : Color.primary)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        if let group = chapter.groupName { Text(group) }
                        if let date = chapter.date { Text(date, style: .date) }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                if record?.lastChapterID == chapter.id {
                    Image(systemName: "bookmark.fill").foregroundStyle(Color.accentColor)
                }
            }
        }
        .tint(.primary)
        .swipeActions(edge: .leading) {
            Button(read ? "Unread" : "Read") { setRead([chapter], !read) }
                .tint(read ? Color.gray : Color.accentColor)
        }
        .contextMenu {
            Button(read ? "Mark as unread" : "Mark as read") { setRead([chapter], !read) }
            Button("Mark previous as read") {
                if let index = chapters.firstIndex(of: chapter) { setRead(Array(chapters[..<index]), true) }
            }
        }
    }

    // MARK: Actions

    private var continueLabel: String {
        if let id = record?.lastChapterID, let chapter = chapters.first(where: { $0.id == id }) {
            return "Resume \(chapter.label)"
        }
        return "Start reading"
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            async let fetchedManga = MangaDexAPI.shared.manga(id: mangaID)
            async let fetchedChapters = MangaDexAPI.shared.chapters(mangaID: mangaID)
            let (m, c) = try await (fetchedManga, fetchedChapters)
            manga = m
            chapters = c
            if let record {
                record.title = m.displayTitle
                record.coverURLString = m.coverURL()?.absoluteString
            }
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func toggleLibrary() {
        let r = context.savedManga(id: mangaID, title: title, coverURL: coverURL)
        r.inLibrary.toggle()
        r.addedAt = r.inLibrary ? .now : nil
        try? context.save()
    }

    private func setRead(_ list: [Chapter], _ read: Bool) {
        let r = context.savedManga(id: mangaID, title: title, coverURL: coverURL)
        for chapter in list { r.setRead(chapter.id, read) }
        try? context.save()
    }

    private func continueReading() {
        if let id = record?.lastChapterID, let chapter = chapters.first(where: { $0.id == id }) {
            open(chapter, page: record?.lastPage ?? 0)
        } else if let firstUnread = chapters.first(where: { record?.isRead($0.id) != true }) {
            open(firstUnread, page: 0)
        } else if let first = chapters.first {
            open(first, page: 0)
        }
    }

    private func open(_ chapter: Chapter, page: Int) {
        guard let index = chapters.firstIndex(of: chapter) else { return }
        reader = ReaderTarget(mangaID: mangaID, mangaTitle: title, coverURL: coverURL,
                              chapters: chapters, startIndex: index, startPage: page)
    }

    private func metaLine(_ manga: Manga) -> String {
        var parts: [String] = []
        if let status = manga.attributes.status { parts.append(status.capitalized) }
        if let year = manga.attributes.year { parts.append(String(year)) }
        if let rating = manga.attributes.contentRating, rating != "safe" { parts.append(rating.capitalized) }
        return parts.joined(separator: " · ")
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
