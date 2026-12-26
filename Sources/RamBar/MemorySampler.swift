import Foundation

/// One point-in-time view of system memory, derived from `vm_stat` + sysctl.
struct MemorySnapshot {
    var totalBytes: UInt64 = 0
    var freeBytes: UInt64 = 0
    var activeBytes: UInt64 = 0
    var inactiveBytes: UInt64 = 0
    var speculativeBytes: UInt64 = 0
    var wiredBytes: UInt64 = 0
    var compressedBytes: UInt64 = 0           // "Pages occupied by compressor"
    var storedInCompressorBytes: UInt64 = 0   // "Pages stored in compressor" (pre-compression size)
    var cachedFileBytes: UInt64 = 0           // "File-backed pages" (~Cached Files in Activity Monitor)
    var anonymousBytes: UInt64 = 0            // "Anonymous pages"
    var purgeableBytes: UInt64 = 0
    var swapTotalBytes: UInt64 = 0
    var swapUsedBytes: UInt64 = 0
    var pressureLevel: Int32 = 1              // 1 = normal, 2 = warn, 4 = critical
    var timestamp = Date()

    /// A metric read can fail (e.g. sysctl denied) while the sample as a whole is
    /// still valid. Failed metrics carry the *last known good value* and are marked
    /// so the UI can show them as stale instead of pretending they're fresh.
    var swapValid = false
    var pressureValid = false

    /// Activity-Monitor-style residual: total minus everything already accounted for.
    var appMemoryBytes: UInt64 {
        let usedSoFar = totalBytes > freeBytes + cachedFileBytes
            ? totalBytes - freeBytes - cachedFileBytes
            : 0
        if usedSoFar > wiredBytes + compressedBytes {
            return usedSoFar - wiredBytes - compressedBytes
        }
        return 0
    }

    /// "Memory Used" in the Activity Monitor sense: app + wired + compressed.
    var usedBytes: UInt64 { appMemoryBytes + wiredBytes + compressedBytes }

    /// Conservative estimate of what can be reclaimed *without* compression or swap.
    /// Deliberately excludes inactive pages: vm_stat cannot split them into clean
    /// (reclaimable) and dirty (would need compression/swap), so promising them
    /// overstates reality. Free + speculative are both guaranteed-safe buckets.
    var availableBytes: UInt64 { freeBytes + speculativeBytes }

    var usedFraction: Double {
        totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) : 0
    }
}

/// Samples memory stats. `vm_stat` gives us exactly the page categories Activity
/// Monitor displays; sysctl gives total RAM, swap usage and kernel pressure level.
/// Stateless apart from the page size → safe to call from a background queue.
final class MemorySampler {

    private var pageSize: UInt64 = 16384

    /// Last successful readings for the secondary metrics, used as fallbacks.
    private var lastSwap: (total: UInt64, used: UInt64)?
    private var lastPressure: Int32?

    init() {
        let detected = UInt64(getpagesize())
        if detected > 0 { pageSize = detected }
    }

    /// Returns nil when the core reading (vm_stat + hw.memsize) fails, so callers
    /// can keep the last valid snapshot instead of publishing an all-zeros one
    /// (which would masquerade as "100% used"). Swap/pressure failures do NOT
    /// fail the sample — they fall back to the last good values, flagged stale.
    func sample() -> MemorySnapshot? {
        guard var snapshot = parseVMStat() else { return nil }
        guard let total = totalPhysicalMemory(), total > 0 else { return nil }
        snapshot.totalBytes = total

        if let (swapTotal, swapUsed) = readSwapUsage() {
            snapshot.swapTotalBytes = swapTotal
            snapshot.swapUsedBytes = swapUsed
            snapshot.swapValid = true
            lastSwap = (swapTotal, swapUsed)
        } else if let last = lastSwap {
            snapshot.swapTotalBytes = last.total
            snapshot.swapUsedBytes = last.used
        }

        if let level = memoryPressureLevel() {
            snapshot.pressureLevel = level
            snapshot.pressureValid = true
            lastPressure = level
        } else if let last = lastPressure {
            snapshot.pressureLevel = last
        }

        snapshot.timestamp = Date()
        return snapshot
    }

    // MARK: - vm_stat parsing

    /// Nil if vm_stat could not run or yielded no recognizable page counters.
    private func parseVMStat() -> MemorySnapshot? {
        var snapshot = MemorySnapshot()
        guard let output = runCapturingOutput("/usr/bin/vm_stat") else { return nil }
        var sawPageCounters = false

        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(rawLine)

            // Header carries the authoritative page size: "(page size of 16384 bytes)"
            if line.contains("page size of"),
               let range = line.range(of: #"page size of (\d+)"#, options: .regularExpression) {
                let digits = String(line[range].filter(\.isNumber))
                if let detected = UInt64(digits), detected > 0 { pageSize = detected }
                continue
            }

            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[line.startIndex..<colon])
                .trimmingCharacters(in: .whitespaces)
            let valueText = line[line.index(after: colon)...]
                .trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: ".", with: "")
            guard let pages = UInt64(valueText) else { continue }

            switch key {
            case "Pages free":                   snapshot.freeBytes = pages * pageSize; sawPageCounters = true
            case "Pages active":                 snapshot.activeBytes = pages * pageSize; sawPageCounters = true
            case "Pages inactive":               snapshot.inactiveBytes = pages * pageSize; sawPageCounters = true
            case "Pages speculative":            snapshot.speculativeBytes = pages * pageSize; sawPageCounters = true
            case "Pages wired down":             snapshot.wiredBytes = pages * pageSize; sawPageCounters = true
            case "Pages purgeable":              snapshot.purgeableBytes = pages * pageSize; sawPageCounters = true
            case "File-backed pages":            snapshot.cachedFileBytes = pages * pageSize; sawPageCounters = true
            case "Anonymous pages":              snapshot.anonymousBytes = pages * pageSize; sawPageCounters = true
            case "Pages stored in compressor":   snapshot.storedInCompressorBytes = pages * pageSize; sawPageCounters = true
            case "Pages occupied by compressor": snapshot.compressedBytes = pages * pageSize; sawPageCounters = true
            default: break
            }
        }
        // Ran but recognized nothing → treat as a failed read, not as zeroed memory.
        return sawPageCounters ? snapshot : nil
    }

    // MARK: - sysctl helpers

    private func totalPhysicalMemory() -> UInt64? {
        var bytes: UInt64 = 0
        var size = MemoryLayout<UInt64>.stride
        if sysctlbyname("hw.memsize", &bytes, &size, nil, 0) == 0 { return bytes }
        return nil
    }

    private func readSwapUsage() -> (total: UInt64, used: UInt64)? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.stride
        if sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 {
            return (usage.xsu_total, usage.xsu_used)
        }
        return nil
    }

    private func memoryPressureLevel() -> Int32? {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.stride
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
            return level
        }
        return nil
    }
}
