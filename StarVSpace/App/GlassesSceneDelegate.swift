import UIKit

final class GlassesSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let screen = windowScene.screen
        screen.overscanCompensation = .none

        let window = UIWindow(windowScene: windowScene)
        window.backgroundColor = .black
        window.rootViewController = SpatialStageViewController()
        window.isHidden = false
        self.window = window

        let nativeW = Int(screen.nativeBounds.width)
        let nativeH = Int(screen.nativeBounds.height)
        let maxDim = max(nativeW, nativeH)
        let minDim = min(nativeW, nativeH)

        DispatchQueue.main.async {
            let state = SpatialState.shared
            state.isGlassesConnected = true
            state.showLocalPreviewOnPhone = false
            state.glassesResolutionText = "\(maxDim)×\(minDim)"
            state.is3DSBSResolutionDetected = (maxDim >= 3840)
            UIApplication.shared.isIdleTimerDisabled = true
        }

        HeadTrackingManager.shared.startTracking()
        HeadTrackingManager.shared.recenter()
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        self.window = nil
        DispatchQueue.main.async {
            let state = SpatialState.shared
            state.isGlassesConnected = false
            state.glassesResolutionText = "未连接眼镜"
            state.is3DSBSResolutionDetected = false
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}
