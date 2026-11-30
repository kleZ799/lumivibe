import Foundation
import Combine
import Core

/// Extraction → 1 s fade → encode → WriteGate (≤10/s, changes only) → controller.
@MainActor
final class LightPipeline: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var lastColor: RGB?
    @Published private(set) var lastPacket: Data?
    @Published private(set) var totalWrites = 0
    @Published private(set) var writesLastSecond = 0
    @Published private(set) var controller: LightController

    private var smoother = ColorSmoother(initial: .black, duration: 1.0)
    private var gate: WriteGate
    private var tickTask: Task<Void, Never>?
    private var recentWriteTimes: [TimeInterval] = []
    private var wasReady = false
    private var cancellable: AnyCancellable?

    init(controller: LightController, poller: NowPlayingPoller) {
        self.controller = controller
        self.gate = WriteGate(maxWritesPerSecond: controller.profile.maxWritesPerSecond)
        cancellable = poller.$extraction.sink { [weak self] extraction in
            guard let self, let extraction else { return }
            self.smoother.setTarget(extraction.color, at: Self.now)
        }
    }

    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Switch between mock and real lights. Stops syncing first.
    func use(_ new: LightController) {
        guard new !== controller else { return }
        stop()
        controller = new
        gate = WriteGate(maxWritesPerSecond: new.profile.maxWritesPerSecond)
        lastPacket = nil
        totalWrites = 0
    }

    func start() {
        guard tickTask == nil else { return }
        gate.reset()
        wasReady = false
        isRunning = true
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(nanoseconds: 50_000_000) // 20 Hz tick; gate caps writes at 10/s
            }
        }
    }

    func stop() {
        tickTask?.cancel()
        tickTask = nil
        isRunning = false
        writesLastSecond = 0
    }

    private func tick() {
        let t = Self.now
        recentWriteTimes.removeAll { t - $0 > 1 }
        writesLastSecond = recentWriteTimes.count
        guard controller.isReady else {
            wasReady = false
            return
        }
        if !wasReady {
            // (Re)connected: resend the current colour even if unchanged.
            wasReady = true
            gate.reset()
        }
        let color = smoother.color(at: t)
        let packet = LightCommandEncoder.encode(color, profile: controller.profile)
        guard gate.shouldSend(packet, at: t) else { return }
        guard controller.write(packet, color: color) else {
            gate.markFailed() // retry the same packet on a later tick
            return
        }
        recentWriteTimes.append(t)
        writesLastSecond = recentWriteTimes.count
        totalWrites += 1
        lastColor = color
        lastPacket = packet
    }
}
