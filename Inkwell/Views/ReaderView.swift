import SwiftUI
import SwiftData

struct ReaderTarget: Identifiable {
    let id = UUID()
    let mangaID: String
    let mangaTitle: String
    let coverURL: URL?
    let chapters: [Chapter]   // reading order, oldest first
    let startIndex: Int
    let startPage: Int
}

struct ReaderView: View {
    let target: ReaderTarget

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(Prefs.readerModeKey) private var mode: ReaderMode = .vertical
    @AppStorage(Prefs.dataSaverKey) private var dataSaver = false

    @State private var index: Int
    @State private var pages: [URL] = []
    @State private var currentPage = 0
    @State private var pendingStartPage: Int?
    @State private var loading = false
    @State private var error: String?
    @State private var showControls = true
    @State private var sliderPage: Double = 0

    init(target: ReaderTarget) {
        self.target = target
        _index = State(initialValue: target.startIndex)
        _pendingStartPage = State(initialValue: target.startPage)
    }

    private var chapter: Chapter { target.chapters[index] }
    private var hasNext: Bool { index + 1 < target.chapters.count }
    private var hasPrevious: Bool { index > 0 }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if loading {
                ProgressView().tint(.white)
            } else if let error {
                VStack(spacing: 12) {
                    Text(error).foregroundStyle(.white).multilineTextAlignment(.center)
                    Button("Try again") { Task { await loadChapter() } }.buttonStyle(.borderedProminent)
                }
                .padding()
            } else if !pages.isEmpty {
                switch mode {
                case .vertical: verticalReader
                case .pagedLTR, .pagedRTL: pagedReader
                }
            }

