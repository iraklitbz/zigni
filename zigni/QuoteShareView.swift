import SwiftUI

struct SharedQuote: Identifiable {
    let book: Quote
    var title: String { book.bookTitle }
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
            var drawing: RoseStudy?
            if item.book.usesQuill {
                drawing = EngravingLoader.quill
            } else if let received = item.book.specialEngraving ?? item.book.receivedDrawing {
                drawing = received
            } else if item.book.kind == .book {
                drawing = await RoseStudy.load(title: item.book.artKey, workID: nil)
            }
            guard !Task.isCancelled else { return }
            artwork = render(drawing: drawing)
            rendered = true
        }
    }

    private func render(drawing: RoseStudy?) -> Image? {
        let key = item.book.artKey
        let bundled = BookEngraving.matches(key) && !(RoseStudy.testingAstra && BookEngraving.isRose(key))
        let illustrated = item.book.kind == .book && (drawing != nil || bundled)
        let engraving = BookEngraving(title: key, rose: drawing, progress: 1, seed: item.book.id.uuid.0)
        // Medir el texto completo antes de exportar para evitar recortes.
        for size in [26.0, 23, 20, 17, 15] {
            let content = VStack(alignment: .leading, spacing: 18) {
                if !illustrated {
                    Text("“").font(.system(size: 62, design: .serif))
                        .foregroundStyle(gold).frame(height: 40)
                }
                Text(item.passage.text)
                    .font(.system(size: size, design: .serif))
                    .lineSpacing(5)
                    .foregroundStyle(ReadingTheme.exportInk)
                if !item.title.isEmpty {
                    Rectangle().fill(gold).frame(width: 32, height: 1)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 15, weight: .medium, design: .serif))
                            .foregroundStyle(gold)
                        if let author = item.book.choice?.authors, !author.isEmpty {
                            Text(author.uppercased())
                                .font(.system(size: 10, design: .monospaced))
                                .tracking(1.4)
                                .foregroundStyle(gold)
                        }
                    }
                }
            }
            .frame(width: 288, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            guard let measurement = ImageRenderer(content: content).uiImage,
                  measurement.size.height <= 378 else { continue }
            let available = 378 - measurement.size.height - 12
            let above = illustrated && available >= 100
            let poster = VStack(spacing: 12) {
                if above {
                    engraving.frame(width: 320, height: min(200, available))
                }
                content
            }
            .frame(width: 360, height: 450)
            .background {
                if illustrated && !above {
                    engraving.frame(width: 320, height: 210).opacity(0.23)
                }
            }
            .background(paper.gradient)
            .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: poster)
            renderer.scale = 3
            if let image = renderer.uiImage { return Image(uiImage: image) }
        }
        return nil
    }
}
