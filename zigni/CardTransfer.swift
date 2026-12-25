import SwiftUI
import UIKit

struct CardTransfer: Codable, Identifiable {
    let version: Int
    var card: Quote
    var id: UUID { card.id }
    private static let limit = 5 * 1024 * 1024

    static func export(_ original: Quote) async throws -> URL {
        var card = original
        if card.kind == .book, let special = card.specialEngraving {
            card.sharedDrawing = try JSONEncoder().encode(special)
        }
        if card.kind == .book && !card.usesQuill {
            let metadata = await BookService.shared.localMetadata(for: [original])[original.id]
            if card.sharedSynopsis == nil, let info = metadata, !info.description.isEmpty {
                card.sharedSynopsis = info.description
            }
            if card.sharedDrawing == nil, let drawing = await RoseStudy.load(title: card.artKey, workID: nil) {
                card.sharedDrawing = try JSONEncoder().encode(drawing)
            }
        }
        let data = try JSONEncoder().encode(CardTransfer(version: 1, card: card))
        guard data.count <= limit else { throw CocoaError(.fileWriteOutOfSpace) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = card.bookTitle.prefix(64).map { $0.isLetter || $0.isNumber || $0 == " " ? $0 : "-" }
        let url = folder.appendingPathComponent(name.isEmpty ? "Tarjeta" : String(name)).appendingPathExtension("zigni")
        try data.write(to: url, options: .atomic)
        return url
    }

    static func read(_ url: URL) throws -> Self {
        let invalid = CocoaError(.fileReadCorruptFile)
        guard url.isFileURL, url.pathExtension.lowercased() == "zigni" else { throw invalid }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: limit + 1), data.count <= limit else { throw invalid }
        var packet = try JSONDecoder().decode(Self.self, from: data)
        let card = packet.card
        guard packet.version == 1, card.bookTitle.count <= 1000, card.passages.count <= 5000,
              !card.bookTitle.isEmpty || card.passages.contains(where: { !$0.text.isEmpty }),
              (card.sharedSynopsis?.count ?? 0) <= 50000 else { throw invalid }
        if let choice = card.choice {
            guard choice.id.range(of: #"^OL[0-9]{1,16}W$"#, options: .regularExpression) != nil,
                  choice.title == card.bookTitle, choice.authors.count <= 2000 else { throw invalid }
        }
        if let bytes = card.sharedDrawing {
            guard bytes.count <= 300000 else { throw invalid }
            let drawing = try JSONDecoder().decode(RoseStudy.self, from: bytes)
            for layer in [drawing.ink, drawing.shade] {
                for (paths, count) in [(layer.lines, 0), (layer.curves, 8), (layer.circles, 3)] {
                    guard paths.count <= 4000, paths.allSatisfy({ path in
                        (count == 0 ? path.count >= 4 && path.count.isMultiple(of: 2) : path.count == count)
                            && path.allSatisfy { abs($0) <= 4096 }
                    }) else { throw invalid }
                }
            }
        }
        // El identificador de otra biblioteca nunca debe sustituir una tarjeta local.
        packet.card.id = UUID()
        return packet
    }
}

struct CardFileSheet: UIViewControllerRepresentable, Identifiable {
    let url: URL
    var id: URL { url }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        let file = url
        controller.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: file)
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

extension Quote {
    var receivedDrawing: RoseStudy? {
        guard let sharedDrawing else { return nil }
        return try? JSONDecoder().decode(RoseStudy.self, from: sharedDrawing)
    }
}

struct CardImportPreview: View {
    let card: Quote
    let plan: QuotesStore.ImportPlan
    let accept: (Set<Int>) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0
    @State private var selected: Set<Int>
    @State private var expanded: Int?

    init(card: Quote, plan: QuotesStore.ImportPlan, accept: @escaping (Set<Int>) -> Void) {
        self.card = card
        self.plan = plan
        self.accept = accept
        _selected = State(initialValue: plan.available)
    }

