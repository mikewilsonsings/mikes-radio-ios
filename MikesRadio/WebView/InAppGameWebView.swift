import SwiftUI
import UIKit
import WebKit

struct InAppGameOverlayView: View {
    @ObservedObject var router: ClubActionRouter
    @State private var reloadToken = UUID()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("🕹️ \(router.inAppGameTitle)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Spacer()
                Button {
                    reloadToken = UUID()
                } label: {
                    Text("↻")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(ClubTheme.surfaceCard)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(ClubTheme.accentViolet.opacity(0.6), lineWidth: 1))
                }
                if let url = router.inAppGameURL {
                    Button {
                        router.openExternalUrl(url)
                    } label: {
                        Text("↗")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(ClubTheme.surfaceCard)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(ClubTheme.accentViolet.opacity(0.6), lineWidth: 1))
                    }
                }
                Button {
                    router.closeInAppGame()
                } label: {
                    Text("✕ Club")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(ClubTheme.cyanPillGradient)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(ClubTheme.accentNeon.opacity(0.8), lineWidth: 1))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 52)
            .background(ClubTheme.barBg)

            if let url = router.inAppGameURL {
                GameWebViewRepresentable(url: url, reloadToken: reloadToken)
                    .id(reloadToken)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .background(ClubTheme.bgDeep.ignoresSafeArea())
    }
}

private struct GameWebViewRepresentable: UIViewRepresentable {
    let url: URL
    let reloadToken: UUID

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.uiDelegate = context.coordinator
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 6/255, green: 3/255, blue: 16/255, alpha: 1)
        wv.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

        var req = URLRequest(url: url)
        req.setValue("https://club.mikesradio.com/", forHTTPHeaderField: "Referer")
        wv.load(req)
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKUIDelegate {
        func webView(
            _ webView: WKWebView,
            requestMediaCapturePermissionFor origin: WKSecurityOrigin,
            initiatedByFrame frame: WKFrameInfo,
            type: WKMediaCaptureType,
            decisionHandler: @escaping (WKPermissionDecision) -> Void
        ) {
            decisionHandler(.grant)
        }
    }
}
