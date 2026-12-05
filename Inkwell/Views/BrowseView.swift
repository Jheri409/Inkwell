import SwiftUI

struct BrowseView: View {
    @AppStorage(Prefs.languageKey) private var language = "en"

    @State private var sort: MangaDexAPI.Sort = .popular
    @State private var query = ""
    @State private var submittedQuery = ""
    @State private var results: [Manga] = []
    @State private var total = 0
    @State private var loading = false
    @State private var error: String?
    @State private var generation = 0

    var body: some View {
        NavigationStack {
            Group {
                if let error, results.isEmpty {
                    ErrorView(message: error) { Task { await reload() } }
                } else if !loading && results.isEmpty && !submittedQuery.isEmpty {
                    ContentUnavailableView.search(text: submittedQuery)
                } else {
                    grid
                }
            }
            .navigationTitle(submittedQuery.isEmpty ? sort.title : "Results")
            .searchable(text: $query, prompt: "Search MangaDex")
            .onSubmit(of: .search) {
                submittedQuery = query.trimmingCharacters(in: .whitespaces)
                Task { await reload() }
            }
            .onChange(of: query) { _, newValue in
                if newValue.isEmpty && !submittedQuery.isEmpty {
                    submittedQuery = ""
                    Task { await reload() }
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort", selection: $sort) {
                            ForEach(MangaDexAPI.Sort.allCases) { Text($0.title).tag($0) }
                        }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                    .disabled(!submittedQuery.isEmpty)
                }
            }
            .onChange(of: sort) { Task { await reload() } }
            .onChange(of: language) { Task { await reload() } }
            .task { if results.isEmpty { await reload() } }
        }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: mangaGridColumns, spacing: 16) {
                ForEach(results) { manga in
                    NavigationLink {
                        MangaDetailView(manga: manga)
                    } label: {
                        MangaGridCell(title: manga.displayTitle, coverURL: manga.coverURL())
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        if manga.id == results.last?.id { Task { await loadMore() } }
                    }
                }
            }
            .padding()

            if loading { ProgressView().padding() }
        }
        .refreshable { await reload() }
    }

    private func reload() async {
        generation += 1
        results = []
        total = 0
        error = nil
        await fetch(offset: 0, generation: generation)
    }

    private func loadMore() async {
        guard !loading, results.count < total else { return }
        await fetch(offset: results.count, generation: generation)
    }

    private func fetch(offset: Int, generation gen: Int) async {
        loading = true
        defer { if gen == generation { loading = false } }
        do {
            let page = try await MangaDexAPI.shared.searchManga(title: submittedQuery, sort: sort, offset: offset)
            guard gen == generation else { return }
            let known = Set(results.map(\.id))
            results += page.data.filter { !known.contains($0.id) }
            total = page.total
        } catch {
            guard gen == generation, !(error is CancellationError) else { return }
            self.error = error.localizedDescription
        }
    }
}
