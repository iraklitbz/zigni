//
//  ContentView.swift
//  zigni
//

import SwiftUI

struct ContentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store       = QuotesStore()
    @State private var fontReady = false
    @State private var titleReady = false
    @State private var draft = Quote(passages: [])
    @AppStorage(ReadingTheme.preference) private var daytime = false
    @State private var showingSettings = false
    @State private var showingEditor = false
    @State private var saveFailed = false
    @State private var scrolledID: Quote.ID?
    @State private var hasLaunched = false
    @AppStorage("libraryLaunches") private var launches = 0
    @State private var memory: (id: UUID, passage: Passage)?
    @State private var removed: Quote?
    @State private var cardError = false

    // ── Flip / expansión del dorso ────────────────────────────────────
    @State private var loadingArt: Set<String> = []
    @State private var artRevision: [String: Int] = [:]

    private func requestArt(_ title: String, info: BookInfo) {
        let rose = BookEngraving.isRose(title)
        guard rose || !BookEngraving.matches(title),
              let id = rose ? "OL8996439W" : info.workID,
              loadingArt.insert(title).inserted else { return }
        // La descarga sobrevive al cierre de la ficha y al reciclado de la tarjeta.
        Task {
            defer { loadingArt.remove(title) }
            if await RoseStudy.load(title: title, workID: id, info: info) != nil {
                artRevision[title, default: 0] += 1
            }
        }
    }
    @State private var flippedCardID: Quote.ID? = nil   // qué tarjeta está girada
    @State private var expandedCardID: Quote.ID? = nil  // qué tarjeta está expandida a pantalla completa

    // ── Modo edición ──────────────────────────────────────────────────
    @State private var editingIsNew = false
    @State private var editorCanAdd = false
    @State private var addRequest = false

    private let bgColor     = ReadingTheme.background

    var body: some View {
        // ignoresSafeArea aquí para que geo.size.height = pantalla completa
        GeometryReader { geo in
            let layout = LibraryLayout(height: geo.size.height)
            let indexed = store.index.sections.count > 1
            let inset: CGFloat = indexed ? 14 : 0

            ZStack {
                bgColor.ignoresSafeArea()

                LibraryCarousel(cards: store.index.cards, layout: layout, indexWidth: inset,
                                currentID: $scrolledID, settingsAvailable: !store.loadFailed,
                                openSettings: { showingSettings = true }) { quote in
                    SwipeableCard(
                        cardWidth: geo.size.width - inset,
                        canPage: quote.passageCount > 1,
                        isFlipped: flipBinding(for: quote.id)
                    ) {
                        CardView(
                            quote: quote,
                            showingBack: flippedCardID == quote.id,
                            artRevision: artRevision[quote.bookTitle, default: 0],
                            drawingArt: loadingArt.contains(quote.bookTitle),
                            fontReady: fontReady,
                            titleReady: titleReady,
                            memory: memory?.id == quote.id ? memory?.passage : nil
                        ) {
                            draft = quote
                            editorCanAdd = true
                            editingIsNew = false
                            showingEditor = true
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                deleteCard(quote)
                            } label: {
                                Label("Eliminar libro y sus citas", systemImage: "trash")
                            }
                        }
                    }
                }
                .allowsHitTesting(flippedCardID == nil)

                if indexed && expandedCardID == nil && flippedCardID == nil {
                    BookIndexView(index: store.index, currentID: $scrolledID)
                        .frame(height: min(560, geo.size.height * 0.68))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

                // ── Dorso expandido a pantalla completa ───────────────
                // Inicia la consulta al confirmar el giro, mientras se completa la animación.
                if let eid = flippedCardID,
                   let eq  = store.quotes.first(where: { $0.id == eid }) {
                    let expanded = expandedCardID == eid
                    let last = eid == store.index.cards.last?.id
                    ExpandedCardBack(onWork: { requestArt(eq.bookTitle, info: $0) }, bookTitle: eq.bookTitle) {
                        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.42, bounce: 0.06)) {
                            flippedCardID  = nil
                            expandedCardID = nil
                        }
                    }
                    .id(eid)
                    // La ficha se presenta aunque SwiftUI interrumpa el giro de la tarjeta.
                    // La consulta de ExpandedCardBack corre en paralelo desde el inicio.
                    .task(id: eid) {
                        if !reduceMotion {
                            do { try await Task.sleep(for: .milliseconds(330)) } catch { return }
                        }
                        guard !Task.isCancelled, flippedCardID == eid else { return }
                        withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.36, bounce: 0.04)) {
                            expandedCardID = eid
                        }
                    }
                    .ignoresSafeArea()
                    .mask {
                        let full = expanded || reduceMotion
                        RoundedRectangle(cornerRadius: full ? 0 : 28, style: .continuous)
                            .padding(.leading, full ? 0 : 18)
                            .padding(.trailing, full ? 0 : 18 + inset)
                            .padding(.top, full ? 0 : (last ? layout.lastTop : layout.edge))
                            .padding(.bottom, full ? 0 : (last ? layout.footerHeight : layout.edge))
                    }
                    .opacity(expanded ? 1 : 0)
                    .allowsHitTesting(expanded)
                    .accessibilityHidden(!expanded)
                    .transition(.opacity)
                    .zIndex(10)
                }
            }
        }
        .ignoresSafeArea()
        .background {
            FloatingAddButton(
                daytime: daytime,
                visible: !showingSettings && flippedCardID == nil && !store.loadFailed && !saveFailed && !cardError
                    && (!showingEditor || editorCanAdd),
                action: {
                    if showingEditor {
                        guard editorCanAdd else { return }
                        editorCanAdd = false
                        addRequest = true
                    } else {
                        enterCreateMode()
                    }
                }
            )
        }
        .preferredColorScheme(daytime ? .light : .dark)
        .task { fontReady = await CardTypeface.passage.load() }
        .task { titleReady = await CardTypeface.title.load() }
        .overlay {
            if store.loadFailed {
                ContentUnavailableView("No se pudieron leer tus citas", systemImage: "book.closed",
                    description: Text("El archivo original se conserva. Vuelve a abrir la app para reintentar."))
            }
        }
        .onAppear {
            guard !hasLaunched, !store.loadFailed else { return }
            hasLaunched = true
            launches += 1
            if launches.isMultiple(of: 3), let found = store.rediscover() {
                memory = found
                scrolledID = found.id
            }
        }
        .onChange(of: scrolledID) { _, id in
            if let id, id != memory?.id { memory = nil }
        }
        .overlay(alignment: .bottomLeading) {
            if let removed, flippedCardID == nil {
                Button { undoDelete(removed) } label: {
                    Label("Deshacer", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 18)
                        .frame(height: 46)
                        .background(.regularMaterial, in: Capsule())
                }
                .foregroundStyle(.primary)
                .accessibilityLabel("Deshacer eliminación de " + removed.bookTitle)
                .padding(.leading, 24)
                .padding(.bottom, 24)
                .transition(.opacity)
                .task(id: removed.id) {
                    do { try await Task.sleep(for: .seconds(8)) } catch { return }
                    guard self.removed?.id == removed.id, !cardError else { return }
                    withAnimation { self.removed = nil }
                }
            }
        }
        .alert("No se pudo actualizar la biblioteca", isPresented: $cardError) {
            Button("Aceptar", role: .cancel) {}
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView(daytime: $daytime)
                .presentationBackground(ReadingTheme.background)
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showingEditor, onDismiss: saveDraft) {
            EditView(draft: $draft, isNewQuote: editingIsNew,
                     canAdd: $editorCanAdd, addRequest: $addRequest)
                .presentationBackground(bgColor)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(28)
        }
        .alert("No se pudo guardar la cita", isPresented: $saveFailed) {
            Button("Reintentar") { saveDraft() }
            Button("Volver al borrador") { showingEditor = true }
        }
    }

    private func deleteCard(_ quote: Quote) {
        do {
            try withAnimation(.easeOut(duration: 0.22)) {
                removed = try store.deleteCard(quote.id)
                memory = nil
            }
        } catch { cardError = true }
    }

    private func undoDelete(_ card: Quote) {
        do {
            try withAnimation(.easeOut(duration: 0.22)) {
                try store.restoreCard(card)
                scrolledID = card.id
                removed = nil
            }
        } catch { cardError = true }
    }

    // MARK: - Flip binding

    private func flipBinding(for id: Quote.ID) -> Binding<Bool> {
        Binding(
            get: { flippedCardID == id },
            set: { flippedCardID = $0 ? id : nil }
        )
    }

    // MARK: - Modo creación

    private func enterCreateMode() {
        draft = Quote(passages: [])
        editorCanAdd = false
        editingIsNew = true
        showingEditor = true
    }

    private func saveDraft() {
        addRequest = false
        do {
            if let id = try store.commit(draft) {
                memory = nil
                scrolledID = id
            }
        } catch {
            saveFailed = true
        }
    }
}

#Preview {
    ContentView()
}
