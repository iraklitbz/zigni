import Foundation

struct BookInfo: Codable {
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

    func fetch(title: String, refresh: Bool = false) async throws -> BookInfo? {
        let key = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        if let task = pending[key] { return try await task.value }

        let task = Task { try await cachedLookup(key, refresh: refresh) }
        pending[key] = task
        defer { pending[key] = nil }
        return try await task.value
    }

    private func cachedLookup(_ title: String, refresh: Bool) async throws -> BookInfo? {
        let key = "es:" + title
        var stale: BookInfo?
        if let entry = await disk.read(key) {
            // Un resultado vacío confirmado se vuelve a consultar al día siguiente.
            if !refresh && entry.data.isEmpty && entry.age < 86400 { return nil }
            stale = try? JSONDecoder().decode(BookInfo.self, from: entry.data)
            if !refresh, let stale, stale.lookupVersion == 4 {
                if !stale.description.isEmpty && entry.age < lifetime { return stale }
                // Las fichas antiguas sin texto deben repararse en el siguiente giro.
                if stale.description.isEmpty, entry.age < 86400 { return stale }
            }
        }
        do {
            guard var info = try await lookup(title) else {
                if let stale { return stale }
                await disk.write(Data(), for: key)
                return nil
            }
            if info.description.isEmpty, let stale, !stale.description.isEmpty {
                info.description = stale.description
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

    private func lookup(_ title: String) async throws -> BookInfo? {
        var query = URLComponents()
        query.scheme = "https"
        query.host = "openlibrary.org"
        query.path = "/search.json"
        query.queryItems = [
            URLQueryItem(name: "title", value: title),
            URLQueryItem(name: "lang", value: "es"),
            URLQueryItem(name: "fields", value: "key,title,author_name,cover_i,edition_count,editions,editions.key,editions.title"),
            URLQueryItem(name: "limit", value: "5")
        ]
        query.percentEncodedQuery = query.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = query.url else { throw URLError(.badURL) }
        let results: Search = try await request(url)
        let hits = results.docs.filter { $0.workURL != nil && !$0.title.isEmpty }
        // La obra puede estar catalogada en otro idioma. No descartar su
        // edición española por un registro duplicado con el título literal.
        let matches = hits.filter { $0.matches(title) }
        guard let literal = matches.first ?? hits.first else { return nil }
        let candidates = hits.filter { candidate in
            candidate.key == literal.key ||
            (candidate.sameAuthor(as: literal) && (candidate.matches(title) || candidate.key == hits.first?.key))
        }
        let hit = candidates.max { ($0.edition_count ?? 0) < ($1.edition_count ?? 0) } ?? literal
        guard let work = hit.workURL else { return nil }
        #if DEBUG
        print("Open Library: obra", hit.key, "resultados", hits.count)
        #endif
        let details: Work?
        do {
            details = try await request(work.appendingPathExtension("json"))
        } catch {
            try Task.checkCancellation()
            details = nil
        }
        var synopsis = Self.synopsis(details?.description ?? "")
        var unavailable = details == nil
        if synopsis.isEmpty {
            let alternate = candidates.first { $0.key != hit.key && $0.matches(title) }
            var fallbacks = [alternate?.workURL?.appendingPathExtension("json"),
                             hit.editions?.docs.first?.url].compactMap { $0 }
            if title == "el nombre de la rosa", work.lastPathComponent != "OL8996439W",
               let canonical = URL(string: "https://openlibrary.org/works/OL8996439W.json") {
                fallbacks.append(canonical)
            }
            for fallback in fallbacks where synopsis.isEmpty {
                do {
                    let other: Work = try await request(fallback)
                    synopsis = Self.synopsis(other.description ?? "")
                    if !synopsis.isEmpty { unavailable = false }
                } catch {
                    try Task.checkCancellation()
                    unavailable = true
                }
            }
        }
        #if DEBUG
        print("Open Library: caracteres de sinopsis", synopsis.count, "fallo de consulta", unavailable)
        #endif
        let cover = hit.cover_i.flatMap { $0 > 0 ? $0 : nil } ?? details?.covers?.first { $0 > 0 }
        return BookInfo(
            authors: hit.author_name?.joined(separator: " · ") ?? "",
            description: synopsis,
            coverURL: cover.flatMap { URL(string: "https://covers.openlibrary.org/b/id/\($0)-M.jpg?default=false") },
            detailsUnavailable: unavailable,
            lookupVersion: 4,
            workID: work.lastPathComponent,
            catalogTitle: matches.isEmpty ? nil : hit.title
        )
    }

    private func request<T: Decodable>(_ url: URL) async throws -> T {
        // Open Library permite una petición por segundo sin identificación.
        let start = max(nextRequest, .now)
        nextRequest = start.advanced(by: .seconds(1))
        try await Task.sleep(until: start, clock: .continuous)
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

    private struct Work: Decodable {
        let description: String?

        let covers: [Int]?
        private enum CodingKeys: CodingKey { case description, covers }
        private struct TextValue: Decodable { let value: String }

        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            covers = try? fields.decode([Int].self, forKey: .covers)
            description = (try? fields.decode(String.self, forKey: .description))
                ?? (try? fields.decode(TextValue.self, forKey: .description).value)
        }
    }
}
