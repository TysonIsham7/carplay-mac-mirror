import Foundation

final class ProbeLog: ObservableObject {
    static let shared = ProbeLog()

    @Published private(set) var lines: [String] = []

    func add(_ line: String) {
        let write = {
            let stamp = Self.clock.string(from: Date())
            self.lines.append("\(stamp)  \(line)")
            if self.lines.count > 200 {
                self.lines.removeFirst(self.lines.count - 200)
            }
        }
        if Thread.isMainThread {
            write()
        } else {
            DispatchQueue.main.async(execute: write)
        }
    }

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SSS"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
}
