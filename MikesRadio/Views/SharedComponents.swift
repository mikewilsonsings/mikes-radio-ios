import SafariServices
import SwiftUI
import UIKit

// MARK: - Reusable Neon Surfaces & Buttons

struct NeonCard<Content: View>: View {
    var borderColor: Color = ClubTheme.accentViolet.opacity(0.45)
    var fillColor: Color = ClubTheme.surfaceCard
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fillColor)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(borderColor, lineWidth: 1)
        )
    }
}

struct NeonPillButton: View {
    let title: String
    var primary: Bool = false
    var accentBorder: Color? = nil
    var height: CGFloat = 40
    var fullWidth: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .frame(height: height)
                .background {
                    if primary {
                        ClubTheme.ctaGradient
                    } else {
                        ClubTheme.surfaceElevated
                    }
                }
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(
                        accentBorder ?? (primary ? ClubTheme.accentNeon.opacity(0.8) : ClubTheme.accentViolet.opacity(0.55)),
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(.plain)
    }
}

struct SectionHeaderLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .heavy))
            .tracking(0.8)
            .foregroundColor(ClubTheme.accentNeon)
            .padding(.top, 6)
    }
}

struct HubSheetHeader: View {
    let title: String
    let subtitle: String
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Capsule()
                .fill(ClubTheme.accentViolet.opacity(0.55))
                .frame(width: 42, height: 4)
                .padding(.top, 8)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundColor(ClubTheme.textMuted)
                        .lineLimit(1)
                }
                Spacer()
                Button(action: onClose) {
                    Text("✕")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(ClubTheme.cyanPillGradient)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(ClubTheme.accentNeon.opacity(0.75), lineWidth: 1))
                }
            }
            .padding(.horizontal, 14)
        }
    }
}

// MARK: - Circular Avatar View (Photo + Deterministic Initials Fallback)

struct ClubAvatarView: View {
    let displayName: String
    var explicitUrl: String = ""
    var isMod: Bool = false
    var size: CGFloat = 36
    var borderColor: Color = ClubTheme.accentNeon.opacity(0.75)
    var borderWidth: CGFloat = 1.5

    @ObservedObject private var loader = ClubAvatarLoader.shared
    @State private var image: UIImage?

    var body: some View {
        let pair = ClubTheme.accentPair(for: displayName, isMod: isMod)
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing))

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .clipShape(Circle())
                    .padding(borderWidth)
            } else {
                Text(ClubAvatarLoader.twoLetterInitials(displayName))
                    .font(.system(size: max(10, size * 0.36), weight: .heavy))
                    .foregroundColor(.white)
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(borderColor, lineWidth: borderWidth))
        .task(id: "\(displayName)|\(explicitUrl)|\(loader.mapVersion)") {
            let resolved = loader.resolveUrl(username: displayName, explicitUrl: explicitUrl)
            if let cached = loader.cachedImage(for: resolved) {
                image = cached
            } else {
                image = await loader.loadAvatar(username: displayName, explicitUrl: explicitUrl)
            }
        }
    }
}

// MARK: - Animated GIF / WebP UIImageView Wrapper

struct AnimatedImageContainer: UIViewRepresentable {
    let image: UIImage
    var contentMode: UIView.ContentMode = .scaleAspectFit

    func makeUIView(context: Context) -> UIImageView {
        let iv = UIImageView()
        iv.contentMode = contentMode
        iv.clipsToBounds = true
        iv.backgroundColor = .clear
        iv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        iv.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return iv
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {
        uiView.contentMode = contentMode
        uiView.image = image
    }
}

struct GifBubbleCardView: View {
    let match: GifMatch
    var maxHeight: CGFloat = 170
    let onTapOpen: (String) -> Void

    @State private var animatedImage: UIImage?
    @State private var failed = false
    @State private var resolvedProvider: String = ""

