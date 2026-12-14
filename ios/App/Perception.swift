import CoreGraphics
import Foundation

struct GrayFrame {
    static let width = 90
    static let height = 120
    let pixels: [UInt8]
}

struct Perception {
    let columns: [Double]
    let edges: [UInt8]

    var clearance: Double {
        100 * (1 - columns[3...5].reduce(0, +) / 3)
    }

    var edgeImage: CGImage? {
        guard let provider = CGDataProvider(data: Data(edges) as CFData) else { return nil }
        return CGImage(
            width: GrayFrame.width, height: GrayFrame.height, bitsPerComponent: 8,
            bitsPerPixel: 8, bytesPerRow: GrayFrame.width, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false,
            intent: .defaultIntent
        )
    }
}

enum EdgePerception {
    static func analyze(_ frame: GrayFrame) -> Perception {
        let width = GrayFrame.width
        let height = GrayFrame.height
        let band = (height * 4 / 10)..<(height * 6 / 10)
        var edges = [UInt8](repeating: 0, count: width * height)
        var counts = [Int](repeating: 0, count: 9)
        var samples = counts

        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                let i = y * width + x
                let dx = abs(Int(frame.pixels[i + 1]) - Int(frame.pixels[i - 1]))
                let dy = abs(Int(frame.pixels[i + width]) - Int(frame.pixels[i - width]))
                let edge = dx + dy >= 70
                if edge { edges[i] = 255 }
                if band.contains(y) {
                    let column = x * 9 / width
                    samples[column] += 1
                    if edge { counts[column] += 1 }
                }
            }
        }

        let columns = zip(counts, samples).map { count, total in
            min(1, Double(count) / Double(total) / 0.4)
        }
        return Perception(columns: columns, edges: edges)
    }
}

enum DemoScene: String, CaseIterable, Identifiable {
    case clear, obstacleLeft, obstacleRight, blocked
    var id: Self { self }

    var frame: GrayFrame {
        let width = GrayFrame.width
        let height = GrayFrame.height
        let obstacle: Range<Int>
        let spacing: Int
        switch self {
        case .clear: obstacle = 0..<0; spacing = 1
        case .obstacleLeft: obstacle = 10..<57; spacing = 14
        case .obstacleRight: obstacle = 33..<80; spacing = 14
        case .blocked: obstacle = 20..<70; spacing = 5
        }

        var pixels = [UInt8](repeating: 35, count: width * height)
        for y in 0..<height {
            let laneInset = max(4, 29 - y / 4)
            pixels[y * width + laneInset] = 145
            pixels[y * width + width - laneInset - 1] = 145
            for x in obstacle where (34..<87).contains(y) {
                pixels[y * width + x] = (y / spacing).isMultiple(of: 2) ? 215 : 35
            }
        }
        return GrayFrame(pixels: pixels)
    }
}
