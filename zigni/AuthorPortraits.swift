import Foundation
import Observation

@MainActor @Observable
final class AuthorPortraits {
    struct Profile: Codable {
        let id: String?
        let article: URL?
        let reference: Bool
    }

    static let shared = AuthorPortraits()
    private let cache = BookCache()
    private let base = URL(string: "https://zigni-api.iraklitbz.workers.dev/api/authors")!
    private var profiles: [String: Profile] = [:]
    private var drawings: [String: RoseStudy] = [:]
    private var active = Set<String>()
    private var failures: [String: String] = [:]

    private func key(_ name: String) -> String {
        name.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
    }

    func profile(_ name: String) -> Profile? { profiles[key(name)] }
    func drawing(_ name: String) -> RoseStudy? { drawings[key(name)] }
    func loading(_ name: String) -> Bool { active.contains(key(name)) }
    func failure(_ name: String) -> String? { failures[key(name)] }

    func open(_ name: String, generate: Bool = true) {
        let k = key(name)
        guard !k.isEmpty, active.insert(k).inserted else { return }
        failures[k] = nil
        Task {
            defer { active.remove(k) }
            do {
                let profileKey = "author-wiki:" + k
                let saved = await cache.read(profileKey)
                let decoder = JSONDecoder()
                var info = saved.flatMap { try? decoder.decode(Profile.self, from: $0.data) }
                if let info { profiles[k] = info }
                if info == nil || (saved?.age ?? 0) > 86400 {
                    let url = base.appending(queryItems: [URLQueryItem(name: "name", value: name)])
                    let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 18))
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                    info = try decoder.decode(Profile.self, from: data)
                    await cache.write(data, for: profileKey)
                }
                guard let info else { return }
                profiles[k] = info
                guard info.article != nil, let id = info.id, info.reference else {
                    drawings[k] = RoseStudy.writer
                    return
                }
                let artKey = "portrait:" + id
                if let local = await cache.read(artKey), let art = try? decoder.decode(RoseStudy.self, from: local.data) {
                    drawings[k] = art
                    return
                }
                let url = base.appending(path: id).appending(path: "portrait")
                let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
                var (data, response) = try await URLSession.shared.data(for: request)
                let pending = "portrait-pending:" + k
                if (response as? HTTPURLResponse)?.statusCode == 404, generate,
                   let token = RoseStudy.personalToken, !token.isEmpty {
                    var post = request
                    post.httpMethod = "POST"
                    post.timeoutInterval = 360
                    post.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
                    UserDefaults.standard.set(Date(), forKey: pending)
                    (data, response) = try await URLSession.shared.data(for: post)
                }
                if (response as? HTTPURLResponse)?.statusCode == 409 || !generate {
                    for _ in 0..<24 {
                        guard [404,409].contains((response as? HTTPURLResponse)?.statusCode ?? 0),
                              let start = UserDefaults.standard.object(forKey: pending) as? Date,
                              Date().timeIntervalSince(start) < 360 else { break }
                        try await Task.sleep(for: .seconds(10))
                        (data, response) = try await URLSession.shared.data(for: request)
                    }
                }
                UserDefaults.standard.removeObject(forKey: pending)
                switch (response as? HTTPURLResponse)?.statusCode {
                case 200:
                    let payload = data
                    let vectors = try await Task.detached { try EngravingTrace.convert(payload) }.value
                    drawings[k] = try decoder.decode(RoseStudy.self, from: vectors)
                    await cache.write(vectors, for: artKey)
                case 404 where generate && !RoseStudy.testingAstra:
                    drawings[k] = RoseStudy.writer
                    #if DEBUG
                    failures[k] = "Sin autorización de generación en Xcode"
                    #endif
                case 404, 422: drawings[k] = RoseStudy.writer
                default:
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    let reason = try? decoder.decode([String: String].self, from: data)
                    failures[k] = "HTTP \(status) · \(reason?["error"] ?? "Retrato no disponible")"
                    throw URLError(.badServerResponse)
                }
            } catch {
                if failures[k] == nil { failures[k] = error.localizedDescription }
                if drawings[k] == nil { drawings[k] = RoseStudy.writer }
                #if DEBUG
                print("Retrato:", failures[k] ?? "")
                #endif
            }
        }
    }

    func restore(_ name: String) async {
        let k = key(name)
        guard !active.contains(k) else { return }
        if UserDefaults.standard.object(forKey: "portrait-pending:" + k) != nil {
            open(name, generate: false)
            return
        }
        guard drawings[k] == nil, let saved = await cache.read("author-wiki:" + k),
              let info = try? JSONDecoder().decode(Profile.self, from: saved.data) else { return }
        profiles[k] = info
        if let id = info.id, info.reference {
            if let local = await cache.read("portrait:" + id) {
                drawings[k] = try? JSONDecoder().decode(RoseStudy.self, from: local.data)
            }
        } else {
            drawings[k] = RoseStudy.writer
        }
    }
}
