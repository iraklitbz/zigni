//
//  ContentView.swift
//  zigni
//

import SwiftUI

struct ContentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store       = QuotesStore()
    @State private var draft = Quote(passages: [])
    @AppStorage(ReadingTheme.preference) private var daytime = false
    @State private var outgoing: CardFileSheet?
    @State private var incoming: CardTransfer?
    @State private var transferError = false
    @State private var searching = false
    @State private var showingSettings = false
    @State private var showingEditor = false
    @State private var saveFailed = false
    @AppStorage("librarySection") private var preferredSection = Quote.Kind.book
    @State private var bookPosition: Quote.ID?
    @State private var authorPosition: Quote.ID?

    private var section: Quote.Kind {
        if store.authors.cards.isEmpty { return .book }
        if store.books.cards.isEmpty { return .author }
        return preferredSection
    }

    private func reveal(_ id: Quote.ID) {
        guard let card = store.quotes.first(where: { $0.id == id }) else { return }
        preferredSection = card.kind
        if card.kind == .author { authorPosition = id }
        else { bookPosition = id }
    }

    @State private var hasLaunched = false
    @AppStorage("libraryLaunches") private var launches = 0
    @State private var memory: (id: UUID, passage: Passage)?
    @State private var removed: Quote?
    @State private var cardError = false

    // ── Flip / expansión del dorso ────────────────────────────────────
    @Environment(\.scenePhase) private var scenePhase
    @State private var resumingArt: Set<String> = []
    @State private var loadingArt: Set<String> = []
    @State private var artRevision: [String: Int] = [:]

    private var pendingKey: String {
        "pendingDrawings." + RoseStudy.drawingVersion
    }

    private var pendingArt: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: pendingKey) as? [String: String] ?? [:] }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: pendingKey) }
    }

    private var pendingSince: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: pendingKey + ".since") as? [String: Double] ?? [:] }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: pendingKey + ".since") }
    }

    private func finishArt(_ title: String) {
        pendingArt[title] = nil
        pendingSince[title] = nil
        resumingArt.remove(title)
    }

    private func refreshArt() async {
        let books = store.quotes.filter { $0.kind == .book && !$0.usesQuill && $0.specialEngraving == nil && $0.sharedDrawing == nil }
        let titles = Set(books.map(\.artKey))
        var chosen: [String: String] = [:]
        for card in books { chosen[card.artKey] = card.choice?.id }
        let pending = pendingArt
        let now = Date().timeIntervalSince1970
        let started = pendingSince
        // Los trabajos de D1 caducan a los cinco minutos. No animar intentos antiguos.
        resumingArt = Set(pending.keys.filter { titles.contains($0) && now - (started[$0] ?? 0) < 300 })
        for title in pending.keys where !titles.contains(title) { finishArt(title) }
        var queue = Array(pending.keys.filter(titles.contains)) + Array(titles.subtracting(pending.keys))
        for delay in [0, 4, 6, 10, 15, 20, 25, 30, 30, 30, 30, 30, 30, 30, 10] {
            guard !queue.isEmpty else { return }
            if delay > 0 {
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            }
            for title in queue {
                guard !Task.isCancelled else { return }
                if delay > 0 && !resumingArt.contains(title) { continue }
                if pending[title] == nil {
                    guard !BookEngraving.matches(title),
                          await RoseStudy.load(title: title, workID: nil) == nil else { continue }
                }
                let workID: String?
                if let id = pending[title] ?? chosen[title] { workID = id }
                else if BookEngraving.isRose(title) { workID = "OL8996439W" }
                else { workID = await BookService.shared.cachedWorkID(title: title) }
                guard let workID, !Task.isCancelled else { continue }
                let revision = artRevision[title, default: 0]
                // Sin BookInfo solo se permite GET, nunca generar otra ilustración.
                let drawing = await RoseStudy.load(title: title, workID: workID)
                guard !Task.isCancelled else { return }
                if drawing != nil {
                    finishArt(title)
                    if revision == artRevision[title, default: 0] { artRevision[title, default: 0] += 1 }
                } else if pending[title] != nil && Date().timeIntervalSince1970 - (started[title] ?? 0) >= 300 {
                    finishArt(title)
                }
            }
            queue = Array(resumingArt)
        }
        resumingArt.removeAll()
    }

    private func requestArt(_ title: String, info: BookInfo) {
        let rose = BookEngraving.isRose(title)
        guard rose || !BookEngraving.matches(title),
              let id = rose ? "OL8996439W" : info.workID,
              loadingArt.insert(title).inserted else { return }
        let revision = artRevision[title, default: 0]
        // La descarga sobrevive al cierre de la ficha y al reciclado de la tarjeta.
        Task {
            defer { loadingArt.remove(title) }
            let drawing = await RoseStudy.load(title: title, workID: id, info: info, onSubmission: {
                pendingArt[title] = id
                pendingSince[title] = Date().timeIntervalSince1970
            }, onRejection: { finishArt(title) })
            if drawing != nil {
                finishArt(title)
                if revision == artRevision[title, default: 0] { artRevision[title, default: 0] += 1 }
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
            let index = section == .book ? store.books : store.authors
            let position = section == .book ? $bookPosition : $authorPosition
            let indexed = index.sections.count > 1
            let inset: CGFloat = indexed ? 14 : 0

            ZStack {
                bgColor.ignoresSafeArea()

                LibraryCarousel(cards: index.cards, layout: layout, indexWidth: inset,
                                currentID: position, section: $preferredSection,
                                hasSections: !store.books.cards.isEmpty && !store.authors.cards.isEmpty,
                                hasSearch: store.quotes.count > 2, settingsAvailable: !store.loadFailed,
                                openSettings: { showingSettings = true }, openSearch: { searching = true }) { quote in
                    SwipeableCard(
                        cardWidth: geo.size.width - inset,
                        canPage: quote.passageCount > 1,
                        isFlipped: flipBinding(for: quote.id)
                    ) {
                        CardView(
                            quote: quote,
                            showingBack: flippedCardID == quote.id,
                            artRevision: artRevision[quote.artKey, default: 0],
                            drawingArt: quote.kind == .author ? AuthorPortraits.shared.loading(quote.bookTitle) : (loadingArt.contains(quote.artKey) || resumingArt.contains(quote.artKey)),
                            memory: memory?.id == quote.id ? memory?.passage : nil
                        ) {
                            openEditor(quote)
                        }
                        .contextMenu {
                            Button {
                                Task {
                                    do { outgoing = CardFileSheet(url: try await CardTransfer.export(quote)) }
                                    catch { transferError = true }
                                }
                            } label: {
                                Label("Compartir tarjeta", systemImage: "square.and.arrow.up")
                            }
                            Button(role: .destructive) {
                                deleteCard(quote)
                            } label: {
                                Label(quote.kind == .author ? "Eliminar autor y sus citas" : "Eliminar libro y sus citas", systemImage: "trash")
                            }
                        }
                    }
                }
                .allowsHitTesting(flippedCardID == nil && !searching)

                if indexed && expandedCardID == nil && flippedCardID == nil && !searching {
                    BookIndexView(index: index, currentID: position)
                        .frame(height: min(560, geo.size.height * 0.68))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

                // ── Dorso expandido a pantalla completa ───────────────
                // Inicia la consulta al confirmar el giro, mientras se completa la animación.
                if let eid = flippedCardID,
                   let eq  = store.quotes.first(where: { $0.id == eid }) {
                    let expanded = expandedCardID == eid
                    let last = eid == index.cards.last?.id
                    ExpandedCardBack(onWork: { if eq.specialEngraving == nil && eq.sharedDrawing == nil { requestArt(eq.artKey, info: $0) } },
                                     sharedSynopsis: eq.sharedSynopsis,
                                     bookTitle: eq.bookTitle, choice: eq.choice,
                                     isAuthor: eq.kind == .author, manualTitle: eq.usesQuill,
                                     offersMatching: eq.offersMatching,
                                     identify: { identify(eq, as: $0) }) {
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
                visible: outgoing == nil && incoming == nil && !searching && !showingSettings && flippedCardID == nil && !store.loadFailed && !saveFailed && !cardError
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
        .overlay {
            if store.index.cards.isEmpty && !store.loadFailed {
                EmptyLibraryView(openSettings: { showingSettings = true }, create: enterCreateMode)
            }
        }
        .overlay {
            if searching {
                LibrarySearchView(cards: store.index.cards, close: { searching = false }) { quote in
                    searching = false
                    reveal(quote.id)
                    openEditor(quote)
                }
            }
        }
        .preferredColorScheme(daytime ? .light : .dark)
        .overlay {
            if store.loadFailed {
                ContentUnavailableView("No se pudieron leer tus citas", systemImage: "book.closed",
                    description: Text("El archivo original se conserva. Vuelve a abrir la app para reintentar."))
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active, !store.loadFailed else { return }
            resumingArt = Set(pendingSince.filter { Date().timeIntervalSince1970 - $0.value < 300 }.keys)
            for author in store.quotes where author.kind == .author {
                await AuthorPortraits.shared.restore(author.bookTitle)
            }
            await EditorialCatalog.shared.refresh()
            guard !Task.isCancelled else { return }
            await refreshArt()
        }
        .onAppear {
            guard !hasLaunched, !store.loadFailed else { return }
            hasLaunched = true
            launches += 1
            if launches.isMultiple(of: 3), let found = store.rediscover(),
               store.quotes.contains(where: { $0.id == found.id && $0.kind == section }) {
                memory = found
                reveal(found.id)
            }
        }
        .onChange(of: section == .book ? bookPosition : authorPosition) { _, id in
            if let id, id != memory?.id { memory = nil }
        }
        .overlay(alignment: .bottomLeading) {
            if let removed, flippedCardID == nil, !searching {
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
        .onOpenURL { url in
            do {
                guard !store.loadFailed else { throw CocoaError(.fileReadCorruptFile) }
                incoming = try CardTransfer.read(url)
            } catch { transferError = true }
        }
        .sheet(item: $outgoing) { file in file }
        .sheet(item: $incoming) { packet in
            CardImportPreview(card: packet.card, plan: store.importPlan(for: packet.card)) { selection in
                do {
                    let id = try store.importCard(packet.card, selection: selection)
                    flippedCardID = nil
                    expandedCardID = nil
                    searching = false
                    memory = nil
                    reveal(id)
                    incoming = nil
                } catch {
                    incoming = nil
                    transferError = true
                }
            }
        }
        .alert("No se pudo procesar la tarjeta", isPresented: $transferError) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text("Comprueba que el archivo .zigni sea válido y que tengas espacio disponible.")
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView(daytime: $daytime)
                .presentationBackground(ReadingTheme.background)
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(28)
        }
        .fullScreenCover(isPresented: $showingEditor, onDismiss: saveDraft) {
            EditView(draft: $draft, isNewQuote: editingIsNew,
                     showFirstPassageHint: editingIsNew && store.quotes.isEmpty,
                     canAdd: $editorCanAdd, addRequest: $addRequest)
                .presentationBackground(bgColor)
        }
        .alert("No se pudo guardar la cita", isPresented: $saveFailed) {
            Button("Reintentar") { saveDraft() }
            Button("Volver al borrador") { showingEditor = true }
        }
    }

    private func identify(_ quote: Quote, as selection: Quote.Identification) {
        guard flippedCardID == quote.id, quote.offersMatching else { return }
        var updated = quote
        updated.identify(as: selection)
        do {
            guard let savedID = try store.commit(updated) else { return }
            // La fusión con un libro existente puede cambiar el identificador de tarjeta.
            memory = nil
            reveal(savedID)
            flippedCardID = savedID
            expandedCardID = savedID
        } catch {
            cardError = true
        }
    }

    private func openEditor(_ quote: Quote) {
        draft = quote
        editorCanAdd = true
        editingIsNew = false
        showingEditor = true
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
                reveal(card.id)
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
        draft.manualTitle = true
        draft.kind = section
        editingIsNew = true
        showingEditor = true
    }

    private func saveDraft() {
        addRequest = false
        do {
            if let id = try store.commit(draft) {
                memory = nil
                reveal(id)
            }
        } catch {
            saveFailed = true
        }
    }
}

#Preview {
    ContentView()
}
