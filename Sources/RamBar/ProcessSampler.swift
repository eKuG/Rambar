import Foundation

struct ProcessRow: Identifiable {
    let pid: Int
    let name: String
    let rssBytes: UInt64 // resident memory (uncompressed-ish, as reported by the kernel)
    var id: Int { pid }
}

/// Samples the top memory-consuming processes via `ps`.
/// Runs on the sampler's background queue; cheap enough (~few ms) to run every few seconds.
final class ProcessSampler {

    func sample(top limit: Int = 8) -> [ProcessRow] {
        guard let output = runCapturingOutput("/bin/ps", ["-axo", "pid=,rss=,comm="]) else {
            return []
        }

        var rows: [ProcessRow] = []
        rows.reserveCapacity(64)

        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: true) {
            // Format: "  1234  56789 /Applications/Foo.app/Contents/MacOS/Foo --flag"
            // rss is in KiB; the command path may contain spaces, so split at most twice.
            let parts = rawLine.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3,
                  let pid = Int(parts[0]),
                  let rssKiB = UInt64(parts[1]) else { continue }

            let name = (String(parts[2]) as NSString).lastPathComponent
            rows.append(ProcessRow(pid: pid, name: name, rssBytes: rssKiB * 1024))
        }

        rows.sort { $0.rssBytes > $1.rssBytes }
        return Array(rows.prefix(limit))
    }
}
