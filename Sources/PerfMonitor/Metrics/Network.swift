import Darwin

struct NetCounters: Sendable, Equatable {
    var received: UInt64
    var sent: UInt64
}

enum NetworkReader {
    /// Physical interfaces only (Wi-Fi/Ethernet `en*`, cellular `pdp_ip*`), so VPN
    /// tunnels and loopback don't double-count traffic.
    private static let prefixes = ["en", "pdp_ip"]

    static func read() -> NetCounters {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return NetCounters(received: 0, sent: 0) }
        defer { freeifaddrs(head) }

        var counters = NetCounters(received: 0, sent: 0)
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            guard let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  let data = ifa.ifa_data else { continue }
            let name = String(cString: ifa.ifa_name)
            guard prefixes.contains(where: name.hasPrefix) else { continue }
            let stats = data.assumingMemoryBound(to: if_data.self).pointee
            counters.received += UInt64(stats.ifi_ibytes)
            counters.sent += UInt64(stats.ifi_obytes)
        }
        return counters
    }

    /// Bytes/second between two snapshots. A counter that went backwards
    /// (32-bit wrap or interface reset) yields 0 for that sample.
    static func rate(from old: NetCounters, to new: NetCounters, seconds: Double) -> (down: Double, up: Double) {
        guard seconds > 0 else { return (0, 0) }
        func delta(_ a: UInt64, _ b: UInt64) -> Double { b >= a ? Double(b - a) / seconds : 0 }
        return (delta(old.received, new.received), delta(old.sent, new.sent))
    }
}
