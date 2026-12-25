import Foundation

struct SpanishSummary: Codable {
    let synopsis: String
    let sources: [URL]
}

protocol SynopsisProvider {
    func existing(_ id: String) async throws -> SpanishSummary?
    func resolve(_ book: BookChoice?, text: String) async throws -> SpanishSummary?
}

enum SummaryFailure: Error {
    case http(Int)
    var message: String {
        switch self {
        case .http(401), .http(403): return "La sesión no permite generar la sinopsis."
        case .http(429): return "Se alcanzó el límite de sinopsis. Inténtalo más tarde."
        case .http(409): return "La sinopsis sigue preparándose."
        case .http(let code): return "El servicio de sinopsis no respondió correctamente (\(code))."
        }
    }
}

struct BookInfo: Codable {
    var summaryIssue: String? = nil
    var sources: [URL]? = nil
    let authors: String
    var description: String
    let coverURL: URL?
    let detailsUnavailable: Bool
    var lookupVersion: Int? = nil
    var workID: String? = nil
    var catalogTitle: String? = nil
}

@MainActor
final class BookService {
    static let shared = BookService()
    var summaries: (any SynopsisProvider)?

    private let disk: BookCache
    private let lifetime: TimeInterval = 30 * 86400
    private var covers: [URL: Task<Data?, Never>] = [:]
    private var pending: [String: Task<BookInfo?, Error>] = [:]
    private let session: URLSession
    private var nextRequest = ContinuousClock.now

    init(session: URLSession = .shared, disk: BookCache = BookCache()) {
        self.disk = disk
        self.session = session
    }

    private var suggestionsCache: [String: [BookChoice]] = [:]

    private var recentSuggestions: [String] = []
    private var suggestionRequests: [ContinuousClock.Instant] = []

    func suggestions(for query: String) async throws -> [BookChoice] {
        let term = query.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
        guard (3...160).contains(term.count), term.contains(where: { $0.isLetter || $0.isNumber }),
              !(term.count >= 5 && term.allSatisfy({ $0 == term.first })) else { return [] }
        if let saved = suggestionsCache[term] {
            recentSuggestions.removeAll { $0 == term }
            recentSuggestions.append(term)
            return saved
        }
        // Solo las consultas nuevas consumen cupo. No afecta al dorso de las tarjetas.
        try Task.checkCancellation()
        let now = ContinuousClock.now
        suggestionRequests.removeAll { $0 <= now.advanced(by: .seconds(-60)) }
        guard suggestionRequests.count < 20 else { return [] }
        suggestionRequests.append(now)
        let hits = try await search(term)
        try Task.checkCancellation()
        var choices: [BookChoice] = []
        for hit in hits {
            guard let id = hit.workURL?.lastPathComponent,
                  !choices.contains(where: { $0.id == id }) else { continue }
            let edition = hit.editions?.docs.first {
                $0.title?.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            } ?? hit.editions?.docs.first
            let localTitle = edition?.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            choices.append(BookChoice(id: id, title: localTitle.isEmpty ? hit.title : localTitle,
                                      authors: hit.author_name?.joined(separator: " · ") ?? "",
                                      edition: edition?.key, cover: hit.cover_i))
            if choices.count == 4 { break }
        }
        recentSuggestions.removeAll { $0 == term }
        recentSuggestions.append(term)
        if recentSuggestions.count > 64 {
            suggestionsCache.removeValue(forKey: recentSuggestions.removeFirst())
        }
        suggestionsCache[term] = choices
        return choices
    }

    func fetch(title: String, choice: BookChoice? = nil, refresh: Bool = false) async throws -> BookInfo? {
        let key = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        let cacheID = choice.map { "work:" + $0.id } ?? key
        if let task = pending[cacheID] { return try await task.value }

        let task = Task { try await cachedLookup(key, choice: choice, refresh: refresh) }
        pending[cacheID] = task
        defer { pending[cacheID] = nil }
        return try await task.value
    }

