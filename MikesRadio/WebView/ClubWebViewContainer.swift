import SwiftUI
import UIKit
import WebKit

/// Hardware-accelerated 3D Club WKWebView bridging `window.MikesRadioAndroid` to native iOS.
/// Injects a lightweight proxy shim at document start so 100% of club.mikesradio.com's
/// `android-bridge.js`, `radio-player.js`, `room3d-core.js`, `club-auth-hud.js`, and OTA
/// updates work identically on iOS without any website changes.
struct ClubWebViewContainer: UIViewRepresentable {
    @ObservedObject var router: ClubActionRouter

    func makeCoordinator() -> Coordinator {
        Coordinator(router: router)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "mikesRadio")

        let shimScript = WKUserScript(
            source: Self.bridgeShimJS,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        controller.addUserScript(shimScript)
        config.userContentController = controller

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 10/255, green: 5/255, blue: 20/255, alpha: 1)
        wv.scrollView.backgroundColor = UIColor(red: 10/255, green: 5/255, blue: 20/255, alpha: 1)
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.scrollView.bounces = false
        wv.allowsBackForwardNavigationGestures = false
        wv.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1 MikesRadioApp/5.6.2 (iOS)"

        context.coordinator.observeProgress(of: wv)
        router.webView = wv

        let req = URLRequest(url: router.initialLoadURL, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30)
        wv.load(req)
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if router.webView !== uiView {
            router.webView = uiView
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.invalidate()
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "mikesRadio")
    }

    /// Exposes `window.MikesRadioAndroid` on iOS by forwarding all calls to `webkit.messageHandlers.mikesRadio`.
    /// `isNativeRadioEngineAvailable()` returns `true` synchronously just like Android.
    private static let bridgeShimJS: String = """
    (function(){
      if (window.MikesRadioAndroid && window.MikesRadioAndroid.__isIOSBridge) return;
      function send(method, args) {
        try {
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.mikesRadio) {
            window.webkit.messageHandlers.mikesRadio.postMessage({ method: method, args: Array.prototype.slice.call(args) });
          }
        } catch (e) {}
      }
      var methods = [
        'onPreloaderProgress',
        'nativeRadioControl',
        'onModBotVideoFrame',
        'onModBotVideoStatus',
        'onClubStateJson',
        'onAsyncData',
        'onAvatarMapJson',
        'onChatMessage',
        'onUserSignedOn',
        'onLiveEventPopup',
        'onNativeRoute',
        'onNpcDialogue',
        'onSessionEnded',
        'onWebGLFatalCrash',
        'launchGooglePayBundle',
        'openExternalUrl',
        'openLegalDoc',
        'showNativeToast',
        'shareText',
        'saveTextFile',
        'startAppPasskeyLogin',
        'startAppPasskeyRegister'
      ];
      var bridge = {
        __isIOSBridge: true,
        isNativeRadioEngineAvailable: function() { return true; },
        isPasskeyHandoffAvailable: function() { return true; },
        isNativePasskeyHandoffPreferred: function() { return true; }
      };
      methods.forEach(function(m) {
        bridge[m] = function() { send(m, arguments); };
      });
      window.MikesRadioAndroid = bridge;
    })();
    """

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        private let router: ClubActionRouter
        private var progressObservation: NSKeyValueObservation?

        private let allowedInAppHosts: Set<String> = ["club.mikesradio.com", "about.mikesradio.com"]
        private let trustedWebRtcHosts: Set<String> = ["club.mikesradio.com", "about.mikesradio.com", "chat.mikesradio.com", "mikesradio.com"]

        init(router: ClubActionRouter) {
            self.router = router
        }

        func observeProgress(of webView: WKWebView) {
            progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in
                    self?.router.updateWebLoadProgress(wv.estimatedProgress)
                }
            }
        }

        func invalidate() {
            progressObservation?.invalidate()
            progressObservation = nil
        }

        // MARK: - WKScriptMessageHandler

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "mikesRadio",
                  let body = message.body as? [String: Any],
                  let method = body["method"] as? String else { return }
            let args = body["args"] as? [Any] ?? []
            Task { @MainActor in
                self.router.handleBridgeMessage(method: method, args: args)
            }
        }

        // MARK: - WKNavigationDelegate

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            let scheme = (url.scheme ?? "").lowercased()
            if scheme == "about" || scheme == "blob" || scheme == "data" {
                decisionHandler(.allow)
                return
            }
            guard scheme == "http" || scheme == "https" else {
                Task { @MainActor in self.router.openExternalUrl(url) }
                decisionHandler(.cancel)
                return
            }

            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            if isMainFrame {
                if let doc = ClubActionRouter.legalDocType(from: url) {
                    Task { @MainActor in self.router.openLegalDocument(doc) }
                    decisionHandler(.cancel)
                    return
                }
                let host = (url.host ?? "").lowercased()
                let isDownload = url.pathExtension.lowercased() == "apk" || url.pathExtension.lowercased() == "ipa"
                if !allowedInAppHosts.contains(host) || isDownload {
                    Task { @MainActor in self.router.openExternalUrl(url) }
                    decisionHandler(.cancel)
                    return
                }
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in
                self.router.offlineVisible = false
                self.injectClubBridge(into: webView)

                let path = (webView.url?.path ?? "").lowercased()
                let host = (webView.url?.host ?? "").lowercased()
                let isEntry = self.allowedInAppHosts.contains(host) && (path.isEmpty || path == "/" || path == "/index.html")
                if !isEntry {
                    self.router.dismissSplash()
                }
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            let nsErr = error as NSError
            if nsErr.code == NSURLErrorCancelled { return }
            Task { @MainActor in
                self.router.offlineDetail = error.localizedDescription
                self.router.offlineVisible = true
                self.router.dismissSplash()
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            let nsErr = error as NSError
            if nsErr.code == NSURLErrorCancelled { return }
            Task { @MainActor in
                self.router.offlineDetail = error.localizedDescription
                self.router.offlineVisible = true
            }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            Task { @MainActor in
                self.router.recoverWebViewFromCrash(reason: "WebKit process restarted")
            }
        }

        // MARK: - WKUIDelegate (WebRTC Camera/Mic & Popups)

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url {
                let host = (url.host ?? "").lowercased()
                if allowedInAppHosts.contains(host) {
                    webView.load(navigationAction.request)
                } else {
                    Task { @MainActor in self.router.openExternalUrl(url) }
                }
            }
            return nil
        }

        func webView(
            _ webView: WKWebView,
            requestMediaCapturePermissionFor origin: WKSecurityOrigin,
            initiatedByFrame frame: WKFrameInfo,
            type: WKMediaCaptureType,
            decisionHandler: @escaping (WKPermissionDecision) -> Void
        ) {
            let host = origin.host.lowercased()
            if trustedWebRtcHosts.contains(host) || host.hasSuffix(".mikesradio.com") {
                decisionHandler(.grant)
            } else {
                decisionHandler(.deny)
            }
        }

        // Native JS alert / confirm / prompt dialogs (needed for Rename/Remove Passkey & account actions)
        @MainActor
        private func topPresentingViewController() -> UIViewController? {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let root = scenes.flatMap(\.windows).first(where: { $0.isKeyWindow })?.rootViewController
                ?? scenes.flatMap(\.windows).first?.rootViewController
            var top = root
            while let presented = top?.presentedViewController {
                top = presented
            }
            return top
        }

        @MainActor
        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping () -> Void
        ) {
            guard let presenter = topPresentingViewController() else {
                completionHandler()
                return
            }
            let alert = UIAlertController(title: "Mike's Radio", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            presenter.present(alert, animated: true)
        }

        @MainActor
        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (Bool) -> Void
        ) {
            guard let presenter = topPresentingViewController() else {
                completionHandler(false)
                return
            }
            let alert = UIAlertController(title: "Mike's Radio", message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "Confirm", style: .destructive) { _ in completionHandler(true) })
            presenter.present(alert, animated: true)
        }

        @MainActor
        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (String?) -> Void
        ) {
            guard let presenter = topPresentingViewController() else {
                completionHandler(nil)
                return
            }
            let alert = UIAlertController(title: "Mike's Radio", message: prompt, preferredStyle: .alert)
            alert.addTextField { tf in
                tf.text = defaultText
            }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
            alert.addAction(UIAlertAction(title: "Save", style: .default) { _ in
                completionHandler(alert.textFields?.first?.text)
            })
            presenter.present(alert, animated: true)
        }

        // MARK: - Bridge & Preloader Injection

        @MainActor
        private func injectClubBridge(into webView: WKWebView) {
            let preloaderAndStateJS = """
            (function(){
              if (!document.getElementById('mr-native-preloader-hide')) {
                var st = document.createElement('style');
                st.id = 'mr-native-preloader-hide';
                st.textContent = '#studio-preloader{display:none!important;opacity:0!important;pointer-events:none!important;}';
                (document.head || document.documentElement).appendChild(st);
              }
              if (!window.__mrPreloaderFallbackRunning) {
                window.__mrPreloaderFallbackRunning = true;
                var poll = setInterval(function(){
                  try {
                    var pct = 35, msg = 'Loading Mike\\'s Radio 3D Club...', ready = false;
                    if (window.Preloader) {
                      if (typeof Preloader.taskProgress === 'number') pct = Math.round(Preloader.taskProgress);
                      if (Preloader.unlocked || Preloader.isVisible === false) ready = true;
                    }
                    var stEl = document.getElementById('preloader-status');
                    if (stEl && stEl.textContent) msg = stEl.textContent.trim();
                    if (window.Room3D && Room3D._localAvatar && Room3D._localAvatar.root) ready = true;
                    if (window.MikesRadioAndroid) {
                      window.MikesRadioAndroid.onPreloaderProgress(pct, msg, ready);
                    }
                    if (ready) {
                      window.__mrPreloaderAutoDismissed = true;
                      if (window.Preloader && typeof Preloader.dismiss === 'function') {
                        try { Preloader.dismiss(false); } catch(e) {}
                      }
                      clearInterval(poll);
                    }
                  } catch(e) {}
                }, 160);
              }
              document.body && document.body.classList.toggle('mr-radar-hidden', \(!router.radarEnabled ? "true" : "false"));
              window.__mrNativeRadioPlaying = \(router.radio.isPlaying ? "true" : "false");
              window.__mrNativeRadioBuffering = \(router.radio.isBuffering ? "true" : "false");
              window.__mrNativeRadioMuted = \(router.radio.isMuted ? "true" : "false");
              window.__mrNativeRadioVolume = \(String(format: "%.3f", router.radio.volume01));
              window.__mrNativeRadioDirect = \(router.radio.isDirectMp3 ? "true" : "false");
            })();
            """
            webView.evaluateJavaScript(preloaderAndStateJS, completionHandler: nil)

            if let cachedJS = OtaAndUpdateManager.shared.cachedBridgeJS() {
                webView.evaluateJavaScript(cachedJS, completionHandler: nil)
            } else {
                let ts = Int(Date().timeIntervalSince1970 * 1000)
                let loader = """
                (function(){
                  if (document.getElementById('mr-ota-bridge-script')) return;
                  var s = document.createElement('script');
                  s.id = 'mr-ota-bridge-script';
                  s.src = '\(RadioSharedConstants.bridgeJSFallbackURL)?t=\(ts)';
                  (document.head || document.documentElement).appendChild(s);
                })();
                """
                webView.evaluateJavaScript(loader, completionHandler: nil)
            }
        }
    }
}
