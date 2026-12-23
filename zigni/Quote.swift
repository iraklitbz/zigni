//
//  Quote.swift
//  zigni
//
//  Un `Quote` representa una TARJETA DE LIBRO.
//  Puede contener múltiples frases (passages) del mismo libro.
//  Al migrar desde el formato antiguo (text: String), se convierte automáticamente.
//

import Foundation

// Una frase individual dentro de una tarjeta de libro
struct Passage: Identifiable, Codable, Equatable {
    var id: UUID   = UUID()
    var text: String = ""
    var createdAt: Date = Date()
}

struct BookChoice: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let authors: String
    let edition: String?
    let cover: Int?
}

// Tarjeta de libro — puede tener N frases
struct Quote: Identifiable, Codable, Equatable {
    var id: UUID         = UUID()
    var bookTitle: String = ""
    enum Kind: String, Codable { case book, author }
    var kind: Kind = .book
    // Las tarjetas anteriores al autocompletado conservan su búsqueda e ilustración.
    var manualTitle = false
    var declinedMatching = false
    var offersMatching: Bool {
        usesQuill && !declinedMatching && !bookTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    enum Identification {
        case book(BookChoice), author, none
    }

    mutating func identify(as selection: Identification) {
        switch selection {
        case .book(let book):
            choice = book
            bookTitle = book.title
            kind = .book
            manualTitle = false
            declinedMatching = false
        case .author, .none:
            choice = nil
            manualTitle = true
            if case .author = selection {
                kind = .author
                declinedMatching = false
            } else {
                kind = .book
                declinedMatching = true
            }
        }
    }

    var usesQuill: Bool { kind == .book && choice == nil && manualTitle }
    var choice: BookChoice?
    var sharedDrawing: Data?
    var sharedSynopsis: String?
    var artKey: String { choice.map { "work:" + $0.id } ?? bookTitle }

    var passages: [Passage] = []
    var updatedAt: Date  = Date()
    var featuredPassageID: UUID? = nil

    // Accesos rápidos
    var lastPassage: Passage?  { passages.last }
    var coverPassage: Passage? {
        if let featuredPassageID, let passage = passages.first(where: { $0.id == featuredPassageID }) {
            return passage
        }
        return lastPassage
    }

    var passageCount: Int      { passages.count }

    // ── Init cómodo para crear desde título + texto ───────────────────
    init(
        id: UUID = UUID(),
        bookTitle: String = "",
        text: String = "",
        createdAt: Date = Date()
    ) {
        self.id        = id
        self.bookTitle = bookTitle
        self.passages  = text.isEmpty ? [] : [Passage(text: text, createdAt: createdAt)]
        self.updatedAt = createdAt
    }

    // Init directo con passages (para QuotesStore)
    init(
        id: UUID = UUID(),
        bookTitle: String = "",
        passages: [Passage] = [],
        updatedAt: Date = Date()
    ) {
        self.id        = id
        self.bookTitle = bookTitle
        self.passages  = passages
        self.updatedAt = updatedAt
    }

    // ── Codable: migración desde formato antiguo (text: String) ───────
    enum CodingKeys: String, CodingKey {
        case id, bookTitle, kind, manualTitle, declinedMatching, choice, passages, updatedAt, featuredPassageID
        case sharedDrawing, sharedSynopsis
        case legacyText      = "text"
        case legacyCreatedAt = "createdAt"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id        = try c.decode(UUID.self, forKey: .id)
        bookTitle = try c.decodeIfPresent(String.self, forKey: .bookTitle) ?? ""
        declinedMatching = try c.decodeIfPresent(Bool.self, forKey: .declinedMatching) ?? false
        sharedDrawing = try c.decodeIfPresent(Data.self, forKey: .sharedDrawing)
        sharedSynopsis = try c.decodeIfPresent(String.self, forKey: .sharedSynopsis)
        manualTitle = try c.decodeIfPresent(Bool.self, forKey: .manualTitle) ?? false
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .book
        choice = kind == .book ? try c.decodeIfPresent(BookChoice.self, forKey: .choice) : nil
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
                 ?? c.decodeIfPresent(Date.self, forKey: .legacyCreatedAt)
                 ?? Date()

        if let existing = try c.decodeIfPresent([Passage].self, forKey: .passages) {
            passages = existing
        } else if let old = try c.decodeIfPresent(String.self, forKey: .legacyText), !old.isEmpty {
            // Migración automática desde el modelo anterior
            passages = [Passage(text: old, createdAt: updatedAt)]
        } else {
            passages = []
        }
        featuredPassageID = try c.decodeIfPresent(UUID.self, forKey: .featuredPassageID)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id,        forKey: .id)
        try c.encode(bookTitle, forKey: .bookTitle)
        try c.encode(declinedMatching, forKey: .declinedMatching)
        try c.encodeIfPresent(sharedDrawing, forKey: .sharedDrawing)
        try c.encodeIfPresent(sharedSynopsis, forKey: .sharedSynopsis)
        try c.encode(manualTitle, forKey: .manualTitle)
        try c.encode(kind, forKey: .kind)
        try c.encodeIfPresent(choice, forKey: .choice)
        try c.encode(passages,  forKey: .passages)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encodeIfPresent(featuredPassageID, forKey: .featuredPassageID)
    }
}
