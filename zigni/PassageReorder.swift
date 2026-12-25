import CoreGraphics
import Foundation

/// Mantiene el orden original hasta soltar. Los vecinos solo se desplazan visualmente.
struct PassageReorder {
    let id: UUID
    let source: Int
    let originY: CGFloat
    let initialScroll: CGFloat
    var fingerY: CGFloat
    var target: Int
    var landingOffset: CGFloat?

    mutating func settle(frames: [CGRect], cancelled: Bool) {
        if cancelled || !frames.indices.contains(target) || !frames.indices.contains(source) {
            target = source
            landingOffset = 0
            return
        }
        // Al bajar, el borde inferior ocupa el lugar del borde inferior de destino.
        landingOffset = target > source
            ? frames[target].maxY - frames[source].maxY
            : frames[target].minY - frames[source].minY
    }

    var translation: CGFloat { fingerY - originY }

    func destination(frames: [CGRect], scroll: CGFloat) -> Int {
        let delta = translation + scroll - initialScroll
        let row = frames[source]
        var index = source
        if delta > 0 {
            let bottom = row.maxY + delta
            while index + 1 < frames.count && frames[index + 1].midY < bottom { index += 1 }
        } else {
            let top = row.minY + delta
            while index > 0 && frames[index - 1].midY > top { index -= 1 }
        }
        return index
    }

    func offset(index: Int, scroll: CGFloat, stride: CGFloat) -> CGFloat {
        if index == source { return landingOffset ?? (translation + scroll - initialScroll) }
        if source < index && index <= target { return -stride }
        if target <= index && index < source { return stride }
        return 0
    }

    func scrollSpeed(height: CGFloat) -> CGFloat {
        guard height > 0, abs(translation) > 3 else { return 0 }
        let edge = min(72, height / 4)
        let depth = max(0, min(1, 1 - min(fingerY, height - fingerY) / edge))
        return (fingerY < height / 2 ? -1 : 1) * 540 * depth * depth
    }
}
