import Darwin

/// Raw cumulative tick counters for one core. Counters are 32-bit and wrap,
/// so deltas use wrapping subtraction.
struct CPUTicks: Sendable, Equatable {
    var user: UInt32
    var system: UInt32
    var idle: UInt32
    var nice: UInt32
}

struct CPUDelta: Sendable {
    var busy: UInt64
    var total: UInt64

    var usage: Double { total == 0 ? 0 : Double(busy) / Double(total) }

    init(from a: CPUTicks, to b: CPUTicks) {
        let user = UInt64(b.user &- a.user)
        let system = UInt64(b.system &- a.system)
        let nice = UInt64(b.nice &- a.nice)
        let idle = UInt64(b.idle &- a.idle)
        busy = user + system + nice
        total = busy + idle
    }
}

enum CPUReader {
    /// Per-core tick snapshot via `host_processor_info`.
    static func read() -> [CPUTicks] {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard kr == KERN_SUCCESS, let info else { return [] }
        defer {
            let size = vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }
        return (0..<Int(cpuCount)).map { core in
            let base = core * Int(CPU_STATE_MAX)
            func tick(_ state: Int32) -> UInt32 { UInt32(bitPattern: info[base + Int(state)]) }
            return CPUTicks(
                user: tick(CPU_STATE_USER),
                system: tick(CPU_STATE_SYSTEM),
                idle: tick(CPU_STATE_IDLE),
                nice: tick(CPU_STATE_NICE)
            )
        }
    }

    /// Returns (total usage, per-core usage), each 0...1.
    static func usage(from old: [CPUTicks], to new: [CPUTicks]) -> (total: Double, cores: [Double])? {
        guard !old.isEmpty, old.count == new.count else { return nil }
        let deltas = zip(old, new).map { CPUDelta(from: $0, to: $1) }
        let busy = deltas.reduce(0) { $0 + $1.busy }
        let total = deltas.reduce(0) { $0 + $1.total }
        return (total == 0 ? 0 : Double(busy) / Double(total), deltas.map(\.usage))
    }
}
