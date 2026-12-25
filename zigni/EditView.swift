//
//  EditView.swift
//  zigni
//

import SwiftUI
import UIKit

// MARK: - Preference key para capturar frames de cada passage
private struct PassageFrameKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct EditView: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var draft: Quote
    @FocusState private var titleFocused: Bool
    @State private var suggestions: [BookChoice] = []
    @State private var resultsFor = ""
    @State private var titleSearchStarted = false

    private var titleQuery: String {
        guard titleSearchStarted else { return "" }
        return draft.bookTitle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var searchingTitle: Bool {
        draft.kind == .book && draft.choice == nil && titleQuery.count >= 3 && resultsFor != titleQuery
    }

    private func suggestTitles(_ query: String) async {
        resultsFor = ""
        guard query.count >= 3 else { return }
        var books: [BookChoice] = []
        if draft.kind == .book, draft.choice == nil {
            do {
                try await Task.sleep(for: .milliseconds(350))
                books = try await BookService.shared.suggestions(for: query)
            } catch {
                // Sin conexión se puede seguir escribiendo y elegir «Es un autor».
            }
        }
        guard !Task.isCancelled, titleQuery == query else { return }
        suggestions = books
        resultsFor = query
    }

    private func chooseBook(_ book: BookChoice) {
        titleSearchStarted = false
        draft.sharedDrawing = nil
        draft.sharedSynopsis = nil
        draft.identify(as: .book(book))
        if titleFocused { titleFocused = false }
    }

    private var proposedBook: BookChoice? {
        guard !titleFocused, !draft.declinedMatching, draft.choice == nil, draft.kind == .book,
              !resultsFor.isEmpty, resultsFor == titleQuery else { return nil }
        return suggestions.first
    }

    private func bookConfirmation(_ book: BookChoice) -> some View {
        HStack(spacing: 0) {
            Menu {
                ForEach(suggestions) { item in
                    Button {
                        chooseBook(item)
                    } label: {
                        Text(item.title)
                        Text(item.authors.isEmpty ? "Autor desconocido" : item.authors)
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text("¿Es este libro?").font(.caption).foregroundStyle(titleColor)
                    Text(book.title).font(.system(.body, design: .serif)).foregroundStyle(quoteColor)
                    if !book.authors.isEmpty {
                        Text(book.authors).font(.subheadline).foregroundStyle(titleColor)
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityHint("Ver opciones de libros")
            Button { chooseBook(book) } label: {
                Image(systemName: "checkmark").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Vincular libro")
            Button {
                draft.identify(as: .none)
            } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Mantener mi título")
        }
        .buttonStyle(.plain)
        .foregroundStyle(titleColor)
        .padding(.leading, 34)
        .padding(.trailing, 22)
        .padding(.vertical, 8)
        .background(titleColor.opacity(0.055))
    }

    private var suggestionList: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                ForEach(suggestions) { book in
                    Button {
                        chooseBook(book)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(book.title)
                                .font(.system(.body, design: .serif))
                                .foregroundStyle(quoteColor)
                                .lineLimit(2)
                            Text(book.authors.isEmpty ? "Autor desconocido" : book.authors)
                                .font(.subheadline)
                                .foregroundStyle(titleColor)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(titleColor.opacity(0.18))
                }
                Button {
                    draft.declinedMatching = false
                    draft.sharedDrawing = nil
                    draft.sharedSynopsis = nil
                    draft.choice = nil
                    draft.manualTitle = true
                    draft.kind = draft.kind == .book ? .author : .book
                    if draft.kind == .author { titleFocused = false }
                } label: {
                    Label(draft.kind == .book ? "Es un autor" : "Es un libro",
                          systemImage: draft.kind == .book ? "person" : "book.closed")
                        .font(.subheadline)
                        .foregroundStyle(titleColor)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 34)
            .background(bgColor)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, height in
            suggestionHeight = height
        }
        .frame(maxHeight: suggestionHeight > 0 ? suggestionHeight : 280)
    }

    @State private var suggestionHeight: CGFloat = 0
    @State private var expandedID: UUID?
    @State private var openingHeight: CGFloat?
    @State private var readingTarget: PassageReadingTarget?
    @State private var autofocusID: UUID?
    @State private var started = false
    private var focusedPassageID: UUID? { activeEditor == nil ? nil : expandedID }
    let isNewQuote: Bool
    let showFirstPassageHint: Bool

    // Paleta
    private let bgColor     = ReadingTheme.background
    private let cardBg      = ReadingTheme.paper
    private let titleColor  = ReadingTheme.bronze
    private let quoteColor  = ReadingTheme.ink

    // ── Teclado ───────────────────────────────────────────────────────
    @State private var keyboardVisible = false
    @State private var pendingFocus: UUID?
    @State private var clipboardText: String? = nil

    // ── Escáner de cámara ─────────────────────────────────────────────
    @State private var scanUnavailable = false
    @State private var activeEditor: UITextView?
    @State private var editorFrame: CGRect = .zero
    @State private var manualScroll = false
    @State private var closing = false

    // ── Debug ──────────────────────────────────────────────────────────
    #if DEBUG && GESTURE_DIAGNOSTICS
    @State private var showDebug = false
    @State private var gestureLog: [(time: String, msg: String)] = []

    private func glog(_ msg: String) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"
        let entry = (time: f.string(from: Date()), msg: msg)
        DispatchQueue.main.async {
            gestureLog.insert(entry, at: 0)
            if gestureLog.count > 20 { gestureLog.removeLast() }
        }
    }
    #endif


    // ── Modo selección (multi) ─────────────────────────────────────────
    @State private var selectedPassageIDs: Set<UUID> = []
    @State private var share: SharedQuote?
    @State private var showDeleteConfirm = false

    // ── Reordenación ──────────────────────────────────────────────────
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pickup = UIImpactFeedbackGenerator(style: .medium)
    @State private var landing = UIImpactFeedbackGenerator(style: .soft)
    @State private var crossing = UISelectionFeedbackGenerator()
    @State private var drag: PassageReorder?
    @State private var passageFrames: [UUID: CGRect] = [:]
    @State private var position = ScrollPosition(edge: .top)
    @State private var scrollY: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    @State private var maxScroll: CGFloat = 0

    @Binding private var canAdd: Bool
    @Binding private var addRequest: Bool

    init(draft: Binding<Quote>, isNewQuote: Bool, showFirstPassageHint: Bool = false,
         canAdd: Binding<Bool> = .constant(false), addRequest: Binding<Bool> = .constant(false)) {
        _canAdd = canAdd
        _addRequest = addRequest
        _draft = draft
        self.isNewQuote = isNewQuote
        self.showFirstPassageHint = showFirstPassageHint
    }

    private var reorderAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.14) : .spring(duration: 0.26, bounce: 0.08)
    }

    private var passageActionsBlocked: Bool {
        expandedID != nil || titleFocused || keyboardVisible
    }

    private var canClose: Bool {
        !closing && !passageActionsBlocked && activeEditor == nil && pendingFocus == nil
            && selectedPassageIDs.isEmpty && drag == nil
    }

    private func saveAndClose() {
        guard canClose else { return }
        closing = true
        removeEmptyPassages()
        dismiss()
    }

    private var focusedPassageIsEmpty: Bool {
        guard let id = focusedPassageID, id == expandedID else { return false }
        return draft.passages.first(where: { $0.id == id })?
            .text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
    }

    private var openingMotion: Animation? {
        reduceMotion ? nil : .timingCurve(0.20, 0.84, 0.25, 1, duration: 0.36)
    }

    private func expandPassage(_ id: UUID, target: PassageReadingTarget?) {
        readingTarget = target
        withAnimation(openingMotion) { expandedID = id }
    }

    // Usar la altura desplegada una sola vez. No seguir el texto al editar.
    private func alignReadingStart(_ id: UUID, height: CGFloat) async {
        guard let frame = passageFrames[id], viewportHeight > 0 else { return }
        guard let target = readingTarget, let list = target.scroll else {
            let y = PassageReadingLayout.offset(top: scrollY + frame.minY, height: height,
                                                viewport: viewportHeight, current: scrollY)
            if abs(y - scrollY) > 0.5 {
                withAnimation(openingMotion) { position.scrollTo(y: y) }
            }
            return
        }
        let inset = list.adjustedContentInset
        let current = list.contentOffset.y + inset.top
        let viewport = list.bounds.height - inset.top - inset.bottom
        let destination = PassageReadingLayout.offset(top: target.y, height: height,
                                                      viewport: viewport, current: current)
        guard abs(destination - current) > 0.5 else { return }
        // Esperar solo si UIKit todavía conserva la altura de la lista cerrada.
        for _ in 0..<40 {
            guard !Task.isCancelled, expandedID == id, activeEditor == nil,
                  !list.isDragging, list.window != nil else { return }
            if list.contentSize.height - viewport + 0.5 >= destination {
                let point = CGPoint(x: list.contentOffset.x, y: destination - inset.top)
                list.setContentOffset(point, animated: !reduceMotion)
                return
            }
            do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
        }
    }

    private func dismissEditing() {
        guard drag == nil else { return }
        openingHeight = nil
        readingTarget = nil
        hideKeyboard()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) {
            if let id = expandedID, draft.passages.contains(where: {
                $0.id == id && $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }) {
                draft.passages.removeAll { $0.id == id }
                if draft.featuredPassageID == id { draft.featuredPassageID = nil }
            }
            expandedID = nil
        }
    }

    private func tapBelowPassages() {
        guard selectedPassageIDs.isEmpty, drag == nil, pendingFocus == nil else { return }
        if expandedID != nil || activeEditor != nil {
            dismissEditing()
            return
        }
        titleFocused = false
        appendPassage()
    }

    private func appendPassage() {
        guard selectedPassageIDs.isEmpty, drag == nil, pendingFocus == nil else { return }
        let passage = Passage()
        pendingFocus = passage.id
        draft.passages.append(passage)
    }

    private func hideKeyboard() {
        autofocusID = nil
        titleFocused = false
        activeEditor?.resignFirstResponder()
    }

    var body: some View {
        ZStack {
            bgColor.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {

                HStack {
                    if canClose {
                        ZigniIconButton(symbol: "chevron.down", label: "Guardar y cerrar libro", action: saveAndClose)
                    } else if focusedPassageIsEmpty && UIImagePickerController.isSourceTypeAvailable(.camera) {
                        ZigniIconButton(symbol: "text.viewfinder", label: "Escanear texto", action: scanPassage)
                    }

                    Spacer()
                        .frame(height: 44)
                        .contentShape(Rectangle())
                        .onTapGesture { dismissEditing() }

                    if !selectedPassageIDs.isEmpty {
                        ZigniIconButton(symbol: "checkmark", label: "Terminar selección") {
                            selectedPassageIDs.removeAll()
                            showDeleteConfirm = false
                        }
                    } else if activeEditor != nil || titleFocused || keyboardVisible {
                        ZigniIconButton(symbol: "keyboard.chevron.compact.down", label: "Ocultar teclado") {
                            dismissEditing()
                        }
                    }
                }
                .disabled(drag != nil)
                .frame(height: ZigniIconButton.diameter)
                .padding(.horizontal, 22)
                .padding(.top, 24)

                Color.clear
                    .frame(height: 18)
                    .contentShape(Rectangle())
                    .onTapGesture { dismissEditing() }

                // ── Campo: título del libro ───────────────────────────
                TextField(draft.kind == .author ? "Nombre del autor" : "Título del libro", text: Binding(
                    get: { draft.bookTitle },
                    set: { value in
                        if value != draft.bookTitle {
                            draft.declinedMatching = false
                            draft.sharedDrawing = nil
                            draft.sharedSynopsis = nil
                            draft.choice = nil
                            draft.manualTitle = true
                        }
                        draft.bookTitle = value
                    }
                ), axis: .vertical)
                    .font(ReadingTheme.bookTitleFont)
                    .tracking(0.35)
                    .lineSpacing(4)
                    .textInputAutocapitalization(.sentences)
                    .lineLimit(1...3)
                    .foregroundStyle(titleFocused ? quoteColor : titleColor)
                    .tint(titleColor)
                    .focused($titleFocused)
                    .onChange(of: titleFocused) { _, focused in
                        if focused { titleSearchStarted = true }
                    }
                    .padding(.trailing, titleFocused || searchingTitle ? 28 : 0)
                    .overlay(alignment: .trailing) {
                        if searchingTitle {
                            BookshelfLoader()
                                .scaleEffect(0.58)
                                .frame(width: 20, height: 20)
                                .accessibilityLabel("Buscando libros")
                                .allowsHitTesting(false)
                        }
                    }
                    .task(id: [titleQuery, draft.kind.rawValue, draft.choice?.id ?? ""]) { await suggestTitles(titleQuery) }
                    .disabled(drag != nil || !selectedPassageIDs.isEmpty)
                    .overlay {
                        if drag != nil || expandedID != nil { Color.clear.contentShape(Rectangle()).onTapGesture { dismissEditing() } }
                    }
                    .padding(.top, 18)
                    .padding(.horizontal, 34)

                Rectangle()
                    .fill(titleColor.opacity(0.22))
                    .frame(height: 0.5)
                    .padding(.horizontal, 34)
                    .padding(.top, 14)

                VStack(spacing: 0) {
                    if let book = proposedBook {
                        bookConfirmation(book)
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: proposedBook?.id)

                // ── Pasajes ───────────────────────────────────────────
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            let nextToExpanded = expandedID.flatMap { id in
                                draft.passages.drop(while: { $0.id != id }).dropFirst().first?.id
                            }
                            ForEach($draft.passages) { $passage in
                                passageRow(passage: passage, text: $passage.text)
                                    .overlay(alignment: .top) {
                                        if passage.id != draft.passages.first?.id {
                                            let hidden = passage.id == expandedID || passage.id == nextToExpanded || drag != nil
                                            Rectangle()
                                                .fill(titleColor.opacity(0.26))
                                                .frame(height: 0.5)
                                                .padding(.horizontal, 34)
                                                .opacity(hidden ? 0 : 1)
                                                .animation(.easeOut(duration: 0.18), value: hidden)
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    .zIndex(drag?.id == passage.id ? 1 : 0)
                                    .id(passage.id)
                            }
                        }
                        .scrollTargetLayout()
                        // El espacio libre queda debajo de la lista, sin estirar las filas.
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                        Color.clear
                            .frame(maxWidth: .infinity, minHeight: keyboardVisible ? 44 : 120)
                            .contentShape(Rectangle())
                            .onTapGesture { tapBelowPassages() }
                    }
                    .frame(minHeight: viewportHeight, alignment: .top)
                    .background(Color.clear.contentShape(Rectangle()).onTapGesture { dismissEditing() })
                }
                .frame(maxHeight: .infinity)
                .scrollPosition($position)
                .onChange(of: focusedPassageID) { _, id in
                    if let id { revealPassage(id) }
                }
                .scrollDisabled(drag != nil)
                .onScrollGeometryChange(for: ScrollGeometry.self) { $0 } action: { _, geo in
                    let shrank = geo.containerSize.height < viewportHeight
                    viewportHeight = geo.containerSize.height
                    maxScroll = max(0, geo.contentSize.height - geo.containerSize.height)
                    scrollY = geo.contentOffset.y
                    updateDestination()
                    if shrank, let id = focusedPassageID {
                        if let frame = passageFrames[id], frame.height > viewportHeight {
                            revealCaret()
                        } else {
                            revealPassage(id)
                        }
                    }
                }
                .task(id: openingHeight) {
                    if let id = expandedID, let height = openingHeight {
                        await alignReadingStart(id, height: height)
                    }
                }
                .task(id: drag?.id) { await autoScroll() }
                .coordinateSpace(name: "passageScroll")
                .scrollDismissesKeyboard(.never)
                .onScrollPhaseChange { _, phase in
                    manualScroll = phase == .tracking || phase == .interacting || phase == .decelerating
                }
                .scrollBounceBehavior(.basedOnSize)
                .onPreferenceChange(PassageFrameKey.self) { frames in
                    passageFrames = frames
                    if let id = pendingFocus, frames[id] != nil {
                        pendingFocus = nil
                        autofocusID = id
                        expandedID = id
                    }
                }

                .overlay(alignment: .top) {
                    if titleFocused, resultsFor == titleQuery, !resultsFor.isEmpty {
                        suggestionList
                    }
                }

                if let clip = clipboardText, keyboardVisible, focusedPassageIsEmpty {
                    pasteBar(clip)
                }
            }

            #if DEBUG && GESTURE_DIAGNOSTICS
            // ── Debug overlay ──────────────────────────────────────────
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    HStack(spacing: 8) {
                        if showDebug {
                            Button {
                                gestureLog.removeAll()
                            } label: {
                                Text("clear")
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(.gray)
                            }
                        }
                        Button {
                            withAnimation { showDebug.toggle() }
                        } label: {
                            Text(showDebug ? "✕" : "⚙")
                                .font(.system(size: 12))
                                .foregroundStyle(.white)
                                .padding(6)
                                .background(Circle().fill(Color.white.opacity(showDebug ? 0.25 : 0.12)))
                        }
                    }
                    .padding(.trailing, 12)
                    .padding(.top, 8)
                }

                if showDebug {
                    VStack(alignment: .leading, spacing: 0) {
                        // Estado actual
                        VStack(alignment: .leading, spacing: 3) {
                            Text("ESTADO")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundStyle(.yellow)
                                .padding(.bottom, 2)
                            debugLine("focused   ", focusedPassageID?.uuidString.prefix(6) ?? "nil")
                            debugLine("reordering", drag?.id.uuidString.prefix(6) ?? "nil")
                            debugLine("dragY     ", String(format: "%.0f", drag?.translation ?? 0))
                            debugLine("selected  ", "\(selectedPassageIDs.count)")
                            debugLine("passages  ", "\(draft.passages.count)")
                            debugLine("keyboard  ", keyboardVisible ? "visible" : "hidden")
                        }
                        .padding(.bottom, 8)

                        Rectangle()
                            .fill(Color.white.opacity(0.15))
                            .frame(height: 0.5)
                            .padding(.bottom, 6)

                        // Log de gestos
                        Text("GESTOS (recientes)")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(.yellow)
                            .padding(.bottom, 4)

                        if gestureLog.isEmpty {
                            Text("— sin eventos —")
                                .font(.system(size: 8, design: .monospaced))
                                .foregroundStyle(.gray)
                        } else {
                            ForEach(Array(gestureLog.prefix(12).enumerated()), id: \.offset) { _, entry in
                                HStack(alignment: .top, spacing: 6) {
                                    Text(entry.time)
                                        .font(.system(size: 7, design: .monospaced))
                                        .foregroundStyle(.gray)
                                    Text(entry.msg)
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.85)))
                    .padding(.horizontal, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                Spacer()
            }
            .animation(.spring(duration: 0.2), value: showDebug)
            .animation(.default, value: gestureLog.count)
            .allowsHitTesting(true)
            #endif
        }
        .onChange(of: selectedPassageIDs.isEmpty && drag == nil && !passageActionsBlocked
                  && pendingFocus == nil && (!isNewQuote || started), initial: true) { _, available in
            canAdd = available
        }
        .onChange(of: addRequest, initial: true) { _, requested in
            guard requested else { return }
            addRequest = false
            guard !passageActionsBlocked else { return }
            appendPassage()
        }
        .overlay(alignment: .bottom) {
            if !selectedPassageIDs.isEmpty {
                if showDeleteConfirm {
                    Color.clear
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.spring(duration: 0.25)) {
                                showDeleteConfirm = false
                            }
                        }
                        .accessibilityHidden(true)
                }
                deleteNotch
                    .padding(.bottom, 14)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: selectedPassageIDs.isEmpty)
        .gesture(PassageSwipeGesture(enabled: canClose, direction: .right) { state, offset in
            if state == .ended && offset >= 72 { saveAndClose() }
        })
        .interactiveDismissDisabled(drag != nil || passageActionsBlocked)
        .sheet(item: $share) { QuoteShareView(item: $0) }
        .alert("Escáner de texto no disponible", isPresented: $scanUnavailable) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text("Comprueba que Texto en vivo esté activado en Ajustes › General › Idioma y región.")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
            if isNewQuote && focusedPassageIsEmpty { checkClipboard() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
            withAnimation(.spring(duration: 0.3)) { clipboardText = nil }
        }
        .onAppear {
            guard !started else { return }
            started = true
            if isNewQuote && selectedPassageIDs.isEmpty {
                if draft.passages.isEmpty { draft.passages.append(Passage()) }
                if let id = draft.passages.first?.id {
                    if passageFrames[id] != nil { autofocusID = id; expandedID = id }
                    else { pendingFocus = id }
                }
            }
        }
    }

    private func revealPassage(_ id: UUID) {
        guard !manualScroll, let frame = passageFrames[id], viewportHeight > 0 else { return }
        // El segundo toque respeta el párrafo elegido para editar.
        guard frame.height <= viewportHeight else { return }
        guard frame.minY < 0 || frame.maxY > viewportHeight else { return }
        position.scrollTo(id: id, anchor: .center)
    }

    private func revealCaret() {
        guard !manualScroll, viewportHeight > 0, !editorFrame.isEmpty,
              let editor = activeEditor, editor.isFirstResponder,
              let range = editor.selectedTextRange, range.isEmpty else { return }
        let caret = editor.caretRect(for: range.end)
            .offsetBy(dx: 0, dy: editorFrame.minY - editor.bounds.minY)
        let margin: CGFloat = 16
        if caret.maxY > viewportHeight - margin {
            position.scrollTo(y: max(0, scrollY + caret.maxY - viewportHeight + margin))
        } else if caret.minY < margin {
            position.scrollTo(y: max(0, scrollY + caret.minY - margin))
        }
    }

    private func rowMode(for id: UUID) -> PassageRow.Mode {
        if expandedID == id { return .expanded }
        if passageActionsBlocked { return .outside }
        if drag != nil { return .dragging }
        return selectedPassageIDs.isEmpty ? .reading : .selecting
    }

    // MARK: - Passage Row

    @ViewBuilder
    private func passageRow(passage: Passage, text: Binding<String>) -> some View {
        let isSelected = selectedPassageIDs.contains(passage.id)
        let isReordering = drag?.id == passage.id && drag?.landingOffset == nil
        PassageRow(
            text: text,
            mode: rowMode(for: passage.id),
            isSelected: isSelected,
            isReordering: isReordering,
            canReorder: draft.passages.count > 1 && (drag == nil || isReordering),
            onDrag: { state, y in handleDrag(state, y: y, id: passage.id) },
            autofocus: autofocusID == passage.id,
            onTap: { target in
                if passageActionsBlocked { dismissEditing() }
                else { expandPassage(passage.id, target: target) }
            },
            onSelect: {
                haptic(.soft)
                if !isSelected { removeEmptyPassages(except: passage.id) }
                withAnimation(reorderAnimation) {
                    if isSelected { selectedPassageIDs.remove(passage.id) }
                    else { selectedPassageIDs.insert(passage.id) }
                    showDeleteConfirm = false
                }
            },
            onFocus: { editor in
                activeEditor = editor
                if editor != nil { autofocusID = nil }
            },
            onFrame: { editorFrame = $0 },
            onTextChange: revealCaret,
            showHint: showFirstPassageHint && draft.passages.count == 1
        )
        .overlay(alignment: .bottomTrailing) {
            if expandedID == passage.id, !keyboardVisible, activeEditor == nil,
               autofocusID == nil, !passage.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                PassageReadingActions(
                    text: passage.text,
                    isFeatured: draft.featuredPassageID == passage.id,
                    onFeature: {
                        haptic(.soft)
                        draft.featuredPassageID = draft.featuredPassageID == passage.id ? nil : passage.id
                    },
                    onShare: { share = SharedQuote(book: draft, passage: passage) }
                )
                .padding(.trailing, 20)
                .padding(.bottom, 6)
                .transition(.opacity)
            }
        }
        .onGeometryChange(for: CGFloat?.self) { proxy in
            expandedID == passage.id ? proxy.size.height : nil
        } action: { height in
            guard let height, height > 0, expandedID == passage.id,
                  openingHeight == nil, autofocusID == nil, activeEditor == nil else { return }
            openingHeight = height
        }
        .accessibilityAction(named: "Subir cita") { movePassage(passage.id, by: -1) }
        .accessibilityAction(named: "Bajar cita") { movePassage(passage.id, by: 1) }
        .clipShape(RoundedRectangle(cornerRadius: isReordering ? 16 : 0, style: .continuous))
        .shadow(color: ReadingTheme.shadow.opacity(isReordering ? 0.35 : 0), radius: isReordering ? 10 : 0, y: 5)
        .scaleEffect(isReordering && !reduceMotion ? 1.025 : 1)
        .offset(y: passageOffset(passage.id))
        // Medir la posición de reposo, sin incluir el desplazamiento visual.
        .background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: PassageFrameKey.self,
                    value: [passage.id: geo.frame(in: .named("passageScroll"))]
                )
            }
        )
        .animation(.spring(duration: 0.3), value: isSelected)
    }

    // MARK: - Delete Notch

    private var deleteNotch: some View {
        ZStack(alignment: .bottom) {
            // Tooltip de confirmación — flota sobre el notch
            if showDeleteConfirm {
                VStack(spacing: 4) {
                    Text(selectedPassageIDs.count == 1
                            ? "¿Eliminar esta cita?"
                            : "¿Eliminar las \(selectedPassageIDs.count) citas?")
                        .font(.system(.subheadline, design: .serif, weight: .medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(quoteColor)

                    Button {
                        deleteSelectedPassages()
                    } label: {
                        Text("Eliminar")
                            .font(.system(.subheadline, design: .serif, weight: .bold))
                            .foregroundStyle(.red)
                            .frame(minWidth: 100, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 4)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(cardBg)
                        .shadow(color: ReadingTheme.shadow.opacity(0.35), radius: 14, y: 4)
                )
                .offset(y: -60)
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)))
            }

            Button {
                if showDeleteConfirm {
                    deleteSelectedPassages()
                } else {
                    withAnimation(.spring(duration: 0.25)) {
                        showDeleteConfirm = true
                    }
                }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 17, weight: .light))
                    .foregroundStyle(Color.red)
                    .frame(width: 64, height: 46)
            }
            .accessibilityLabel(showDeleteConfirm ? "Confirmar eliminación" : "Eliminar selección")
            .background(
                RoundedRectangle(cornerRadius: 23)
                    .fill(cardBg)
                    .shadow(color: ReadingTheme.shadow.opacity(0.25), radius: 10, y: 2)
            )
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func pasteBar(_ text: String) -> some View {
        HStack(spacing: 12) {
            Text(text)
                .font(.system(size: 12, weight: .regular, design: .serif))
                .foregroundStyle(quoteColor.opacity(0.55))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            ZigniIconButton(symbol: "doc.on.clipboard", label: "Pegar texto") {
                UIApplication.shared.sendAction(
                    #selector(UIResponder.paste(_:)),
                    to: nil, from: nil, for: nil
                )
                withAnimation(.spring(duration: 0.25)) { clipboardText = nil }
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(cardBg)
                .shadow(color: ReadingTheme.shadow.opacity(0.3), radius: 10, y: -2)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func scanPassage() {
        guard focusedPassageID != nil, focusedPassageIsEmpty else { return }
        // El editor activo recibe la selección de Texto en vivo al pulsar Insertar.
        let action = #selector(UIResponder.captureTextFromCamera(_:))
        guard let editor = activeEditor, editor.isFirstResponder,
              editor.canPerformAction(action, withSender: nil) else {
            scanUnavailable = true
            return
        }
        clipboardText = nil
        editor.captureTextFromCamera(nil)
    }

    private func checkClipboard() {
        let text = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let valid = !text.isEmpty && text.contains(where: { $0.isLetter })
        withAnimation(.spring(duration: 0.35)) {
            clipboardText = valid ? text : nil
        }
    }

    private func deleteSelectedPassages() {
        haptic(.rigid)
        withAnimation(.spring(duration: 0.3)) {
            draft.passages.removeAll { selectedPassageIDs.contains($0.id) }
            if let featured = draft.featuredPassageID, selectedPassageIDs.contains(featured) {
                draft.featuredPassageID = nil
            }
            selectedPassageIDs.removeAll()
            showDeleteConfirm = false
        }
    }

    private func handleDrag(_ state: UIGestureRecognizer.State, y: CGFloat, id: UUID) {
        switch state {
        case .began:
            guard drag == nil, let index = draft.passages.firstIndex(where: { $0.id == id }) else { return }
            pickup.impactOccurred()
            crossing.prepare()
            landing.prepare()
            withAnimation(reorderAnimation) {
                drag = PassageReorder(id: id, source: index, originY: y, initialScroll: scrollY,
                                      fingerY: y, target: index)
            }
        case .changed:
            guard drag?.id == id else { return }
            drag?.fingerY = y
            updateDestination()
        case .ended, .cancelled:
            guard var active = drag, active.id == id, active.landingOffset == nil else { return }
            let frames = draft.passages.compactMap { passageFrames[$0.id] }
            let cancelled = state != .ended || frames.count != draft.passages.count
            if !cancelled {
                active.fingerY = y
                active.target = active.destination(frames: frames, scroll: scrollY)
            }
            active.settle(frames: frames, cancelled: cancelled)
            let source = active.source
            let target = active.target
            if source != target { landing.impactOccurred() }

            // Encajar en el hueco antes de sustituir los offsets por el orden real.
            withAnimation(.easeOut(duration: reduceMotion ? 0.1 : 0.18), completionCriteria: .removed) {
                drag = active
            } completion: {
                guard drag?.id == id else { return }
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    if source != target, draft.passages.indices.contains(source),
                       draft.passages.indices.contains(target), draft.passages[source].id == id {
                        var passages = draft.passages
                        let passage = passages.remove(at: source)
                        passages.insert(passage, at: target)
                        draft.passages = passages
                    }
                    drag = nil
                }
            }
        default: break
        }
    }

    private func updateDestination() {
        guard let active = drag, active.landingOffset == nil else { return }
        let frames = draft.passages.compactMap { passageFrames[$0.id] }
        guard frames.count == draft.passages.count else { return }
        let target = active.destination(frames: frames, scroll: scrollY)
        guard target != active.target else { return }
        crossing.selectionChanged()
        crossing.prepare()
        landing.prepare()
        withAnimation(reorderAnimation) { drag?.target = target }
    }

    private func passageOffset(_ id: UUID) -> CGFloat {
        guard let active = drag, let frame = passageFrames[active.id],
              let index = draft.passages.firstIndex(where: { $0.id == id }) else { return 0 }
        return active.offset(index: index, scroll: scrollY, stride: frame.height)
    }

    private func autoScroll() async {
        while let active = drag, active.landingOffset == nil, !Task.isCancelled {
            let speed = active.scrollSpeed(height: viewportHeight)
            let next = min(maxScroll, max(0, scrollY + speed / 60))
            if speed != 0 && next != scrollY { position.scrollTo(y: next) }
            do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
        }
    }

    private func movePassage(_ id: UUID, by step: Int) {
        guard drag == nil, !passageActionsBlocked, selectedPassageIDs.isEmpty,
              let index = draft.passages.firstIndex(where: { $0.id == id }),
              draft.passages.indices.contains(index + step) else { return }
        withAnimation(reorderAnimation) {
            draft.passages.swapAt(index, index + step)
        }
        selectionHaptic()
    }

    private func removeEmptyPassages(except keepID: UUID? = nil) {
        draft.passages.removeAll {
            $0.id != keepID && $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    #if DEBUG && GESTURE_DIAGNOSTICS
    @ViewBuilder
    private func debugLine(_ label: String, _ value: some StringProtocol) -> some View {
        HStack(spacing: 6) {
            Text(label + ":")
                .font(.system(size: 9, weight: .regular, design: .monospaced))
                .foregroundStyle(.gray)
            Text(value)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
        }
    }
    #endif

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    private func selectionHaptic() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

#Preview {
    EditView(draft: .constant(Quote(bookTitle: "Siddhartha", text: "La sabiduría no puede transmitirse.")), isNewQuote: false)
}
