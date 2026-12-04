import Foundation

struct DiskSample: Sendable {
    var total: Int64
    var available: Int64

    var usedFraction: Double { total == 0 ? 0 : Double(total - available) / Double(total) }
}

enum DiskReader {
    static func read(volume: URL = URL(fileURLWithPath: "/")) -> DiskSample? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? volume.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return DiskSample(total: Int64(total), available: available)
    }
}
