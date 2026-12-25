//
//  SwipeableCard.swift
//  zigni
//
//  Deslizar izquierda  → flip interactivo al dorso (portada + sinopsis de Open Library)
//  Al completar el flip → ContentView expande el dorso a pantalla completa
//  Desde la vista expandida → overscroll abajo → colapsa de vuelta a cara A
//

import SwiftUI
import UIKit

struct CardPagingTop: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct SwipeableCard<Content: View>: View {
    let cardWidth: CGFloat
    @State private var pagingTop: CGFloat = 0
    let canPage: Bool
    @Binding var isFlipped: Bool              // ContentView gestiona este estado
    @ViewBuilder let content: () -> Content

    @State private var dragDegrees: Double = 0
    @State private var gestureDirection: Bool? = nil

    private var totalDegrees: Double {
        (isFlipped ? -180.0 : 0.0) + dragDegrees
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func flip() {
        if !isFlipped {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.55)
        }
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.43, bounce: 0.06)) {
            isFlipped.toggle()
            dragDegrees = 0
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(ReadingTheme.reverse)
                .padding(.horizontal, 18)
                .modifier(CardFace(angle: totalDegrees + 180, reduceMotion: reduceMotion))
                .accessibilityHidden(true)
            content()
                .modifier(CardFace(angle: totalDegrees, reduceMotion: reduceMotion))
                .allowsHitTesting(!isFlipped)
        }
        .onPreferenceChange(CardPagingTop.self) { pagingTop = $0 }
        .accessibilityAction(named: "Ver libro") { flip() }
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onChanged { v in
                    if gestureDirection == nil {
                        if canPage && v.startLocation.y >= pagingTop {
                            gestureDirection = false
                            return
                        }
                        if abs(v.translation.height) > abs(v.translation.width) {
                            gestureDirection = false
                        } else if abs(v.translation.width) > abs(v.translation.height) * 2.0 {
                            gestureDirection = true
                        }
                    }
                    guard gestureDirection == true else { return }
                    let raw = min(180, max(-180, v.translation.width / max(cardWidth, 1) * 180.0))
                    dragDegrees = isFlipped ? max(0, raw) : min(0, raw)
                }
                .onEnded { v in
                    let wasH = gestureDirection == true
                    gestureDirection = nil
                    guard wasH else { return }
                    let progress = abs(dragDegrees) / 180.0
                    let isFling  = isFlipped ? v.velocity.width > 500 : v.velocity.width < -500
                    if progress > 0.35 || isFling {
                        flip()
                    } else {
                        withAnimation(.spring(duration: 0.32, bounce: 0.1)) {
                            dragDegrees = 0
                        }
                    }
                }
        )
    }
}

// Cambia la cara visible al cruzar 90° durante la interpolación.
private struct CardFace: AnimatableModifier {
    var angle: Double
    let reduceMotion: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let visibility = max(0, 1 - abs(angle) / 180)
        return content
            .rotation3DEffect(.degrees(reduceMotion ? 0 : angle),
                              axis: (x: 0, y: 1, z: 0), perspective: 0.38)
            .opacity(reduceMotion ? visibility : (abs(angle) < 90 ? 1 : 0))
    }
}

private struct BookIntro: View {
    let title: String

    var body: some View {
        VStack(spacing: 18) {
            BookshelfLoader()
            Text(title)
                .font(.system(.title2, design: .serif))
                .foregroundStyle(ReadingTheme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(4)
        }
        .padding(34)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Buscando información de \(title)")
    }
}

struct BookshelfLoader: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lifted: Int?
    private let heights: [CGFloat] = [19, 25, 22, 17]

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(heights.indices, id: \.self) { index in
                let up = lifted == index
                RoundedRectangle(cornerRadius: 1.4, style: .continuous)
                    .fill(ReadingTheme.bronze)
                    .frame(width: index == 1 ? 6 : 5, height: heights[index])
                    .opacity(up ? 1 : 0.64)
                    .offset(y: up ? -6 : 0)
            }
        }
        .frame(height: 32, alignment: .bottom)
        .task(id: !reduceMotion) {
            lifted = nil
            guard !reduceMotion else { return }
            do {
                while !Task.isCancelled {
                    for index in heights.indices {
                        withAnimation(.easeInOut(duration: 0.23)) { lifted = index }
                        try await Task.sleep(for: .milliseconds(200))
                    }
                    withAnimation(.easeInOut(duration: 0.23)) { lifted = nil }
                    try await Task.sleep(for: .milliseconds(460))
                }
            } catch { return }
        }
    }
}

