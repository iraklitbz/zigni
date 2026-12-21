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
    @FocusState private var focusedPassageID: UUID?
    let isNewQuote: Bool

    // Paleta
    private let bgColor     = Color(red: 0.071, green: 0.059, blue: 0.051)
    private let cardBg      = Color(red: 0.11,  green: 0.094, blue: 0.082)
    private let titleColor  = Color(red: 0.79,  green: 0.66, blue: 0.49)
    private let quoteColor  = Color(red: 0.918, green: 0.890, blue: 0.847)
    private let accentColor = Color(red: 0.48,  green: 0.384, blue: 0.282)

    // ── Teclado ───────────────────────────────────────────────────────
    @State private var keyboardVisible = false
    @State private var pendingFocus: UUID?
    @State private var clipboardText: String? = nil

    // ── Escáner de cámara ─────────────────────────────────────────────
    @State private var scanUnavailable = false
    @State private var activeEditor: UITextView?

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

    // ── Geometría ─────────────────────────────────────────────────────
    @State private var screenWidth: CGFloat = 390

    // ── Modo selección (multi) ─────────────────────────────────────────
    @State private var selectedPassageIDs: Set<UUID> = []
    @State private var dragOffset: [UUID: CGFloat] = [:]
    @State private var share: SharedQuote?
    @State private var showDeleteConfirm = false

    // ── Reordenación ──────────────────────────────────────────────────
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sorting = false
    @State private var drag: PassageReorder?
    @State private var passageFrames: [UUID: CGRect] = [:]
    @State private var position = ScrollPosition(edge: .top)
    @State private var scrollY: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    @State private var maxScroll: CGFloat = 0

    private var reorderAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.14) : .spring(duration: 0.26, bounce: 0.08)
    }

    private var focusedPassageIsEmpty: Bool {
        guard let id = focusedPassageID else { return true }
        return draft.passages.first(where: { $0.id == id })?
            .text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
    }

    private func dismissEditing() {
        if sorting {
            guard drag == nil else { return }
            withAnimation(reorderAnimation) { sorting = false }
            return
        }
        focusedPassageID = nil
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
    }

    var body: some View {
        ZStack {
            bgColor.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {

                // ── Barra superior ────────────────────────────────────
                HStack {
                    // Cámara — solo cuando hay un pasaje enfocado y está vacío
                    if selectedPassageIDs.isEmpty && UIImagePickerController.isSourceTypeAvailable(.camera)
                        && focusedPassageID != nil && focusedPassageIsEmpty {
                        Button(action: scanPassage) {
                            Image(systemName: "text.viewfinder")
                                .font(.system(size: 15, weight: .light))
                                .foregroundStyle(titleColor)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(titleColor.opacity(0.10)))
                        }
                        .accessibilityLabel("Escanear texto de la página")
                        .padding(.leading, 34)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    } else {
                        Spacer().frame(width: 34)
                    }

                    Spacer()

                    if !selectedPassageIDs.isEmpty {
                        // Modo selección → ok
                        Button {
                            withAnimation(.spring(duration: 0.3)) {
                                selectedPassageIDs.removeAll()
                                showDeleteConfirm = false
                            }
                        } label: {
                            Text("ok")
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .tracking(2)
                                .foregroundStyle(bgColor)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(titleColor))
                        }
                        .padding(.trailing, 34)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    } else if keyboardVisible {
                        // Teclado visible → bajar teclado
                        Button {
                            UIApplication.shared.sendAction(
                                #selector(UIResponder.resignFirstResponder),
                                to: nil, from: nil, for: nil
                            )
                        } label: {
                            Image(systemName: "keyboard.chevron.compact.down")
                                .font(.system(size: 15, weight: .light))
                                .foregroundStyle(bgColor)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(titleColor))
                        }
                        .padding(.trailing, 34)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    } else {
                        // Reposo → listo
                        Button {
                            if sorting {
                                dismissEditing()
                            } else {
                                removeEmptyPassages()
                                dismiss()
                            }
                        } label: {
                            Text(sorting ? "hecho" : "listo")
                                .font(.system(size: 12, weight: .regular, design: .monospaced))
                                .tracking(2)
                                .foregroundStyle(titleColor)
                                .padding(.vertical, 10)
                                .padding(.horizontal, 16)
                        }
                        .padding(.trailing, 18)
                        .transition(.opacity)
                    }
                }
                .frame(height: 36)
                .padding(.top, 58)
                .contentShape(Rectangle())
                .onTapGesture { dismissEditing() }
                .animation(.spring(duration: 0.3), value: selectedPassageIDs.isEmpty)
                .animation(.spring(duration: 0.3), value: keyboardVisible)

                Color.clear
                    .frame(height: 18)
                    .contentShape(Rectangle())
                    .onTapGesture { dismissEditing() }

                // ── Campo: título del libro ───────────────────────────
                TextField("título del libro", text: $draft.bookTitle)
                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                    .tracking(2.5)
                    .textCase(.uppercase)
                    .foregroundStyle(titleColor)
                    .tint(titleColor)
                    .focused($titleFocused)
                    .disabled(sorting || !selectedPassageIDs.isEmpty)
                    .overlay {
                        if sorting { Color.clear.contentShape(Rectangle()).onTapGesture { dismissEditing() } }
                    }
                    .padding(.top, 28)
                    .padding(.horizontal, 34)

                Rectangle()
                    .fill(titleColor.opacity(0.22))
                    .frame(height: 0.5)
                    .padding(.horizontal, 34)
                    .padding(.top, 14)

                // ── Pasajes ───────────────────────────────────────────
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach($draft.passages) { $passage in
                            let first = passage.id == draft.passages.first?.id
                            passageRow(passage: passage, text: $passage.text)
                                .padding(.top, first ? 0 : 0.5)
                                .overlay(alignment: .top) {
                                    if !first {
                                        Rectangle()
                                            .fill(titleColor.opacity(0.12))
                                            .frame(height: 0.5)
                                            .padding(.horizontal, 34)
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
                    .padding(.bottom, keyboardVisible ? 24 : 120)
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
                    if shrank, let id = focusedPassageID { revealPassage(id) }
                }
                .task(id: drag?.id) { await autoScroll() }
                .coordinateSpace(name: "passageScroll")
                .scrollDismissesKeyboard(.interactively)
                .scrollBounceBehavior(.basedOnSize)
                .onPreferenceChange(PassageFrameKey.self) { frames in
                    let previous = passageFrames
                    passageFrames = frames
                    if let id = pendingFocus, frames[id] != nil {
                        pendingFocus = nil
                        focusedPassageID = id
                    } else if let id = focusedPassageID, let frame = frames[id],
                              let old = previous[id], frame.height > old.height + 0.5,
                              frame.maxY > viewportHeight {
                        position.scrollTo(id: id, anchor: .bottom)
                    }
                }

                if let clip = clipboardText, keyboardVisible, focusedPassageIsEmpty {
                    pasteBar(clip)
                }
            }

            // ── Botón añadir pasaje ───────────────────────────────────
            if selectedPassageIDs.isEmpty && !sorting && !keyboardVisible {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            let newPassage = Passage()
                            draft.passages.append(newPassage)
                            draft.updatedAt = Date()
                            pendingFocus = newPassage.id
                        } label: {
                            Text("+")
                                .font(.system(size: 30, weight: .ultraLight))
                                .foregroundStyle(accentColor)
                                .frame(width: 48, height: 48)
                        }
                        .padding(.bottom, 52)
                        .padding(.trailing, 32)
                    }
                }
                .transition(.opacity)
            }

            // ── Notch de eliminar ─────────────────────────────────────
            if !selectedPassageIDs.isEmpty {
                VStack {
                    Spacer()
                    deleteNotch
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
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
        .animation(.spring(duration: 0.35), value: selectedPassageIDs.isEmpty)
        .interactiveDismissDisabled(sorting)
        .sheet(item: $share) { QuoteShareView(item: $0) }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { screenWidth = $0 }
        .alert("Escáner de texto no disponible", isPresented: $scanUnavailable) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text("Comprueba que Texto en vivo esté activado en Ajustes › General › Idioma y región.")
        }
        .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidBeginEditingNotification)) { event in
            activeEditor = event.object as? UITextView
        }
        .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidEndEditingNotification)) { event in
            if activeEditor === event.object as? UITextView { activeEditor = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
            if isNewQuote { checkClipboard() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
            withAnimation(.spring(duration: 0.3)) { clipboardText = nil }
        }
        .onAppear {
            if isNewQuote && selectedPassageIDs.isEmpty {
                if draft.passages.isEmpty { draft.passages.append(Passage()) }
                if let id = draft.passages.first?.id {
                    if passageFrames[id] != nil { focusedPassageID = id }
                    else { pendingFocus = id }
                }
            }
        }
    }

    private func revealPassage(_ id: UUID) {
        guard let frame = passageFrames[id], viewportHeight > 0 else { return }
        guard frame.minY < 0 || frame.maxY > viewportHeight else { return }
        position.scrollTo(id: id, anchor: frame.height > viewportHeight ? .top : .center)
    }

    // MARK: - Passage Row

    @ViewBuilder
    private func passageRow(passage: Passage, text: Binding<String>) -> some View {
        let isSelected   = selectedPassageIDs.contains(passage.id)
        let isReordering = drag?.id == passage.id
        let xOffset      = dragOffset[passage.id] ?? 0
        let isDragging   = xOffset != 0
        let threshold    = screenWidth * 0.20

        ZStack(alignment: .leading) {
            if isDragging { titleColor.transition(.identity) }

            // Interior deslizante
            ZStack(alignment: .leading) {
                // Mismo color que pantalla → invisible en reposo
                bgColor

                // Tinte sutil de selección
                if isSelected {
                    accentColor.opacity(0.07)
                }

                // Tinte reordenación — color del botón ok
                if isReordering {
                    titleColor.opacity(0.12)
                }

                // Radio button + texto en HStack
                // El radio button siempre ocupa su espacio (no hay reflow al seleccionar)
                HStack(alignment: .center, spacing: 20) {
                    let isFocused = focusedPassageID == passage.id

                    ZStack(alignment: .leading) {
                        // TextEditor siempre en el árbol para que el focus funcione.
                        TextEditor(text: text)
                            .scrollDisabled(true)
                            .font(.system(size: 19, weight: .light, design: .serif))
                            .foregroundStyle(quoteColor)
                            .tint(titleColor)
                            .lineSpacing(7)
                            .scrollContentBackground(.hidden)
                            .background(Color.clear)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .focused($focusedPassageID, equals: passage.id)
                            .opacity(isFocused && !isDragging && !isReordering ? 1 : 0.01)
                            .allowsHitTesting(isFocused && !isDragging && !isReordering)

                        if !isFocused || isDragging || isReordering {
                            // Modo lectura / drag / reorder: Text visible encima
                            Text(passage.text.isEmpty ? " " : passage.text)
                                .font(.system(size: 19, weight: .light, design: .serif))
                                .foregroundStyle(quoteColor)
                                .lineSpacing(7)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    // Radio button: visible solo cuando seleccionado
                    ZStack {
                        Circle()
                            .stroke(accentColor, lineWidth: 1.5)
                            .frame(width: 18, height: 18)
                        Circle()
                            .fill(accentColor)
                            .frame(width: 9, height: 9)
                    }
                    .opacity(isSelected ? 1 : 0)
                    .scaleEffect(isSelected ? 1 : 0.1, anchor: .center)
                    .animation(.spring(duration: 0.35, bounce: 0.3), value: isSelected)
                    .frame(width: 18)
                }
                .padding(.leading, 34)
                .padding(.trailing, 24)
                .padding(.vertical, 18)
            }
            .frame(maxWidth: .infinity, minHeight: 80)
            .offset(x: xOffset)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        // ── Gestos ───────────────────────────────────────────────────
        .onTapGesture {
            #if DEBUG && GESTURE_DIAGNOSTICS
            glog("TAP focused=\(focusedPassageID?.uuidString.prefix(6) ?? "nil") reorder=\(drag?.id.uuidString.prefix(6) ?? "nil") sel=\(selectedPassageIDs.count) drag=\(isDragging)")
            #endif
            guard focusedPassageID != passage.id else { return }
            guard selectedPassageIDs.isEmpty && !sorting else { return }
            guard !isDragging && !isReordering else { return }
            #if DEBUG && GESTURE_DIAGNOSTICS
            glog("TAP → focusing [\(passage.id.uuidString.prefix(6))]")
            #endif
            focusedPassageID = passage.id
        }
        .gesture(PassageSwipeGesture(enabled: focusedPassageID == nil && !sorting) { state, offset in
            switch state {
            case .began, .changed:
                dragOffset[passage.id] = offset
            case .ended:
                if isSelected {
                    #if DEBUG && GESTURE_DIAGNOSTICS
                    glog("SWIPE ended → deselect")
                    #endif
                    haptic(.soft)
                    withAnimation(.spring(duration: 0.3)) {
                        selectedPassageIDs.remove(passage.id)
                        if selectedPassageIDs.isEmpty { showDeleteConfirm = false }
                    }
                } else if abs(offset) > threshold {
                    #if DEBUG && GESTURE_DIAGNOSTICS
                    glog("SWIPE ended → select (offset=\(Int(offset)))")
                    #endif
                    haptic(.soft)
                    removeEmptyPassages(except: passage.id)
                    withAnimation(.spring(duration: 0.3)) {
                        selectedPassageIDs.insert(passage.id)
                        showDeleteConfirm = false
                    }
                } else {
                    #if DEBUG && GESTURE_DIAGNOSTICS
                    glog("SWIPE ended → cancelled (offset=\(Int(offset)) threshold=\(Int(threshold)))")
                    #endif
                }
                resetSwipe(passage.id)
            case .cancelled, .failed:
                resetSwipe(passage.id)
            default: break
            }
        })
        .gesture(PassageDragGesture(
            delay: 0.4,
            enabled: selectedPassageIDs.isEmpty && focusedPassageID == nil && !titleFocused
        ) { state, y in
            handleDrag(state, y: y, id: passage.id)
        })
        .overlay(alignment: .trailing) {
            if sorting {
                Image(systemName: "equal")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(titleColor)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .gesture(PassageDragGesture(delay: 0, enabled: true) { state, y in
                        handleDrag(state, y: y, id: passage.id)
                    })
                    .accessibilityLabel("Mover cita")
                    .accessibilityAdjustableAction { direction in
                        movePassage(passage.id, by: direction == .increment ? 1 : -1)
                    }
                    .padding(.trailing, 11)
                    .transition(.opacity)
            }
        }
        .shadow(color: .black.opacity(isReordering ? 0.35 : 0), radius: isReordering ? 10 : 0, y: 5)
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
        .animation(reorderAnimation, value: isReordering)
    }

    // MARK: - Delete Notch

    private var deleteNotch: some View {
        ZStack(alignment: .bottom) {
            // Tooltip de confirmación — flota sobre el notch
            if showDeleteConfirm {
                VStack(spacing: 10) {
                    Text("¿Seguro que deseas\neliminar este quote?")
                        .font(.system(size: 11, weight: .regular, design: .monospaced))
                        .tracking(0.5)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(quoteColor.opacity(0.85))

                    Button {
                        deleteSelectedPassages()
                    } label: {
                        Text("Eliminar")
                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                            .tracking(1.5)
                            .foregroundStyle(.red)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(cardBg)
                        .shadow(color: .black.opacity(0.35), radius: 14, y: 4)
                )
                .offset(y: -60)
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)))
            }

            HStack(spacing: 0) {
                if selectedPassageIDs.count == 1,
                   let featuredID = selectedPassageIDs.first,
                   let passage = draft.passages.first(where: { $0.id == featuredID }) {
                    let isFeatured = draft.coverPassage?.id == featuredID
                    Button {
                        guard draft.featuredPassageID != nil || !isFeatured else { return }
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.65)
                        withAnimation(reorderAnimation) {
                            draft.featuredPassageID = isFeatured ? nil : featuredID
                        }
                    } label: {
                        Image(systemName: "bookmark")
                            .symbolVariant(isFeatured ? .fill : .none)
                            .symbolEffect(.bounce, value: !reduceMotion && isFeatured)
                            .font(.system(size: 17, weight: .light))
                            .foregroundStyle(isFeatured ? titleColor : titleColor.opacity(0.55))
                            .frame(width: 64, height: 46)
                    }
                    .accessibilityLabel(isFeatured ? "Cita de portada" : "Destacar en portada")
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))

                    Rectangle()
                        .fill(titleColor.opacity(0.15))
                        .frame(width: 0.5, height: 26)
                        .transition(.opacity)

                    Button {
                        showDeleteConfirm = false
                        share = SharedQuote(title: draft.bookTitle, passage: passage)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .light))
                            .foregroundStyle(titleColor)
                            .frame(width: 64, height: 46)
                    }
                    .accessibilityLabel("Compartir cita")
                    .disabled(passage.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Rectangle()
                        .fill(titleColor.opacity(0.15))
                        .frame(width: 0.5, height: 26)
                }

                // Eliminar
                Button {
                    withAnimation(.spring(duration: 0.25)) {
                        showDeleteConfirm.toggle()
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 17, weight: .light))
                        .foregroundStyle(showDeleteConfirm ? Color.red.opacity(0.5) : Color.red)
                        .frame(width: 64, height: 46)
                }
            }
            .animation(.spring(duration: 0.3), value: selectedPassageIDs.count == 1)
            .background(
                RoundedRectangle(cornerRadius: 23)
                    .fill(cardBg)
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 2)
            )
        }
        .padding(.bottom, 44)
    }

    // MARK: - Helpers

    @ViewBuilder
    private func pasteBar(_ text: String) -> some View {
        HStack(spacing: 12) {
            Text(text)
                .font(.system(size: 12, weight: .light, design: .serif))
                .foregroundStyle(quoteColor.opacity(0.55))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                UIApplication.shared.sendAction(
                    #selector(UIResponder.paste(_:)),
                    to: nil, from: nil, for: nil
                )
                withAnimation(.spring(duration: 0.25)) { clipboardText = nil }
            } label: {
                Text("pegar")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(bgColor)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(titleColor))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(cardBg)
                .shadow(color: .black.opacity(0.3), radius: 10, y: -2)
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

    private func resetSwipe(_ id: UUID) {
        withAnimation(.spring(duration: 0.3, bounce: 0)) {
            dragOffset[id] = 0
        }
    }

    private func handleDrag(_ state: UIGestureRecognizer.State, y: CGFloat, id: UUID) {
        switch state {
        case .began:
            guard drag == nil, let index = draft.passages.firstIndex(where: { $0.id == id }) else { return }
            dragOffset.removeAll()
            haptic(.medium)
            withAnimation(reorderAnimation) {
                sorting = true
                drag = PassageReorder(id: id, source: index, originY: y, initialScroll: scrollY,
                                      fingerY: y, target: index)
            }
        case .changed:
            guard drag?.id == id else { return }
            drag?.fingerY = y
            updateDestination()
        case .ended, .cancelled:
            guard drag?.id == id else { return }
            if state == .ended {
                drag?.fingerY = y
                updateDestination()
            }
            guard let active = drag else { return }
            withAnimation(reorderAnimation) {
                if state == .ended && active.source != active.target {
                    let passage = draft.passages.remove(at: active.source)
                    draft.passages.insert(passage, at: active.target)
                }
                drag = nil
            }
        default: break
        }
    }

    private func updateDestination() {
        guard let active = drag else { return }
        let frames = draft.passages.compactMap { passageFrames[$0.id] }
        guard frames.count == draft.passages.count else { return }
        let target = active.destination(frames: frames, scroll: scrollY)
        guard target != active.target else { return }
        selectionHaptic()
        withAnimation(reorderAnimation) { drag?.target = target }
    }

    private func passageOffset(_ id: UUID) -> CGFloat {
        guard let active = drag, let frame = passageFrames[active.id],
              let index = draft.passages.firstIndex(where: { $0.id == id }) else { return 0 }
        return active.offset(index: index, scroll: scrollY, stride: frame.height + 0.5)
    }

    private func autoScroll() async {
        while let active = drag, !Task.isCancelled {
            let speed = active.scrollSpeed(height: viewportHeight)
            let next = min(maxScroll, max(0, scrollY + speed / 60))
            if speed != 0 && next != scrollY { position.scrollTo(y: next) }
            do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
        }
    }

    private func movePassage(_ id: UUID, by step: Int) {
        guard drag == nil, let index = draft.passages.firstIndex(where: { $0.id == id }),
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
