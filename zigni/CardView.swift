//
//  CardView.swift
//  zigni
//

import SwiftUI
import UIKit

private struct PassageHeights: PreferenceKey {
    static let defaultValue: [UUID: CGFloat] = [:]
    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, height in height })
    }
}

struct CardView: View {
    let quote: Quote
    var showingBack = false
    var artRevision = 0
    var drawingArt = false
    @State private var showsDrawing = false
    @State private var downloadedRose: RoseStudy?
    @State private var artTitle = ""
    @State private var drawingProgress: CGFloat = 1
    @State private var traceRequest = 0
    @ScaledMetric(relativeTo: .title2) private var coverQuoteSize: CGFloat = 21
    var memory: Passage? = nil
    var onOpen: () -> Void = {}
    @State private var revealed = false

    // Paleta
    private let cardBG      = ReadingTheme.paper
    private let titleColor  = ReadingTheme.bronze
    private let quoteColor  = ReadingTheme.ink
    private let emptyColor  = ReadingTheme.muted

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var passageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 14))
                .combined(with: .scale(scale: 0.985, anchor: .bottomLeading))
                .animation(.spring(duration: 0.4, bounce: 0.08).delay(0.09)),
            removal: .opacity.combined(with: .offset(y: -8))
                .animation(.easeOut(duration: 0.15))
        )
    }

    @State private var heights: [UUID: CGFloat] = [:]
    @State private var visibleID: UUID?
    @State private var pageProgress: CGFloat = 0
    @State private var centered = false
    @State private var scrolling = false
    @State private var favoriteReveal: CGFloat = 1

    private var pages: [Passage] {
        guard let first = memory ?? quote.coverPassage else { return [] }
        return [first] + quote.passages.filter { $0.id != first.id }
    }

    var body: some View {
        let items = pages
        let title = quote.artKey
        let art = quote.specialEngraving ?? (quote.kind == .author ? nil : quote.usesQuill ? EngravingLoader.quill : (artTitle == title ? downloadedRose : nil))
        let illustrated = art != nil || (quote.kind == .book && BookEngraving.matches(title))
        VStack(alignment: .leading, spacing: 0) {
            // ── Título del libro ──────────────────────────────
            VStack(alignment: .leading, spacing: 12) {
                Text(quote.bookTitle.isEmpty ? "Título del libro" : quote.bookTitle)
                    .font(.system(.title, design: .serif))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(quote.bookTitle.isEmpty ? emptyColor : ReadingTheme.coverTitle)
                if let authors = quote.choice?.authors, !authors.isEmpty {
                    Text(authors)
                        .font(.system(size: 10, design: .monospaced))
                        .tracking(2.5)
                        .textCase(.uppercase)
                        .foregroundStyle(titleColor)
                        .lineLimit(2)
                }
                Rectangle()
                    .fill(titleColor.opacity(0.18))
                    .frame(height: 0.5)
            }
            .padding(.top, 24)
            .padding(.horizontal, 34)

            if items.count > 1 {
                let pageHeight = visibleID.flatMap { heights[$0] } ?? heights[items[0].id]
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(items) { passage in
                            sheet(passage)
                                .containerRelativeFrame(.horizontal)
                                .background {
                                    GeometryReader { geo in
                                        Color.clear.preference(key: PassageHeights.self,
                                                               value: [passage.id: geo.size.height])
                                    }
                                }
                                .frame(maxHeight: .infinity, alignment: .bottomLeading)
                                .contentShape(Rectangle())
                        }
                    }
                    .scrollTargetLayout()
                }
                .onPreferenceChange(PassageHeights.self) { heights = $0 }
                // Mantener el alto completo para que una cita larga pueda entrar
                // sin recortes. El espacio libre recibe el gesto de giro.
                .overlay(alignment: .top) {
                    GeometryReader { geo in
                        let emptyHeight = max(0, geo.size.height - (pageHeight ?? geo.size.height))
                        Color.clear
                            .frame(height: emptyHeight)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: onOpen)
                            .accessibilityHidden(true)
                            .preference(key: CardPagingTop.self,
                                        value: geo.frame(in: .named("cardFace")).minY + emptyHeight)
                    }
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $visibleID, anchor: .center)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    geometry.contentOffset.x / max(1, geometry.containerSize.width)
                } action: { _, progress in
                    pageProgress = progress
                }
                .onScrollPhaseChange { _, phase in scrolling = phase != .idle }
                .overlay(alignment: .bottomLeading) {
                    PassageIndicator(count: items.count, progress: pageProgress,
                                     centered: centered, scrolling: scrolling)
                        .foregroundStyle(titleColor)
                        .padding(.leading, 34)
                        .padding(.bottom, 26)
                        .allowsHitTesting(false)
                }
                .onChange(of: items.map(\.id)) { _, ids in
                    visibleID = ids.first
                }
                .onChange(of: visibleID) { old, new in
                    guard let old, let new, items.contains(where: { $0.id == old }),
                          items.contains(where: { $0.id == new }) else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            } else {
                sheet(items.first)
                    .frame(maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
        .task(id: [title, quote.kind.rawValue, String(quote.usesQuill), String(quote.sharedDrawing?.count ?? 0), String(artRevision)]) {
            guard quote.kind == .book, !quote.usesQuill, quote.specialEngraving == nil else { return }
            if let received = quote.receivedDrawing {
                artTitle = title
                downloadedRose = received
                return
            }
            guard art == nil || artRevision > 0 else { return }
            if let drawing = await RoseStudy.load(title: title, workID: nil), !Task.isCancelled {
                artTitle = title
                downloadedRose = drawing
                if !showingBack && artRevision > 0 { traceRequest += 1 }
            }
        }
        .onChange(of: art?.source) { _, source in
            if quote.kind == .author, source != nil, !showingBack { traceRequest += 1 }
        }
        .onChange(of: showingBack) { _, back in
            if !back && illustrated { traceRequest += 1 }
        }
        .task(id: traceRequest) {
            guard traceRequest > 0, !reduceMotion else { drawingProgress = 1; return }
            // Separar el reinicio del trazo de la transacción que gira la tarjeta.
            withTransaction(Transaction(animation: nil)) { drawingProgress = 0 }
            do { try await Task.sleep(for: .milliseconds(230)) } catch { return }
            withAnimation(.easeInOut(duration: 2.4)) { drawingProgress = 1 }
        }
        .coordinateSpace(name: "cardFace")
        .onChange(of: quote.featuredPassageID) { _, favorite in
            visibleID = items.first?.id
            guard favorite != nil, !reduceMotion else { favoriteReveal = 1; return }
            withTransaction(Transaction(animation: nil)) { favoriteReveal = 0 }
            withAnimation(.easeInOut(duration: 0.95).delay(0.08)) { favoriteReveal = 1 }
        }
        .background {
            if illustrated {
                EngravingCorners(seed: quote.id.uuid.0, color: titleColor, progress: drawingProgress)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                BookEngraving(title: title, rose: art, progress: drawingProgress, seed: quote.id.uuid.0)
                    .aspectRatio(360.0 / 236.0, contentMode: .fit)
                    .scaleEffect(1.15 * (quote.kind == .author ? 1.2 : min(1.32, max(1, art?.cardScale ?? 1))))
                    .padding(.horizontal, 12)
            } else if showsDrawing && !showingBack && centered {
                EngravingGlint(color: titleColor, reduceMotion: reduceMotion)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .task(id: drawingArt) {
            // Un dibujo ya guardado llega antes de que aparezca el aviso.
            if drawingArt {
                do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            }
            withAnimation(.easeInOut(duration: 0.3)) { showsDrawing = drawingArt }
        }
        .background(cardBG)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(titleColor.opacity(0.14))
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onOpen()
        }
        .onScrollVisibilityChange(threshold: 0.65) { centered = $0 }
        .padding(.horizontal, 18)
    }

    private func sheet(_ passage: Passage?) -> some View {
        let text = passage?.text ?? ""
        return ZStack(alignment: .bottomLeading) {
            Text(text.isEmpty ? "toca para escribir tu cita…" : text)
                .font(.system(size: coverQuoteSize, weight: .regular, design: .serif))
                .foregroundStyle(text.isEmpty ? emptyColor : quoteColor)
                .lineSpacing(7)
                .lineLimit(3)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .bottomLeading)
                .mask {
                    if let id = passage?.id, id == quote.featuredPassageID, !reduceMotion {
                        GeometryReader { geo in
                            LinearGradient(stops: [.init(color: .black, location: 0.8),
                                                   .init(color: .clear, location: 1)],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: geo.size.width * 1.5)
                                .offset(x: (favoriteReveal - 1) * geo.size.width * 1.5)
                        }
                    } else {
                        Color.black
                    }
                }
                .id(passage?.id)
                .transition(passageTransition)
        }
        .animation(.easeInOut(duration: 0.2), value: quote.coverPassage?.id)
        .opacity(memory == nil || revealed ? 1 : 0)
        .onAppear {
            if memory != nil {
                withAnimation(.easeOut(duration: reduceMotion ? 0.18 : 0.55)) { revealed = true }
            }
        }
        .padding(.horizontal, 34)
        .padding(.top, 14)
        .padding(.bottom, quote.passageCount > 1 ? 48 : 22)
    }
}

