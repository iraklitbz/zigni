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
    @State private var showingEditor = false
    @State private var saveFailed = false
    @State private var scrolledID: Quote.ID?
    @State private var hasLaunched = false
    @AppStorage("libraryLaunches") private var launches = 0
    @State private var memory: (id: UUID, passage: Passage)?
    @State private var removed: Quote?
    @State private var cardError = false

    // ── Flip / expansión del dorso ────────────────────────────────────
    @State private var flippedCardID: Quote.ID? = nil   // qué tarjeta está girada
    @State private var expandedCardID: Quote.ID? = nil  // qué tarjeta está expandida a pantalla completa

    // ── Modo edición ──────────────────────────────────────────────────
    @State private var editingIsNew = false

    private let bgColor     = Color(red: 0.071, green: 0.059, blue: 0.051)
    private let accentColor = Color(red: 0.48,  green: 0.384, blue: 0.282)

    var body: some View {
        // ignoresSafeArea aquí para que geo.size.height = pantalla completa
        GeometryReader { geo in
            let cardH = geo.size.height * 0.84
            let indexed = store.index.sections.count > 1
            let inset: CGFloat = indexed ? 14 : 0

            ZStack {
                bgColor.ignoresSafeArea()

                // ── Carrusel ──────────────────────────────────────────
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(store.index.cards) { quote in
                            SwipeableCard(
                                cardWidth: geo.size.width - inset,
                                canPage: quote.passageCount > 1,
                                bookTitle: quote.bookTitle,
                                isFlipped: flipBinding(for: quote.id),
                                onFlipComplete: {
                                    guard flippedCardID == quote.id else { return }
                                    withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.36, bounce: 0.04)) {
                                        expandedCardID = quote.id
                                    }
                                }
                            ) {
                                CardView(
                                    quote: quote,
                                    fontReady: fontReady,
                                    titleReady: titleReady,
                                    memory: memory?.id == quote.id ? memory?.passage : nil
                                ) {
                                    draft = quote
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
                            .frame(height: cardH)
                            .scrollTransition(
                                .interactive
                            ) { [reduceMotion] content, phase in
                                let distance = abs(phase.value)
                                return content
                                    .scaleEffect(reduceMotion ? 1 : 1 - 0.07 * distance)
                                    .opacity(1 - 0.42 * distance)
                            }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $scrolledID, anchor: .center)
                .padding(.trailing, inset)
                .contentMargins(
                    .vertical,
                    (geo.size.height - cardH) / 2,
                    for: .scrollContent
                )
                // El ScrollView ocupa toda la pantalla incluidas safe areas
                .ignoresSafeArea()

                // ── Degradados: capas independientes que cubren la pantalla entera ──
                // Así no hay corte visual en el notch ni en el home indicator
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [bgColor, bgColor.opacity(0)],
                        startPoint: .top, endPoint: .bottom
                    )
                    .frame(height: 130)
                    Spacer()
                    LinearGradient(
                        colors: [bgColor.opacity(0), bgColor],
                        startPoint: .top, endPoint: .bottom
                    )
                    .frame(height: 130)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)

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
                    ExpandedCardBack(bookTitle: eq.bookTitle) {
                        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.42, bounce: 0.06)) {
                            flippedCardID  = nil
                            expandedCardID = nil
                        }
                    }
                    .id(eid)
                    .ignoresSafeArea()
                    .mask {
                        let full = expanded || reduceMotion
                        RoundedRectangle(cornerRadius: full ? 0 : 28, style: .continuous)
                            .padding(.leading, full ? 0 : 18)
                            .padding(.trailing, full ? 0 : 18 + inset)
                            .padding(.vertical, full ? 0 : (geo.size.height - cardH) / 2)
                    }
                    .opacity(expanded ? 1 : 0)
                    .allowsHitTesting(expanded)
                    .accessibilityHidden(!expanded)
                    .transition(.opacity)
                    .zIndex(10)
                }

                // ── Botón "+" ─────────────────────────────────────────
                if !showingEditor && expandedCardID == nil && !store.loadFailed {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Button { enterCreateMode() } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundStyle(.white)
                                    .frame(width: 48, height: 48)
                                    .background(accentColor.gradient, in: Circle())
                                    .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                            }
                            .accessibilityLabel("Nueva cita")
                            .padding(.bottom, 24)
                            .padding(.trailing, 32)
                        }
                    }
                    .ignoresSafeArea()
                    .transition(.opacity.animation(.easeInOut(duration: 0.25)))
                }
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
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
            } else {
                enterCreateMode()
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
        .sheet(isPresented: $showingEditor, onDismiss: saveDraft) {
            EditView(draft: $draft, isNewQuote: editingIsNew)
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
        editingIsNew = true
        showingEditor = true
    }

    private func saveDraft() {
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
