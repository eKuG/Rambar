import AppKit

// MARK: - Probe mode (verifies sampled numbers without the GUI):
//   RamBar --probe
if CommandLine.arguments.contains("--probe") {
    guard let snapshot = MemorySampler().sample() else {
        print("== RamBar probe == sample FAILED (vm_stat unreadable?)")
        exit(1)
    }
    let processes = ProcessSampler().sample(top: 10)

    func gb(_ bytes: UInt64) -> String {
        String(format: "%.2f GB", Double(bytes) / 1_073_741_824.0)
    }

    print("== RamBar probe ==")
    print("total:       \(gb(snapshot.totalBytes))")
    print("used:        \(gb(snapshot.usedBytes)) (\(String(format: "%.1f", snapshot.usedFraction * 100))%)")
    print("appMemory:   \(gb(snapshot.appMemoryBytes))")
    print("wired:       \(gb(snapshot.wiredBytes))")
    print("compressed:  \(gb(snapshot.compressedBytes))")
    print("cachedFiles: \(gb(snapshot.cachedFileBytes))")
    print("free:        \(gb(snapshot.freeBytes))")
    print("inactive:    \(gb(snapshot.inactiveBytes))")
    print("available:   \(gb(snapshot.availableBytes)) (conservative: free + speculative)")
    print("anonymous:   \(gb(snapshot.anonymousBytes))")
    print("purgeable:   \(gb(snapshot.purgeableBytes))")
    let swapNote = snapshot.swapValid ? "" : "  (STALE — last known value)"
    print("swap:        \(gb(snapshot.swapUsedBytes)) / \(gb(snapshot.swapTotalBytes))\(swapNote)")
    let pressureNote = snapshot.pressureValid ? "" : "  (STALE — last known value)"
    print("pressure:    \(snapshot.pressureLevel)  (1=normal 2=warn 4=critical)\(pressureNote)")
    print("top processes:")
    for p in processes {
        // NOTE: no %-s format strings with Swift Strings — interpolate instead.
        print("  pid \(p.pid)  \(gb(p.rssBytes))  \(p.name)")
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu-bar only, no Dock icon
app.run()
