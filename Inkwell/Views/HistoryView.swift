import SwiftUI
import SwiftData

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<SavedManga> { $0.lastReadAt != nil },
           sort: [SortDescriptor(\SavedManga.lastReadAt, order: .reverse)])
    private var history: [SavedManga]

    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Group {
                if history.isEmpty {
                    ContentUnavailableView(
                        "Nothing read yet",
                        systemImage: "clock",
                        description: Text("Chapters you open show up here so you can pick up where you left off.")
                    )
                } else {
                    List {
                        ForEach(history) { item in
                            NavigationLink {
                                MangaDetailView(mangaID: item.mangaID, title: item.title, coverURL: item.coverURL)
                            } label: {
                                MangaRow(
                                    title: item.title,
                                    coverURL: item.coverURL,
                                    subtitle: [item.lastChapterLabel, "Page \(item.lastPage + 1)"]
                                        .compactMap { $0 }
                                        .joined(separator: " · "),
                                    detail: item.lastReadAt?.formatted(.relative(presentation: .named))
                                )
                            }
                        }
                        .onDelete { offsets in
                            for i in offsets { remove(history[i]) }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("History")
            .toolbar {
                if !history.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Clear") { confirmClear = true }
                    }
                }
            }
            .confirmationDialog("Clear all reading history?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear History", role: .destructive) { history.forEach(remove) }
            } message: {
                Text("Library entries are kept, but resume positions are lost.")
            }
        }
    }

    private func remove(_ item: SavedManga) {
        if item.inLibrary {
            item.lastReadAt = nil
            item.lastChapterID = nil
            item.lastChapterLabel = nil
            item.lastPage = 0
        } else {
            context.delete(item)
        }
        try? context.save()
    }
}
