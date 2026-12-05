import Foundation

public enum StreamScale {
    /// Fits a framebuffer inside `maxEdge` on the long side and rounds both axes down to even numbers.
    public static func fit(width: Int, height: Int, maxEdge: Int) -> (width: Int, height: Int) {
        guard width > 0, height > 0, maxEdge > 1 else { return (0, 0) }
        let longSide = max(width, height)
        let scale = min(1.0, Double(maxEdge) / Double(longSide))
        let fittedWidth = even(Int((Double(width) * scale).rounded(.down)))
        let fittedHeight = even(Int((Double(height) * scale).rounded(.down)))
        return (max(2, fittedWidth), max(2, fittedHeight))
    }

    private static func even(_ value: Int) -> Int {
        value - (value % 2)
    }
}

public enum TestPattern {
    public static func bgra(width: Int, height: Int, frameIndex: Int) -> [UInt8] {
        guard width > 0, height > 0 else { return [] }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let shift = frameIndex % max(width, 1)
        for y in 0..<height {
            for x in 0..<width {
                let offset = (y * width + x) * 4
                let band = ((x + shift) / 32) % 3
                bytes[offset] = band == 0 ? 220 : 20
                bytes[offset + 1] = band == 1 ? 200 : 30
                bytes[offset + 2] = band == 2 ? 210 : 40
                bytes[offset + 3] = 255
            }
        }
        return bytes
    }
}