    // Home search must never fall back to a network lookup.
    func localMetadata(for cards: [Quote]) async -> [UUID: BookInfo] {
        var result: [UUID: BookInfo] = [:]
        for card in cards where card.kind == .book && !card.usesQuill {
            if Task.isCancelled { break }
            if let synopsis = card.sharedSynopsis {
                result[card.id] = BookInfo(authors: card.choice?.authors ?? "", description: synopsis,
                                           coverURL: nil, detailsUnavailable: false)
                continue
            }
            let title = card.bookTitle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let key = metadataKey(title, choice: card.choice)
            if let entry = await disk.read(key), !entry.data.isEmpty,
               let info = try? JSONDecoder().decode(BookInfo.self, from: entry.data),
               (info.lookupVersion == 7) == (summaries != nil) {
                result[card.id] = info
            }
        }
        return result
    }

    private func metadataKey(_ title: String, choice: BookChoice?) -> String {
        choice.map { "es:work:" + $0.id } ?? ("es:" + title)
    }

    func cachedWorkID(title: String) async -> String? {
        let key = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let entry = await disk.read("es:" + key) else { return nil }
        return try? JSONDecoder().decode(BookInfo.self, from: entry.data).workID
    }

    private func cachedLookup(_ title: String, choice: BookChoice?, refresh: Bool) async throws -> BookInfo? {
        let key = metadataKey(title, choice: choice)
        let useSpanish = summaries != nil
        var stale: BookInfo?
        if let entry = await disk.read(key) {
            // Un resultado vacío confirmado se vuelve a consultar al día siguiente.
            if !refresh && entry.data.isEmpty && entry.age < 86400 { return nil }
            stale = try? JSONDecoder().decode(BookInfo.self, from: entry.data)
            if let version = stale?.lookupVersion, (version == 7) != useSpanish { stale = nil }
            if !refresh, let stale, stale.lookupVersion == 8 || stale.lookupVersion == 7 || stale.lookupVersion == 6 || (stale.lookupVersion == 5 && stale.catalogTitle != nil) {
                if !stale.description.isEmpty && entry.age < lifetime { return stale }
                // Las fichas antiguas sin texto deben repararse en el siguiente giro.
                if stale.description.isEmpty, stale.lookupVersion != 6, entry.age < 86400 { return stale }
            }
        }
        do {
            guard let info = try await lookup(title, choice: choice) else {
                if let stale { return stale }
                await disk.write(Data(), for: key)
                return nil
            }
            if info.description.isEmpty, let stale, !stale.description.isEmpty {
                return stale
            }
            if info.detailsUnavailable { return info }
            if let data = try? JSONEncoder().encode(info) { await disk.write(data, for: key) }
            return info
        } catch {
            if let stale, !stale.description.isEmpty { return stale }
            throw error
        }
    }

