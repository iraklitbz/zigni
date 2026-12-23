import SwiftUI
import UIKit

/// Capturar el origen antes de que la vista de lectura sustituya a la fila.
struct PassageReadingTarget {
    weak var scroll: UIScrollView?
    let y: CGFloat

    init?(row: UIView) {
        var parent = row.superview
        while let view = parent, !(view is UIScrollView) {
            parent = view.superview
        }
        guard let list = parent as? UIScrollView else { return nil }
        scroll = list
        y = row.convert(row.bounds, to: list).minY
    }
}

/// El toque espera a que falle la pulsación larga. La superficie se conserva
/// mientras la fila se mueve para no cancelar el gesto al cambiar de modo.
struct PassageTouchSurface: UIViewRepresentable {
    let canReorder: Bool
    let onTap: (PassageReadingTarget?) -> Void
    let onDrag: (UIGestureRecognizer.State, CGFloat) -> Void

    final class Coordinator: NSObject {
        var surface: PassageTouchSurface
        let press = UILongPressGestureRecognizer()
        weak var viewport: UIScrollView?

        init(_ surface: PassageTouchSurface) {
            self.surface = surface
        }

        @objc func tapRow(_ tap: UITapGestureRecognizer) {
            surface.onTap(tap.view.flatMap { PassageReadingTarget(row: $0) })
        }

        @objc func dragRow(_ gesture: UILongPressGestureRecognizer) {
            if gesture.state == .began {
                var parent = gesture.view?.superview
                while let view = parent, !(view is UIScrollView) {
                    parent = view.superview
                }
                viewport = parent as? UIScrollView
            }
            // Coordenada relativa al área visible, independiente del scroll y de la fila.
            let y = gesture.location(in: viewport).y - (viewport?.bounds.minY ?? 0)
            surface.onDrag(gesture.state, y)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let coordinator = context.coordinator
        let press = coordinator.press
        press.minimumPressDuration = 0.35
        press.allowableMovement = 14
        press.isEnabled = canReorder
        press.addTarget(coordinator, action: #selector(Coordinator.dragRow(_:)))
        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.tapRow(_:)))
        tap.require(toFail: press)
        view.addGestureRecognizer(press)
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let coordinator = context.coordinator
        coordinator.surface = self
        if coordinator.press.isEnabled != canReorder {
            coordinator.press.isEnabled = canReorder
        }
    }
}

/// El desplazamiento vertical queda en manos del ScrollView desde el inicio.
struct PassageSwipeGesture: UIGestureRecognizerRepresentable {
    enum Direction { case left, right, both }
    let enabled: Bool
    var direction: Direction = .both
    let action: (UIGestureRecognizer.State, CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var direction: Direction = .both

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            guard abs(velocity.x) > abs(velocity.y) * 1.5 else { return false }
            switch direction {
            case .left: return velocity.x < 0
            case .right: return velocity.x > 0
            case .both: return true
            }
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        context.coordinator.direction = direction
        pan.delegate = context.coordinator
        pan.isEnabled = enabled
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        context.coordinator.direction = direction
        if pan.isEnabled != enabled { pan.isEnabled = enabled }
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        action(pan.state, pan.translation(in: pan.view).x)
    }
}
