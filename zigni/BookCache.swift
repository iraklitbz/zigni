import Foundation
import CryptoKit

/// Datos descargables. Las citas del usuario nunca se guardan ni se purgan aquí.
actor BookCache {
    private let directory: URL
    private let limit: Int
    private let files = FileManager.default

    init(directory: URL = URL.cachesDirectory.appendingPathComponent("ZigniBooks-v1"),
         limit: Int = 50 * 1024 * 1024) {
        self.directory = directory
        self.limit = limit
    }

    private func file(_ key: String) -> URL {
        let name = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name)
    }

    func read(_ key: String) -> (data: Data, age: TimeInterval)? {
        let url = file(key)
        guard let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
              let data = try? Data(contentsOf: url) else { return nil }
        return (data, max(0, -date.timeIntervalSinceNow))
    }

    // Retira todas las copias del mismo dibujo, incluidas las guardadas con títulos alternativos.
    func removeDrawings(digests: Set<String>) throws {
        guard files.fileExists(atPath: directory.path) else { return }
        let entries = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])
        for url in entries {
            guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size > 0, size <= 100_000 else { continue }
            let data = try Data(contentsOf: url)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            if digests.contains(digest) { try files.removeItem(at: url) }
        }
    }

    func write(_ data: Data, for key: String) {
        guard data.count <= limit else { return }
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: file(key), options: .atomic)
            try trim()
        } catch {
            // Si falta espacio, conservar el resultado de red para esta sesión.
        }
    }

    private func trim() throws {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        let urls = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))
        var entries: [(url: URL, size: Int, date: Date)] = []
        var total = 0
        for url in urls {
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
                  let size = values.fileSize else { continue }
            total += size
            entries.append((url, size, values.contentModificationDate ?? .distantPast))
        }
        guard total > limit else { return }
        for entry in entries.sorted(by: { $0.date < $1.date }) where total > limit {
            try files.removeItem(at: entry.url)
            total -= entry.size
        }
    }
}
