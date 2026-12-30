import SwiftUI

@main
struct MikesRadioApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var router = ClubActionRouter.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainShellView(router: router)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    router.handleIncomingURL(url)
                }
                .onChange(of: scenePhase) { newPhase in
                    switch newPhase {
                    case .active:
                        router.handleScenePhaseChanged(active: true)
                    case .background:
                        router.handleScenePhaseChanged(active: false)
                    default:
                        break
                    }
                }
        }
    }
}
