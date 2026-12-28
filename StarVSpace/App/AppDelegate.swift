import UIKit
import AVFoundation

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        configureAudioSession()
        return true
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [.allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            // Non-fatal: system default audio routing will still work
        }
    }

    // MARK: - UISceneSession Lifecycle

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if connectingSceneSession.role == .windowExternalDisplayNonInteractive {
            return UISceneConfiguration(
                name: "Glasses Display Configuration",
                sessionRole: connectingSceneSession.role
            )
        }
        if connectingSceneSession.role == .windowExternalDisplay {
            return UISceneConfiguration(
                name: "Glasses Display Legacy Configuration",
                sessionRole: connectingSceneSession.role
            )
        }
        return UISceneConfiguration(
            name: "Phone Configuration",
            sessionRole: connectingSceneSession.role
        )
    }
}