    private var actionTitle: String {
        if plan.available.isEmpty { return plan.existing == nil ? "Añadir tarjeta" : "Cerrar" }
        return selected.count == 1 ? "Importar 1 cita" : "Importar \(selected.count) citas"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header.padding(.bottom, 16)
                    ForEach(card.passages.indices, id: \.self) { i in
                        Divider()
                        ImportPassageRow(text: card.passages[i].text, expanded: expanded == i,
                                         selected: selected.contains(i), selectable: plan.available.contains(i),
                                         alreadySaved: plan.saved.contains(i)) {
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                                expanded = expanded == i ? nil : i
                            }
                        } toggle: {
                            if !selected.insert(i).inserted { selected.remove(i) }
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
            }
            .background(ReadingTheme.paper)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 4) {
                    if !plan.available.isEmpty {
                        Button(selected == plan.available ? "Deseleccionar todas" : "Seleccionar todas") {
                            selected = selected == plan.available ? [] : plan.available
                        }
                        .font(.subheadline)
                        .frame(minHeight: 40)
                    }
                    Button {
                        if plan.available.isEmpty && plan.existing != nil { dismiss() }
                        else { accept(selected) }
                    } label: {
                        Text(actionTitle).frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(ReadingTheme.paper)
                    .disabled(selected.isEmpty && !plan.available.isEmpty)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
                .background(.regularMaterial)
            }
            .navigationTitle("Importar tarjeta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
        .tint(ReadingTheme.bronze)
        .onAppear { withAnimation(.easeInOut(duration: 1.6)) { progress = 1 } }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(card.bookTitle.isEmpty ? "Sin título" : card.bookTitle)
                .font(.system(.title, design: .serif))
            if let author = card.choice?.authors, !author.isEmpty {
                Text(author).font(.subheadline).foregroundStyle(ReadingTheme.bronze)
            }
            if plan.existing != nil {
                Text(card.kind == .author ? "Este autor ya está en tu biblioteca." : "Este libro ya está en tu biblioteca.")
                    .font(.system(.body, design: .serif))
            }
            if let art = card.specialEngraving ?? (card.usesQuill ? EngravingLoader.quill : card.receivedDrawing) {
                BookEngraving(title: card.artKey, rose: art, progress: reduceMotion ? 1 : progress)
                    .frame(height: 130)
            }
            let total = card.passages.count
            let fresh = plan.available.count
            let saved = plan.saved.count
            let received = total == 1 ? "1 cita recibida" : "\(total) citas recibidas"
            let known = saved == 1 ? "1 ya guardada" : "\(saved) ya guardadas"
            let added = fresh == 1 ? "1 nueva" : "\(fresh) nuevas"
            Text([received, known, added].joined(separator: " · "))
                .font(.subheadline).foregroundStyle(ReadingTheme.bronze)
            if fresh > 0 {
                Text("Toca para leer. Desliza a la izquierda para cambiar la selección.")
                    .font(.footnote).foregroundStyle(ReadingTheme.muted)
            }
        }
    }
}

private struct ImportPassageRow: View {
    let text: String
    let expanded: Bool
    let selected: Bool
    let selectable: Bool
    let alreadySaved: Bool
    let read: () -> Void
    let toggle: () -> Void
    @State private var offset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Button(action: read) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(text)
                        .font(.system(size: ReadingTheme.passageSize, design: .serif))
                        .lineSpacing(6)
                        .lineLimit(expanded ? nil : 3)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(selectable || expanded ? ReadingTheme.ink : ReadingTheme.muted)
                    if !selectable {
                        Label(alreadySaved ? "Ya guardada" : "Repetida en el envío", systemImage: "checkmark")
                            .font(.caption).foregroundStyle(ReadingTheme.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .accessibilityHint(expanded ? "Contraer cita" : "Leer cita completa")
            if selectable {
                Button(action: toggle) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(ReadingTheme.bronze)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(selected ? "Desmarcar cita" : "Seleccionar cita")
            }
        }
        .buttonStyle(.plain)
        .offset(x: offset)
        .gesture(PassageSwipeGesture(enabled: selectable, direction: .left) { state, x in
            switch state {
            case .changed:
                if !reduceMotion { offset = max(-32, min(0, x * 0.4)) }
            case .ended, .failed, .cancelled:
                if state == .ended && x < -54 { toggle() }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { offset = 0 }
            default: break
            }
        })
    }
}
