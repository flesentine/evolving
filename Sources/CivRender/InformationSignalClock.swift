/// Matches the Metal traffic signal material. Time is animation seconds.
/// Compute departures analytically so scrubbing needs no frame history.
struct InformationSignalClock {
    let phase: Float
    let bias: Float

    var frequency: Float { 0.45 + bias * 0.15 }
    private var greenSpan: Float { 0.36 + bias * 0.18 }
    private var greenStart: Float { (1 - greenSpan - 0.06) + 0.06 }

    func isGreen(at time: Float) -> Bool {
        let cycle = time * frequency + phase
        return cycle - cycle.rounded(.down) >= greenStart
    }

    /// Earliest departure for a vehicle waiting at the stop line.
    func departure(after arrival: Float) -> Float {
        if isGreen(at: arrival) { return arrival }
        let cycle = (arrival * frequency + phase).rounded(.down)
        let start = (cycle + greenStart - phase) / frequency
        // Round into the green interval when the inverse transform loses precision.
        var candidate = max(start, arrival)
        for _ in 0..<8 {
            if isGreen(at: candidate) { break }
            candidate = candidate.nextUp
        }
        return candidate
    }
}
