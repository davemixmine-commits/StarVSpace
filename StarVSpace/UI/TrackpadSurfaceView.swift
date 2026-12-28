import SwiftUI
import UIKit

/// Native UIKit multi-touch trackpad surface:
/// - 1-finger pan: move laser cursor on active virtual screen
/// - 1-finger tap: click at cursor
/// - 2-finger pan: scroll active web page
/// - 2-finger tap: recenter 3DoF spatial view
struct TrackpadSurfaceView: UIViewRepresentable {
    var onMoveDelta: (CGPoint) -> Void
    var onScrollDelta: (CGPoint) -> Void
    var onSingleTap: () -> Void
    var onTwoFingerTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onMoveDelta: onMoveDelta,
            onScrollDelta: onScrollDelta,
            onSingleTap: onSingleTap,
            onTwoFingerTap: onTwoFingerTap
        )
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true

        let oneFingerPan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleOneFingerPan(_:)))
        oneFingerPan.minimumNumberOfTouches = 1
        oneFingerPan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(oneFingerPan)

        let twoFingerPan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTwoFingerPan(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        view.addGestureRecognizer(twoFingerPan)

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTouchesRequired = 1
        view.addGestureRecognizer(singleTap)

        let twoFingerTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTwoFingerTap(_:)))
        twoFingerTap.numberOfTouchesRequired = 2
        view.addGestureRecognizer(twoFingerTap)

        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onMoveDelta = onMoveDelta
        context.coordinator.onScrollDelta = onScrollDelta
        context.coordinator.onSingleTap = onSingleTap
        context.coordinator.onTwoFingerTap = onTwoFingerTap
    }

    final class Coordinator: NSObject {
        var onMoveDelta: (CGPoint) -> Void
        var onScrollDelta: (CGPoint) -> Void
        var onSingleTap: () -> Void
        var onTwoFingerTap: () -> Void
        private let haptic = UIImpactFeedbackGenerator(style: .light)
        private let heavyHaptic = UIImpactFeedbackGenerator(style: .medium)

        init(
            onMoveDelta: @escaping (CGPoint) -> Void,
            onScrollDelta: @escaping (CGPoint) -> Void,
            onSingleTap: @escaping () -> Void,
            onTwoFingerTap: @escaping () -> Void
        ) {
            self.onMoveDelta = onMoveDelta
            self.onScrollDelta = onScrollDelta
            self.onSingleTap = onSingleTap
            self.onTwoFingerTap = onTwoFingerTap
        }

        @objc func handleOneFingerPan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view else { return }
            let translation = gesture.translation(in: view)
            gesture.setTranslation(.zero, in: view)
            if translation != .zero {
                onMoveDelta(translation)
            }
        }

        @objc func handleTwoFingerPan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view else { return }
            let translation = gesture.translation(in: view)
            gesture.setTranslation(.zero, in: view)
            if translation != .zero {
                // Natural scrolling direction
                onScrollDelta(CGPoint(x: -translation.x * 2.2, y: -translation.y * 2.5))
            }
        }

        @objc func handleSingleTap(_ gesture: UITapGestureRecognizer) {
            haptic.impactOccurred()
            onSingleTap()
        }

        @objc func handleTwoFingerTap(_ gesture: UITapGestureRecognizer) {
            heavyHaptic.impactOccurred()
            onTwoFingerTap()
        }
    }
}

/// SwiftUI wrapper to preview SpatialStageViewController directly on iPhone when glasses are unplugged.
struct SpatialStagePreviewRepresentable: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> SpatialStageViewController {
        SpatialStageViewController()
    }

    func updateUIViewController(_ uiViewController: SpatialStageViewController, context: Context) {}
}
