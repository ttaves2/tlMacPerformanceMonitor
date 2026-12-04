// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PerfMonitor",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "PerfMonitor", path: "Sources/PerfMonitor"),
        .testTarget(name: "PerfMonitorTests", dependencies: ["PerfMonitor"], path: "Tests/PerfMonitorTests"),
    ]
)
