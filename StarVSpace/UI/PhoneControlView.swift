import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct PhoneControlView: View {
    @ObservedObject var state = SpatialState.shared
    @ObservedObject var tracking = HeadTrackingManager.shared

    @State private var urlInputText: String = "https://www.bilibili.com"
    @State private var streamURLText: String = ""
    @State private var showSettingsSheet = false
    @State private var showVideoURLAlert = false
    @State private var showFileImporter = false
    @State private var selectedPhotoItem: PhotosPickerItem?

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.04, blue: 0.07)
                .ignoresSafeArea()

            if state.stealthTrackpadMode {
                stealthTrackpadOverlay
            } else {
                mainControllerContent
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            tracking.startTracking()
            if state.slots.indices.contains(state.activeSlotIndex) {
                urlInputText = state.slots[state.activeSlotIndex].currentURL
            }
        }
        .onChange(of: state.activeSlotIndex) { _, newIdx in
            if state.slots.indices.contains(newIdx) {
                urlInputText = state.slots[newIdx].currentURL
            }
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                await loadPickedPhotoVideo(newItem)
            }
        }
        .sheet(isPresented: $showSettingsSheet) {
            SpatialSettingsSheet()
        }
        .fullScreenCover(isPresented: $state.showLocalPreviewOnPhone) {
            LocalPreviewContainerView()
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.movie, .mpeg4Movie, .quickTimeMovie, .video],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                _ = url.startAccessingSecurityScopedResource()
                state.videoControlCommand.send(.load(url, title: url.lastPathComponent))
            }
        }
        .alert("输入网络视频流地址", isPresented: $showVideoURLAlert) {
            TextField("https://.../video.mp4 或 .m3u8", text: $streamURLText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("播放") {
                let trimmed = streamURLText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let url = URL(string: trimmed) {
                    state.videoControlCommand.send(.load(url, title: url.lastPathComponent.isEmpty ? "网络视频" : url.lastPathComponent))
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("支持 MP4 / MOV / HLS (.m3u8) / 局域网 NAS 直链")
        }
    }

    // MARK: - Main Controller UI

    private var mainControllerContent: some View {
        VStack(spacing: 12) {
            topStatusHeader
            modeAndLayoutBar

            if state.layout == .videoTheater {
                videoTheaterControlPanel
            } else {
                webControlPanel
            }

            trackpadCard
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var topStatusHeader: some View {
        HStack(spacing: 10) {
            // Glasses Connection Pill
            Button {
                if !state.isGlassesConnected {
                    state.showLocalPreviewOnPhone = true
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(state.isGlassesConnected ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(state.isGlassesConnected ? "StarV View 已连接" : "未连眼镜 · 点此预览")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(state.glassesResolutionText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)

            // AirPods 3DoF Pill
            Button {
                showSettingsSheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: tracking.isAirPodsConnected ? "airpodspro" : "gyroscope")
                        .font(.subheadline)
                        .foregroundStyle(tracking.isAirPodsConnected ? .cyan : (tracking.usingPhoneGyroFallback ? .yellow : .gray))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(tracking.isAirPodsConnected ? "AirPods 3DoF" : (tracking.usingPhoneGyroFallback ? "手机陀螺仪" : "等待 AirPods"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(String(format: "Y:%.0f° P:%.0f°", tracking.displayYawDeg, tracking.displayPitchDeg))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)

            Spacer()

            // Stealth Mode (Dim screen)
            Button {
                state.stealthTrackpadMode = true
            } label: {
                Image(systemName: "moon.fill")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.08), in: Circle())
            }

            // Settings
            Button {
                showSettingsSheet = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
        }
    }

    private var modeAndLayoutBar: some View {
        VStack(spacing: 8) {
            // Layout Switcher
            HStack(spacing: 8) {
                ForEach(SpatialLayout.allCases) { layout in
                    Button {
                        state.layout = layout
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: layout.systemImage)
                                .font(.caption)
                            Text(layout.rawValue)
                                .font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            state.layout == layout
                                ? Color.cyan.opacity(0.24)
                                : Color.white.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(state.layout == layout ? Color.cyan : Color.clear, lineWidth: 1)
                        )
                        .foregroundStyle(state.layout == layout ? .cyan : .white.opacity(0.8))
                    }
                }
            }

            // Tracking Mode + Recenter
            HStack(spacing: 8) {
                ForEach(TrackingMode.allCases) { mode in
                    Button {
                        state.trackingMode = mode
                    } label: {
                        Text(mode.rawValue)
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                state.trackingMode == mode
                                    ? Color.indigo.opacity(0.45)
                                    : Color.white.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 9)
                            )
                            .foregroundStyle(state.trackingMode == mode ? .white : .secondary)
                    }
                }

                Button {
                    let gen = UIImpactFeedbackGenerator(style: .medium)
                    gen.impactOccurred()
                    tracking.recenter()
                } label: {
                    Label("居中", systemImage: "viewfinder")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.cyan, in: RoundedRectangle(cornerRadius: 9))
                        .foregroundStyle(.black)
                }
            }
        }
    }

    // MARK: - Web Control Panel

    private var webControlPanel: some View {
        VStack(spacing: 8) {
            if state.layout == .tripleArc {
                HStack(spacing: 6) {
                    // Visual order: Left (1), Center (0), Right (2)
                    ForEach([1, 0, 2], id: \.self) { slotIdx in
                        let slot = state.slots[slotIdx]
                        Button {
                            state.activeSlotIndex = slotIdx
                        } label: {
                            VStack(spacing: 2) {
                                Text(slot.title)
                                    .font(.caption2.weight(.bold))
                                Text(slot.pageTitle)
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 6)
                            .background(
                                state.activeSlotIndex == slotIdx
                                    ? Color.cyan.opacity(0.2)
                                    : Color.white.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 9)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(state.activeSlotIndex == slotIdx ? Color.cyan : Color.clear, lineWidth: 1)
                            )
                            .foregroundStyle(.white)
                        }
                    }
                }
            }

            // Address Bar + Navigation
            HStack(spacing: 6) {
                Button { state.browserActionCommand.send(.goBack) } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 30, height: 32)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                }
                Button { state.browserActionCommand.send(.goForward) } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 30, height: 32)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                }
                Button { state.browserActionCommand.send(.reload) } label: {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 30, height: 32)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                }

                TextField("输入网址或搜索词", text: $urlInputText)
                    .font(.footnote)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit {
                        let normalized = state.normalizedURLString(from: urlInputText)
                        urlInputText = normalized
                        state.loadURLCommand.send((state.activeSlotIndex, normalized))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                Button("前往") {
                    let normalized = state.normalizedURLString(from: urlInputText)
                    urlInputText = normalized
                    state.loadURLCommand.send((state.activeSlotIndex, normalized))
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.cyan.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(.cyan)
            }
            .foregroundStyle(.white)

            // Quick Bookmarks
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SpatialState.defaultBookmarks) { bm in
                        Button {
                            urlInputText = bm.url
                            state.loadURLCommand.send((state.activeSlotIndex, bm.url))
                        } label: {
                            Label(bm.title, systemImage: bm.icon)
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.07), in: Capsule())
                                .foregroundStyle(.white.opacity(0.9))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Video Theater Control Panel

    private var videoTheaterControlPanel: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .videos) {
                    Label("相册视频", systemImage: "photo.on.rectangle")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }

                Button {
                    showFileImporter = true
                } label: {
                    Label("本地文件", systemImage: "folder")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }

                Button {
                    showVideoURLAlert = true
                } label: {
                    Label("网络流", systemImage: "link")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .foregroundStyle(.white)

            HStack {
                Text(state.currentVideoTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Picker("投影", selection: $state.videoProjectionMode) {
                    ForEach(VideoProjectionMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 175)
            }

            // Playback Scrubber & Transport
            if state.videoDuration > 0 {
                Slider(
                    value: Binding(
                        get: { state.videoProgress },
                        set: { state.videoControlCommand.send(.seek($0)) }
                    ),
                    in: 0...max(1, state.videoDuration)
                )
                .tint(.cyan)
            }

            HStack(spacing: 24) {
                Button { state.videoControlCommand.send(.skip(-15)) } label: {
                    Image(systemName: "gobackward.15").font(.title3)
                }
                Button { state.videoControlCommand.send(.togglePlayPause) } label: {
                    Image(systemName: state.isVideoPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(.cyan)
                }
                Button { state.videoControlCommand.send(.skip(15)) } label: {
                    Image(systemName: "goforward.15").font(.title3)
                }
            }
            .foregroundStyle(.white)
        }
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Giant Trackpad Card

    private var trackpadCard: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.07), Color.white.opacity(0.03)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )

            VStack(spacing: 6) {
                Image(systemName: "hand.point.up.left.and.text")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.18))
                Text("单指移动光标 · 单指轻点点击\n双指上下滚动 · 双指轻点居中")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.28))
            }
            .allowsHitTesting(false)

            TrackpadSurfaceView(
                onMoveDelta: { delta in
                    moveCursor(by: delta)
                },
                onScrollDelta: { delta in
                    state.cursorScrollCommand.send(delta)
                },
                onSingleTap: {
                    state.cursorClickCommand.send(state.cursorPosition)
                },
                onTwoFingerTap: {
                    tracking.recenter()
                }
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Stealth (OLED Black) Trackpad Mode

    private var stealthTrackpadOverlay: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TrackpadSurfaceView(
                onMoveDelta: { delta in
                    moveCursor(by: delta)
                },
                onScrollDelta: { delta in
                    state.cursorScrollCommand.send(delta)
                },
                onSingleTap: {
                    state.cursorClickCommand.send(state.cursorPosition)
                },
                onTwoFingerTap: {
                    tracking.recenter()
                }
            )

            VStack {
                HStack {
                    Button {
                        state.stealthTrackpadMode = false
                    } label: {
                        Label("退出暗黑触控", systemImage: "sun.max")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.35))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.05), in: Capsule())
                    }

                    Spacer()

                    Button {
                        tracking.recenter()
                    } label: {
                        Label("居中", systemImage: "viewfinder")
                            .font(.caption)
                            .foregroundStyle(.cyan.opacity(0.5))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.05), in: Capsule())
                    }
                }
                .padding()
                Spacer()
                Text("暗黑防漏光模式 · 双指轻点居中")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.16))
                    .padding(.bottom, 16)
            }
        }
    }

    // MARK: - Helpers

    private func moveCursor(by delta: CGPoint) {
        let sensitivity: CGFloat = 0.0028
        let nextX = max(0.0, min(1.0, state.cursorPosition.x + delta.x * sensitivity))
        let nextY = max(0.0, min(1.0, state.cursorPosition.y + delta.y * sensitivity))
        state.cursorPosition = CGPoint(x: nextX, y: nextY)
    }

    private func loadPickedPhotoVideo(_ item: PhotosPickerItem) async {
        do {
            if let data = try await item.loadTransferable(type: Data.self) {
                let tempURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent("starv_video_\(UUID().uuidString).mov")
                try data.write(to: tempURL)
                await MainActor.run {
                    state.videoControlCommand.send(.load(tempURL, title: "相册本地视频"))
                }
            }
        } catch {
            // Silently ignore canceled picker transfers
        }
    }
}

