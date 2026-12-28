import UIKit
import WebKit
import AVFoundation
import Combine

/// Individual floating spatial web window rendered natively on GPU via CATransform3D.
final class SpatialWebPanelView: UIView, WKNavigationDelegate {
    let slotIndex: Int
    let webView: WKWebView
    private let headerBar = UIView()
    private let titleLabel = UILabel()
    private let borderLayer = CAShapeLayer()
    let cursorDot = UIView()

    var onTitleChanged: ((String) -> Void)?
    var onURLChanged: ((String) -> Void)?

    init(slotIndex: Int, initialURL: String) {
        self.slotIndex = slotIndex

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsPictureInPictureMediaPlayback = false

        let prefs = WKWebpagePreferences()
        prefs.preferredContentMode = .desktop
        config.defaultWebpagePreferences = prefs

        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init(frame: .zero)

        backgroundColor = UIColor(white: 0.06, alpha: 1.0)
        layer.cornerRadius = 18
        layer.masksToBounds = true
        layer.borderWidth = 1.5
        layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor

        // Subtle glass header bar
        headerBar.backgroundColor = UIColor(white: 0.10, alpha: 0.95)
        addSubview(headerBar)

        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = UIColor.white.withAlphaComponent(0.85)
        titleLabel.textAlignment = .center
        titleLabel.text = "窗口 \(slotIndex + 1)"
        headerBar.addSubview(titleLabel)

        webView.navigationDelegate = self
        webView.isOpaque = true
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        addSubview(webView)

        // Glowing laser pointer cursor
        cursorDot.frame = CGRect(x: 0, y: 0, width: 18, height: 18)
        cursorDot.layer.cornerRadius = 9
        cursorDot.backgroundColor = UIColor.systemCyan.withAlphaComponent(0.88)
        cursorDot.layer.borderWidth = 2
        cursorDot.layer.borderColor = UIColor.white.cgColor
        cursorDot.layer.shadowColor = UIColor.systemCyan.cgColor
        cursorDot.layer.shadowOpacity = 0.9
        cursorDot.layer.shadowRadius = 8
        cursorDot.layer.shadowOffset = .zero
        cursorDot.isUserInteractionEnabled = false
        addSubview(cursorDot)

        load(urlString: initialURL)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let headerHeight: CGFloat = 28
        headerBar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: headerHeight)
        titleLabel.frame = headerBar.bounds.insetBy(dx: 16, dy: 0)
        webView.frame = CGRect(x: 0, y: headerHeight, width: bounds.width, height: max(0, bounds.height - headerHeight))
    }

    func setActive(_ active: Bool) {
        layer.borderColor = active
            ? UIColor.systemCyan.withAlphaComponent(0.85).cgColor
            : UIColor.white.withAlphaComponent(0.14).cgColor
        layer.borderWidth = active ? 2.5 : 1.0
        cursorDot.isHidden = !active
    }

    func updateCursor(normalizedPoint: CGPoint, visible: Bool) {
        let x = webView.frame.minX + normalizedPoint.x * webView.frame.width
        let y = webView.frame.minY + normalizedPoint.y * webView.frame.height
        cursorDot.center = CGPoint(x: x, y: y)
        cursorDot.alpha = visible ? 1.0 : 0.0
    }

    func load(urlString: String) {
        guard let url = URL(string: urlString) else { return }
        webView.load(URLRequest(url: url))
    }

    func injectClick(at normalizedPoint: CGPoint) {
        let px = Double(normalizedPoint.x * webView.bounds.width)
        let py = Double(normalizedPoint.y * webView.bounds.height)

        // Visual pulse feedback on cursor
        UIView.animate(withDuration: 0.08, animations: {
            self.cursorDot.transform = CGAffineTransform(scaleX: 1.45, y: 1.45)
        }) { _ in
            UIView.animate(withDuration: 0.12) {
                self.cursorDot.transform = .identity
            }
        }

        let js = """
        (function() {
            var el = document.elementFromPoint(\(px), \(py));
            if (!el) return;
            var evtOpts = { bubbles: true, cancelable: true, view: window, clientX: \(px), clientY: \(py) };
            el.dispatchEvent(new MouseEvent('mousedown', evtOpts));
            el.dispatchEvent(new MouseEvent('mouseup', evtOpts));
            el.dispatchEvent(new MouseEvent('click', evtOpts));
            if (typeof el.click === 'function') { el.click(); }
            if (el.tagName === 'VIDEO') {
                if (el.paused) { el.play(); } else { el.pause(); }
            }
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func injectScroll(delta: CGPoint, at normalizedPoint: CGPoint) {
        let px = Double(normalizedPoint.x * webView.bounds.width)
        let py = Double(normalizedPoint.y * webView.bounds.height)
        let dx = Double(delta.x)
        let dy = Double(delta.y)

        let js = """
        (function() {
            var el = document.elementFromPoint(\(px), \(py));
            while (el && el !== document.body && el !== document.documentElement) {
                var style = window.getComputedStyle(el);
                var overflowY = style.overflowY;
                if ((overflowY === 'auto' || overflowY === 'scroll') && el.scrollHeight > el.clientHeight) {
                    el.scrollTop += \(dy);
                    el.scrollLeft += \(dx);
                    return;
                }
                el = el.parentElement;
            }
            window.scrollBy(\(dx), \(dy));
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let title = (webView.title?.isEmpty == false) ? webView.title! : "窗口 \(slotIndex + 1)"
        titleLabel.text = title
        onTitleChanged?(title)
        if let urlStr = webView.url?.absoluteString {
            onURLChanged?(urlStr)
        }
    }
}

/// Dedicated Video Theater panel supporting 2D giant cinema and 3D SBS output.
final class SpatialVideoPanelView: UIView {
    let player = AVPlayer()
    let playerLayer = AVPlayerLayer()
    private let emptyLabel = UILabel()
    private var timeObserver: Any?

    var onProgressUpdate: ((Double, Double, Bool) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        layer.cornerRadius = 16
        layer.masksToBounds = true
        layer.borderWidth = 1.5
        layer.borderColor = UIColor.white.withAlphaComponent(0.16).cgColor

        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspect
        layer.addSublayer(playerLayer)

        emptyLabel.text = "影音巨幕已就绪\n请在 iPhone 控制端选择本地视频或输入网络流地址"
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        emptyLabel.textColor = UIColor.white.withAlphaComponent(0.55)
        emptyLabel.font = .systemFont(ofSize: 22, weight: .medium)
        addSubview(emptyLabel)

        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            let current = CMTimeGetSeconds(time)
            let duration = CMTimeGetSeconds(self.player.currentItem?.duration ?? .zero)
            let safeDuration = (duration.isFinite && duration > 0) ? duration : 0
            let safeCurrent = (current.isFinite && current >= 0) ? current : 0
            let isPlaying = self.player.rate > 0.01
            self.onProgressUpdate?(safeCurrent, safeDuration, isPlaying)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let obs = timeObserver {
            player.removeTimeObserver(obs)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
        emptyLabel.frame = bounds.insetBy(dx: 40, dy: 40)
    }

    func loadVideo(url: URL) {
        emptyLabel.isHidden = true
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        player.play()
    }

    func setProjectionMode(_ mode: VideoProjectionMode) {
        switch mode {
        case .standard2D:
            playerLayer.videoGravity = .resizeAspect
            layer.cornerRadius = 16
            layer.borderWidth = 1.5
        case .sbs3DFull:
            // Fill the full 3840x1080 or 1920x1080 frame for hardware 3D SBS decoding on StarV View.
            playerLayer.videoGravity = .resize
            layer.cornerRadius = 0
            layer.borderWidth = 0
        }
    }

    func togglePlayPause() {
        if player.rate > 0.01 {
            player.pause()
        } else {
            player.play()
        }
    }

    func seek(to seconds: Double) {
        let target = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func skip(by delta: Double) {
        let current = CMTimeGetSeconds(player.currentTime())
        guard current.isFinite else { return }
        seek(to: current + delta)
    }
}

/// Core 3DoF Spatial Compositor rendered onto the StarV View external display (or local preview).
final class SpatialStageViewController: UIViewController {
    private let state = SpatialState.shared
    private let tracking = HeadTrackingManager.shared
    private var cancellables = Set<AnyCancellable>()

    private var displayLink: CADisplayLink?
    private var webPanels: [SpatialWebPanelView] = []
    private let videoPanel = SpatialVideoPanelView()

    // Subtle status toast on glasses display
    private let hudToastLabel = UILabel()
    private var toastHideWorkItem: DispatchWorkItem?

    override func viewDidLoad() {
        super.viewDidLoad()
        // Pure black = 100% transparent on StarV View Sony OLED BirdBath optics.
        view.backgroundColor = .black
        view.clipsToBounds = true

        setupPanels()
        setupHUDToast()
        bindCommands()
        startRenderLoop()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutPanelBaseFrames()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopRenderLoop()
    }

    deinit {
        stopRenderLoop()
    }

    // MARK: - Setup

    private func setupPanels() {
        for slot in state.slots {
            let panel = SpatialWebPanelView(slotIndex: slot.index, initialURL: slot.currentURL)
            panel.onTitleChanged = { [weak self] newTitle in
                DispatchQueue.main.async {
                    guard let self, self.state.slots.indices.contains(slot.index) else { return }
                    self.state.slots[slot.index].pageTitle = newTitle
                }
            }
            panel.onURLChanged = { [weak self] newURL in
                DispatchQueue.main.async {
                    guard let self, self.state.slots.indices.contains(slot.index) else { return }
                    self.state.slots[slot.index].currentURL = newURL
                }
            }
            view.addSubview(panel)
            webPanels.append(panel)
        }

        videoPanel.onProgressUpdate = { [weak self] current, duration, playing in
            guard let self else { return }
            self.state.videoProgress = current
            self.state.videoDuration = duration
            self.state.isVideoPlaying = playing
        }
        videoPanel.isHidden = true
        view.addSubview(videoPanel)

        layoutPanelBaseFrames()
        applyLayoutVisibility()
    }

    private func setupHUDToast() {
        hudToastLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        hudToastLabel.textColor = .white
        hudToastLabel.backgroundColor = UIColor(white: 0.12, alpha: 0.85)
        hudToastLabel.textAlignment = .center
        hudToastLabel.layer.cornerRadius = 16
        hudToastLabel.layer.masksToBounds = true
        hudToastLabel.alpha = 0
        view.addSubview(hudToastLabel)
    }

    private func showToast(_ text: String) {
        toastHideWorkItem?.cancel()
        hudToastLabel.text = "  \(text)  "
        hudToastLabel.sizeToFit()
        let w = hudToastLabel.bounds.width + 24
        let h: CGFloat = 34
        hudToastLabel.frame = CGRect(x: (view.bounds.width - w) / 2, y: 24, width: w, height: h)

        UIView.animate(withDuration: 0.18) {
            self.hudToastLabel.alpha = 1
        }
        let item = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.3) {
                self?.hudToastLabel.alpha = 0
            }
        }
        toastHideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: item)
    }

    private func layoutPanelBaseFrames() {
        let w = view.bounds.width
        let h = view.bounds.height
        guard w > 0, h > 0 else { return }

        // Keep 16:9 aspect ratio for virtual screens
        let panelW = min(w * 0.88, h * 0.88 * (16.0 / 9.0))
        let panelH = panelW * (9.0 / 16.0)
        let centerRect = CGRect(
            x: (w - panelW) / 2.0,
            y: (h - panelH) / 2.0,
            width: panelW,
            height: panelH
        )

        for panel in webPanels {
            panel.layer.transform = CATransform3DIdentity
            panel.bounds = CGRect(origin: .zero, size: centerRect.size)
            panel.center = CGPoint(x: w / 2.0, y: h / 2.0)
        }

        if state.layout == .videoTheater && state.videoProjectionMode == .sbs3DFull {
            videoPanel.layer.transform = CATransform3DIdentity
            videoPanel.bounds = view.bounds
            videoPanel.center = CGPoint(x: w / 2.0, y: h / 2.0)
        } else {
            videoPanel.layer.transform = CATransform3DIdentity
            videoPanel.bounds = CGRect(origin: .zero, size: centerRect.size)
            videoPanel.center = CGPoint(x: w / 2.0, y: h / 2.0)
        }
    }

    private func applyLayoutVisibility() {
        switch state.layout {
        case .singleCinema:
            videoPanel.isHidden = true
            for (idx, panel) in webPanels.enumerated() {
                panel.isHidden = (idx != state.activeSlotIndex)
                panel.setActive(idx == state.activeSlotIndex)
            }
        case .tripleArc:
            videoPanel.isHidden = true
            for (idx, panel) in webPanels.enumerated() {
                panel.isHidden = false
                panel.setActive(idx == state.activeSlotIndex)
            }
        case .videoTheater:
            videoPanel.isHidden = false
            videoPanel.setProjectionMode(state.videoProjectionMode)
            for panel in webPanels {
                panel.isHidden = true
            }
            layoutPanelBaseFrames()
        }
    }

    // MARK: - Combine Command Bindings

    private func bindCommands() {
        state.$layout
            .receive(on: DispatchQueue.main)
            .sink { [weak self] layout in
                self?.applyLayoutVisibility()
                self?.showToast("已切换：\(layout.rawValue)")
            }
            .store(in: &cancellables)

        state.$activeSlotIndex
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyLayoutVisibility()
            }
            .store(in: &cancellables)

        state.$trackingMode
            .receive(on: DispatchQueue.main)
            .sink { [weak self] mode in
                self?.showToast("追踪模式：\(mode.rawValue)")
            }
            .store(in: &cancellables)

        state.$videoProjectionMode
            .receive(on: DispatchQueue.main)
            .sink { [weak self] mode in
                self?.videoPanel.setProjectionMode(mode)
                self?.layoutPanelBaseFrames()
                self?.showToast("影院投影：\(mode.rawValue)")
            }
            .store(in: &cancellables)

        state.$cursorPosition
            .combineLatest(state.$isCursorVisible)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] pos, visible in
                guard let self, self.webPanels.indices.contains(self.state.activeSlotIndex) else { return }
                self.webPanels[self.state.activeSlotIndex].updateCursor(normalizedPoint: pos, visible: visible)
            }
            .store(in: &cancellables)

        state.loadURLCommand
            .receive(on: DispatchQueue.main)
            .sink { [weak self] slotIndex, urlString in
                guard let self, self.webPanels.indices.contains(slotIndex) else { return }
                self.webPanels[slotIndex].load(urlString: urlString)
            }
            .store(in: &cancellables)

        state.browserActionCommand
            .receive(on: DispatchQueue.main)
            .sink { [weak self] action in
                guard let self, self.webPanels.indices.contains(self.state.activeSlotIndex) else { return }
                let webView = self.webPanels[self.state.activeSlotIndex].webView
                switch action {
                case .goBack: if webView.canGoBack { webView.goBack() }
                case .goForward: if webView.canGoForward { webView.goForward() }
                case .reload: webView.reload()
                case .zoomIn:
                    webView.pageZoom = min(2.0, webView.pageZoom + 0.15)
                case .zoomOut:
                    webView.pageZoom = max(0.5, webView.pageZoom - 0.15)
                }
            }
            .store(in: &cancellables)

        state.cursorClickCommand
            .receive(on: DispatchQueue.main)
            .sink { [weak self] normalizedPoint in
                guard let self else { return }
                if self.state.layout == .videoTheater {
                    self.videoPanel.togglePlayPause()
                } else if self.webPanels.indices.contains(self.state.activeSlotIndex) {
                    self.webPanels[self.state.activeSlotIndex].injectClick(at: normalizedPoint)
                }
            }
            .store(in: &cancellables)

        state.cursorScrollCommand
            .receive(on: DispatchQueue.main)
            .sink { [weak self] delta in
                guard let self, self.state.layout != .videoTheater,
                      self.webPanels.indices.contains(self.state.activeSlotIndex) else { return }
                self.webPanels[self.state.activeSlotIndex].injectScroll(delta: delta, at: self.state.cursorPosition)
            }
            .store(in: &cancellables)

        state.videoControlCommand
            .receive(on: DispatchQueue.main)
            .sink { [weak self] action in
                guard let self else { return }
                switch action {
                case .load(let url, let title):
                    self.state.currentVideoURL = url
                    self.state.currentVideoTitle = title
                    self.state.layout = .videoTheater
                    self.videoPanel.loadVideo(url: url)
                    self.showToast("正在播放：\(title)")
                case .togglePlayPause:
                    self.videoPanel.togglePlayPause()
                case .seek(let seconds):
                    self.videoPanel.seek(to: seconds)
                case .skip(let delta):
                    self.videoPanel.skip(by: delta)
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - 60/120fps 3DoF Render Loop

    private func startRenderLoop() {
        stopRenderLoop()
        let link = CADisplayLink(target: self, selector: #selector(renderFrame))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopRenderLoop() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func renderFrame() {
        let h = Double(view.bounds.height)
        guard h > 0 else { return }

        // Full 3D SBS mode bypasses 3DoF warp so left/right stereo pixels stay 1:1 aligned.
        if state.layout == .videoTheater && state.videoProjectionMode == .sbs3DFull {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            videoPanel.layer.transform = CATransform3DIdentity
            CATransaction.commit()
            return
        }

        let pose = tracking.samplePoseForRender(
            mode: state.trackingMode,
            smoothing: state.smoothingFactor,
            lockRoll: state.lockRoll,
            invertYaw: state.invertYaw,
            invertPitch: state.invertPitch
        )

        // Perspective focal length matched to StarV View vertical FOV
        let fovRad = max(12.0, min(50.0, state.verticalFOVDegrees)) * Double.pi / 180.0
        let focalLength = (h * 0.5) / tan(fovRad * 0.5)
        let radius = focalLength / max(0.45, min(1.8, state.screenScale))

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        switch state.layout {
        case .singleCinema:
            if webPanels.indices.contains(state.activeSlotIndex) {
                let transform = makeSpatialTransform(
                    focalLength: focalLength,
                    radius: radius,
                    pose: pose,
                    arcAngleRadians: 0
                )
                webPanels[state.activeSlotIndex].layer.transform = transform
            }

        case .tripleArc:
            let spacingRad = state.tripleArcSpacingDegrees * Double.pi / 180.0
            // Slot 0 = Center (0), Slot 1 = Left (-spacing), Slot 2 = Right (+spacing)
            let angles: [Double] = [0.0, -spacingRad, spacingRad]
            for (idx, panel) in webPanels.enumerated() {
                let arc = angles[idx]
                panel.layer.transform = makeSpatialTransform(
                    focalLength: focalLength,
                    radius: radius,
                    pose: pose,
                    arcAngleRadians: arc
                )
            }

        case .videoTheater:
            videoPanel.layer.transform = makeSpatialTransform(
                focalLength: focalLength,
                radius: radius,
                pose: pose,
                arcAngleRadians: 0
            )
        }

        CATransaction.commit()
    }

    private func makeSpatialTransform(
        focalLength: Double,
        radius: Double,
        pose: HeadPose,
        arcAngleRadians: Double
    ) -> CATransform3D {
        var t = CATransform3DIdentity
        t.m34 = CGFloat(-1.0 / focalLength)

        // Position virtual camera at eye (0, 0, +focalLength)
        t = CATransform3DTranslate(t, 0, 0, CGFloat(focalLength))

        // Apply inverse head rotation so virtual screens remain anchored in 3D space
        t = CATransform3DRotate(t, CGFloat(-pose.roll), 0, 0, 1)
        t = CATransform3DRotate(t, CGFloat(pose.pitch), 1, 0, 0)
        t = CATransform3DRotate(t, CGFloat(pose.yaw), 0, 1, 0)

        // Place screen on a cylinder of radius `radius` around the viewer
        if abs(arcAngleRadians) > 0.0001 {
            t = CATransform3DRotate(t, CGFloat(arcAngleRadians), 0, 1, 0)
        }
        t = CATransform3DTranslate(t, 0, 0, CGFloat(-radius))

        return t
    }
}
