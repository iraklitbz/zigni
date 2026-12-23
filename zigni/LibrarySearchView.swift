import SwiftUI

struct LibrarySearchView: View {
    let cards: [Quote]
    let close: () -> Void
    let select: (Quote) -> Void
    @FocusState private var focused: Bool
    @State private var query = ""
    @State private var index: LibrarySearchIndex?
    @State private var metadata: [UUID: BookInfo] = [:]

    private var term: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(ReadingTheme.bronze)
                TextField("Buscar", text: $query)
                    .focused($focused)
                    .font(.system(.body, design: .serif))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                Button {
                    focused = false
                    close()
                } label: {
                    Image(systemName: "xmark")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Cerrar búsqueda")
            }
            .padding(.leading, 18)
            .background(ReadingTheme.paper, in: Capsule())
            .overlay { Capsule().strokeBorder(ReadingTheme.bronze.opacity(0.35)) }

            if term.isEmpty {
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: close)
            } else if let index {
                let results = index.matches(term)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if results.isEmpty {
                            Text("Sin coincidencias en tu biblioteca")
                                .foregroundStyle(ReadingTheme.muted)
                                .padding(.vertical, 22)
                        }
                        ForEach(results) { card in
                            Button {
                                focused = false
                                select(card)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(card.bookTitle.isEmpty ? "Sin título" : card.bookTitle)
                                        .font(.system(.title3, design: .serif))
                                    let author = card.choice?.authors ?? metadata[card.id]?.authors ?? ""
                                    if card.kind == .author || !author.isEmpty {
                                        Text(card.kind == .author ? "Autor" : author)
                                            .font(.subheadline)
                                            .foregroundStyle(ReadingTheme.bronze)
                                    }
                                }
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 15)
                                .contentShape(Rectangle())
                            }
                            Divider().overlay(ReadingTheme.bronze.opacity(0.18))
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .id(term)
            } else {
                ProgressView()
                Spacer()
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(ReadingTheme.ink)
        .tint(ReadingTheme.bronze)
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .background(ReadingTheme.background.ignoresSafeArea())
        .accessibilityAction(.escape, close)
        .onAppear { focused = true }
        .task {
            let local = await BookService.shared.localMetadata(for: cards)
            guard !Task.isCancelled else { return }
            metadata = local
            index = LibrarySearchIndex(cards: cards, metadata: local)
        }
    }
}
