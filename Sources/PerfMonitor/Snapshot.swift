import AppKit
import SwiftUI

/// Debug mode: `PerfMonitor --snapshot out.png` samples for a few seconds, prints the
/// readings, renders the panel to a PNG and exits. Useful for checking layout and numbers
/// without clicking the menu bar.
@MainActor
enum Snapshot {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let flag = args.firstIndex(of: "--snapshot") else { return }
        let path = args.indices.contains(flag + 1) ? args[flag + 1] : "snapshot.png"

        let store = MetricsStore()
        for _ in 0..<3 {
            Thread.sleep(forTimeInterval: 1)
            store.sample()
        }

        if let mem = store.memory {
            print("cpu=\(MetricsStore.percent(store.cpuTotal)) cores=\(store.cpuCores.count)")
            print("mem used=\(mem.used) app=\(mem.app) wired=\(mem.wired) compressed=\(mem.compressed) total=\(mem.total) pressure=\(store.pressure.label)")
        }
        print("net down=\(Int(store.downRate))B/s up=\(Int(store.upRate))B/s")
        if let disk = store.disk { print("disk available=\(disk.available) total=\(disk.total)") }
        print("thermal=\(store.thermal.rawValue)")

        let clock = ContinuousClock()
        let cost = clock.measure { _ = store.processReader.sample() }
        print("processes readable=\(store.processReader.lastReadable)/\(store.processReader.lastTotal) sample took \(cost)")
        for p in store.topByCPU { print("  cpu  \(p.pid) \(p.name) \(String(format: "%.1f%%", p.cpu * 100))") }
        for p in store.topByMemory { print("  mem  \(p.pid) \(p.name) \(p.memory / 1_048_576) MB") }

        let renderer = ImageRenderer(content: PanelView(store: store).background(Color(nsColor: .windowBackgroundColor)))
        renderer.scale = 2
        if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
            print("wrote \(path)")
        }
        exit(0)
    }
}
