import Foundation
import SwiftUI
#if DEBUG
import Security
#endif

struct RoseStudy: Codable {
    static let writer: RoseStudy? = {
        guard let url = Bundle.main.url(forResource: "WriterStudy", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(RoseStudy.self, from: data)
    }()

    let source: String
    let ink: Layer
    let shade: Layer
    var cardScale: CGFloat? = nil

    struct Layer: Codable {
        let lines: [[CGFloat]]
        let circles: [[CGFloat]]
        let curves: [[CGFloat]]

        func draw(_ c: CGContext, progress: CGFloat) {
            for p in lines where p.count >= 4 && p.count.isMultiple(of: 2) {
                c.move(to: CGPoint(x: p[0], y: p[1]))
                for i in stride(from: 2, to: p.count, by: 2) {
                    c.addLine(to: CGPoint(x: p[i], y: p[i+1]))
                }
            }
            for p in curves where p.count == 8 {
                c.move(to: CGPoint(x: p[0], y: p[1]))
                c.addCurve(to: CGPoint(x: p[6], y: p[7]), control1: CGPoint(x: p[2], y: p[3]),
                           control2: CGPoint(x: p[4], y: p[5]))
            }
            for p in circles where p.count == 3 && p[2] > 0 {
                c.addEllipse(in: CGRect(x: p[0]-p[2], y: p[1]-p[2], width: 2*p[2], height: 2*p[2]))
            }
            c.strokeEngraving(progress)
        }
    }

    func draw(_ c: CGContext, progress: CGFloat = 1) {
        c.setLineCap(.round)
        c.setLineJoin(.round)
        if source == "Zigni - Never Again" {
            drawNeverAgain(c, progress: progress)
            return
        }
        c.setAlpha(0.25)
        c.setLineWidth(0.65)
        shade.draw(c, progress: (progress - 0.48) / 0.52)
        c.setAlpha(0.49)
        c.setLineWidth(1)
        ink.draw(c, progress: progress / 0.82)
    }
}

extension RoseStudy {
    private static let disk = BookCache()
    // Limpieza puntual de grabados retirados. No afecta a futuras versiones de las obras.
    private static let cleanup = Task {
        let marker = "removedEngravings.20261223.3"
        guard !UserDefaults.standard.bool(forKey: marker) else { return }
        do {
            try await disk.removeDrawings(digests: [
                "90722b865ed7074aa95ca9b524b3c3e753ba2d654dee56953a2591fa779c7cfa",
                "ef734c29e4b32421fe26166b758f73ac188c7dd1c1dfe0a4c365ab7ee2207abc",
                "6141fce96ed715b6da9ed3cd7be4be837b50e7f2b7404a6666d4d955e985dec8",
                "a08f6f9dbc2dfc44e2eb24b063416ff994498c97025013f1e7643328baf53301",
                "dbaa5c836bace2f9fa7cd875d6c3c74835fb14444a4bd47d221920573234654d",
                "1ccd3c3a93689bd35e8759704759968525fff215bfe4f4dd7b488d5fe7620a6a",
                "248439d5e2c39362a478908ce996d3ed3e6b6963e6557a1d1e9b0ad7971b4209",
                "afc744e384c9f9dd79a2bba571784786cbf7e72d53fd7f5debd94e2fbc4e9da6",
                "fce8115b4182009937fdd2b30a031bf15bf3f52a7da04fb83eae49e2a3c6c064",
                "580dd61adb030c6eb819fb22ab1208dfee2f7144c8db95614528ed6700f234b4",
                "ae071b74559ecddb0b2a5e9b70911feb153f177377ee336a81b1cd96fb342e28",
                "e4e53dd965bf114059c91e91c451cd6f299fc4cd28b4642c486904bb93006019",
                "2d25a11ac24725771436b470fb500d68dc0d3914c32c42ba19e2990c5ba793db",
                "d0da4a9afd8183cd60b2cd028dca22e15fb5a082249fd90d56ba2c900b5cae02",
                "27a46da0f10051af75a27d95cafd7ebc3fe44487b67942b87b9991b8f1b996e4",
                "1097d8f8cb43264f3187ab90fd173f020b702a575f2754d512de420763a6b09c"
            ])
            for id in ["OL1168083W", "OL3511459W", "OL27448W", "OL8996439W", "OL362427W", "OL36287W", "OL872932W", "OL2625431W", "OL110971W", "OL455327W", "OL34793097W"] {
                for query in ["", "?v=2"] {
                    if let url = URL(string: "https://zigni-api.iraklitbz.workers.dev/api/books/\(id)/illustration" + query) {
                        URLCache.shared.removeCachedResponse(for: URLRequest(url: url))
                    }
                }
            }
            UserDefaults.standard.set(true, forKey: marker)
        } catch {
            // Si el almacenamiento está bloqueado, reintentar en el próximo arranque.
        }
    }

