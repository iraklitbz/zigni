import CoreGraphics
import Foundation

// swiftc zigni/{Quote,QuotesStore,BookService,BookCache,PassageReorder,PassageReadingLayout,LibraryLayout,BookIndex}.swift Tests/CoreChecks.swift -o /tmp/zigniChecks && /tmp/zigniChecks
private struct FailedTranslation: SynopsisProvider {
    func existing(_ id: String) async throws -> SpanishSummary? { nil }
    func resolve(_ book: BookChoice?, text: String) async throws -> SpanishSummary? {
        throw SummaryFailure.http(502)
    }
}

private final class LibraryStub: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        let json: String
        switch url.path {
        case "/search.json":
            if url.absoluteString.contains("soledad") {
                json = #"{"docs":[{"key":"OL5W","title":"Cien años de soledad","author_name":["García Márquez"],"edition_count":1},{"key":"OL6W","title":"One hundred years of solitude","author_name":["García Márquez"],"edition_count":90,"editions":{"docs":[{"key":"OL8M","title":"Cien años de soledad"}]}},{"key":"OL7W","title":"Cien años de soledad","author_name":["Otro"],"edition_count":200}]}"#
                break
            }
            if url.absoluteString.contains("el%20nombre%20de%20la%20rosa") {
                json = #"{"docs":[{"key":"/works/OL3W","title":"El nombre de la rosa"}]}"#
                break
            }
            if url.absoluteString.contains("rosa") {
                json = #"{"docs":[{"key":"/works/OL3W","title":"El nombre de la rosa","editions":{"docs":[{"key":"/books/OL4M"}]}}]}"#
                break
            }
            precondition(url.absoluteString.contains("c%2B%2B"))
            json = #"{"docs":[{"key":"OL1W","title":"Other"},{"key":"/works/OL2W","title":"C++","author_name":["A"]}]}"#
        case "/works/OL28388W.json", "/works/OL77W.json":
            json = "{}"
        case "/works/OL77W/editions.json":
            json = #"{"entries":[{},{"description":{"value":"Otra edición"}}]}"#
        case "/works/OL6W.json":
            json = #"{"description":{"value":"Macondo"}}"#
        case "/works/OL8996439W.json":
            json = #"{"description":{"value":"La abadía"}}"#
        case "/works/OL3W.json":
            json = "{}"
        case "/books/OL4M.json":
            json = #"{"description":"Sinopsis de la edición"}"#
        case "/works/OL2W.json":
            json = #"{"description":{"value":"----\n\n*Texto*\n-----\nAnother version"},"covers":[-1,42]}"#
        case "/b/id/42-M.jpg":
            json = "cover"
        default:
            fatalError("Unexpected URL \(url)")
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": json == "cover" ? "image/jpeg" : "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@main
struct CoreChecks {
    @MainActor static func main() async throws {
        checkReorder()
        let offset = PassageReadingLayout.offset
        precondition(offset(164, 150, 600, 0) == 0)     // Cabe sin desplazar.
        precondition(offset(404, 220, 600, 0) == 48)    // Solo el exceso.
        precondition(offset(244, 950, 600, 0) == 240)   // Texto largo.
        precondition(offset(484, 120, 600, 320) == 320) // Lista desplazada.
        precondition(offset(244, 120, 600, 320) == 240) // Inicio recortado.
        checkBookIndex()
        try checkCardImport()
        let titleMatch = Quote(bookTitle: "El río", text: "Río")
        var byAuthor = Quote(bookTitle: "Poemas", text: "")
        byAuthor.choice = BookChoice(id: "OL12W", title: "Poemas", authors: "Del Río", edition: nil, cover: nil)
        let bySummary = Quote(bookTitle: "Viaje", text: "")
        let byQuote = Quote(bookTitle: "Notas", text: "Un río lejano")
        let search = LibrarySearchIndex(cards: [byQuote, bySummary, byAuthor, titleMatch], metadata: [
            bySummary.id: BookInfo(authors: "", description: "Cruzan el río", coverURL: nil, detailsUnavailable: false)
        ])
        precondition(search.matches("  RIO ") == [titleMatch, byAuthor, bySummary, byQuote])
        precondition(search.matches("   ").isEmpty && search.matches("inexistente").isEmpty)
        for height: CGFloat in [390, 667, 850, 932, 1366] {
            let layout = LibraryLayout(height: height)
            let center = layout.cardHeight
            let end = 2 * center + layout.footerHeight - layout.edge
            func landing(_ y: CGFloat, _ speed: CGFloat) -> CGFloat {
                layout.alignedOffset(proposed: y, velocity: speed, count: 3, end: end)
            }
            precondition(landing(center * 0.81, 1) == center)
            precondition(landing(center * 0.79, 1) == center * 0.79)
            precondition(landing(center - 20, 1) == center)
            precondition(landing(center + 20, -1) == center)
            precondition(landing(center + 20, 1) == center + 20)
            precondition(landing(center - 20, -1) == center - 20)
            precondition(landing(center - 20, 0) == center - 20)
            precondition(landing(center / 2, 1) == center / 2)
            precondition(landing(end - 20, 1) == end)
            precondition(landing(end - 20, -1) == end - 20)
            precondition(layout.cardHeight + layout.footerHeight <= height)
            precondition(layout.footerHeight >= max(44, layout.edge))
            precondition(abs(layout.cardHeight + 2 * layout.edge - height) < 0.01)
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        // Primera instalación: todavía no existe el archivo de citas.
        var store = QuotesStore(saveURL: file)
        precondition(store.quotes.isEmpty && !store.loadFailed)
        let first = Quote(bookTitle: " Libro ", text: "Uno")
        try store.commit(first)
        precondition(QuotesStore(saveURL: file).quotes.first?.id == first.id)
        try store.commit(Quote(bookTitle: "libro", passages: [Passage(text: "Dos"), Passage(text: "Tres")]))
        precondition(store.quotes.count == 1 && store.quotes[0].id == first.id)
        precondition(store.quotes[0].passages.map(\.text) == ["Uno", "Dos", "Tres"])
        let original = store.quotes[0]
        precondition(store.rediscover() == nil)
        let memory = store.rediscover(now: Date().addingTimeInterval(8 * 86400))
        precondition(memory?.id == first.id && original.passages.contains { $0.id == memory?.passage.id })
        precondition(store.quotes[0] == original)
        let deleted = try store.deleteCard(first.id)
        precondition(deleted == original && QuotesStore(saveURL: file).index.cards.isEmpty)
        try store.restoreCard(original)
        precondition(QuotesStore(saveURL: file).index.cards == [original])
        try store.commit(Quote(id: first.id, passages: []))
        precondition(QuotesStore(saveURL: file).quotes.isEmpty)
        precondition(store.index.sections.isEmpty)
        try store.commit(Quote(text: "Sin título"))
        try store.commit(Quote(text: "Otra"))
        var renamed = store.quotes[1]
        renamed.bookTitle = "Órbita"
        try store.commit(renamed)
        precondition(store.index.firstCard(in: 15) == renamed.id)
        precondition(QuotesStore(saveURL: file).quotes.count == 2)

        var conde = Quote(bookTitle: "El conde de Montecristo", text: "Primera")
        conde.featuredPassageID = conde.passages.first?.id
        let duplicate = Quote(bookTitle: " EL  CONDE DE\nMONTECRISTO ", text: "Segunda")
        try JSONEncoder().encode([conde, duplicate]).write(to: file)
        var library = QuotesStore(saveURL: file)
        precondition(library.index.cards.count == 1)
        precondition(library.quotes[0].passages == conde.passages + duplicate.passages)
        precondition(library.quotes[0].featuredPassageID == conde.featuredPassageID)
        let third = Quote(bookTitle: "Otro título", text: "Tercera")
        try library.commit(third)
        var edited = third
        edited.bookTitle = "el conde de montecristo"
        edited.featuredPassageID = third.passages.first?.id
        let mergedID = try library.commit(edited)
        precondition(mergedID == conde.id)
        let reopenedLibrary = QuotesStore(saveURL: file)
        precondition(reopenedLibrary.quotes.count == 1)
        precondition(reopenedLibrary.quotes[0].passages.map(\.text) == ["Primera", "Segunda", "Tercera"])
        precondition(reopenedLibrary.quotes[0].coverPassage?.text == "Tercera")

        let corrupt = Data("invalid".utf8)
        try corrupt.write(to: file)
        var broken = QuotesStore(saveURL: file)
        precondition(broken.loadFailed)
        do {
            try broken.commit(first)
            fatalError("Expected read protection")
        } catch CocoaError.fileReadCorruptFile {}
        let preserved = try Data(contentsOf: file)
        precondition(preserved == corrupt)

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LibraryStub.self]
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = BookService(session: URLSession(configuration: config), disk: BookCache(directory: directory))
        let cache = BookCache(directory: directory)
        let old = Data(#"{"authors":"A","description":"","detailsUnavailable":false}"#.utf8)
        await cache.write(old, for: "es:c++")
        let empty = Data(#"{"authors":"A","description":"","detailsUnavailable":false,"synopsisChecked":true}"#.utf8)
        await cache.write(empty, for: "es:cien años de soledad")
        let short = try await service.suggestions(for: "ab")
        precondition(short.isEmpty)
        for noise in ["...", "aaaaaa", String(repeating: "ab", count: 81)] {
            let ignored = try await service.suggestions(for: noise)
            precondition(ignored.isEmpty)
        }
        let choices = try await service.suggestions(for: "soledad")
        precondition(choices.map(\.id) == ["OL5W", "OL6W", "OL7W"])
        precondition(choices[1].title == "Cien años de soledad" && choices[1].authors == "García Márquez")
        let chosen = try await service.fetch(title: choices[1].title, choice: choices[1])
        precondition(chosen?.workID == "OL6W" && chosen?.catalogTitle == choices[1].title)
        let choiceFile = directory.appendingPathComponent("test.json")
        try Data("[]".utf8).write(to: choiceFile)
        var choiceStore = QuotesStore(saveURL: choiceFile)
        for option in choices {
            var book = Quote(bookTitle: option.title, passages: [])
            book.choice = option
            try choiceStore.commit(book)
        }
        var authorCard = Quote(bookTitle: choices[0].title, passages: [])
        authorCard.kind = .author
        try choiceStore.commit(authorCard)
        let reloadedChoices = QuotesStore(saveURL: choiceFile)
        precondition(reloadedChoices.quotes.count == 4 && reloadedChoices.quotes.first?.kind == .author)
        precondition(Set(reloadedChoices.quotes.compactMap { $0.choice?.id }).count == 3)
        var manual = Quote(bookTitle: choices[0].title, passages: [])
        manual.manualTitle = true
        try choiceStore.commit(manual)
        let savedManual = QuotesStore(saveURL: choiceFile)
        precondition(savedManual.quotes.count == 5 && savedManual.quotes.first?.usesQuill == true)
        precondition(!authorCard.usesQuill)
        precondition(manual.offersMatching)
        manual.passages = [Passage(text: "Una cita conservada")]
        manual.identify(as: .none)
        try choiceStore.commit(manual)
        let declined = QuotesStore(saveURL: choiceFile).quotes.first { $0.id == manual.id }
        precondition(declined?.offersMatching == false && declined?.usesQuill == true)
        var asAuthor = manual
        asAuthor.identify(as: .author)
        precondition(asAuthor.kind == .author && !asAuthor.offersMatching)
        manual.identify(as: .book(choices[1]))
        let linkedID = try choiceStore.commit(manual)
        let linked = QuotesStore(saveURL: choiceFile).quotes.first { $0.id == linkedID }
        precondition(linkedID != manual.id && linked?.choice == choices[1])
        precondition(linked?.passages == manual.passages && linked?.offersMatching == false)
        let failing = BookService(session: URLSession(configuration: config), disk: BookCache(directory: directory.appendingPathComponent("failed")))
        failing.summaries = FailedTranslation()
        let partial = try await failing.fetch(title: choices[1].title, choice: choices[1])
        precondition(partial?.authors == choices[1].authors && partial?.description.isEmpty == true)
        precondition(partial?.summaryIssue?.contains("502") == true && partial?.detailsUnavailable == true)
        let zweig = BookChoice(id: "OL28388W", title: "Momentos estelares de la humanidad", authors: "Stefan Zweig", edition: nil, cover: nil)
        let review = try await service.fetch(title: zweig.title, choice: zweig)
        precondition(review?.sources?.first?.host == "www.acantilado.es" && review?.description.isEmpty == false)
        let homonym = BookChoice(id: "OL77W", title: zweig.title, authors: "Otro", edition: nil, cover: nil)
        let alternate = try await service.fetch(title: homonym.title, choice: homonym)
        precondition(alternate?.description == "Otra edición" && alternate?.sources == nil)
        let translated = try await service.fetch(title: "Cien años de soledad")
        precondition(translated?.description == "Macondo")
        precondition(translated?.workID == "OL6W" && translated?.catalogTitle == "One hundred years of solitude")
        let rose = try await service.fetch(title: "El nombre de la rosa")
        precondition(rose?.description == "La abadía")
        let edition = try await service.fetch(title: "nombre de la rosa")
        precondition(edition?.description == "Sinopsis de la edición")
        precondition(edition?.workID == "OL3W")
        let book = try await service.fetch(title: " C++ ")
        precondition(book?.authors == "A" && book?.description == "Texto")
        precondition(book?.coverURL?.path == "/b/id/42-M.jpg")
        let url = book!.coverURL!
        let cover = await service.cover(url)
        precondition(cover == Data("cover".utf8))
        let offline = URLSession(configuration: config)
        offline.invalidateAndCancel()
        let reopened = BookService(session: offline, disk: BookCache(directory: directory))
        let cachedBook = try await reopened.fetch(title: "c++")
        let cachedCover = await reopened.cover(url)
        precondition(cachedBook?.description == "Texto" && cachedCover == cover)
        let small = BookCache(directory: directory.appendingPathComponent("small"), limit: 6)
        await small.write(Data(repeating: 1, count: 4), for: "a")
        await small.write(Data(repeating: 2, count: 4), for: "b")
        let cachedA = await small.read("a")
        let cachedB = await small.read("b")
        precondition((cachedA == nil) != (cachedB == nil))
        let retired = Data("abc".utf8)
        await cache.write(retired, for: "drawing:title")
        await cache.write(retired, for: "drawing:work")
        try await cache.removeDrawings(digests: ["ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"])
        let byTitle = await cache.read("drawing:title")
        let byWork = await cache.read("drawing:work")
        let kept = await cache.read("es:c++")
        precondition(byTitle == nil && byWork == nil && kept != nil)
        print("Core checks passed")
    }

    private static func checkCardImport() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        var library = QuotesStore(saveURL: file)
        var sent = Quote(bookTitle: "Libro", passages: [Passage(text: "Uno"), Passage(text: "Dos")])
        sent.choice = BookChoice(id: "OL12W", title: "Libro", authors: "Autora", edition: nil, cover: nil)
        sent.sharedDrawing = Data("trazos".utf8)
        sent.sharedSynopsis = "Una historia"
        sent.featuredPassageID = sent.passages[1].id
        let received = try JSONDecoder().decode(Quote.self, from: JSONEncoder().encode(sent))
        let local = try library.importCard(received)
        precondition(local != sent.id && library.quotes[0].coverPassage?.text == "Dos")
        sent.passages.append(Passage(text: " Tres "))
        sent.featuredPassageID = sent.passages.last?.id
        let merged = try library.importCard(sent)
        precondition(merged == local)
        _ = try library.importCard(sent)
        let reopened = QuotesStore(saveURL: file)
        precondition(reopened.quotes.count == 1)
        let book = reopened.quotes[0]
        precondition(book.passages.map(\.text) == ["Uno", "Dos", " Tres "])
        precondition(book.coverPassage?.text == "Dos")
        precondition(book.sharedDrawing == sent.sharedDrawing && book.sharedSynopsis == sent.sharedSynopsis)
        sent.passages = [" Uno ", "Cuatro", "Cinco", "Cuatro"].map { Passage(text: $0) }
        sent.sharedDrawing = Data("otro".utf8)
        let plan = library.importPlan(for: sent)
        precondition(plan.saved == [0] && plan.available == [1, 2])
        _ = try library.importCard(sent, selection: [0, 2, 3])
        let combined = library.quotes[0]
        precondition(combined.passages.map(\.text) == ["Uno", "Dos", " Tres ", "Cinco"])
        precondition(combined.sharedDrawing == book.sharedDrawing && combined.coverPassage?.text == "Dos")
        var separate = Quote(bookTitle: "Mismo título", passages: sent.passages)
        separate.featuredPassageID = separate.passages[0].id
        let separateFile = file.appendingPathExtension("second")
        defer { try? FileManager.default.removeItem(at: separateFile) }
        var second = QuotesStore(saveURL: separateFile)
        _ = try second.importCard(separate, selection: [2, 1])
        precondition(second.quotes[0].passages.map(\.text) == ["Cuatro", "Cinco"])
        precondition(second.quotes[0].featuredPassageID == nil)
        _ = try second.importCard(separate)
        precondition(second.quotes[0].coverPassage?.text == "Cinco")
        precondition(second.importPlan(for: separate).available.isEmpty)
        var other = Quote(bookTitle: "Otro", text: "Sin relación")
        other.id = local
        _ = try library.importCard(other)
        precondition(library.quotes.count == 2 && library.quotes.last?.id == local)
    }

    private static func checkBookIndex() {
        let titles = ["1984", "Ñandú", "  «Árbol»", "Noche", "Zorro", "Ave", "Órbita", ""]
        let quotes = titles.map { Quote(bookTitle: $0, text: "Cita") }
        let index = BookIndex(quotes)
        precondition(index.cards.prefix(6).map(\.bookTitle) ==
                     ["  «Árbol»", "Ave", "Noche", "Ñandú", "Órbita", "Zorro"])
        precondition(index.firstCard(in: 0) == quotes[2].id)
        precondition(index.section(for: quotes[5].id) == 0)
        precondition(index.section(for: quotes[7].id) == 27)
        precondition(index.section(for: quotes[0].id) == 27)
        precondition(index.nearestSection(at: -1) == 0)
        precondition(index.nearestSection(at: 0.1) == 0)
        precondition(index.nearestSection(at: 14.5 / 28) == 14)
        precondition(index.nearestSection(at: 1.2) == 27)
        precondition(BookIndex([]).nearestSection(at: 0) == nil)
    }

    private static func checkReorder() {
        let frames = [
            CGRect(x: 0, y: 0, width: 300, height: 80),
            CGRect(x: 0, y: 80.5, width: 300, height: 240),
            CGRect(x: 0, y: 321, width: 300, height: 80),
            CGRect(x: 0, y: 401.5, width: 300, height: 110)
        ]
        var drag = PassageReorder(id: UUID(), source: 1, originY: 100, initialScroll: 50,
                                  fingerY: 100, target: 1)
        precondition(drag.destination(frames: frames, scroll: 50) == 1)
        precondition(drag.scrollSpeed(height: 110) == 0)
        drag.fingerY = 140
        precondition(drag.destination(frames: frames, scroll: 50) == 1)
        drag.fingerY = 142
        precondition(drag.destination(frames: frames, scroll: 50) == 2)
        drag.fingerY = 280
        drag.target = drag.destination(frames: frames, scroll: 50)
        var landing = drag
        landing.settle(frames: frames, cancelled: false)
        precondition(landing.offset(index: 1, scroll: 200, stride: 240.5) == 191)
        landing.target = 0
        landing.settle(frames: frames, cancelled: false)
        precondition(landing.offset(index: 1, scroll: 50, stride: 240.5) == -80.5)
        landing.settle(frames: frames, cancelled: true)
        precondition(landing.target == landing.source && landing.landingOffset == 0)
        precondition(drag.target == 3 && drag.scrollSpeed(height: 260) == 540)
        precondition(drag.offset(index: 0, scroll: 50, stride: 240.5) == 0)
        precondition(drag.offset(index: 2, scroll: 50, stride: 240.5) == -240.5)
        precondition(drag.offset(index: 3, scroll: 50, stride: 240.5) == -240.5)
        drag.fingerY = 110
        precondition(drag.destination(frames: frames, scroll: 200) == 3)
        precondition(drag.offset(index: 1, scroll: 200, stride: 240.5) == 160)
        drag.fingerY = -10
        drag.target = drag.destination(frames: frames, scroll: 50)
        precondition(drag.target == 0 && drag.scrollSpeed(height: 260) == -540)
        precondition(drag.offset(index: 0, scroll: 50, stride: 240.5) == 240.5)
        drag.fingerY = 100
        precondition(drag.destination(frames: frames, scroll: 50) == 1)
    }
}
