import SwiftUI
import SwiftData

struct LibraryView: View {
    enum SortOrder: String, CaseIterable, Identifiable {
        case title, recentlyRead, recentlyAdded
        var id: String { rawValue }
        var title: String {
            switch self {
            case .title: "Title"
            case .recentlyRead: "Recently read"
            case .recentlyAdded: "Recently added"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<SavedManga> { $0.inLibrary }) private var items: [SavedManga]
    @AppStorage("librarySort") private var sort: SortOrder = .recentlyRead
    @State private var filter = ""

    private var visible: [SavedManga] {
        let filtered = filter.isEmpty ? items : items.filter { $0.title.localizedCaseInsensitiveContains(filter) }
        switch sort {
        case .title:
            return filtered.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .recentlyRead:
            return filtered.sorted { ($0.lastReadAt ?? .distantPast) > ($1.lastReadAt ?? .distantPast) }
        case .recentlyAdded:
            return filtered.sorted { ($0.addedAt ?? .distantPast) > ($1.addedAt ?? .distantPast) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView(
                        "Your library is empty",
                        systemImage: "books.vertical",
                        description: Text("Find something in Browse and tap Add to Library.")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: mangaGridColumns, spacing: 16) {
                            ForEach(visible) { item in
                                NavigationLink {
                                    MangaDetailView(mangaID: item.mangaID, title: item.title, coverURL: item.coverURL)
                                } label: {
                                    MangaGridCell(title: item.title, coverURL: item.coverURL)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Remove from Library", systemImage: "heart.slash", role: .destructive) {
                                        item.inLibrary = false
                                        try? context.save()
                                    }
                                }
                            }
                        }
                        .padding()
                    }
                    .searchable(text: $filter, prompt: "Filter library")
                }
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort by", selection: $sort) {
                            ForEach(SortOrder.allCases) { Text($0.title).tag($0) }
                        }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                }
            }
        }
    }
}
