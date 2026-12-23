import Foundation
import NaturalLanguage

struct SynopsisService: SynopsisProvider {
    let token: String?

    private func endpoint(_ id: String) -> URL? {
        guard id.range(of: #"^OL[0-9]{1,16}W$"#, options: .regularExpression) != nil else { return nil }
        return URL(string: "https://zigni-api.iraklitbz.workers.dev/api/books/\(id)/synopsis")
    }

    private func send(_ request: URLRequest) async throws -> (SpanishSummary?, Int) {
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { return (nil, code) }
        return (try JSONDecoder().decode(SpanishSummary.self, from: data), code)
    }

    func existing(_ id: String) async throws -> SpanishSummary? {
        guard let url = endpoint(id) else { throw URLError(.badURL) }
        let (result, code) = try await send(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8))
        guard code == 404 || code == 200 else { throw URLError(.badServerResponse) }
        return result
    }

    func resolve(_ book: BookChoice?, text: String) async throws -> SpanishSummary? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let spanish = text.count >= 40 && (recognizer.languageHypotheses(withMaximum: 2)[.spanish] ?? 0) >= 0.8
        guard let book, let url = endpoint(book.id), let token, !token.isEmpty else {
            return spanish ? SpanishSummary(synopsis: text, sources: []) : nil
        }
        var request = URLRequest(url: url, timeoutInterval: 75)
        request.httpMethod = "POST"
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode([
            "title": book.title, "authors": book.authors,
            "text": String(text.prefix(6000)), "language": spanish ? "es" : "auto"
        ])
        let (result, code) = try await send(request)
        if code == 409 {
            for _ in 0..<12 {
                try await Task.sleep(for: .seconds(5))
                if let ready = try await existing(book.id) { return ready }
            }
        }
        guard code == 200 || code == 422 else { throw URLError(.badServerResponse) }
        return result
    }
}
