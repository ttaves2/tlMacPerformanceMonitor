import SwiftUI

struct PanelView: View {
    var store: MetricsStore
    private let capacity = MetricsStore.historyLength

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            cpuSection
            Divider()
            memorySection
            Divider()
            networkSection
            Divider()
            diskSection
            Divider()
            processSection
            Divider()
            intervalSection
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 300)
    }

    // MARK: Sections

    private var cpuSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            header("CPU", value: MetricsStore.percent(store.cpuTotal))
            SparklineView(values: store.cpuHistory.values, capacity: capacity, color: .blue)
            if !store.cpuCores.isEmpty {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(Array(store.cpuCores.enumerated()), id: \.offset) { _, usage in
                        CoreBar(usage: usage)
                    }
                }
                .frame(height: 22)
                .help("Per-core usage")
            }
        }
    }

    private var memorySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            header("Memory", value: store.memory.map { "\(bytes($0.used)) of \(bytes($0.total))" } ?? "–")
            SparklineView(values: store.memHistory.values, capacity: capacity, color: .purple)
            if let mem = store.memory {
                HStack {
                    detail("App", bytes(mem.app))
                    detail("Wired", bytes(mem.wired))
                    detail("Compressed", bytes(mem.compressed))
                }
            }
            HStack(spacing: 6) {
                Text("Pressure").foregroundStyle(.secondary)
                StatusDot(color: pressureColor)
                Text(store.pressure.label)
            }
            .font(.caption)
        }
    }

    private var networkSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Network").font(.headline)
                Spacer()
                Label(rate(store.downRate), systemImage: "arrow.down").foregroundStyle(.green)
                Label(rate(store.upRate), systemImage: "arrow.up").foregroundStyle(.orange)
            }
            .font(.callout.monospacedDigit())
            let peak = max(store.downHistory.values.max() ?? 0, store.upHistory.values.max() ?? 0, 1024)
            ZStack {
                SparklineView(values: store.downHistory.values, capacity: capacity, color: .green, maxValue: peak)
                SparklineView(values: store.upHistory.values, capacity: capacity, color: .orange, maxValue: peak)
            }
        }
    }

    private var diskSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            header("Disk", value: store.disk.map { "\(bytes(UInt64($0.available))) free" } ?? "–")
            if let disk = store.disk {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(.teal).frame(width: geo.size.width * disk.usedFraction)
                    }
                }
                .frame(height: 6)
            }
        }
    }

    private var processSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Top Processes").font(.headline)
                Spacer()
                // Pure-SwiftUI toggle (not a segmented Picker) so it also renders in --snapshot.
                HStack(spacing: 2) {
                    ForEach(MetricsStore.ProcessSort.allCases) { sort in
                        let selected = store.processSort == sort
                        Text(sort.rawValue)
                            .font(.caption.weight(selected ? .semibold : .regular))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(selected ? AnyShapeStyle(.background) : AnyShapeStyle(.clear), in: Capsule())
                            .contentShape(Capsule())
                            .onTapGesture { store.processSort = sort }
                    }
                }
                .padding(2)
                .background(.quaternary, in: Capsule())
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Sort by")
            }
            ForEach(store.topProcesses) { process in
                ProcessRow(process: process, value: store.processSort == .cpu
                    ? String(format: "%.1f%%", process.cpu * 100)
                    : bytes(process.memory))
            }
            // Avoid .help here: tooltips dim the whole view in --snapshot renders.
            Text("Your processes only. System processes need admin rights to read.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private var intervalSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            header("Update Every", value: "\(Int(store.interval)) s")
            // No `step:` — on macOS that draws a tick mark per step. The store rounds
            // to whole seconds instead, so the slider still snaps.
            Slider(value: Binding(get: { store.interval }, set: { store.interval = $0 }),
                   in: MetricsStore.intervalRange) {
                Text("Update interval")
            } minimumValueLabel: {
                Text("1s").font(.caption)
            } maximumValueLabel: {
                Text("60s").font(.caption)
            }
            .labelsHidden()
            Text("Charts show the last \(chartSpan)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private var chartSpan: String {
        Duration.seconds(store.interval * Double(capacity))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    }

    private var footer: some View {
        HStack {
            StatusDot(color: thermalColor)
            Text("Thermal: \(thermalLabel)").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }

    // MARK: Helpers

    private func header(_ title: String, value: String) -> some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Text(value).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
        }
    }

    private func detail(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).foregroundStyle(.secondary)
            Text(value).monospacedDigit()
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bytes(_ value: UInt64) -> String {
        Int64(value).formatted(.byteCount(style: .memory, spellsOutZero: false))
    }

    private func rate(_ bytesPerSecond: Double) -> String {
        Int64(bytesPerSecond).formatted(.byteCount(style: .decimal, spellsOutZero: false)) + "/s"
    }

    private var pressureColor: Color {
        switch store.pressure {
        case .normal: .green
        case .warning: .yellow
        case .critical: .red
        }
    }

    private var thermalLabel: String {
        switch store.thermal {
        case .nominal: "Nominal"
        case .fair: "Fair"
        case .serious: "Serious"
        case .critical: "Critical"
        @unknown default: "Unknown"
        }
    }

    private var thermalColor: Color {
        switch store.thermal {
        case .nominal: .green
        case .fair: .yellow
        case .serious: .orange
        default: .red
        }
    }
}

private struct CoreBar: View {
    var usage: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 2).fill(.quaternary)
                RoundedRectangle(cornerRadius: 2)
                    .fill(.blue)
                    .frame(height: max(1, geo.size.height * min(usage, 1)))
            }
        }
    }
}

private struct ProcessRow: View {
    var process: ProcessSample
    var value: String

    var body: some View {
        HStack(spacing: 6) {
            if let icon = NSRunningApplication(processIdentifier: process.pid)?.icon {
                Image(nsImage: icon).resizable().frame(width: 16, height: 16)
            } else {
                Image(systemName: "gearshape").frame(width: 16, height: 16).foregroundStyle(.secondary)
            }
            Text(process.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Text(value).monospacedDigit().foregroundStyle(.secondary)
        }
        .font(.callout)
    }
}

private struct StatusDot: View {
    var color: Color
    var body: some View { Circle().fill(color).frame(width: 7, height: 7) }
}
