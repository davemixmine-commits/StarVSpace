import UIKit

/// Manages attaching the 3DoF SpatialStageViewController to StarV View via EITHER:
/// 1) Modern iOS 16+ UIWindowScene (windowExternalDisplayNonInteractive / windowExternalDisplay)
/// 2) Classic UIScreen.screens fallback (for iPhones/adapters that stay in mirror mode until a window binds to UIScreen.screens[1])
final class ExternalDisplayManager {
    static let shared = ExternalDisplayManager()

    private var externalWindow: UIWindow?
    private var attachedSceneID: String?
    private var isObserving = false

    private init() {}

    func startMonitoring() {
        guard !isObserving else {
            refreshExternalDisplays()
            return
        }
        isObserving = true

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenDidConnect(_:)),
            name: UIScreen.didConnectNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenDidDisconnect(_:)),
            name: UIScreen.didDisconnectNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenModeDidChange(_:)),
            name: UIScreen.modeDidChangeNotification,
            object: nil
        )

        refreshExternalDisplays()
    }

    // MARK: - Path 1: Modern UIWindowScene Attachment

    func attach(windowScene: UIWindowScene) {
        let screen = windowScene.screen
        screen.overscanCompensation = .none

        let window = UIWindow(windowScene: windowScene)
        window.backgroundColor = .black
        window.rootViewController = SpatialStageViewController()
        window.isHidden = false

        self.externalWindow = window
        self.attachedSceneID = windowScene.session.persistentIdentifier

        updateConnectedState(for: screen, method: "Scene")
    }

    func detach(windowScene: UIWindowScene) {
        if attachedSceneID == windowScene.session.persistentIdentifier {
            externalWindow?.isHidden = true
            externalWindow = nil
            attachedSceneID = nil
            updateDisconnectedState()
        }
    }

    // MARK: - Path 2: UIScreen Fallback & Active Scan

    func refreshExternalDisplays() {
        let allScreens = UIScreen.screens
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }

        // Build diagnostic string for troubleshooting in Settings
        let rolesText = scenes.map { $0.session.role.rawValue }.joined(separator: ", ")
        let diag = "屏幕数: \(allScreens.count) | Scenes: \(scenes.count) (\(rolesText))"
        DispatchQueue.main.async {
            SpatialState.shared.displayDebugInfo = diag
        }

        // 1) Check if an external UIWindowScene already exists in connectedScenes
        if let extScene = scenes.first(where: {
            $0.session.role == .windowExternalDisplayNonInteractive ||
            $0.session.role == .windowExternalDisplay ||
            $0.screen != UIScreen.main
        }) {
            if externalWindow == nil || externalWindow?.windowScene != extScene {
                attach(windowScene: extScene)
            } else {
                updateConnectedState(for: extScene.screen, method: "Scene")
            }
            return
        }

        // 2) Fallback: check UIScreen.screens directly (breaks iPhone out of Mirror Mode)
        if let extScreen = allScreens.first(where: { $0 != UIScreen.main }) {
            attachLegacyScreen(extScreen)
            return
        }

        // 3) No external display detected
        if externalWindow != nil {
            externalWindow?.isHidden = true
            externalWindow = nil
            attachedSceneID = nil
        }
        updateDisconnectedState()
    }

    private func attachLegacyScreen(_ screen: UIScreen) {
        if let existing = externalWindow, existing.screen == screen {
            updateConnectedState(for: screen, method: "UIScreen")
            return
        }

        screen.overscanCompensation = .none

        // Prefer highest resolution mode (e.g. 1920x1080 or 3840x1080 for 3D SBS)
        if let bestMode = screen.availableModes.max(by: {
            ($0.size.width * $0.size.height) < ($1.size.width * $1.size.height)
        }) {
            screen.currentMode = bestMode
        }

        let window = UIWindow(frame: screen.bounds)
        window.screen = screen
        window.backgroundColor = .black
        window.rootViewController = SpatialStageViewController()
        window.isHidden = false
        self.externalWindow = window
        self.attachedSceneID = nil

        updateConnectedState(for: screen, method: "UIScreen")
    }

    // MARK: - Notifications

    @objc private func handleScreenDidConnect(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.refreshExternalDisplays()
        }
    }

    @objc private func handleScreenDidDisconnect(_ notification: Notification) {
        DispatchQueue.main.async {
            self.refreshExternalDisplays()
        }
    }

    @objc private func handleScreenModeDidChange(_ notification: Notification) {
        DispatchQueue.main.async {
            self.refreshExternalDisplays()
        }
    }

    // MARK: - State Updates

    private func updateConnectedState(for screen: UIScreen, method: String) {
        let nativeW = Int(screen.nativeBounds.width)
        let nativeH = Int(screen.nativeBounds.height)
        let maxDim = max(nativeW, nativeH)
        let minDim = min(nativeW, nativeH)

        DispatchQueue.main.async {
            let state = SpatialState.shared
            state.isGlassesConnected = true
            state.showLocalPreviewOnPhone = false
            state.glassesResolutionText = "\(maxDim)×\(minDim) (\(method))"
            state.is3DSBSResolutionDetected = (maxDim >= 3840)
            UIApplication.shared.isIdleTimerDisabled = true
        }

        HeadTrackingManager.shared.startTracking()
        HeadTrackingManager.shared.recenter()
    }

    private func updateDisconnectedState() {
        DispatchQueue.main.async {
            let state = SpatialState.shared
            state.isGlassesConnected = false
            state.glassesResolutionText = "未检测到外接屏"
            state.is3DSBSResolutionDetected = false
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}