// MARK: - Spatial Tuning Settings Sheet

struct SpatialSettingsSheet: View {
    @ObservedObject var state = SpatialState.shared
    @ObservedObject var tracking = HeadTrackingManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("AirPods 头部追踪") {
                    HStack {
                        Text("状态")
                        Spacer()
                        Text(tracking.statusMessage)
                            .foregroundStyle(.secondary)
                            .font(.footnote)
                    }

                    Toggle("无耳机时用 iPhone 陀螺仪测试", isOn: Binding(
                        get: { tracking.usingPhoneGyroFallback },
                        set: { tracking.togglePhoneGyroFallback($0) }
                    ))

                    Toggle("锁定水平歪头（躺看防歪斜）", isOn: $state.lockRoll)
                    Toggle("反转水平方向 (Yaw)", isOn: $state.invertYaw)
                    Toggle("反转垂直方向 (Pitch)", isOn: $state.invertPitch)
                }

                Section("StarV View 光学与空间参数") {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("虚拟巨幕大小")
                            Spacer()
                            Text(String(format: "%.2fx", state.screenScale))
                                .foregroundStyle(.cyan)
                        }
                        Slider(value: $state.screenScale, in: 0.55...1.45, step: 0.02)
                    }

                    VStack(alignment: .leading) {
                        HStack {
                            Text("光学视场角校准 (FOV)")
                            Spacer()
                            Text(String(format: "%.1f°", state.verticalFOVDegrees))
                                .foregroundStyle(.cyan)
                        }
                        Slider(value: $state.verticalFOVDegrees, in: 16...36, step: 0.5)
                        Text("StarV View 推荐 22°~24°；若转头时画面移动偏快请调大，偏慢请调小。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading) {
                        HStack {
                            Text("三屏环绕夹角")
                            Spacer()
                            Text(String(format: "%.0f°", state.tripleArcSpacingDegrees))
                                .foregroundStyle(.cyan)
                        }
                        Slider(value: $state.tripleArcSpacingDegrees, in: 24...50, step: 1)
                    }

                    VStack(alignment: .leading) {
                        HStack {
                            Text("追踪平滑度（越小越稳，越大越跟手）")
                            Spacer()
                            Text(String(format: "%.2f", state.smoothingFactor))
                                .foregroundStyle(.cyan)
                        }
                        Slider(value: $state.smoothingFactor, in: 0.06...0.55, step: 0.02)
                    }
                }

                Section("外接眼镜诊断") {
                    Text(state.displayDebugInfo)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("重新检测 StarV View 外接屏") {
                        ExternalDisplayManager.shared.refreshExternalDisplays()
                    }
                    Button("在 iPhone 屏幕上打开 3DoF 空间预览") {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            state.showLocalPreviewOnPhone = true
                        }
                    }
                }
            }
            .navigationTitle("空间参数校准")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Local Preview Container (When Glasses Are Not Connected)

struct LocalPreviewContainerView: View {
    @ObservedObject var state = SpatialState.shared
    @ObservedObject var tracking = HeadTrackingManager.shared

    var body: some View {
        ZStack(alignment: .top) {
            SpatialStagePreviewRepresentable()
                .ignoresSafeArea()

            HStack {
                Button {
                    state.showLocalPreviewOnPhone = false
                } label: {
                    Label("返回遥控器", systemImage: "xmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                }

                Spacer()

                Button {
                    tracking.recenter()
                } label: {
                    Label("一键居中", systemImage: "viewfinder")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.cyan, in: Capsule())
                        .foregroundStyle(.black)
                }
            }
            .padding()
        }
        .preferredColorScheme(.dark)
    }
}
