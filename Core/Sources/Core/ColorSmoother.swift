import Foundation

/// Fades between colours over a fixed duration. Time is passed in explicitly
/// (seconds, any monotonic clock) so it is deterministic and testable.
public struct ColorSmoother: Sendable {
    public let duration: TimeInterval
    private var from: RGB
    private var to: RGB
    private var start: TimeInterval

    public init(initial: RGB = .black, duration: TimeInterval = 1.0) {
        self.duration = max(0, duration)
        self.from = initial
        self.to = initial
        self.start = 0
    }

    public var target: RGB { to }

    /// Starts a new fade from wherever the colour is *now* (so retargeting
    /// mid-fade never jumps).
    public mutating func setTarget(_ color: RGB, at time: TimeInterval) {
        guard color != to else { return }
        from = self.color(at: time)
        to = color
        start = time
    }

    public func color(at time: TimeInterval) -> RGB {
        guard duration > 0 else { return to }
        let t = (time - start) / duration
        if t >= 1 { return to }
        if t <= 0 { return from }
        let eased = t * t * (3 - 2 * t) // smoothstep
        return from.mixed(with: to, t: eased)
    }

    public func isSettled(at time: TimeInterval) -> Bool {
        duration == 0 || time - start >= duration
    }
}
