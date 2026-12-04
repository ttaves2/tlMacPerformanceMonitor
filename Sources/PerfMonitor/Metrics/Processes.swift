import Darwin
import Foundation

struct ProcessSample: Sendable, Identifiable, Equatable {
    let pid: pid_t
    let name: String
    /// Share of one core (1.0 = one full core), like Activity Monitor's "% CPU" / 100.
    let cpu: Double
    /// Physical footprint in bytes, Activity Monitor's "Memory" column.
    let memory: UInt64

    var id: pid_t { pid }
}

/// Cumulative counters for one process at one moment.
struct ProcessTimes: Sendable, Equatable {
    var cpuNanos: UInt64
    var memory: UInt64
    /// Start time, used to tell a reused pid from the process seen last time.
    var start: UInt64
}

/// Reads per-process CPU time and memory with libproc. Only processes owned by the
/// current user are readable without root, so system daemons (WindowServer,
/// kernel_task, …) are left out.
final class ProcessReader {
    private var last: [pid_t: ProcessTimes] = [:]
    private var lastTime: ContinuousClock.Instant?
    private var names: [pid_t: (start: UInt64, name: String)] = [:]
    private let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    private(set) var lastReadable = 0
    private(set) var lastTotal = 0

    /// All readable processes, with CPU measured since the previous call
    /// (0 on the first call or for a process not seen before).
    func sample() -> [ProcessSample] {
        let now = ContinuousClock.now
        let elapsed = lastTime.map { Self.nanos(now - $0) } ?? 0
        let pids = Self.allPIDs()

        var current: [pid_t: ProcessTimes] = [:]
        var samples: [ProcessSample] = []
        samples.reserveCapacity(pids.count)
        for pid in pids where pid > 0 {
            guard let times = read(pid) else { continue }
            current[pid] = times
            samples.append(ProcessSample(
                pid: pid,
                name: name(for: pid, start: times.start),
                cpu: Self.cpuUsage(previous: last[pid], current: times, elapsedNanos: elapsed),
                memory: times.memory
            ))
        }

        lastReadable = current.count
        lastTotal = pids.count
        last = current
        lastTime = now
        names = names.filter { current[$0.key] != nil }
        return samples
    }

    /// CPU share between two readings of the same process, or 0 if the pid was reused
    /// or there is no earlier reading.
    static func cpuUsage(previous: ProcessTimes?, current: ProcessTimes, elapsedNanos: UInt64) -> Double {
        guard let previous, previous.start == current.start, elapsedNanos > 0,
              current.cpuNanos >= previous.cpuNanos else { return 0 }
        return Double(current.cpuNanos - previous.cpuNanos) / Double(elapsedNanos)
    }

    // MARK: libproc

    private func read(_ pid: pid_t) -> ProcessTimes? {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        guard result == 0 else { return nil }
        // rusage times are in mach absolute time units (not ns on Apple Silicon).
        let ticks = info.ri_user_time + info.ri_system_time
        let nanos = ticks * UInt64(timebase.numer) / UInt64(timebase.denom)
        return ProcessTimes(cpuNanos: nanos, memory: info.ri_phys_footprint, start: info.ri_proc_start_abstime)
    }

    private func name(for pid: pid_t, start: UInt64) -> String {
        if let cached = names[pid], cached.start == start { return cached.name }
        var buffer = [CChar](repeating: 0, count: 4096)
        var name = ""
        if proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 {
            name = (String(cString: buffer) as NSString).lastPathComponent
        }
        if name.isEmpty, proc_name(pid, &buffer, UInt32(buffer.count)) > 0 {
            name = String(cString: buffer)
        }
        if name.isEmpty { name = "pid \(pid)" }
        names[pid] = (start, name)
        return name
    }

    private static func allPIDs() -> [pid_t] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return count > 0 ? Array(pids.prefix(Int(count))) : []
    }

    private static func nanos(_ duration: Duration) -> UInt64 {
        let parts = duration.components
        return UInt64(parts.seconds) * 1_000_000_000 + UInt64(parts.attoseconds / 1_000_000_000)
    }
}
