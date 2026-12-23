import SwiftUI

struct SharedQuote: Identifiable {
    let title: String
    let passage: Passage
    var id: UUID { passage.id }
    var text: String {
        title.isEmpty ? passage.text : "«\(passage.text)»\n\n— \(title)"
    }
}

struct QuoteShareView: View {
    @Environment(\.colorScheme) private var scheme
    let item: SharedQuote
    @Environment(\.dismiss) private var dismiss
    @State private var artwork: Image?
    @State private var rendered = false
    private let gold = ReadingTheme.bronze
    private let paper = ReadingTheme.paper

    var body: some View {
        VStack(spacing: 22) {
            HStack {
                Text("Compartir cita").font(.headline)
                Spacer()
                Button("Cerrar") { dismiss() }
            }
            if let artwork {
                artwork.resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .accessibilityLabel(item.text)
                ShareLink(item: artwork, preview: SharePreview("Cita", image: artwork)) {
                    Label("Compartir imagen", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(ReadingTheme.paper)
            } else if rendered {
                ScrollView {
                    Text(item.text).font(.system(.title3, design: .serif)).lineSpacing(6)
                }
                Text("La cita es larga. Compártela como texto para enviarla completa.")
                    .foregroundStyle(.secondary)
                    .font(.footnote)
            } else {
                ProgressView()
            }
            ShareLink(item: item.text) {
                Label("Compartir como texto", systemImage: "text.quote")
            }
        }
        .padding(24)
        .tint(gold)
        .presentationBackground(ReadingTheme.background)
        .presentationDragIndicator(.visible)
        .task {
            artwork = render()
            rendered = true
        }
    }

    private func render() -> Image? {
        // Medir el texto completo antes de exportar para evitar recortes.
        for size in [26.0, 23, 20, 17, 15] {
            let content = VStack(alignment: .leading, spacing: 18) {
                Text("“").font(.system(size: 62, design: .serif))
                    .foregroundStyle(gold).frame(height: 40)
                Text(item.passage.text)
                    .font(.system(size: size, design: .serif))
                    .lineSpacing(5)
                    .foregroundStyle(ReadingTheme.exportInk)
                if !item.title.isEmpty {
                    Rectangle().fill(gold).frame(width: 32, height: 1)
                    Text(item.title.uppercased())
                        .font(.system(size: 11, weight: .medium, design: .serif))
                        .tracking(1.6).foregroundStyle(gold)
                }
            }
            .frame(width: 288, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            guard let measurement = ImageRenderer(content: content).uiImage,
                  measurement.size.height <= 378 else { continue }
            let renderer = ImageRenderer(content: content
                .frame(width: 360, height: 450)
                .background(paper.gradient)
                .environment(\.colorScheme, scheme))
            renderer.scale = 3
            if let image = renderer.uiImage { return Image(uiImage: image) }
        }
        return nil
    }
}