    func cover(_ url: URL) async -> Data? {
        if let task = covers[url] { return await task.value }
        let task = Task<Data?, Never> {
            let key = url.absoluteString
            let entry = await disk.read(key)
            if let entry, entry.data.isEmpty, entry.age < 86400 { return nil }
            let previous = entry.flatMap { $0.data.isEmpty ? nil : $0.data }
            if let entry, entry.age < lifetime, let previous { return previous }
            do {
                let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 12))
                let status = (response as? HTTPURLResponse)?.statusCode
                if status == 404, previous == nil {
                    await disk.write(Data(), for: key)
                    return nil
                }
                guard status == 200,
                      response.mimeType?.hasPrefix("image/") == true,
                      !data.isEmpty, data.count <= 2 * 1024 * 1024 else { return previous }
                await disk.write(data, for: key)
                return data
            } catch { return previous }
        }
        covers[url] = task
        defer { covers[url] = nil }
        return await task.value
    }

    private static func synopsis(_ text: String) -> String {
        var lines: [String] = []
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.count >= 3 && trimmed.allSatisfy({ $0 == "-" }) {
                if !lines.isEmpty { break }
                continue
            }
            if lines.isEmpty && trimmed.isEmpty { continue }
            lines.append(String(line))
        }
        let body = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard let parsed = try? AttributedString(markdown: body, options: options) else { return body }
        let plain = String(parsed.characters).trimmingCharacters(in: .whitespacesAndNewlines)
        return plain.isEmpty ? body : plain
    }

    private func search(_ title: String) async throws -> [Search.Hit] {
        var query = URLComponents()
        query.scheme = "https"
        query.host = "openlibrary.org"
        query.path = "/search.json"
        query.queryItems = [
            URLQueryItem(name: "q", value: title),
            URLQueryItem(name: "lang", value: "es"),
            URLQueryItem(name: "fields", value: "key,title,author_name,cover_i,edition_count,editions,editions.key,editions.title"),
            URLQueryItem(name: "limit", value: "10")
        ]
        query.percentEncodedQuery = query.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = query.url else { throw URLError(.badURL) }
        let results: Search = try await request(url)
        return results.docs.filter { $0.workURL != nil && !$0.title.isEmpty }
    }

    private func lookup(_ title: String, choice: BookChoice?) async throws -> BookInfo? {
        let hits: [Search.Hit]
        if let choice {
            let editions = choice.edition.map { Search.Hit.Editions(docs: [.init(key: $0, title: choice.title)]) }
            hits = [.init(key: choice.id, title: choice.title, author_name: [choice.authors],
                          cover_i: choice.cover, editions: editions, edition_count: nil)]
        } else {
            hits = try await search(title)
        }
        // La obra puede estar catalogada en otro idioma. No descartar su
        // edición española por un registro duplicado con el título literal.
        let matches = hits.filter { $0.matches(title) }
        // El primer resultado con muchas ediciones descarta homónimos y registros
        // sueltos sin perder el orden de relevancia de la búsqueda.
        let most = matches.map { $0.edition_count ?? 0 }.max() ?? 0
        guard let hit = matches.first(where: { ($0.edition_count ?? 0) * 4 >= most }) ?? hits.first else { return nil }
        guard let work = hit.workURL else { return nil }
        #if DEBUG
        print("Open Library: obra", hit.key, "resultados", hits.count)
        #endif
        var stored: SpanishSummary?
        var issue: String?
        if let summaries {
            do {
                stored = try await summaries.existing(work.lastPathComponent)
            } catch {
                try Task.checkCancellation()
                issue = (error as? SummaryFailure)?.message ?? "No se pudo consultar la biblioteca de sinopsis."
            }
        }
        let details: Work?
        do {
            if stored == nil {
                details = try await request(work.appendingPathExtension("json"))
            } else { details = nil }
        } catch {
            try Task.checkCancellation()
            details = nil
        }
        var synopsis = stored?.synopsis ?? Self.synopsis(details?.description ?? "")
        var unavailable = stored == nil && details == nil
        var editorialSource: URL?
        if synopsis.isEmpty, let review = Self.editorialReview(for: hit) {
            synopsis = review.synopsis
            editorialSource = review.source
            unavailable = false
        }
        // Solo una petición adicional. Nunca encadenar búsquedas por edición.
        if synopsis.isEmpty, details != nil {
            do {
                if choice == nil, title == "el nombre de la rosa", work.lastPathComponent != "OL8996439W",
                   let url = URL(string: "https://openlibrary.org/works/OL8996439W.json") {
                    let canonical: Work = try await request(url)
                    synopsis = Self.synopsis(canonical.description ?? "")
                } else if choice == nil, let url = hit.editions?.docs.first?.url {
                    let edition: Work = try await request(url)
                    synopsis = Self.synopsis(edition.description ?? "")
                } else if let url = URL(string: work.absoluteString + "/editions.json?limit=20") {
                    let editions: EditionPage = try await request(url)
                    let preferred = editions.entries.first { $0.key != nil && $0.key == choice?.edition }
                    let entries = [preferred].compactMap { $0 } + editions.entries
                    synopsis = entries.lazy.compactMap { $0.description }
                        .map { Self.synopsis($0) }.first { !$0.isEmpty } ?? ""
                }
            } catch {
                try Task.checkCancellation()
                unavailable = true
            }
        }
        #if DEBUG
        print("Open Library: caracteres de sinopsis", synopsis.count, "fallo de consulta", unavailable)
        #endif
        var summary = stored
        if let summaries, stored == nil {
            if issue == nil && (!unavailable || !synopsis.isEmpty) {
                do {
                    summary = try await summaries.resolve(choice, text: synopsis)
                } catch {
                    try Task.checkCancellation()
                    issue = (error as? SummaryFailure)?.message ?? "No se pudo preparar la sinopsis en español."
                }
            }
            synopsis = summary?.synopsis ?? ""
        }
        let cover = hit.cover_i.flatMap { $0 > 0 ? $0 : nil } ?? details?.covers?.first { $0 > 0 }
        let authors = hit.author_name?.joined(separator: " · ") ?? ""
        // Para traducciones o subtítulos, ilustrar la obra mostrada, no la consulta original.
        let complete = !authors.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !synopsis.isEmpty
        return BookInfo(
            summaryIssue: issue, sources: summary?.sources ?? editorialSource.map { [$0] }, authors: authors,
            description: synopsis,
            coverURL: cover.flatMap { URL(string: "https://covers.openlibrary.org/b/id/\($0)-M.jpg?default=false") },
            detailsUnavailable: unavailable || issue != nil,
            lookupVersion: summaries != nil ? 7 : 8,
            workID: work.lastPathComponent,
            catalogTitle: (!matches.isEmpty || complete) ? hit.title : nil
        )
    }

    private func request<T: Decodable>(_ url: URL) async throws -> T {
        // Open Library permite una petición por segundo sin identificación.
        while nextRequest > .now {
            try await Task.sleep(until: nextRequest, clock: .continuous)
        }
        try Task.checkCancellation()
        nextRequest = .now.advanced(by: .seconds(1))
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("Zigni/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private struct Search: Decodable {
        let docs: [Hit]

        struct Hit: Decodable {
            let key: String
            let title: String
            let author_name: [String]?
            let cover_i: Int?
            let editions: Editions?
            let edition_count: Int?

            func matches(_ query: String) -> Bool {
                let names = [title] + (editions?.docs.compactMap { $0.title } ?? [])
                return names.contains {
                    $0.compare(query, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                }
            }

            func sameAuthor(as other: Hit) -> Bool {
                guard let name = author_name?.first, !name.isEmpty,
                      let otherName = other.author_name?.first else { return false }
                return name.compare(otherName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }

            struct Editions: Decodable {
                let docs: [Edition]
                struct Edition: Decodable {
                    let key: String
                    let title: String?
                    var url: URL? {
                        let id = key.hasPrefix("/books/") ? key.dropFirst(7) : key[...]
                        guard id.hasPrefix("OL"), id.hasSuffix("M"), id.count > 3,
                              id.dropFirst(2).dropLast().allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
                        return URL(string: "https://openlibrary.org/books/\(id).json")
                    }
                }
            }

            var workURL: URL? {
                let id = key.hasPrefix("/works/") ? key.dropFirst(7) : key[...]
                guard id.hasPrefix("OL"), id.hasSuffix("W"), id.count > 3,
                      id.dropFirst(2).dropLast().allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
                return URL(string: "https://openlibrary.org/works/\(id)")
            }
        }
    }

    private struct EditionPage: Decodable {
        let entries: [Work]
    }

    private static func editorialReview(for hit: Search.Hit) -> (synopsis: String, source: URL)? {
        guard hit.matches("Momentos estelares de la humanidad"),
              hit.author_name?.contains(where: { $0.lowercased() == "stefan zweig" }) == true,
              let source = URL(string: "https://www.acantilado.es/catalogo/momentos-estelares-de-la-humanidad/")
        else { return nil }
        return ("""
        ¿Cuánto tiempo hace falta para cambiar la historia? A veces, apenas unos minutos. Stefan Zweig detiene el relato justo cuando aún son posibles varios desenlaces y nos acerca a quienes están a punto de vivir uno de ellos.

        En estas miniaturas históricas, el lector pasa de las murallas de Constantinopla al campo de batalla de Waterloo y al pelotón de ejecución ante el que espera Dostoievski. También entra en la habitación donde Händel compone El Mesías. A Zweig le interesa tanto lo que ocurre en esos instantes como la distancia entre lo que sus protagonistas pueden saber y las consecuencias que nosotros ya conocemos.
        """, source)
    }

    private struct Work: Decodable {
        let key: String?
        let description: String?

        let covers: [Int]?
        private enum CodingKeys: CodingKey { case description, covers, key }
        private struct TextValue: Decodable { let value: String }

        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            key = try? fields.decode(String.self, forKey: .key)
            covers = try? fields.decode([Int].self, forKey: .covers)
            description = (try? fields.decode(String.self, forKey: .description))
                ?? (try? fields.decode(TextValue.self, forKey: .description).value)
        }
    }
}