    // Xcode provisiona la credencial del Worker una vez en cada dispositivo.
    static let personalToken: String? = {
        #if DEBUG
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.iraklitbz.zigni.debug.illustrations",
            kSecAttrAccount as String: "personal"
        ]
        if let token = ProcessInfo.processInfo.environment["ZIGNI_PERSONAL_TOKEN"]?
            .trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            let attributes: [String: Any] = [
                kSecValueData as String: Data(token.utf8),
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            ]
            var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            if status == errSecItemNotFound {
                let item = query.merging(attributes) { _, value in value }
                status = SecItemAdd(item as CFDictionary, nil)
            }
            if status != errSecSuccess { print("Grabado: error al guardar autorización", status) }
            return token
        }
        var lookup = query
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data, !data.isEmpty else { return nil }
        return String(data: data, encoding: .utf8)
        #else
        return nil
        #endif
    }()

    static var testingAstra: Bool { personalToken?.isEmpty == false }

    static var drawingVersion: String { testingAstra ? "v8" : "v4" }

    static func load(title: String, workID: String?, info: BookInfo? = nil,
                     onSubmission: (() -> Void)? = nil, onRejection: (() -> Void)? = nil) async -> RoseStudy? {
        await cleanup.value
        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let trials = ["don quijote de la mancha": "OL503666W", "don quijote": "OL503666W",
                      "la comunidad del anillo": "OL27513W", "comunidad del anillo": "OL27513W",
                      "romeo y julieta": "OL362427W", "sapiens": "OL17075811W",
                      "el guerrero pacífico": "OL40816W", "el guerrero pacifico": "OL40816W",
                      "way of the peaceful warrior": "OL40816W", "cien años de soledad": "OL274505W", "el nombre de la rosa": "OL8996439W",
                      "el conde de montecristo": "OL36287W", "el conde de monte cristo": "OL36287W"]
        let minimalIDs = ["OL40816W", "OL8996439W", "OL27513W", "OL362427W", "OL258963W", "OL17075811W", "OL503666W"]
        let ids = Set(trials.values).union(minimalIDs)
        let pilotID = trials[normalized] ?? ids.first { normalized == "work:" + $0.lowercased() }
        let pilot = testingAstra && pilotID != nil
        let minimal = minimalIDs.contains(pilotID ?? "")
        let revision = drawingVersion
        // Cambiar el prefijo descarta todas las copias guardadas en el dispositivo.
        let store = "drawing2:"
        let key = store + revision + ":" + normalized
        let revisions = testingAstra ? (pilot ? (minimal ? ["v8"] : ["v8", "v7"]) : ["v8", "v6"]) : [revision]
        for cachedVersion in revisions {
            if let entry = await disk.read(store + cachedVersion + ":" + normalized),
               let art = try? JSONDecoder().decode(Self.self, from: entry.data) {
                return art
            }
        }
        guard let requestedID = workID else { return nil }
        let workID = pilot && !minimalIDs.contains(requestedID) ? (pilotID ?? requestedID) : requestedID
        guard workID.range(of: #"^OL[0-9]{1,16}W$"#, options: .regularExpression) != nil,
              let url = URL(string: "https://zigni-api.iraklitbz.workers.dev/api/books/\(workID)/illustration") else { return nil }
        let remoteKey = store + url.absoluteString + ":" + revision
        let catalog = workID == "OL27448W" ? "6" : "5"
        let endpoint = url.appending(queryItems: [URLQueryItem(name: "v", value: String(revision.dropFirst())),
                                                  URLQueryItem(name: "catalog", value: catalog)])
        if let cached = await disk.read(remoteKey) {
            if personalToken == nil && cached.data.isEmpty && cached.age < 3600 { return nil }
            if let art = try? JSONDecoder().decode(Self.self, from: cached.data) {
                await disk.write(cached.data, for: key)
                return art
            }
        }
        do {
            let request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
            var (data, response) = try await URLSession.shared.data(for: request)
            if (response as? HTTPURLResponse)?.statusCode == 404 {
                guard let info else { return nil }
                guard let token = personalToken, !token.isEmpty,
                      let catalogTitle = info.catalogTitle else {
                    #if DEBUG
                    print("Grabado", workID, testingAstra ? "sin coincidencia de título" : "sin sesión personal de Xcode")
                    #endif
                    await disk.write(Data(), for: remoteKey)
                    return nil
                }
                let declined = remoteKey + ":no-motif:5:" + (info.description.isEmpty ? "title" : "synopsis")
                if let previous = await disk.read(declined), previous.age < 86400 { return nil }
                var post = URLRequest(url: endpoint, timeoutInterval: 320)
                post.httpMethod = "POST"
                post.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
                post.setValue("application/json", forHTTPHeaderField: "Content-Type")
                post.httpBody = try JSONEncoder().encode([
                    "title": catalogTitle, "authors": info.authors,
                    "synopsis": String(info.description.prefix(1800))
                ])
                onSubmission?()
                let (reply, result) = try await URLSession.shared.data(for: post)
                let status = (result as? HTTPURLResponse)?.statusCode
                #if DEBUG
                if testingAstra, status == 200 { print("Grabado", revision, String(decoding: reply, as: UTF8.self)) }
                #endif
                if status != 200 && status != 409 { onRejection?() }
                if status == 422 {
                    await disk.write(Data(), for: declined)
                    return nil
                }
                guard status == 200 || status == 409 else {
                    #if DEBUG
                    let reason = try? JSONDecoder().decode([String: String].self, from: reply)
                    print("Grabado", workID, "HTTP", status ?? 0, reason?["error"] ?? "sin detalle")
                    #endif
                    return nil
                }
                for attempt in 0..<8 {
                    if status == 409 || attempt > 0 { try await Task.sleep(for: .seconds(2 + attempt)) }
                    (data, response) = try await URLSession.shared.data(for: request)
                    if (response as? HTTPURLResponse)?.statusCode != 404 { break }
                }
            }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            if testingAstra && (try? JSONDecoder().decode(Self.self, from: data)) == nil {
                guard data.count <= 2_000_000 else { return nil }
                let payload = data
                data = try await Task.detached(priority: .userInitiated) {
                    try EngravingTrace.convert(payload)
                }.value
            }
            guard data.count <= 100_000 else { return nil }
            let art = try JSONDecoder().decode(Self.self, from: data)
            await disk.write(data, for: remoteKey)
            await disk.write(data, for: key)
            return art
        } catch {
            #if DEBUG
            print("Grabado", workID, error.localizedDescription)
            #endif
            return nil
        }
    }
}

