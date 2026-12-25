import Foundation
import Observation

@MainActor @Observable
final class EditorialCatalog {
    static let shared = EditorialCatalog()

    private struct Entry: Decodable {
        let title: String
        let author: String
        let aliases: [String]
        let works: [String]
        let manual: Bool
        let drawing: RoseStudy

        func matches(_ book: Quote) -> Bool {
            if let choice = book.choice, works.contains(choice.id) { return true }
            let name = book.bookTitle.drop(while: { $0.isWhitespace || $0.isPunctuation }).replacingOccurrences(of: "/", with: " / ").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            guard ([title] + aliases).contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else { return false }
            guard let choice = book.choice else { return manual || !book.usesQuill && !works.isEmpty }
            let tokens = choice.authors.lowercased().split { !$0.isLetter }
            if author == "Tati Ballesteros", tokens.contains("tatiana"), tokens.contains("ballesteros") {
                return true
            }
            return author.lowercased().split { !$0.isLetter }.allSatisfy(tokens.contains)
        }
    }

    private struct Snapshot: Codable {
        let data: Data
        let etag: String?
    }

    private let cache = BookCache()
    private let key = "editorial:1"
    private var entries: [Entry] = []

    func drawing(for book: Quote) -> RoseStudy? {
        entries.first { $0.matches(book) }?.drawing
    }

    func refresh() async {
        let cached = await cache.read(key)
        let decoder = JSONDecoder()
        var request = URLRequest(url: URL(string: "https://zigni-api.iraklitbz.workers.dev/api/editorial")!,
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        if let cached, let snapshot = try? decoder.decode(Snapshot.self, from: cached.data),
           let saved = try? decoder.decode([Entry].self, from: snapshot.data) {
            // Revalidar al arrancar sin bloquear la lectura de la copia local.
            if entries.isEmpty { entries = saved }
            else if cached.age < 3600 { return }
            request.setValue(snapshot.etag, forHTTPHeaderField: "If-None-Match")
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return }
            if http.statusCode == 304, let cached {
                await cache.write(cached.data, for: key)
                return
            }
            guard http.statusCode == 200 else { return }
            entries = try decoder.decode([Entry].self, from: data)
            let snapshot = Snapshot(data: data, etag: http.value(forHTTPHeaderField: "ETag"))
            await cache.write(try JSONEncoder().encode(snapshot), for: key)
        } catch {
            // Si no hay conexión, mantener el último catálogo válido.
        }
    }
}
