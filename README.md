# PerfMonitor

A small macOS menu bar performance monitor written in SwiftUI.

The menu bar shows `CPU x%  MEM y%`; clicking it opens a panel with:

- CPU: total usage, a 60-sample sparkline and per-core bars
- Memory: used of total, app / wired / compressed breakdown, memory pressure
- Network: download and upload rate with a combined sparkline
- Disk: free space on the startup volume
- Top processes: the five busiest processes by CPU or memory (your own processes only; system processes need root to read)
- Update interval: a 1–60 second slider, remembered across launches
- Thermal state

All readings come from public system APIs (Mach host statistics, `getifaddrs`, libproc, `URLResourceValues`), so no special permissions are needed.

## Requirements

- macOS 14 or later
- Swift 6 toolchain. The Xcode Command Line Tools are enough; full Xcode is not required.

## Build and run

```bash
./scripts/bundle.sh          # builds release and wraps it in build/PerfMonitor.app
open build/PerfMonitor.app
```

The app runs only in the menu bar (no Dock icon). Quit it from the panel's Quit button.

For quick iteration you can also use `swift run`.

## Tests

```bash
./scripts/test.sh
```

With only the Command Line Tools installed, SwiftPM doesn't pass the Swift Testing macro plugin to the test target, so the script passes its path explicitly.

## Debug snapshot

```bash
.build/debug/PerfMonitor --snapshot panel.png
```

Samples for a few seconds, prints the raw readings and renders the panel to a PNG. Native AppKit controls (the slider and the Quit button) can't be drawn offscreen, so they appear as placeholders in the image.

## Layout

```
Sources/PerfMonitor/
  PerfMonitorApp.swift   menu bar app entry point
  Sampler.swift          MetricsStore: polling loop, interval, history
  Snapshot.swift         --snapshot debug mode
  Metrics/               CPU, memory, network, disk and process readers
  Views/                 panel and sparkline views
scripts/                 bundle.sh, test.sh
Tests/                   Swift Testing tests
```
