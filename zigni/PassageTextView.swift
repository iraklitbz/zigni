import SwiftUI
import UIKit

/// La lista desplaza la fila completa. UIKit solo edita y selecciona el texto.
struct PassageTextView: UIViewRepresentable {
    @Binding var text: String
    let autofocus: Bool
    let onFocus: (UITextView?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.tintColor = UIColor(red: 0.79, green: 0.66, blue: 0.49, alpha: 1)
        let system = UIFont.systemFont(ofSize: 19, weight: .light)
        let font = UIFont(descriptor: system.fontDescriptor.withDesign(.serif) ?? system.fontDescriptor, size: 19)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 7
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .paragraphStyle: paragraph,
            .foregroundColor: UIColor(red: 0.918, green: 0.890, blue: 0.847, alpha: 1)
        ]
        view.attributedText = NSAttributedString(string: text, attributes: attributes)
        view.typingAttributes = attributes
        view.delegate = context.coordinator
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if autofocus {
            DispatchQueue.main.async { [weak view] in
                guard let view, view.window != nil else { return }
                view.becomeFirstResponder()
            }
        }
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        // No reasignar texto durante la escritura: se perderían selección y composición.
        if !view.isFirstResponder && view.text != text { view.text = text }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0 else { return nil }
        let measured = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: max(44, ceil(measured.height)))
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: PassageTextView
        init(_ parent: PassageTextView) { self.parent = parent }

        func textViewDidBeginEditing(_ textView: UITextView) { parent.onFocus(textView) }
        func textViewDidEndEditing(_ textView: UITextView) { parent.onFocus(nil) }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            textView.invalidateIntrinsicContentSize()
        }
    }
}
