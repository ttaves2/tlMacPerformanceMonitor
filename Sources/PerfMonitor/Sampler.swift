import Foundation
import Observation

/// Fixed-size history of the most recent values, oldest first.
struct History: Sendable {
    let capacity: Int
    private(set) var values: [Double] = []

    init(capacity: Int) { self.capacity = capacity }

    mutating func append(_ value: Double) {
        values.append(value)
        if values.count > capacity { values.removeFirst(values.count - capacity) }
    }
}

@MainActor
@Observable
final class MetricsStore {
    static let historyLength = 60

    private(set) var cpuTotal: Double = 0
    private(set) var cpuCores: [Double] = []
    private(set) var memory: MemorySample?
    private(set) var pressure: MemoryPressure = .normal
    private(set) var downRate: Double = 0
    private(set) var upRate: Double = 0
    private(set) var disk: DiskSample?
    private(set) var thermal: ProcessInfo.ThermalState = .nominal

    enum ProcessSort: String, CaseIterable, Identifiable {
        case cpu = "CPU", memory = "Memory"
        var id: Self { self }
    }

    static let topProcessCount = 5
    var processSort: ProcessSort = .cpu
    private(set) var topByCPU: [ProcessSample] = []
    private(set) var topByMemory: [ProcessSample] = []
    var topProcesses: [ProcessSample] { processSort == .cpu ? topByCPU : topByMemory }

    private(set) var cpuHistory = History(capacity: historyLength)
    private(set) var memHistory = History(capacity: historyLength)
    private(set) var downHistory = History(capacity: historyLength)
    private(set) var upHistory = History(capacity: historyLength)

    @ObservationIgnored private var lastCPU: [CPUTicks] = []
    @ObservationIgnored private var lastNet: (counters: NetCounters, at: ContinuousClock.Instant)?
    @ObservationIgnored private var lastDiskRead: ContinuousClock.Instant?
    @ObservationIgnored let processReader = ProcessReader()
    @ObservationIgnored private var loop: Task<Void, Never>?

    // MARK: Poll interval

    nonisolated static let intervalRange: ClosedRange<Double> = 1...60
    private static let intervalKey = "pollInterval"

    /// Seconds between samples, 1–60. Saved across launches; a change restarts the
    /// timer so it takes effect right away instead of after the old wait.
    var interval: Double {
        didSet {
            let clamped = Self.clampInterval(interval)
            if clamped != interval { interval = clamped; return }
            guard interval != oldValue else { return }
            UserDefaults.standard.set(interval, forKey: Self.intervalKey)
            startLoop()
        }
    }

    nonisolated static func clampInterval(_ value: Double) -> Double {
        min(max(value.rounded(), intervalRange.lowerBound), intervalRange.upperBound)
    }

    var menuBarTitle: String {
        "CPU \(Self.percent(cpuTotal))  MEM \(Self.percent(memory?.usedFraction ?? 0))"
    }

    init() {
        let saved = UserDefaults.standard.double(forKey: Self.intervalKey) // 0 if never set
        interval = saved == 0 ? 1 : Self.clampInterval(saved)
        sample()
        startLoop()
    }

    private func startLoop() {
        loop?.cancel()
        let seconds = interval
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { return }
                self?.sample()
            }
        }
    }

    func sample() {
        let cpu = CPUReader.read()
        if let usage = CPUReader.usage(from: lastCPU, to: cpu) {
            cpuTotal = usage.total
            cpuCores = usage.cores
            cpuHistory.append(usage.total)
        }
        lastCPU = cpu

        if let mem = MemoryReader.read() {
            memory = mem
            memHistory.append(mem.usedFraction)
        }
        pressure = MemoryReader.pressure()

        let now = ContinuousClock.now
        let net = NetworkReader.read()
        if let last = lastNet {
            let elapsed = now - last.at
            let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            let rate = NetworkReader.rate(from: last.counters, to: net, seconds: seconds)
            downRate = rate.down
            upRate = rate.up
            downHistory.append(rate.down)
            upHistory.append(rate.up)
        }
        lastNet = (net, now)

        // Disk space barely changes; check at most every 10 seconds.
        if lastDiskRead.map({ now - $0 >= .seconds(10) }) ?? true {
            disk = DiskReader.read()
            lastDiskRead = now
        }
        thermal = ProcessInfo.processInfo.thermalState

        let processes = processReader.sample()
        topByCPU = Array(processes.sorted { $0.cpu > $1.cpu }.prefix(Self.topProcessCount))
        topByMemory = Array(processes.sorted { $0.memory > $1.memory }.prefix(Self.topProcessCount))
    }

    static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }
}
