import SwiftUI

/// Loads an image through `ImagePipeline` and fills its frame.
struct RemoteImage: View {
    let url: URL?
    var contentMode: ContentMode = .fill

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if failed {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .task(id: url) {
            image = nil
            failed = false
            guard let url else { failed = true; return }
            do { image = try await ImagePipeline.shared.image(for: url) } catch { failed = true }
        }
    }
}

struct CoverView: View {
    let url: URL?
    var cornerRadius: CGFloat = 8

    var body: some View {
        Rectangle()
            .fill(Color(.secondarySystemBackground))
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay { RemoteImage(url: url) }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

struct MangaGridCell: View {
    let title: String
    let coverURL: URL?
    var badge: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverView(url: coverURL)
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text("\(badge)")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor))
                            .padding(6)
                    }
                }
            Text(title)
                .font(.caption.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading)
        }
    }
}

struct MangaRow: View {
    let title: String
    let coverURL: URL?
    let subtitle: String?
    var detail: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            CoverView(url: coverURL, cornerRadius: 6)
                .frame(width: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(2)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
                if let detail { Text(detail).font(.caption2).foregroundStyle(.tertiary) }
            }
        }
        .padding(.vertical, 2)
    }
}

let mangaGridColumns = [GridItem(.adaptive(minimum: 105, maximum: 160), spacing: 12)]

struct ErrorView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Something went wrong", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try again", action: retry).buttonStyle(.borderedProminent)
        }
    }
}
