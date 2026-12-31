import Foundation

/// Turns degrees of a gesture into steps of the volume.
struct VolumeStepper {
    var percentPerTurn: Int
    /// The part of a step not yet made; its sign is the direction of the turn.
    private var carried = 0.0

    init(percentPerTurn: Int) {
        self.percentPerTurn = percentPerTurn
    }

    /// Positive steps raise the volume.
    mutating func steps(forTurn degrees: Double) -> Int {
        if degrees * carried < 0 {
            carried = 0
        }
        carried += degrees / 360 * Double(percentPerTurn) / 100 * Double(SystemVolume.stepsInFullRange)

        // The nudge keeps a sum such as 0.9999999999 from losing its step.
        let whole = (carried + (carried < 0 ? -1e-9 : 1e-9)).rounded(.towardZero)
        carried -= whole
        return Int(whole)
    }

    mutating func reset() {
        carried = 0
    }
}
