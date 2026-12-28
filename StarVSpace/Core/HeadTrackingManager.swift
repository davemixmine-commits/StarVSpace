import Foundation
import CoreMotion
import Combine

struct HeadPose {
    var yaw: Double = 0
    var pitch: Double = 0
    var roll: Double = 0

    static let zero = HeadPose()
}

final class HeadTrackingManager: NSObject, ObservableObject, CMHeadphoneMotionManagerDelegate {
    static let shared = HeadTrackingManager()

    private let headphoneManager = CMHeadphoneMotionManager()
    private let phoneMotionManager = CMMotionManager()
    private let motionQueue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.starvspace.headtracking"
        q.qualityOfService = .userInteractive
        q.maxConcurrentOperationCount = 1
        return q
    }()

    // MARK: - Published UI State
    @Published var isAirPodsConnected: Bool = false
    @Published var isTrackingActive: Bool = false
    @Published var usingPhoneGyroFallback: Bool = false
    @Published var statusMessage: String = "请佩戴 AirPods（支持空间音频型号）"

    // Live telemetry for HUD (throttled on main thread)
    @Published var displayYawDeg: Double = 0
    @Published var displayPitchDeg: Double = 0
    @Published var displayRollDeg: Double = 0

    // High-frequency thread-safe pose consumed by CADisplayLink at 60/120fps
    private let poseLock = NSLock()
    private var _rawPose = HeadPose.zero
    private var _filteredPose = HeadPose.zero
    private var _followAnchor = HeadPose.zero
    private var referenceAttitude: CMAttitude?
    private var lastHUDUpdateTime: TimeInterval = 0

    private override init() {
        super.init()
        headphoneManager.delegate = self
    }

    // MARK: - Public Controls

    func startTracking() {
        stopPhoneGyroFallback()

        guard headphoneManager.isDeviceMotionAvailable else {
            DispatchQueue.main.async {
                self.statusMessage = "当前设备不支持 AirPods 头部追踪"
                self.isTrackingActive = false
            }
            return
        }

        if headphoneManager.isDeviceMotionActive {
            return
        }

        headphoneManager.startDeviceMotionUpdates(to: motionQueue) { [weak self] motion, error in
            guard let self else { return }
            if let error {
                DispatchQueue.main.async {
                    self.statusMessage = "传感器错误: \(error.localizedDescription)"
                    self.isTrackingActive = false
                }
                return
            }
            guard let motion else { return }
            self.processAttitude(motion.attitude, isAirPods: true)
        }

        DispatchQueue.main.async {
            self.isTrackingActive = true
            if self.headphoneManager.isDeviceMotionActive {
                self.statusMessage = self.isAirPodsConnected
                    ? "AirPods 3DoF 追踪运行中"
                    : "等待佩戴 AirPods（已就绪）"
            }
        }
    }

    func stopTracking() {
        headphoneManager.stopDeviceMotionUpdates()
        stopPhoneGyroFallback()
        DispatchQueue.main.async {
            self.isTrackingActive = false
            self.statusMessage = "头部追踪已暂停"
        }
    }

    /// Optional fallback using iPhone's own gyro so users can test 3DoF without AirPods.
    func togglePhoneGyroFallback(_ enabled: Bool) {
        if enabled {
            headphoneManager.stopDeviceMotionUpdates()
            guard phoneMotionManager.isDeviceMotionAvailable else {
                DispatchQueue.main.async {
                    self.statusMessage = "iPhone 陀螺仪不可用"
                }
                return
            }
            referenceAttitude = nil
            phoneMotionManager.deviceMotionUpdateInterval = 1.0 / 120.0
            phoneMotionManager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: motionQueue) { [weak self] motion, _ in
                guard let self, let motion else { return }
                self.processAttitude(motion.attitude, isAirPods: false)
            }
            DispatchQueue.main.async {
                self.usingPhoneGyroFallback = true
                self.isTrackingActive = true
                self.statusMessage = "iPhone 陀螺仪模拟 3DoF 中"
            }
        } else {
            stopPhoneGyroFallback()
            startTracking()
        }
    }

    private func stopPhoneGyroFallback() {
        phoneMotionManager.stopDeviceMotionUpdates()
        DispatchQueue.main.async {
            self.usingPhoneGyroFallback = false
        }
    }

    /// Resets the current head orientation to the center of the virtual workspace.
    func recenter() {
        poseLock.lock()
        referenceAttitude = nil
        _rawPose = .zero
        _filteredPose = .zero
        _followAnchor = .zero
        poseLock.unlock()

        DispatchQueue.main.async {
            self.displayYawDeg = 0
            self.displayPitchDeg = 0
            self.displayRollDeg = 0
        }
    }

    /// Called by the 60/120fps CADisplayLink to get the smoothed camera pose for this frame.
    func samplePoseForRender(
        mode: TrackingMode,
        smoothing: Double,
        lockRoll: Bool,
        invertYaw: Bool,
        invertPitch: Bool
    ) -> HeadPose {
        if mode == .bodyLocked {
            return .zero
        }

        poseLock.lock()
        let raw = _rawPose
        var filtered = _filteredPose
        var anchor = _followAnchor

        let alpha = max(0.04, min(0.85, smoothing))
        filtered.yaw += (raw.yaw - filtered.yaw) * alpha
        filtered.pitch += (raw.pitch - filtered.pitch) * alpha
        filtered.roll += (raw.roll - filtered.roll) * alpha

        var output = filtered

        if mode == .smoothFollow {
            // Gently pull the anchor toward the current head orientation
            // so the screen drifts smoothly back to center with anti-shake stabilization.
            let followSpeed = 0.035
            anchor.yaw += (filtered.yaw - anchor.yaw) * followSpeed
            anchor.pitch += (filtered.pitch - anchor.pitch) * followSpeed
            anchor.roll += (filtered.roll - anchor.roll) * followSpeed

            output.yaw = filtered.yaw - anchor.yaw
            output.pitch = filtered.pitch - anchor.pitch
            output.roll = filtered.roll - anchor.roll
        } else {
            anchor = .zero
        }

        _filteredPose = filtered
        _followAnchor = anchor
        poseLock.unlock()

        if invertYaw { output.yaw = -output.yaw }
        if invertPitch { output.pitch = -output.pitch }
        if lockRoll { output.roll = 0 }

        return output
    }

    // MARK: - Attitude Processing

    private func processAttitude(_ attitude: CMAttitude, isAirPods: Bool) {
        poseLock.lock()
        if referenceAttitude == nil {
            referenceAttitude = attitude.copy() as? CMAttitude
        }
        guard let ref = referenceAttitude,
              let relative = attitude.copy() as? CMAttitude else {
            poseLock.unlock()
            return
        }

        relative.multiply(byInverseOf: ref)

        // CoreMotion AirPods attitude:
        // yaw   = turning head left (+)/right (-)
        // pitch = nodding head up (+)/down (-)
        // roll  = tilting head left/right
        let yaw = relative.yaw
        let pitch = relative.pitch
        let roll = relative.roll

        _rawPose = HeadPose(yaw: yaw, pitch: pitch, roll: roll)
        poseLock.unlock()

        let now = Date().timeIntervalSinceReferenceDate
        if now - lastHUDUpdateTime > 0.08 {
            lastHUDUpdateTime = now
            let rad2deg = 180.0 / Double.pi
            DispatchQueue.main.async {
                if isAirPods && !self.isAirPodsConnected {
                    self.isAirPodsConnected = true
                    self.statusMessage = "AirPods 3DoF 追踪运行中"
                }
                self.displayYawDeg = yaw * rad2deg
                self.displayPitchDeg = pitch * rad2deg
                self.displayRollDeg = roll * rad2deg
            }
        }
    }

    // MARK: - CMHeadphoneMotionManagerDelegate

    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async {
            self.isAirPodsConnected = true
            self.statusMessage = "AirPods 已连接 · 3DoF 追踪运行中"
        }
        recenter()
    }

    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async {
            self.isAirPodsConnected = false
            self.statusMessage = "AirPods 已断开（请佩戴支持空间音频的 AirPods）"
        }
    }
}
