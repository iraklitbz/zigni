//
//  QuotesStore.swift
//  zigni
//

import Foundation

struct QuotesStore {
    private(set) var quotes: [Quote] = []
    private(set) var index: BookIndex
    private(set) var books: BookIndex
    private(set) var authors: BookIndex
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
            quotes = []
        } catch {
            loadFailed = true
        }
        index = BookIndex(quotes)
        books = BookIndex(quotes.filter { $0.kind == .book })
        authors = BookIndex(quotes.filter { $0.kind == .author })
    }

    private static func identity(_ card: Quote) -> String {
        if let choice = card.choice { return "work:" + choice.id }
        let name = card.bookTitle.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
        let namespace = card.usesQuill ? "manual" : card.kind.rawValue
        return name.isEmpty ? "" : namespace + ":" + name
    }

    private static func merge(_ incoming: Quote, into book: inout Quote, preferIncoming: Bool) {
        book.declinedMatching = book.declinedMatching || incoming.declinedMatching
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

    func importTarget(for card: Quote) -> Quote? {
        let key = Self.identity(card)
        return quotes.first { !key.isEmpty && Self.identity($0) == key }
    }

    struct ImportPlan {
        let existing: Quote?
        let available: Set<Int>
        let saved: Set<Int>

        init(card: Quote, existing: Quote?) {
            self.existing = existing
            func key(_ text: String) -> String {
                text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            }
            let local = Set(existing?.passages.map { key($0.text) } ?? [])
            var seen = Set<String>()
            var fresh = Set<Int>()
            var duplicates = Set<Int>()
            for (index, passage) in card.passages.enumerated() {
                let text = key(passage.text)
                if local.contains(text) { duplicates.insert(index) }
                else if !text.isEmpty && seen.insert(text).inserted { fresh.insert(index) }
            }
            available = fresh
            saved = duplicates
        }
    }

    func importPlan(for card: Quote) -> ImportPlan {
        ImportPlan(card: card, existing: importTarget(for: card))
    }

    mutating func importCard(_ card: Quote, selection: Set<Int>? = nil) throws -> UUID {
        let plan = importPlan(for: card)
        let selected = plan.available.intersection(selection ?? plan.available)
        if selected.isEmpty {
            if let existing = plan.existing { return existing.id }
            guard card.passages.isEmpty && !card.bookTitle.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        }
        var next = quotes
        var merged = plan.existing ?? card
        if plan.existing == nil {
            merged.id = UUID()
            merged.passages = []
            merged.featuredPassageID = nil
        }
        for index in selected.sorted() {
            let passage = card.passages[index]
            let fresh = Passage(text: passage.text, createdAt: passage.createdAt)
            merged.passages.append(fresh)
            if plan.existing == nil && card.featuredPassageID == passage.id {
                merged.featuredPassageID = fresh.id
            }
        }
        // Sin favorita explícita, la portada local usa la última cita.
        if let original = plan.existing, merged.featuredPassageID == nil {
            merged.featuredPassageID = original.coverPassage?.id
        }
        merged.updatedAt = Date()
        next.removeAll { $0.id == merged.id }
        next.insert(merged, at: 0)
        try persist(next)
        return merged.id
    }

    private mutating func persist(_ next: [Quote]) throws {
        guard !loadFailed else { throw CocoaError(.fileReadCorruptFile) }
        try JSONEncoder().encode(next).write(to: saveURL, options: .atomic)
        quotes = next
        index = BookIndex(next)
        books = BookIndex(next.filter { $0.kind == .book })
        authors = BookIndex(next.filter { $0.kind == .author })
    }
}
