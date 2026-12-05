import SwiftUI
import UIKit

struct GlassPad: UIViewRepresentable {
    @ObservedObject var session: SessionController

    func makeUIView(context: Context) -> GlassPadUIView {
        let view = GlassPadUIView()
        view.onMove = { dx, dy in
            session.nudge(dx: Double(dx), dy: Double(dy))
        }
        view.onClick = { button in
            session.click(button, at: session.cursor)
        }
        view.onScroll = { horizontal, vertical in
            session.scroll(horizontal: horizontal, vertical: vertical)
        }
        view.onDrag = { down in
            session.button(.left, down: down)
        }
        view.onEdge = { paused in
            session.setEdgePaused(paused)
        }
        view.shouldForward = {
            SessionHub.shared.session.inputGate.isForwarding
        }
        return view
    }

    func updateUIView(_ uiView: GlassPadUIView, context: Context) {}
}

final class GlassPadUIView: UIView {
    var onMove: ((CGFloat, CGFloat) -> Void)?
    var onClick: ((PointerButton) -> Void)?
    var onScroll: ((Int, Int) -> Void)?
    var onDrag: ((Bool) -> Void)?
    var onEdge: ((Bool) -> Void)?
    var shouldForward: () -> Bool = { true }

    private var began = CGPoint.zero
    private var lastTranslation = CGPoint.zero
    private var fingers = 1
    private var scrollRemainder = CGPoint.zero
    private var dragging = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.04, alpha: 1)
        isMultipleTouchEnabled = true
        let pan = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
        pan.maximumNumberOfTouches = 2
        let tap = UITapGestureRecognizer(target: self, action: #selector(tap(_:)))
        let right = UITapGestureRecognizer(target: self, action: #selector(rightTap(_:)))
        right.numberOfTouchesRequired = 2
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(hold(_:)))
        hold.minimumPressDuration = 0.35
        tap.require(toFail: hold)
        addGestureRecognizer(pan)
        addGestureRecognizer(tap)
        addGestureRecognizer(right)
        addGestureRecognizer(hold)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func pan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            began = gesture.location(in: self)
            fingers = max(1, gesture.numberOfTouches)
            lastTranslation = .zero
            scrollRemainder = .zero
        case .changed:
            fingers = max(fingers, gesture.numberOfTouches)
            let translation = gesture.translation(in: self)
            if paused(translation) { return }
            guard shouldForward() else { return }
            let dx = translation.x - lastTranslation.x
            let dy = translation.y - lastTranslation.y
            lastTranslation = translation
            if fingers >= 2 {
                emitScroll(dx: dx, dy: dy)
            } else {
                onMove?(dx, dy)
            }
        default:
            onEdge?(false)
            if dragging {
                dragging = false
                onDrag?(false)
            }
        }
    }

    @objc private func tap(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        began = gesture.location(in: self)
        if paused(.zero) { return }
        guard shouldForward() else { return }
        onClick?(.left)
    }

    @objc private func rightTap(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        began = gesture.location(in: self)
        if paused(.zero) { return }
        guard shouldForward() else { return }
        onClick?(.right)
    }

    @objc private func hold(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            began = gesture.location(in: self)
            if paused(.zero) { return }
            guard shouldForward() else { return }
            dragging = true
            onDrag?(true)
        case .ended, .cancelled, .failed:
            if dragging {
                dragging = false
                onDrag?(false)
            }
            onEdge?(false)
        default:
            break
        }
    }

    private func emitScroll(dx: CGFloat, dy: CGFloat) {
        scrollRemainder.x += dx
        scrollRemainder.y += dy
        let step: CGFloat = 36
        while abs(scrollRemainder.x) >= step {
            let direction = scrollRemainder.x > 0 ? 1 : -1
            onScroll?(direction, 0)
            scrollRemainder.x -= CGFloat(direction) * step
        }
        while abs(scrollRemainder.y) >= step {
            let direction = scrollRemainder.y > 0 ? 1 : -1
            onScroll?(0, direction)
            scrollRemainder.y -= CGFloat(direction) * step
        }
    }

    private func paused(_ translation: CGPoint) -> Bool {
        let decision = EdgeGuard.decide(
            began: PlanePoint(x: began.x, y: began.y),
            translation: PlanePoint(x: translation.x, y: translation.y),
            viewSize: PlaneSize(width: bounds.width, height: bounds.height)
        )
        if case .pause = decision {
            onEdge?(true)
            return true
        }
        onEdge?(false)
        return false
    }
}
