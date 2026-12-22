import SwiftUI
import UIKit

struct ZigniIconButton: View {
    static let diameter: CGFloat = 54

    let symbol: String
    let label: String
    var font: Font = .system(size: 18, weight: .regular)
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(font)
                .foregroundStyle(ReadingTheme.ink)
                .frame(width: Self.diameter, height: Self.diameter)
                .glassEffect(.regular, in: Circle())
                .overlay {
                    Circle().strokeBorder(ReadingTheme.bronze.opacity(0.35),
                                          lineWidth: 0.5)
                }
                .shadow(color: ReadingTheme.shadow.opacity(0.22), radius: 8, y: 4)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    private struct PressStyle: ButtonStyle {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.93 : 1)
                .opacity(configuration.isPressed ? 0.84 : 1)
                .animation(reduceMotion ? nil : .spring(duration: 0.2, bounce: 0.12),
                           value: configuration.isPressed)
        }
    }
}

struct ZigniAddButton: View {
    let action: () -> Void

    var body: some View {
        ZigniIconButton(symbol: "plus", label: "Nueva cita", font: .system(size: 23, weight: .light)) {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.6)
            action()
        }
    }
}

/// La hoja del editor cubre la biblioteca. Una ventana sin foco mantiene
/// el mismo botón sobre ambas vistas sin interceptar el resto de los gestos.
struct FloatingAddButton: UIViewRepresentable {
    let daytime: Bool
    let visible: Bool
    let action: () -> Void

    final class ButtonWindow: UIWindow {
        override var canBecomeKey: Bool { false }
        weak var button: UIView?

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard let button, button.isUserInteractionEnabled else { return false }
            return button.frame.contains(convert(point, to: button.superview))
        }
    }

    final class Anchor: UIView {
        private var floating: ButtonWindow?
        private lazy var host = UIHostingController(rootView: ZigniAddButton { [weak self] in
            self?.action?()
        })
        var action: (() -> Void)?
        var style: UIUserInterfaceStyle = .dark {
            didSet { floating?.overrideUserInterfaceStyle = style }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let scene = window?.windowScene else {
                floating?.isHidden = true
                floating = nil
                return
            }
            guard floating == nil else { return }
            let overlay = ButtonWindow(windowScene: scene)
            let root = UIViewController()
            root.view.backgroundColor = .clear
            overlay.rootViewController = root
            overlay.windowLevel = .normal + 1
            overlay.overrideUserInterfaceStyle = style
            let button = host.view!
            button.backgroundColor = .clear
            button.translatesAutoresizingMaskIntoConstraints = false
            root.addChild(host)
            root.view.addSubview(button)
            host.didMove(toParent: root)
            let safe = root.view.safeAreaLayoutGuide
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(equalToConstant: ZigniIconButton.diameter),
                button.heightAnchor.constraint(equalToConstant: ZigniIconButton.diameter),
                button.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -24),
                button.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -14)
            ])
            overlay.button = button
            floating = overlay
            overlay.isHidden = false
        }

        func setVisible(_ visible: Bool) {
            let button = host.view!
            button.isUserInteractionEnabled = visible
            button.accessibilityElementsHidden = !visible
            let alpha: CGFloat = visible ? 1 : 0
            guard button.alpha != alpha else { return }
            UIView.animate(withDuration: 0.16, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                button.alpha = alpha
            }
        }
    }

    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        return anchor
    }

    func updateUIView(_ anchor: Anchor, context: Context) {
        anchor.style = daytime ? .light : .dark
        anchor.action = action
        anchor.setVisible(visible)
    }
}
