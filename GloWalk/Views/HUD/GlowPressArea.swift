import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// UIKit coordinates the three press recognizers on the same hit area.
struct GlowPressArea: UIViewRepresentable {
    let holdDuration: TimeInterval
    let movementLimit: CGFloat
    let onPressingChanged: (Bool) -> Void
    let onHold: () -> Void
    let onSingleTap: () -> Void
    let onDoubleTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(area: self)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let coordinator = context.coordinator
        let hold = HoldRecognizer(target: coordinator, action: #selector(Coordinator.held))
        hold.minimumPressDuration = holdDuration
        hold.allowableMovement = movementLimit
        hold.onPressingChanged = { [weak coordinator] pressing in
            coordinator?.area.onPressingChanged(pressing)
        }

        let doubleTap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.tapped))
        doubleTap.numberOfTapsRequired = 2
        let singleTap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.tapped))

        // A recognized hold consumes its touch. A fresh double tap takes priority over a single tap.
        doubleTap.require(toFail: hold)
        singleTap.require(toFail: hold)
        singleTap.require(toFail: doubleTap)

        view.addGestureRecognizer(hold)
        view.addGestureRecognizer(doubleTap)
        view.addGestureRecognizer(singleTap)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.area = self
    }

    final class Coordinator: NSObject {
        var area: GlowPressArea

        init(area: GlowPressArea) {
            self.area = area
        }

        @objc func held(_ recognizer: UILongPressGestureRecognizer) {
            if recognizer.state == .began {
                area.onHold()
            }
        }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            if recognizer.numberOfTapsRequired == 2 {
                area.onDoubleTap()
            } else {
                area.onSingleTap()
            }
        }
    }

    private final class HoldRecognizer: UILongPressGestureRecognizer {
        var onPressingChanged: ((Bool) -> Void)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesBegan(touches, with: event)
            if state == .possible {
                onPressingChanged?(true)
            }
        }

        override func reset() {
            super.reset()
            onPressingChanged?(false)
        }
    }
}
