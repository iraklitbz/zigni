import Foundation
import CoreGraphics
import ImageIO

// La miniatura se convierte una vez. Solo los trazos pasan a la caché y a AirDrop.
nonisolated enum EngravingTrace {
    private struct Raster: Decodable {
        let source: String
        let jpeg: Data
    }

    private static let width = 1080
    private static let height = 720
    private static let steps = [-width, 1-width, 1, width+1, width, width-1, -1, -width-1]

    static func convert(_ payload: Data) throws -> Data {
        let raster = try JSONDecoder().decode(Raster.self, from: payload)
        guard let source = CGImageSourceCreateWithData(raster.jpeg as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width == 1536, image.height == 1024 else { throw CocoaError(.fileReadCorruptFile) }
        var pixels = [UInt8](repeating: 0, count: width * height)
        try pixels.withUnsafeMutableBytes { bytes in
            guard let cg = CGContext(data: bytes.baseAddress, width: width, height: height,
                                     bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                     bitmapInfo: CGImageAlphaInfo.none.rawValue) else { throw CocoaError(.fileReadUnknown) }
            cg.interpolationQuality = .high
            cg.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var points: [Int] = []
        for i in pixels.indices {
            let inside = i > width && i < pixels.count - width && i % width > 0 && i % width < width - 1
            pixels[i] = inside && pixels[i] < 173 ? 1 : 0
            if pixels[i] == 1 { points.append(i) }
        }
        guard points.count < pixels.count / 2 else { throw CocoaError(.fileReadCorruptFile) }
        // Adelgazamiento Zhang-Suen en dos pasadas, sin romper las líneas conectadas.
        for pass in 0..<14 {
            var remove: [Int] = []
            for i in points {
                var count = 0, changes = 0, last = pixels[i + steps[7]]
                for delta in steps {
                    let value = pixels[i + delta]
                    count += Int(value)
                    if last == 0 && value == 1 { changes += 1 }
                    last = value
                }
                guard changes == 1, (2...6).contains(count) else { continue }
                let n = pixels[i-width], e = pixels[i+1], s = pixels[i+width], w = pixels[i-1]
                if pass.isMultiple(of: 2) ? (n*e*s == 0 && e*s*w == 0) : (n*e*w == 0 && n*s*w == 0) {
                    remove.append(i)
                }
            }
            for i in remove { pixels[i] = 0 }
            points.removeAll { pixels[$0] == 0 }
        }
        let ends = points.filter { i in steps.reduce(0) { $0 + Int(pixels[i + $1]) } == 1 }
        var contours: [[Int]] = [], hatches: [[Int]] = []
        for start in ends + points where pixels[start] == 1 {
            var path: [Int] = []
            var i = start, direction = 0
            while pixels[i] == 1 {
                path.append(i)
                pixels[i] = 0
                var next = 0, best = Int.max
                for delta in steps where pixels[i + delta] == 1 {
                    let score = abs(delta - direction)
                    if score < best { next = delta; best = score }
                }
                if next == 0 { break }
                direction = next
                i += next
            }
            guard path.count >= 5 else { continue }
            let line = simplify(path)
            if path.count >= 21 { contours.append(line) } else { hatches.append(line) }
        }
        guard contours.count >= 5 else { throw CocoaError(.fileReadCorruptFile) }
        struct Layer: Encodable {
            let lines: [[Int]]
            let curves: [[Int]] = []
            let circles: [[Int]] = []
        }
        struct Result: Encodable {
            let source: String
            let ink: Layer
            let shade: Layer
        }
        // Reservar el presupuesto para contornos antes de las sombras.
        var budget = 22000
        func layer(_ paths: [[Int]]) -> Layer {
            Layer(lines: paths.prefix(3900).filter { path in
                guard budget >= path.count else { return false }
                budget -= path.count
                return true
            })
        }
        let ink = layer(contours)
        return try JSONEncoder().encode(Result(source: raster.source, ink: ink, shade: layer(hatches)))
    }

    private static func simplify(_ path: [Int]) -> [Int] {
        var spans = [(0, path.count - 1)]
        var indices = [0]
        while let (a,b) = spans.popLast() {
            let x = path[a] % width, y = path[a] / width
            let dx = path[b] % width - x, dy = path[b] / width - y
            var maxDistance = 1.22 * hypot(Double(dx), Double(dy))
            var split = a
            for j in (a+1)..<b {
                let px = path[j] % width - x, py = path[j] / width - y
                let distance = Double(abs(px * dy - py * dx))
                if distance > maxDistance { split = j; maxDistance = distance }
            }
            if split == a { indices.append(b) }
            else {
                spans.append((split,b))
                spans.append((a,split))
            }
        }
        return indices.flatMap { j -> [Int] in
            let point = path[j]
            return [18 + (point % width * 3 + 5) / 10, 5 + (point / width * 3 + 5) / 10]
        }
    }
}
