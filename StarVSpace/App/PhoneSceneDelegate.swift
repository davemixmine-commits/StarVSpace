import UIKit
import SwiftUI

final class PhoneSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = UIHostingController(rootView: PhoneControlView())
        window.makeKeyAndVisible()
        self.window = window

        ExternalDisplayManager.shared.startMonitoring()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        HeadTrackingManager.shared.startTracking()
        ExternalDisplayManager.shared.refreshExternalDisplays()
    }
}
