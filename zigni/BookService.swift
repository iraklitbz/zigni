import Foundation

struct BookInfo {
    let authors: String
    let description: String
    let coverURL: URL?
    let workURL: URL
    let detailsUnavailable: Bool
}

@MainActor
final class BookService {
    static let shared = BookService()

    private var cache: [String: BookInfo] = [:]
    private var pending: [String: Task<BookInfo?, Error>] = [:]
    private let session: URLSession
    private var nextRequest = ContinuousClock.now

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetch(title: String) async throws -> BookInfo? {
        let key = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        if let cached = cache[key] { return cached }
        if let task = pending[key] { return try await task.value }

        let task = Task { try await lookup(key) }
        pending[key] = task
        defer { pending[key] = nil }
        let info = try await task.value
        if let info, !info.detailsUnavailable { cache[key] = info }
        return info
    }

    private func lookup(_ title: String) async throws -> BookInfo? {
        var query = URLComponents()
        query.scheme = "https"
        query.host = "openlibrary.org"
        query.path = "/search.json"
        query.queryItems = [
            URLQueryItem(name: "title", value: title),
            URLQueryItem(name: "lang", value: "es"),
            URLQueryItem(name: "fields", value: "key,title,author_name,cover_i"),
            URLQueryItem(name: "limit", value: "5")
        ]
        query.percentEncodedQuery = query.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = query.url else { throw URLError(.badURL) }
        let results: Search = try await request(url)
        let hits = results.docs.filter { $0.workURL != nil && !$0.title.isEmpty }
        let match = hits.first { $0.title.caseInsensitiveCompare(title) == .orderedSame }
            ?? hits.first { $0.title.compare(title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
            ?? hits.first
        guard let hit = match, let work = hit.workURL else {
            return nil
        }
        let details: Work?
        do {
            details = try await request(work.appendingPathExtension("json"))
        } catch {
            try Task.checkCancellation()
            details = nil
        }
        let cover = hit.cover_i.flatMap { $0 > 0 ? $0 : nil } ?? details?.covers?.first { $0 > 0 }
        return BookInfo(
            authors: hit.author_name?.joined(separator: " · ") ?? "",
            description: details?.description ?? "",
            coverURL: cover.flatMap { URL(string: "https://covers.openlibrary.org/b/id/\($0)-M.jpg?default=false") },
            workURL: work,
            detailsUnavailable: details == nil
        )
    }

    private func request<T: Decodable>(_ url: URL) async throws -> T {
        // Open Library permite una petición por segundo sin identificación.
        let start = max(nextRequest, .now)
        nextRequest = start.advanced(by: .seconds(1))
        try await Task.sleep(until: start, clock: .continuous)
        var request = URLRequest(url: url, timeoutInterval: 12)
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