private struct EngravingCorners: View, Animatable {
    let seed: UInt8
    let color: Color
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        // El UUID mantiene la misma combinación al reciclar la tarjeta o reiniciar la app.
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            let first = Int(seed) % 4
            let count = seed & 12 == 0 ? 3 : 2
            let step = count == 3 ? 1 : 1 + Int(seed >> 4) % 3
            for index in 0..<count {
                let corner = (first + index * step) % 4
                let point = CGPoint(x: corner.isMultiple(of: 2) ? 0 : size.width,
                                    y: corner < 2 ? 0 : size.height)
                drawMosaic(in: &context, near: point, bounds: bounds, color: color, reach: 160, seed: seed)
            }
        }
        .opacity(0.63 * min(1, max(0, (Double(progress) - 0.94) / 0.06)))
    }
}

private struct EngravingGlint: View {
    let color: Color
    let reduceMotion: Bool
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(start))
            let phase = reduceMotion ? 0.125 : (elapsed / 3).truncatingRemainder(dividingBy: 1)
            Canvas { context, size in
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
                let border = RoundedRectangle(cornerRadius: 27.5, style: .continuous).path(in: rect)
                let perimeter = max(1, 2 * (rect.width + rect.height) - 48)
                // El reflejo se desvanece lentamente y reaparece al cambiar el ángulo.
                if !reduceMotion {
                    let offset = (phase - 0.62).remainder(dividingBy: 0.5)
                    let width = offset < 0 ? 0.22 : 0.12
                    let t = min(1.0, abs(offset) / width)
                    context.opacity = 0.04 + 0.96 * t * t * (3 - 2 * t)
                }
                let position = CGFloat(phase)
                if let point = border.trimmedPath(from: 0, to: max(0.0001, position)).currentPoint {
                    drawMosaic(in: &context, near: point, bounds: rect, color: color)
                }
                // Superponer trazos cortos suaviza los extremos incluso al pasar por una esquina.
                for step in 1...14 {
                    let radius = CGFloat(step) * 9 / perimeter
                    let lower = CGFloat(phase) - radius
                    let upper = CGFloat(phase) + radius
                    func stroke(_ from: CGFloat, _ to: CGFloat) {
                        context.stroke(border.trimmedPath(from: from, to: to),
                                       with: .color(color.opacity(0.065)), lineWidth: 1.25)
                    }
                    stroke(max(0, lower), min(1, upper))
                    if lower < 0 { stroke(1 + lower, 1) }
                    if upper > 1 { stroke(0, upper - 1) }
                }
            }
        }
    }
}