extension CGContext {
    func strokeEngraving(_ fraction: CGFloat) {
        if fraction >= 1 { strokePath(); return }
        let original = path
        beginPath()
        guard fraction > 0, let original else { return }
        addPath(Path(original).trimmedPath(from: 0, to: fraction).cgPath)
        strokePath()
    }
}

extension Quote {
    var specialEngraving: RoseStudy? {
        if kind == .author { return AuthorPortraits.shared.drawing(bookTitle) ?? receivedDrawing }
        return EditorialCatalog.shared.drawing(for: self)
    }
}

private extension RoseStudy {
    func drawNeverAgain(_ c: CGContext, progress: CGFloat) {
        c.saveGState()
        defer { c.restoreGState() }
        let reveal = (progress - 0.22) / 0.78
        if reveal > 0 {
            c.setAlpha(0.65)
            c.setLineWidth(1.4)
            Layer(lines: Array(ink.lines.dropFirst(2)), circles: [], curves: []).draw(c, progress: reveal)
            c.setAlpha(0.32)
            c.setLineWidth(0.8)
            shade.draw(c, progress: (reveal - 0.7) / 0.3)
        }
        c.setStrokeColor(red: 0.84, green: 0.18, blue: 0.16, alpha: 1)
        c.setAlpha(0.98)
        c.setLineWidth(5)
        Layer(lines: Array(ink.lines.prefix(2)), circles: [], curves: []).draw(c, progress: progress / 0.22)
    }
}