            if showControls { controls }
        }
        .statusBarHidden(!showControls)
        .persistentSystemOverlays(showControls ? .automatic : .hidden)
        .animation(.easeInOut(duration: 0.2), value: showControls)
        .task(id: "\(index)-\(dataSaver)") { await loadChapter() }
        .onChange(of: currentPage) { _, page in
            sliderPage = Double(page)
            saveProgress()
            let upcoming = pages.dropFirst(page + 1).prefix(4)
            Task { await ImagePipeline.shared.prefetch(Array(upcoming)) }
        }
    }

    // MARK: Readers

    private var verticalReader: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { i, url in
                        PageImage(url: url, zoomable: false)
                            .id(i)
                            .onAppear { currentPage = i }
                    }
                    chapterEnd
                        .onAppear { markCurrentChapterRead() }
                }
            }
            .onTapGesture { showControls.toggle() }
            .onAppear {
                if let start = pendingStartPage, start > 0, start < pages.count {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        proxy.scrollTo(start, anchor: .top)
                    }
                }
                pendingStartPage = nil
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private var pagedReader: some View {
        GeometryReader { geo in
            TabView(selection: $currentPage) {
                ForEach(Array(pages.enumerated()), id: \.offset) { i, url in
                    PageImage(url: url, zoomable: true)
                        .environment(\.layoutDirection, .leftToRight)
                        .tag(i)
                }
                chapterEnd
                    .environment(\.layoutDirection, .leftToRight)
                    .tag(pages.count)
                    .onAppear { markCurrentChapterRead() }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .environment(\.layoutDirection, mode == .pagedRTL ? .rightToLeft : .leftToRight)
            .onTapGesture { location in
                handlePagedTap(x: location.x, width: geo.size.width)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            if let start = pendingStartPage, start < pages.count { currentPage = start }
            pendingStartPage = nil
        }
    }

    private var chapterEnd: some View {
        VStack(spacing: 16) {
            Text("End of \(chapter.label)").font(.headline).foregroundStyle(.white)
            if hasNext {
                Button {
                    goTo(index + 1)
                } label: {
                    Label("Next: \(target.chapters[index + 1].label)", systemImage: "chevron.right")
                }
                .buttonStyle(.borderedProminent)
            } else {
                Text("You're all caught up.").foregroundStyle(.gray)
                Button("Close") { dismiss() }.buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 300)
        .padding(.bottom, 40)
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(target.mangaTitle).font(.subheadline.bold()).lineLimit(1)
                    Text(chapter.fullTitle).font(.caption).lineLimit(1).opacity(0.8)
                }
                Spacer()
                Menu {
                    Picker("Reading mode", selection: $mode) {
                        ForEach(ReaderMode.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                    }
                    Toggle("Data saver", isOn: $dataSaver)
                } label: {
                    Image(systemName: "textformat.size").font(.headline)
                }
            }
            .padding()
            .background(.ultraThinMaterial)
            .environment(\.colorScheme, .dark)

            Spacer()

            VStack(spacing: 8) {
                if pages.count > 1 && mode != .vertical {
                    Slider(value: $sliderPage, in: 0...Double(pages.count - 1), step: 1, onEditingChanged: { editing in
                        if !editing { currentPage = Int(sliderPage) }
                    })
                    .environment(\.layoutDirection, mode == .pagedRTL ? .rightToLeft : .leftToRight)
                }
                HStack {
                    Button { goTo(index - 1) } label: {
                        Label("Previous", systemImage: "chevron.left.2")
                    }
                    .disabled(!hasPrevious)
                    Spacer()
                    if !pages.isEmpty {
                        Text("\(min(currentPage, pages.count - 1) + 1) / \(pages.count)")
                            .font(.caption.monospacedDigit())
                    }
                    Spacer()
                    Button { goTo(index + 1) } label: {
                        Label("Next", systemImage: "chevron.right.2")
                    }
                    .disabled(!hasNext)
                }
                .labelStyle(.iconOnly)
                .font(.title3)
            }
            .padding()
            .background(.ultraThinMaterial)
            .environment(\.colorScheme, .dark)
        }
        .foregroundStyle(.white)
        .tint(.white)
        .transition(.opacity)
    }

    // MARK: Logic

    private func handlePagedTap(x: CGFloat, width: CGFloat) {
        let zone = x / max(width, 1)
        guard zone < 0.3 || zone > 0.7 else { showControls.toggle(); return }
        // The left edge moves backward in LTR and forward in RTL.
        let forward = (zone > 0.7) != (mode == .pagedRTL)
        let next = currentPage + (forward ? 1 : -1)
        if next >= 0 && next <= pages.count {
            withAnimation { currentPage = next }
        }
    }

    private func goTo(_ newIndex: Int) {
        guard target.chapters.indices.contains(newIndex) else { return }
        pendingStartPage = nil
        index = newIndex
    }

    private func loadChapter() async {
        loading = true
        error = nil
        pages = []
        currentPage = 0
        do {
            let response = try await MangaDexAPI.shared.pages(chapterID: chapter.id)
            pages = response.pageURLs(dataSaver: dataSaver)
            if pages.isEmpty { error = "This chapter has no pages on MangaDex." }
            await ImagePipeline.shared.prefetch(Array(pages.prefix(3)))
            saveProgress()
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    private func record() -> SavedManga {
        context.savedManga(id: target.mangaID, title: target.mangaTitle, coverURL: target.coverURL)
    }

    private func saveProgress() {
        guard !pages.isEmpty else { return }
        let r = record()
        r.lastReadAt = .now
        r.lastChapterID = chapter.id
        r.lastChapterLabel = chapter.label
        r.lastPage = min(currentPage, pages.count - 1)
        if currentPage >= pages.count - 1 { r.setRead(chapter.id, true) }
    }

    private func markCurrentChapterRead() {
        record().setRead(chapter.id, true)
        try? context.save()
    }
}

/// A single manga page; sized to its image's aspect ratio, with retry on failure.
struct PageImage: View {
    let url: URL
    let zoomable: Bool

    @State private var image: UIImage?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        Group {
            if let image {
                if zoomable {
                    ZoomableImage(image: image)
                } else {
                    Image(uiImage: image).resizable().scaledToFit()
                }
            } else if failed {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                    Text("Couldn't load this page")
                    Button("Retry") { failed = false; attempt += 1 }.buttonStyle(.bordered)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 400)
            } else {
                ProgressView()
                    .tint(.white)
                    .frame(maxWidth: .infinity, minHeight: zoomable ? nil : 500)
                    .frame(maxHeight: zoomable ? CGFloat.infinity : nil)
            }
        }
        .task(id: attempt) {
            do { image = try await ImagePipeline.shared.image(for: url) } catch { failed = !(error is CancellationError) }
        }
    }
}

/// Pinch-to-zoom image backed by UIScrollView, so page swipes still work when not zoomed.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> ZoomScrollView { ZoomScrollView(image: image) }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        if view.imageView.image !== image {
            view.imageView.image = image
            view.setZoomScale(1, animated: false)
        }
    }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()

    init(image: UIImage) {
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 4
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        backgroundColor = .clear
        imageView.contentMode = .scaleAspectFit
        imageView.image = image
        addSubview(imageView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if zoomScale == 1 {
            imageView.frame = bounds
            contentSize = bounds.size
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
}