// MARK: - Vista expandida a pantalla completa

struct ExpandedCardBack: View {
    private let closeButtonTop: CGFloat = 60
    var onWork: (BookInfo) -> Void = { _ in }
    let sharedSynopsis: String?
    let bookTitle: String
    var choice: BookChoice? = nil
    var isAuthor = false
    var manualTitle = false
    let offersMatching: Bool
    let identify: (Quote.Identification) -> Void
    @State private var matches: [BookChoice] = []
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bookInfo: BookInfo? = nil
    @State private var isLoading = true
    @State private var failed = false
    @State private var attempt = 0
    @State private var hasDismissed = false

    private let cardBG     = ReadingTheme.reverse
    private let titleColor = ReadingTheme.bronze
    private let quoteColor = ReadingTheme.ink

    var body: some View {
        ZStack {
            cardBG.ignoresSafeArea()

            if offersMatching {
                identificationView
            } else if isAuthor {
                let portraits = AuthorPortraits.shared
                VStack(spacing: 20) {
                    if portraits.profile(bookTitle) == nil && portraits.loading(bookTitle) {
                        BookshelfLoader()
                    }
                    Text(bookTitle)
                        .font(.system(.title, design: .serif))
                        .foregroundStyle(quoteColor)
                        .multilineTextAlignment(.center)
                    if let article = portraits.profile(bookTitle)?.article {
                        Link(destination: article) {
                            Label("Más info", systemImage: "arrow.up.right")
                                .font(.system(.body, design: .serif))
                                .frame(minHeight: 44)
                        }
                        .accessibilityLabel("Más información en Wikipedia")
                    }
                    if let failure = portraits.failure(bookTitle) {
                            #if DEBUG
                            Text(failure).font(.caption).foregroundStyle(.secondary)
                            #endif
                        Button("Reintentar") { portraits.open(bookTitle) }
                    }
                }
                .foregroundStyle(titleColor)
                .padding(34)
            } else if manualTitle {
                Text(bookTitle).font(.system(.title, design: .serif))
                    .multilineTextAlignment(.center)
                    .padding(34)
            } else if isLoading {
                BookIntro(title: bookTitle)
                    .transition(.opacity)
            } else if let info = bookInfo {
                expandedContent(info)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
            } else {
                VStack(spacing: 16) {
                    Text(bookTitle).font(.system(.title2, design: .serif))
                    Text(failed ? "No se pudo consultar Open Library" :
                            (bookTitle.isEmpty ? "Añade un título para buscar el libro" : "Sin resultados en Open Library"))
                        .foregroundStyle(.secondary)
                    if failed {
                        Button("Reintentar") { attempt += 1 }
                    }
                }
                .multilineTextAlignment(.center)
                .padding(32)
            }
        }
        .overlay(alignment: .topTrailing) {
            ZigniIconButton(symbol: "xmark", label: "Cerrar ficha", action: onDismiss)
                .padding(.top, closeButtonTop)
                .padding(.trailing, 20)
        }
        // Swipe derecha siempre disponible, sin importar el estado del contenido
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { v in
                    guard !hasDismissed else { return }
                    let isHorizontal = abs(v.translation.width) > abs(v.translation.height) * 1.5
                    let isRightSwipe = v.translation.width > 60 || v.velocity.width > 450
                    guard isHorizontal && isRightSwipe else { return }
                    hasDismissed = true
                    onDismiss()
                }
        )
        .task(id: [String(attempt), choice?.id ?? "", String(offersMatching)]) {
            if isAuthor { AuthorPortraits.shared.open(bookTitle); return }
            if let sharedSynopsis, !sharedSynopsis.isEmpty {
                bookInfo = BookInfo(authors: choice?.authors ?? "", description: sharedSynopsis,
                                    coverURL: nil, detailsUnavailable: false)
                isLoading = false
                return
            }
            if offersMatching {
                isLoading = true
                failed = false
                do {
                    let books = try await BookService.shared.suggestions(for: bookTitle)
                    guard !Task.isCancelled else { return }
                    matches = books
                } catch {
                    guard !Task.isCancelled else { return }
                    failed = true
                }
                isLoading = false
                return
            }
            guard !isAuthor, !manualTitle else { return }
            isLoading = true
            failed = false
            do {
                let result = try await BookService.shared.fetch(title: bookTitle, choice: choice, refresh: attempt > 0)
                if let result, result.summaryIssue == nil, !result.detailsUnavailable { onWork(result) }
                guard !Task.isCancelled else { return }
                bookInfo = result
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
            }
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: reduceMotion ? 0.16 : 0.32)) { isLoading = false }
        }
    }

    private var identificationView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text(bookTitle)
                    .font(.system(.title, design: .serif))
                    .foregroundStyle(quoteColor)
                Text("¿A qué libro pertenecen estas citas?")
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(ReadingTheme.muted)
                    .padding(.vertical, 18)
                Divider()
                if isLoading {
                    BookshelfLoader()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .accessibilityLabel("Buscando libros")
                } else if matches.isEmpty {
                    Text(failed ? "No se pudo consultar Open Library." : "No encontramos coincidencias.")
                        .foregroundStyle(ReadingTheme.muted)
                        .padding(.top, 16)
                    if failed {
                        Button("Reintentar") { attempt += 1 }
                            .frame(minHeight: 44)
                    }
                } else {
                    ForEach(matches) { book in
                        Button {
                            identify(.book(book))
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(book.title)
                                    .font(.system(.title3, design: .serif))
                                    .foregroundStyle(quoteColor)
                                Text(book.authors.isEmpty ? "Autor desconocido" : book.authors)
                                    .font(.subheadline)
                            }
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())
                        }
                        Divider()
                    }
                }
                Button { identify(.none) } label: {
                    Label("Ninguno de estos libros", systemImage: "pencil")
                        .frame(minHeight: 44)
                }
                .padding(.top, 18)
                Button { identify(.author) } label: {
                    Label("Es un autor", systemImage: "person")
                        .frame(minHeight: 44)
                }
            }
            .foregroundStyle(titleColor)
            .buttonStyle(.plain)
            .padding(.horizontal, 34)
            .padding(.top, closeButtonTop + ZigniIconButton.diameter + 32)
            .padding(.bottom, 60)
        }
    }

    @ViewBuilder
    private func expandedContent(_ info: BookInfo) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {

                Text(bookTitle)
                    .font(.system(.title, design: .serif))
                    .padding(.horizontal, 34)
                    .padding(.top, closeButtonTop + ZigniIconButton.diameter + 32)

                if !info.authors.isEmpty {
                    Text(info.authors)
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .tracking(2.5)
                        .textCase(.uppercase)
                        .foregroundStyle(titleColor)
                        .padding(.top, 16)
                        .padding(.horizontal, 34)
                }

                Rectangle()
                    .fill(titleColor.opacity(0.18))
                    .frame(height: 0.5)
                    .padding(.horizontal, 34)
                    .padding(.top, 14)

                if !info.description.isEmpty {
                    Text(info.description)
                        .font(.system(.body, design: .serif))
                        .foregroundStyle(quoteColor.opacity(0.88))
                        .lineSpacing(6)
                        .padding(.top, 20)
                        .padding(.horizontal, 34)
                }
                if let sources = info.sources, !sources.isEmpty {
                    ForEach(sources, id: \.self) { url in
                        Link(url.host ?? "Fuente", destination: url)
                            .font(.footnote)
                            .foregroundStyle(titleColor)
                            .padding(.horizontal, 34)
                    }
                }
                if info.description.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        if failed || info.detailsUnavailable {
                            Text(info.summaryIssue ?? "No se pudo cargar la sinopsis de Open Library.")
                        } else if attempt > 0 {
                            Text("No encontramos sinopsis para esta obra.")
                        }
                        if failed || info.detailsUnavailable || attempt == 0 {
                            Button(attempt == 0 ? "Volver a buscar sinopsis" : "Reintentar") {
                                attempt += 1
                            }
                            .frame(minHeight: 44)
                            .foregroundStyle(titleColor)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 34)
                    .padding(.top, 20)
                }
            }
            .padding(.bottom, 80)
        }
        // Siempre permite bounce para que el overscroll sea detectado
        .scrollBounceBehavior(.always)
        // Detecta overscroll al final para contenido largo Y corto.
        // Para contenido corto, hay un "overscroll natural en reposo" = containerSize - contentSize
        // que hay que restar para medir solo el desplazamiento real del usuario.
        .onScrollGeometryChange(for: CGFloat.self) { geo in
            let rawOverscroll   = geo.contentOffset.y + geo.containerSize.height - geo.contentSize.height
            let naturalAtRest   = max(0, geo.containerSize.height - geo.contentSize.height)
            return rawOverscroll - naturalAtRest
        } action: { _, overscroll in
            guard !hasDismissed, overscroll > 60 else { return }
            hasDismissed = true
            onDismiss()
        }
    }
}