    var body: some View {
        Button {
            onTapOpen(match.originalUrl)
        } label: {
            ZStack(alignment: .bottomTrailing) {
                if let animatedImage {
                    AnimatedImageContainer(image: animatedImage, contentMode: .scaleAspectFit)
                        .frame(maxWidth: 250, maxHeight: maxHeight)
                        .frame(minHeight: 90)
                } else if failed {
                    Text(match.kind == .share ? "🔗 \(match.originalUrl)" : "🎞️ Open \(match.provider) GIF ↗")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(ClubTheme.accentNeon)
                        .padding(10)
                } else {
                    HStack(spacing: 6) {
                        ProgressView().tint(ClubTheme.accentNeon)
                        Text("🎞️ Loading \(match.provider) GIF...")
                            .font(.system(size: 11.5))
                            .foregroundColor(ClubTheme.textSoft)
                    }
                    .padding(12)
                }

                if animatedImage != nil {
                    Text(resolvedProvider.isEmpty ? match.provider : resolvedProvider)
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.65))
                        .clipShape(Capsule())
                        .padding(6)
                }
            }
            .background(Color(hex: 0x0D0722, alpha: 0.85))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(ClubTheme.accentNeon.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .task(id: match.id) {
            var targetUrl = match.mediaUrl
            var prov = match.provider
            if match.kind == .share {
                if let resolved = await ClubGifManager.shared.resolveShareUrl(match.originalUrl) {
                    targetUrl = resolved.mediaUrl
                    prov = resolved.provider
                } else {
                    failed = true
                    return
                }
            }
            resolvedProvider = prov
            if let data = await ClubGifMediaCache.shared.fetchBytes(for: targetUrl),
               let decoded = await Task.detached(priority: .utility, operation: {
                   ClubGifManager.decodeAnimatedImage(from: data, maxDimension: 480)
               }).value {
                animatedImage = decoded
            } else {
                failed = true
            }
        }
    }
}

// MARK: - Live ModBot Video Feed Card (Shared by Casino Games, Trivia, Icebreaker & ModBot Shop)

struct ModBotVideoCardView: View {
    @ObservedObject var router: ClubActionRouter
    var videoHeight: CGFloat = 180
    var onOpenLounge: () -> Void

    @State private var expanded = true

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                if router.modBotVideoFrame != nil {
                    Text("● LIVE VIDEO • \(router.modBotVideoLabel)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(ClubTheme.accentGreen)
                        .lineLimit(1)
                } else {
                    Text("⏳ \(router.modBotVideoStatus)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(ClubTheme.accentGold)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    expanded.toggle()
                    router.setModBotVideoFeedActive(expanded)
                } label: {
                    Text(expanded ? "▾ Hide" : "▸ Video")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(ClubTheme.surfaceElevated)
                        .clipShape(Capsule())
                }
                Button(action: onOpenLounge) {
                    Text("📺 Lounge")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(ClubTheme.cyanPillGradient)
                        .clipShape(Capsule())
                }
            }

            if expanded {
                ZStack {
                    Color(hex: 0x070312)
                    if let frame = router.modBotVideoFrame {
                        Image(uiImage: frame)
                            .resizable()
                            .scaledToFit()
                    } else {
                        VStack(spacing: 6) {
                            ProgressView().tint(ClubTheme.accentNeon)
                            Text("Waiting for ModBot Live Stream...")
                                .font(.system(size: 11.5))
                                .foregroundColor(ClubTheme.textMuted)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: videoHeight)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(ClubTheme.accentViolet.opacity(0.45), lineWidth: 1)
                )
            }
        }
        .padding(10)
        .background(ClubTheme.surfaceCard)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(ClubTheme.accentNeon.opacity(0.4), lineWidth: 1)
        )
        .onAppear { router.setModBotVideoFeedActive(expanded) }
        .onDisappear { router.setModBotVideoFeedActive(false) }
    }
}

// MARK: - Native UIKit Wrappers (Safari Checkout & Share Sheet)

struct SafariViewControllerWrapper: UIViewControllerRepresentable {
    let url: URL
    var onDismiss: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(onDismiss: onDismiss) }

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.preferredBarTintColor = UIColor(red: 11/255, green: 5/255, blue: 27/255, alpha: 1)
        vc.preferredControlTintColor = UIColor(red: 0, green: 229/255, blue: 1, alpha: 1)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let onDismiss: (() -> Void)?
        init(onDismiss: (() -> Void)?) { self.onDismiss = onDismiss }
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
            onDismiss?()
        }
    }
}

struct ShareSheetWrapper: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct ToastBannerView: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(hex: 0x160D2E, alpha: 0.96))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.85), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.45), radius: 10, y: 4)
            .padding(.horizontal, 20)
    }
}
