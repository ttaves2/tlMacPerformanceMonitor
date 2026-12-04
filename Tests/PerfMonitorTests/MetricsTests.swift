import Darwin
import Testing
@testable import PerfMonitor

@Suite struct CPUTests {
    @Test func usageFromDeltas() {
        let a = [CPUTicks(user: 100, system: 50, idle: 850, nice: 0)]
        let b = [CPUTicks(user: 130, system: 60, idle: 910, nice: 0)]
        let usage = CPUReader.usage(from: a, to: b)
        #expect(usage?.total == 0.4) // 40 busy / 100 total
    }

    @Test func handlesCounterWrap() {
        let a = CPUTicks(user: UInt32.max - 9, system: 0, idle: 0, nice: 0)
        let b = CPUTicks(user: 10, system: 0, idle: 20, nice: 0)
        let delta = CPUDelta(from: a, to: b)
        #expect(delta.busy == 20)
        #expect(delta.total == 40)
    }

    @Test func noPreviousSampleGivesNil() {
        #expect(CPUReader.usage(from: [], to: [CPUTicks(user: 1, system: 1, idle: 1, nice: 0)]) == nil)
    }

    @Test func liveReadReturnsCores() {
        #expect(!CPUReader.read().isEmpty)
    }
}

@Suite struct ProcessTests {
    @Test func cpuUsageIsShareOfOneCore() {
        let a = ProcessTimes(cpuNanos: 1_000_000_000, memory: 0, start: 7)
        let b = ProcessTimes(cpuNanos: 2_500_000_000, memory: 0, start: 7)
        // 1.5s of CPU in 1s of wall time = 150% (multi-threaded).
        #expect(ProcessReader.cpuUsage(previous: a, current: b, elapsedNanos: 1_000_000_000) == 1.5)
    }

    @Test func reusedPidReadsZero() {
        let a = ProcessTimes(cpuNanos: 1_000, memory: 0, start: 7)
        let b = ProcessTimes(cpuNanos: 9_000, memory: 0, start: 8)
        #expect(ProcessReader.cpuUsage(previous: a, current: b, elapsedNanos: 1_000) == 0)
        #expect(ProcessReader.cpuUsage(previous: nil, current: b, elapsedNanos: 1_000) == 0)
    }

    @Test func liveReadFindsThisProcess() {
        let samples = ProcessReader().sample()
        let me = samples.first { $0.pid == getpid() }
        #expect(me != nil)
        #expect((me?.memory ?? 0) > 0)
    }
}

@Suite struct OtherMetricTests {
    @Test func networkRateIgnoresBackwardsCounters() {
        let rate = NetworkReader.rate(
            from: NetCounters(received: 1_000, sent: 5_000),
            to: NetCounters(received: 3_000, sent: 10),
            seconds: 2)
        #expect(rate.down == 1_000)
        #expect(rate.up == 0)
    }

    @Test func intervalClampsAndRounds() {
        #expect(MetricsStore.clampInterval(0) == 1)
        #expect(MetricsStore.clampInterval(7.4) == 7)
        #expect(MetricsStore.clampInterval(7.6) == 8)
        #expect(MetricsStore.clampInterval(600) == 60)
    }

    @Test func historyKeepsNewest() {
        var h = History(capacity: 3)
        for v in 1...5 { h.append(Double(v)) }
        #expect(h.values == [3, 4, 5])
    }

    @Test func liveMemoryIsPlausible() throws {
        let mem = try #require(MemoryReader.read())
        #expect(mem.used > 0 && mem.used <= mem.total)
    }
}