// Los rombos permanecen fijos. Solo cambia la intensidad al pasar el reflejo.
private func drawMosaic(in context: inout GraphicsContext, near point: CGPoint, bounds: CGRect, color: Color, reach: CGFloat = 112, seed: UInt8? = nil) {
    let rows = Int(ceil(reach / 8))
    let columns = Int(ceil(reach / 16))
    let row = Int(point.y / 8)
    let column = Int(point.x / 16)
    for i in (row - rows)...(row + rows) {
        for j in (column - columns)...(column + columns) {
            let x = CGFloat(j * 16 + (i.isMultiple(of: 2) ? 0 : 8))
            let y = CGFloat(i * 8)
            let distance = hypot(x - point.x, y - point.y)
            guard distance < reach, bounds.contains(CGPoint(x: x, y: y)) else { continue }
            let falloff = 1 - distance / reach
            let opacity = Double(falloff * falloff) * ((i + j).isMultiple(of: 3) ? 0.11 : 0.055)
            let tint = seed.map { ReadingTheme.mosaicColor(row: i, column: j, seed: $0) } ?? color
            context.fill(mosaicTile(x: x, y: y), with: .color(tint.opacity(opacity)))
        }
    }
}

func mosaicTile(x: CGFloat, y: CGFloat) -> Path {
    var tile = Path()
    tile.move(to: CGPoint(x: x, y: y - 6))
    tile.addLine(to: CGPoint(x: x + 6, y: y))
    tile.addLine(to: CGPoint(x: x, y: y + 6))
    tile.addLine(to: CGPoint(x: x - 6, y: y))
    tile.closeSubpath()
    return tile
}

