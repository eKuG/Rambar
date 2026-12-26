import SwiftUI
import AppKit

struct PopoverView: View {
    @ObservedObject var store: RamStore

    var body: some View {
        let snap = store.snapshot
        VStack(alignment: .leading, spacing: 12) {
            if !store.hasValidSample {
                // Never show the zeroed initial snapshot as if it were real data.
                Text(store.lastSampleFailed
                     ? "⚠️  Cannot read memory statistics."
                     : "Reading memory statistics…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 24)
            } else {
                if store.lastSampleFailed {
                    Text("⚠️  Sampling failed — showing last good reading.")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.orange)
                }
                header(snap)
                stackedBar(snap)
                legendRows(snap)
                usageTrendSection
                Divider()
                topProcessesSection
            }
            footer
        }
        .padding(14)
        .frame(width: 320)
    }

    // MARK: - Header

    private func header(_ snap: MemorySnapshot) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 1) {
                Text("MEMORY USED")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text("\(formatBytes(snap.usedBytes)) of \(formatBytes(snap.totalBytes))")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("\(Int((snap.usedFraction * 100).rounded()))% used • \(formatBytes(snap.availableBytes)) available")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            pressureChip(snap.pressureLevel)
        }
    }

    private func pressureChip(_ level: Int32) -> some View {
        let color = pressureColor(level)
        var label: String = {
            switch level {
            case 4: return "Critical"
            case 2, 3: return "Elevated"
            default: return "Normal"
            }
        }()
        if !store.snapshot.pressureValid { label += " (stale)" }
        return HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).font(.system(size: 11, weight: .medium))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.15)))
    }

    // MARK: - Stacked bar (Activity Monitor style)

    private struct Segment: Identifiable {
        let name: String
        let color: Color
        let bytes: UInt64
        var fraction: Double
        var id: String { name }
    }

    private func segments(_ snap: MemorySnapshot) -> [Segment] {
        let total = max(1, snap.totalBytes)
        func segment(_ name: String, _ color: Color, _ bytes: UInt64) -> Segment {
            Segment(name: name, color: color, bytes: bytes, fraction: Double(bytes) / Double(total))
        }
        return [
            segment("App Memory", .green, snap.appMemoryBytes),
            segment("Wired", .indigo, snap.wiredBytes),
            segment("Compressed", .orange, snap.compressedBytes),
            segment("Cached Files", .blue, snap.cachedFileBytes),
            segment("Free", Color.secondary.opacity(0.35), snap.freeBytes),
        ]
    }

    private func stackedBar(_ snap: MemorySnapshot) -> some View {
        GeometryReader { geo in
            HStack(spacing: 1.5) {
                ForEach(segments(snap)) { seg in
                    if seg.fraction > 0.002 {
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(seg.color)
                            .frame(width: max(3, geo.size.width * seg.fraction))
                    }
                }
            }
        }
        .frame(height: 10)
    }

    // MARK: - Legend / detailed rows

    private func legendRows(_ snap: MemorySnapshot) -> some View {
        var rows: [(String, Color, String)] = [
            ("App Memory", .green, formatBytes(snap.appMemoryBytes)),
            ("Wired", .indigo, formatBytes(snap.wiredBytes)),
            ("Compressed", .orange, formatBytes(snap.compressedBytes)),
            ("Cached Files", .blue, formatBytes(snap.cachedFileBytes)),
            ("Free", Color.secondary, formatBytes(snap.freeBytes)),
            ("Available (conservative)", Color.secondary, formatBytes(snap.availableBytes)),
            ("Swap used", .purple,
             snap.swapValid ? formatBytes(snap.swapUsedBytes)
                            : formatBytes(snap.swapUsedBytes) + " (stale)"),
        ]
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(rows.indices, id: \.self) { index in
                HStack(spacing: 6) {
                    Circle().fill(rows[index].1).frame(width: 6, height: 6)
                    Text(rows[index].0).font(.system(size: 11))
                    Spacer()
                    Text(rows[index].2)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Trend sparkline

    private var usageTrendSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("USAGE TREND (LAST 5 MIN)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            Sparkline(data: store.history, color: pressureColor(store.snapshot.pressureLevel))
                .frame(height: 46)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
        }
    }

    // MARK: - Top processes

    private var topProcessesSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("TOP MEMORY")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            if store.processes.isEmpty {
                Text("Collecting process data…")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.processes.prefix(6)) { proc in
                    HStack(spacing: 8) {
                        Text(proc.name)
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(formatBytes(proc.rssBytes))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Open Activity Monitor") {
                let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
            }
            .controlSize(.small)
            Spacer()
            Text("every 2 s")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            Button(action: { NSApp.terminate(nil) }) {
                Label("Quit", systemImage: "power")
                    .font(.system(size: 11))
            }
            .controlSize(.small)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Sparkline

struct Sparkline: View {
    let data: [Double] // fractions in 0...1
    var color: Color = .green

    var body: some View {
        Canvas { context, size in
            guard data.count > 1 else { return }

            let lo = max(0, (data.min() ?? 0) - 0.03)
            let hi = min(1, (data.max() ?? 1) + 0.03)
            let span = max(0.001, hi - lo)

            func point(_ index: Int) -> CGPoint {
                let x = size.width * CGFloat(index) / CGFloat(data.count - 1)
                let v = CGFloat((data[index] - lo) / span)
                return CGPoint(x: x, y: size.height - v * (size.height - 4) - 2)
            }

            var line = Path()
            for index in data.indices {
                let p = point(index)
                if index == 0 { line.move(to: p) } else { line.addLine(to: p) }
            }

            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()

            context.fill(fill, with: .color(color.opacity(0.15)))
            context.stroke(line, with: .color(color), lineWidth: 1.5)
        }
    }
}

func pressureColor(_ level: Int32) -> Color {
    switch level {
    case 4: return .red
    case 2, 3: return .yellow
    default: return .green
    }
}
