import Foundation
import Combine
import CoreGraphics

enum TrackingMode: String, CaseIterable, Identifiable {
    case anchor3DoF = "3DoF 悬停"
    case smoothFollow = "柔和防抖"
    case bodyLocked = "固定跟头"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .anchor3DoF: return "画面锁定在空间中，转头可环视多屏"
        case .smoothFollow: return "画面柔顺跟随视线，过滤晃动防晕眩"
        case .bodyLocked: return "画面完全跟随头部，适合无耳机使用"
        }
    }

    var systemImage: String {
        switch self {
        case .anchor3DoF: return "cube.transparent"
        case .smoothFollow: return "scope"
        case .bodyLocked: return "lock.display"
        }
    }
}

enum SpatialLayout: String, CaseIterable, Identifiable {
    case singleCinema = "单巨幕"
    case tripleArc = "三屏环绕"
    case videoTheater = "影音影院"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .singleCinema: return "rectangle.inset.filled"
        case .tripleArc: return "rectangle.3.group"
        case .videoTheater: return "film"
        }
    }
}

enum VideoProjectionMode: String, CaseIterable, Identifiable {
    case standard2D = "2D 巨幕"
    case sbs3DFull = "3D 左右 (SBS)"

    var id: String { rawValue }
}

struct QuickBookmark: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let url: String
    let icon: String
}

struct SpatialScreenSlot: Identifiable {
    let index: Int // 0 = Center, 1 = Left, 2 = Right
    let title: String
    var currentURL: String
    var pageTitle: String

    var id: Int { index }
}

final class SpatialState: ObservableObject {
    static let shared = SpatialState()

    // MARK: - External Display Status
    @Published var isGlassesConnected: Bool = false
    @Published var glassesResolutionText: String = "未连接眼镜"
    @Published var is3DSBSResolutionDetected: Bool = false
    @Published var showLocalPreviewOnPhone: Bool = false
    @Published var displayDebugInfo: String = "等待检测..."

    // MARK: - Tracking & Spatial Tuning
    @Published var trackingMode: TrackingMode = .anchor3DoF
    @Published var layout: SpatialLayout = .singleCinema
    @Published var videoProjectionMode: VideoProjectionMode = .standard2D

    /// StarV View diagonal FOV is ~43.5 deg (~22.1 deg vertical for 16:9).
    @Published var verticalFOVDegrees: Double = 22.5
    /// Virtual screen scale (0.55x - 1.50x).
    @Published var screenScale: Double = 0.88
    /// Angle between side screens in Triple Arc mode (degrees).
    @Published var tripleArcSpacingDegrees: Double = 36.0
    /// Smoothing factor (0.05 = ultra smooth/slow, 0.45 = snappy).
    @Published var smoothingFactor: Double = 0.22
    /// Lock roll (tilting head left/right won't tilt the horizon).
    @Published var lockRoll: Bool = true
    /// Axis inversion toggles in case of AirPods orientation differences.
    @Published var invertYaw: Bool = false
    @Published var invertPitch: Bool = false
    /// Dim iPhone trackpad screen to avoid light bleed while watching.
    @Published var stealthTrackpadMode: Bool = false

    // MARK: - Active Window & Browser State
    @Published var activeSlotIndex: Int = 0
    @Published var slots: [SpatialScreenSlot] = [
        SpatialScreenSlot(index: 0, title: "主屏", currentURL: "https://www.bilibili.com", pageTitle: "哔哩哔哩"),
        SpatialScreenSlot(index: 1, title: "左屏", currentURL: "https://m.youtube.com", pageTitle: "YouTube"),
        SpatialScreenSlot(index: 2, title: "右屏", currentURL: "https://www.baidu.com", pageTitle: "百度")
    ]

    // MARK: - Video Theater State
    @Published var currentVideoURL: URL?
    @Published var currentVideoTitle: String = "未选择视频"
    @Published var isVideoPlaying: Bool = false
    @Published var videoProgress: Double = 0.0
    @Published var videoDuration: Double = 0.0

    // MARK: - Laser Pointer Cursor (Normalized 0...1 in active slot)
    @Published var cursorPosition: CGPoint = CGPoint(x: 0.5, y: 0.5)
    @Published var isCursorVisible: Bool = true

    // MARK: - Command Subjects (Phone -> Glasses Stage)
    let loadURLCommand = PassthroughSubject<(slotIndex: Int, urlString: String), Never>()
    let browserActionCommand = PassthroughSubject<BrowserAction, Never>()
    let cursorClickCommand = PassthroughSubject<CGPoint, Never>()
    let cursorScrollCommand = PassthroughSubject<CGPoint, Never>()
    let videoControlCommand = PassthroughSubject<VideoControlAction, Never>()

    enum BrowserAction {
        case goBack
        case goForward
        case reload
        case zoomIn
        case zoomOut
    }

    enum VideoControlAction {
        case load(URL, title: String)
        case togglePlayPause
        case seek(Double)
        case skip(Double)
    }

    static let defaultBookmarks: [QuickBookmark] = [
        QuickBookmark(title: "B站", url: "https://www.bilibili.com", icon: "play.tv"),
        QuickBookmark(title: "YouTube", url: "https://m.youtube.com", icon: "play.rectangle.fill"),
        QuickBookmark(title: "爱奇艺", url: "https://www.iqiyi.com", icon: "film"),
        QuickBookmark(title: "腾讯视频", url: "https://v.qq.com", icon: "tv"),
        QuickBookmark(title: "百度", url: "https://www.baidu.com", icon: "magnifyingglass"),
        QuickBookmark(title: "GitHub", url: "https://github.com", icon: "chevron.left.forwardslash.chevron.right")
    ]

    private init() {}

    func normalizedURLString(from input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "https://www.bilibili.com" }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return trimmed
        }
        if trimmed.contains(".") && !trimmed.contains(" ") {
            return "https://" + trimmed
        }
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
        return "https://www.baidu.com/s?wd=\(encoded)"
    }
}
