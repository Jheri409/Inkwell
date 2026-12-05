import SwiftUI
import SwiftData

/// Newest chapters for everything in the library.
struct UpdatesView: View {
    @Query(filter: #Predicate<SavedManga> { $0.inLibrary }) private var library: [SavedManga]

    @State private var chapters: [Chapter] = []
    @State private var loading = false
    @State private var error: String?
    @State private var loadedIDs: Set<String> = []

    private var libraryByID: [String: SavedManga] {
        Dictionary(library.map { ($0.mangaID, $0) }, uniquingKeysWith: { a, _ in a })
    }

    var body: some View {
        NavigationStack {
            Group {
                if library.isEmpty {
                    ContentUnavailableView(
                        "No updates yet",
                        systemImage: "bell",
                        description: Text("New chapters for manga in your library show up here.")
                    )
                } else if let error, chapters.isEmpty {
                    ErrorView(message: error) { Task { await load() } }
                } else if loading && chapters.isEmpty {
                    ProgressView()
                } else {
                    list
                }
            }
            .navigationTitle("Updates")
            .task(id: Set(library.map(\.mangaID))) {
                let ids = Set(library.map(\.mangaID))
                if ids != loadedIDs { await load() }
            }
        }
    }

    private var list: some View {
        let byID = libraryByID
        return List(chapters) { chapter in
            let mangaID = chapter.mangaID ?? ""
            let saved = byID[mangaID]
            let title = saved?.title ?? chapter.mangaTitle ?? "Unknown"
            NavigationLink {
                MangaDetailView(mangaID: mangaID, title: title, coverURL: saved?.coverURL)
            } label: {
                HStack {
                    MangaRow(
                        title: title,
                        coverURL: saved?.coverURL,
                        subtitle: chapter.fullTitle,
                        detail: [chapter.groupName, chapter.date.map { $0.formatted(.relative(presentation: .named)) }]
                            .compactMap { $0 }
                            .joined(separator: " · ")
                    )
                    Spacer()
                    if saved?.isRead(chapter.id) != true {
                        Circle().fill(Color.accentColor).frame(width: 8, height: 8)
                    }
                }
            }
        }
        .listStyle(.plain)
        .refreshable { await load() }
    }

    private func load() async {
        let ids = library.map(\.mangaID)
        guard !ids.isEmpty else { chapters = []; return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            chapters = try await MangaDexAPI.shared.latestChapters(mangaIDs: ids)
            loadedIDs = Set(ids)
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }
}