private struct PassageIndicator: View {
    let count: Int
    let progress: CGFloat
    let centered: Bool
    let scrolling: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bright = false

    var body: some View {
        let slots = min(count, 5)
        let page = min(CGFloat(count - 1), max(0, progress))
        let position = reduceMotion ? page.rounded() : page
        let start = min(CGFloat(count - slots), max(0, position - 2))
        let active = position - start
        let stretch = reduceMotion ? 0 : 6 * abs(sin(position * .pi))

        ZStack(alignment: .leading) {
            ForEach(0..<slots, id: \.self) { slot in
                let distance = CGFloat(slot) - active
                let edge = (slot == 0 && start > 0) || (slot == slots - 1 && start + CGFloat(slots) < CGFloat(count))
                Circle()
                    .frame(width: 4, height: 4)
                    .scaleEffect(edge ? 0.72 : 1)
                    .opacity(0.52 * min(1, abs(distance)))
                    .offset(x: CGFloat(slot) * 12 + (distance > 0 ? 12 : 0))
            }
            Capsule()
                .frame(width: 16 + stretch, height: 4)
                .offset(x: active * 12 - stretch / 2)
        }
        .frame(width: CGFloat(slots) * 12 + 4, height: 4, alignment: .leading)
        .opacity(bright ? 1 : 0.46)
        .task(id: [centered, scrolling]) {
            withAnimation(.easeOut(duration: 0.18)) { bright = centered || scrolling }
            guard centered, !scrolling else { return }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            withAnimation(.easeInOut(duration: 0.6)) { bright = false }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cita \(Int(page.rounded()) + 1) de \(count)")
    }
}

#Preview {
    ZStack {
        ReadingTheme.background.ignoresSafeArea()
        CardView(quote: Quote(
            bookTitle: "Don Quijote de la Mancha",
            text: "El que lee mucho y anda mucho, ve mucho y sabe mucho.",
            createdAt: Date()
        ))
        .frame(height: 560)
    }
}
