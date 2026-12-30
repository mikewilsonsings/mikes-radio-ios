import SwiftUI
import UIKit

struct InlineGifPickerView: View {
    var compact: Bool = false
    var onSelectGif: (GifItem) -> Void
    var onClose: () -> Void

    @State private var config: GifProviderConfig = .fallback
    @State private var selectedProvider: String = "klipy"
    @State private var searchText: String = ""
    @State private var items: [GifItem] = []
    @State private var currentPage: Int = 1
    @State private var hasNext: Bool = false
    @State private var isLoading: Bool = false
    @State private var searchTask: Task<Void, Never>?
    @State private var fetchSeq: Int = 0

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 6), count: compact ? 2 : 3)
    }

    var body: some View {
        VStack(spacing: 6) {
            // Provider tabs + Close
            HStack(spacing: 6) {
                ForEach(config.providers, id: \.self) { prov in
                    let isSelected = selectedProvider == prov
                    Button {
                        selectedProvider = prov
                        loadPage(1, append: false)
                    } label: {
                        Text(providerDisplayName(prov))
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                            .background {
                                if isSelected {
                                    LinearGradient(colors: [Color(hex: 0x6200EA), Color(hex: 0x00B0FF)], startPoint: .leading, endPoint: .trailing)
                                } else {
                                    ClubTheme.surfaceElevated
                                }
                            }
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(isSelected ? ClubTheme.accentNeon : ClubTheme.accentViolet.opacity(0.4), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button(action: onClose) {
                    Text("✕")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 28, height: 28)
                        .background(ClubTheme.surfaceElevated)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }

            // Search bar
            HStack(spacing: 6) {
                TextField(
                    config.liveSearchEnabled ? "Search KLIPY / GIPHY GIFs..." : "Filter curated GIFs...",
                    text: $searchText
                )
                .font(.system(size: 13))
                .foregroundColor(.white)
                .submitLabel(.search)
                .onSubmit { loadPage(1, append: false) }
                .onChange(of: searchText) { newVal in
                    if newVal.count > 80 { searchText = String(newVal.prefix(80)) }
                    searchTask?.cancel()
                    searchTask = Task {
                        try? await Task.sleep(nanoseconds: 340_000_000)
                        guard !Task.isCancelled else { return }
                        await MainActor.run { loadPage(1, append: false) }
                    }
                }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                        loadPage(1, append: false)
                    } label: {
                        Text("✕")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(ClubTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(ClubTheme.bgDark)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(ClubTheme.accentViolet.opacity(0.5), lineWidth: 1))

            // Grid
            ScrollView {
                if isLoading && items.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView().tint(ClubTheme.accentNeon).padding(24)
                        Spacer()
                    }
                } else if items.isEmpty {
                    Text("No GIFs found.")
                        .font(.system(size: 12))
                        .foregroundColor(ClubTheme.textMuted)
                        .padding(20)
                } else {
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(items) { item in
                            GifPickerTileView(item: item, height: compact ? 74 : 88) {
                                onSelectGif(item)
                            }
                        }
                    }

                    if hasNext && currentPage < 20 {
                        Button {
                            loadPage(currentPage + 1, append: true)
                        } label: {
                            Text(isLoading ? "Loading..." : "Load more GIFs")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(ClubTheme.accentNeon)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                                .background(ClubTheme.surfaceElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 6)
                    }
                }
            }
            .frame(height: compact ? 168 : 218)
        }
        .padding(8)
        .background(Color(hex: 0x110824))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(ClubTheme.accentNeon.opacity(0.45), lineWidth: 1)
        )
        .task {
            let cfg = await ClubGifManager.shared.fetchConfig()
            config = cfg
            selectedProvider = cfg.defaultProvider
            loadPage(1, append: false)
        }
    }

    private func providerDisplayName(_ raw: String) -> String {
        switch raw.lowercased() {
        case "klipy": return "KLIPY"
        case "giphy": return "GIPHY"
        case "curated": return "Curated"
        default: return raw.capitalized
        }
    }

    private func loadPage(_ page: Int, append: Bool) {
        fetchSeq += 1
        let seq = fetchSeq
        isLoading = true
        let prov = selectedProvider
        let query = searchText
        Task {
            let res = await ClubGifManager.shared.fetchGifs(provider: prov, query: query, page: page)
            await MainActor.run {
                guard seq == fetchSeq else { return }
                isLoading = false
                currentPage = page
                hasNext = res.hasNext
                if append {
                    let existing = Set(items.map(\.id))
                    items.append(contentsOf: res.items.filter { !existing.contains($0.id) })
                } else {
                    items = res.items
                }
            }
        }
    }
}

private struct GifPickerTileView: View {
    let item: GifItem
    let height: CGFloat
    let onTap: () -> Void

    @State private var image: UIImage?

    var body: some View {
        Button(action: onTap) {
            ZStack {
                Color(hex: 0x0A0514)
                if let image {
                    AnimatedImageContainer(image: image, contentMode: .scaleAspectFill)
                } else {
                    ProgressView().scaleEffect(0.7).tint(ClubTheme.accentViolet)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(ClubTheme.accentViolet.opacity(0.35), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .task(id: item.previewUrl) {
            if let data = await ClubGifMediaCache.shared.fetchBytes(for: item.previewUrl),
               let decoded = await Task.detached(priority: .utility, operation: {
                   ClubGifManager.decodeAnimatedImage(from: data, maxDimension: 260)
               }).value {
                image = decoded
            }
        }
    }
}
