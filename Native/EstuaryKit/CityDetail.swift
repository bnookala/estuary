/// Controls city detail within a renderer's existing visibility and streaming limits.
/// Distances are in metres from the camera, including the vertical separation.
public struct EstuaryCityDetail: Sendable, Equatable {
    enum Mode: Sendable, Equatable {
        case automatic, full, adaptive(Float, Float)
    }
    let mode: Mode
    private init(_ mode: Mode) { self.mode = mode }

    /// Preserve the renderer's original projected-size and distance budgets.
    public static let automatic = Self(.automatic)

    /// Keep all available city detail within the visible city region. The detailed
    /// renderer draws even small fixtures. Flight uses its finest aerial map and
    /// skyline shapes. Neither renderer changes terrain, visibility or haze.
    public static let full = Self(.full)

    public enum ConfigurationError: Error, Equatable {
        case invalidDistanceRange
    }

    /// Keep maximum detail through the inner distance and taper to the city
    /// backdrop by the outer distance. The detailed renderer drops the finest
    /// fixture tiers first, then blends mapped buildings into coverage. Flight
    /// blends individual lot markings into its filtered neighbourhood map.
    /// The range must be finite, nonnegative and strictly increasing.
    public static func adaptive(fullThrough: Float, fadeBy: Float) throws -> Self {
        guard fullThrough.isFinite, fadeBy.isFinite, fullThrough >= 0, fadeBy > fullThrough else {
            throw ConfigurationError.invalidDistanceRange
        }
        return Self(.adaptive(fullThrough,fadeBy))
    }

    /// Both shaders use the same mode codes. A negative end means full
    /// detail, zero selects the original budget, positive selects a ramp.
    var distances: SIMD2<Float> {
        switch mode {
        case .automatic: return .zero
        case .full: return SIMD2(0,-1)
        case let .adaptive(start,end): return SIMD2(start,end)
        }
    }

    // Same conservative elevation envelope used for the flight frustum.
    // Leave exact slant and the transition to the shaders.
    static let elevationLimit: Float = 3500
    static func horizontalReach(slant: Float, altitude: Float) -> Float {
        let drop = max(0,altitude-elevationLimit)
        guard slant > drop else { return 0 }
        let ratio = drop/slant
        return slant * (1-ratio*ratio).squareRoot()
    }

    func lotRadius(altitude: Float, automaticLots: Bool) -> Double {
        switch mode {
        case .automatic: return automaticLots ? 15400 : 0
        case .full: return 15400
        case .adaptive(_,let end):
            return min(15400,Double(Self.horizontalReach(slant:end,altitude:altitude)))
        }
    }

    /// Optional detail comes in three additive mesh tiers. Reserve the last
    /// quarter of the distance interval for the base geometry to map handoff.
    func band(level: Int) -> SIMD2<Float> {
        guard case let .adaptive(start,end) = mode else { return distances }
        let step = (end-start)*0.25
        let lo = start+Float(3-level)*step
        let hi = level == 0 ? end : start+Float(4-level)*step
        // A very narrow Float interval may not contain four distinct steps.
        return lo < hi ? SIMD2(lo,hi) : SIMD2(start,end)
    }
}
