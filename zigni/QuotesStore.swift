//
//  QuotesStore.swift
//  zigni
//

import Foundation

struct QuotesStore {
    private(set) var quotes: [Quote] = []
    private(set) var index: BookIndex
    private(set) var loadFailed = false
    private let saveURL: URL

    init(saveURL: URL = URL.documentsDirectory.appendingPathComponent("zigni_quotes.json")) {
        self.saveURL = saveURL
        do {
            let saved = try JSONDecoder().decode([Quote].self, from: Data(contentsOf: saveURL))
            var positions: [String: Int] = [:]
            for card in saved {
                let key = Self.identity(card)
                if let position = positions[key] {
                    Self.merge(card, into: &quotes[position], preferIncoming: false)
                } else {
                    if !key.isEmpty { positions[key] = quotes.count }
                    quotes.append(card)
                }
            }
        } catch CocoaError.fileReadNoSuchFile {
            quotes = Self.defaultQuotes
        } catch {
            loadFailed = true
        }
        index = BookIndex(quotes)
    }

    private static func identity(_ card: Quote) -> String {
        if let choice = card.choice { return "work:" + choice.id }
        let name = card.bookTitle.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
        let namespace = card.usesQuill ? "manual" : card.kind.rawValue
        return name.isEmpty ? "" : namespace + ":" + name
    }

    private static func merge(_ incoming: Quote, into book: inout Quote, preferIncoming: Bool) {
        book.passages.append(contentsOf: incoming.passages)
        if let favorite = incoming.featuredPassageID, preferIncoming || book.featuredPassageID == nil {
            book.featuredPassageID = favorite
        }
        book.updatedAt = max(book.updatedAt, incoming.updatedAt)
    }

    /// Solo publica cambios después de escribirlos en disco.
    @discardableResult
    mutating func commit(_ draft: Quote) throws -> UUID? {
        guard !loadFailed else { throw CocoaError(.fileReadCorruptFile) }
        var card = draft
        card.bookTitle = card.bookTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        card.passages.removeAll { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if !card.passages.contains(where: { $0.id == card.featuredPassageID }) {
            card.featuredPassageID = nil
        }

        var next = quotes
        let empty = card.bookTitle.isEmpty && card.passages.isEmpty
        let key = Self.identity(card)
        if !key.isEmpty, let target = next.firstIndex(where: {
            $0.id != card.id && Self.identity($0) == key
        }) {
            var existing = next.remove(at: target)
            next.removeAll { $0.id == card.id }
            Self.merge(card, into: &existing, preferIncoming: true)
            existing.updatedAt = Date()
            next.insert(existing, at: 0)
            try persist(next)
            return existing.id
        } else if let index = next.firstIndex(where: { $0.id == card.id }) {
            if empty {
                next.remove(at: index)
            } else {
                guard next[index] != card else { return card.id }
                card.updatedAt = Date()
                next[index] = card
            }
        } else {
            guard !empty else { return nil }
            card.updatedAt = Date()
            next.insert(card, at: 0)
        }

        try persist(next)
        return empty ? nil : card.id
    }

    mutating func deleteCard(_ id: UUID) throws -> Quote? {
        guard let i = quotes.firstIndex(where: { $0.id == id }) else { return nil }
        var next = quotes
        let removed = next.remove(at: i)
        try persist(next)
        return removed
    }

    mutating func restoreCard(_ card: Quote) throws {
        guard !quotes.contains(where: { $0.id == card.id }) else { return }
        let key = Self.identity(card)
        if !key.isEmpty && quotes.contains(where: { Self.identity($0) == key }) {
            try commit(card)
            return
        }
        try persist([card] + quotes)
    }

    func rediscover(now: Date = Date()) -> (id: UUID, passage: Passage)? {
        let cutoff = now.addingTimeInterval(-7 * 86400)
        return quotes.flatMap { card in
            card.passages.filter { $0.createdAt <= cutoff && !$0.text.isEmpty }
                .map { (id: card.id, passage: $0) }
        }.randomElement()
    }

    private mutating func persist(_ next: [Quote]) throws {
        guard !loadFailed else { throw CocoaError(.fileReadCorruptFile) }
        try JSONEncoder().encode(next).write(to: saveURL, options: .atomic)
        quotes = next
        index = BookIndex(next)
    }

    // MARK: - Citas de ejemplo (primer arranque)

    private static let defaultQuotes: [Quote] = [
        Quote(bookTitle: "El Principito",
              text: "Lo esencial es invisible a los ojos. Solo se ve bien con el corazón.",
              createdAt: Date().addingTimeInterval(-86400 * 1)),
        Quote(bookTitle: "Cien años de soledad",
              text: "No llores porque ya se acabó. Sonríe porque sucedió.",
              createdAt: Date().addingTimeInterval(-86400 * 3)),
        Quote(bookTitle: "Kafka en la orilla",
              text: "Perderse en ocasiones no es siempre un error.",
              createdAt: Date().addingTimeInterval(-86400 * 6)),
        Quote(bookTitle: "Siddhartha",
              text: "La sabiduría no puede transmitirse. La sabiduría que un sabio intenta transmitir suena siempre como una tontería.",
              createdAt: Date().addingTimeInterval(-86400 * 10)),
        Quote(bookTitle: "1984",
              text: "Si quieres tener un secreto, debes ocultártelo también a ti mismo.",
              createdAt: Date().addingTimeInterval(-86400 * 14)),
        Quote(bookTitle: "La insoportable levedad del ser",
              text: "La felicidad es el anhelo de la repetición.",
              createdAt: Date().addingTimeInterval(-86400 * 20)),
        Quote(bookTitle: "El nombre de la rosa",
              text: "Los libros no están hechos para que creamos lo que dicen, sino para que los examinemos.",
              createdAt: Date().addingTimeInterval(-86400 * 27)),
        Quote(bookTitle: "Stoner",
              text: "Un hombre que trabaja con sus manos, su mente y su corazón, con amor e imaginación, puede lograr la grandeza.",
              createdAt: Date().addingTimeInterval(-86400 * 35)),
        Quote(bookTitle: "Don Quijote de la Mancha",
              text: "El que lee mucho y anda mucho, ve mucho y sabe mucho.",
              createdAt: Date().addingTimeInterval(-86400 * 45)),
        Quote(bookTitle: "Ficciones",
              text: "El tiempo se bifurca perpetuamente hacia innumerables futuros.",
              createdAt: Date().addingTimeInterval(-86400 * 60)),
    ]
}
