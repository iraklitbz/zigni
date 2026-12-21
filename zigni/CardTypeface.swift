import UIKit
import CoreText

@MainActor
enum CardTypeface {
    case passage, title

    var name: String {
        switch self {
        case .passage: "EBGaramond-Regular"
        case .title: "DMSans-9ptRegular"
        }
    }

    private var source: String {
        switch self {
        case .passage: "ebgaramond/EBGaramond%5Bwght%5D.ttf"
        case .title: "dmsans/DMSans%5Bopsz,wght%5D.ttf"
        }
    }

    func load() async -> Bool {
        if UIFont(name: name, size: 24) != nil { return true }
        if let bundled = Bundle.main.url(forResource: name, withExtension: "ttf"),
           register(bundled) { return true }

        let file = URL.applicationSupportDirectory.appendingPathComponent("\(name).ttf")
        if FileManager.default.fileExists(atPath: file.path), register(file) { return true }

        guard let url = URL(string: "https://raw.githubusercontent.com/google/fonts/main/ofl/\(source)") else { return false }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let provider = CGDataProvider(data: data as CFData),
                  let font = CGFont(provider), font.postScriptName as String? == name else { return false }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            return register(file)
        } catch {
            return false
        }
    }

    private func register(_ url: URL) -> Bool {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return UIFont(name: name, size: 24) != nil
    }
}
