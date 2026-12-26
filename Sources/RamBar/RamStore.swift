import Foundation

/// Observable state shared by the menu-bar view and the popover.
/// Sampling happens on a background utility queue; publications happen on main.
final class RamStore: ObservableObject {

    @Published var snapshot = MemorySnapshot()
    @Published var history: [Double] = []   // rolling used-fraction samples (0...1)
    @Published var processes: [ProcessRow] = []

    /// True once a sample has succeeded; false while we're waiting for the first
    /// valid reading (the zeroed initial snapshot must never be shown as truth).
    @Published private(set) var hasValidSample = false

    /// Set when the most recent sample attempt failed. The last good snapshot is
    /// kept on screen (never overwritten with zeros), but the UI flags staleness.
    @Published private(set) var lastSampleFailed = false

    /// Invoked on the main thread after every sample. Used to paint the menu-bar item.
    var onSample: ((MemorySnapshot) -> Void)?

    private let memorySampler = MemorySampler()
    private let processSampler = ProcessSampler()
    private let queue = DispatchQueue(label: "rambar.sampler", qos: .utility)
    private var timer: Timer?
    private var tickCount = 0
    private let maxHistory = 150 // 150 samples × 2 s ≈ 5 minutes of trend

    func start() {
        sampleOnce()
        let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.sampleOnce()
        }
        RunLoop.main.add(timer, forMode: .common) // keep ticking while menus/popovers are open
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func sampleOnce() {
        tickCount += 1
        let shouldSampleProcesses = tickCount == 1 || tickCount % 3 == 0 // ps every ~6 s

        // Hoist samplers into locals so the closure captures only what it needs
        // (no implicit strong `self` capture across queue hops).
        let memorySampler = self.memorySampler
        let processSampler = self.processSampler

        queue.async {
            // A nil snapshot means the read failed — do NOT publish it. The
            // previously published (valid) snapshot simply stays, flagged stale.
            guard let snapshot = memorySampler.sample() else {
                DispatchQueue.main.async { self.lastSampleFailed = true }
                return
            }
            let processes = shouldSampleProcesses ? processSampler.sample(top: 8) : nil

            // Transient capture of `self` is fine here: the block runs once and
            // releases immediately; no retain cycle is possible.
            DispatchQueue.main.async {
                self.snapshot = snapshot
                self.hasValidSample = true
                self.lastSampleFailed = false
                if let processes { self.processes = processes }

                self.history.append(snapshot.usedFraction)
                if self.history.count > self.maxHistory {
                    self.history.removeFirst(self.history.count - self.maxHistory)
                }
                self.onSample?(snapshot)
            }
        }
    }
}
