import Foundation

struct BookIndex {
    static let letters = Array("ABCDEFGHIJKLMNÑOPQRSTUVWXYZ#").map(String.init)
    private static let spanish = Locale(identifier: "es_ES")

    let cards: [Quote]
    let sections: [Int]
    private let firstID: [Int: UUID]
    private let sectionByID: [UUID: Int]

    init(_ quotes: [Quote]) {
        let entries = quotes.map { quote in
            let title = String(quote.bookTitle.drop(while: { !$0.isLetter && !$0.isNumber }))
            let initial = String(title.prefix(1)).uppercased(with: Self.spanish)
            let letter = initial == "Ñ" ? initial : initial.folding(options: .diacriticInsensitive, locale: Self.spanish)
            let section = Self.letters.firstIndex(of: letter) ?? Self.letters.count - 1
            return (card: quote, title: title, section: section)
        }.sorted { lhs, rhs in
            if lhs.section != rhs.section { return lhs.section < rhs.section }
            return lhs.title.compare(rhs.title, options: [.caseInsensitive, .numeric],
                                     locale: Self.spanish) == .orderedAscending
        }

        var first: [Int: UUID] = [:]
        var byID: [UUID: Int] = [:]
        for entry in entries {
            if first[entry.section] == nil { first[entry.section] = entry.card.id }
            byID[entry.card.id] = entry.section
        }
        cards = entries.map(\.card)
        firstID = first
        sectionByID = byID
        sections = first.keys.sorted()
    }

    func section(for id: UUID?) -> Int? {
        id.flatMap { sectionByID[$0] } ?? sections.first
    }

    func firstCard(in section: Int) -> UUID? { firstID[section] }

    func nearestSection(at fraction: Double) -> Int? {
        let slot = Int(min(1, max(0, fraction)) * Double(Self.letters.count))
        return sections.min { abs($0 - slot) < abs($1 - slot) }
    }
}
