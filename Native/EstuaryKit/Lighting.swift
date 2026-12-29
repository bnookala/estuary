import simd

/// Per-frame lighting in Estuary's east, up, south coordinate system.
/// RGB values are multipliers in the renderer's working colour space. The
/// direction points from the surface toward the sun (or moon at night).
/// Set on the render thread between frames. No streamed content is invalidated.
public struct EstuaryLighting: Equatable, Sendable {
    public var direction: SIMD3<Float>
    public var direct, ambient, horizon, zenith: SIMD3<Float>
    /// Independent emission strengths. Zero is off, one is nominal intensity.
    public var windows, streetlights, vehicles, signals, buildings, airfields, brakeLights: Float

    public init(direction: SIMD3<Float> = SIMD3(0.5683,0.6820,-0.4603),
                direct: SIMD3<Float> = SIMD3(0.86,0.801,0.689),
                ambient: SIMD3<Float> = SIMD3(0.465,0.535,0.649),
                horizon: SIMD3<Float> = SIMD3(0.853,0.902,0.956),
                zenith: SIMD3<Float> = SIMD3(0.224,0.478,0.721),
                windows: Float = 0, streetlights: Float = 0, vehicles: Float = 0,
                signals: Float = 1, buildings: Float = 0, airfields: Float = 0,
                brakeLights: Float = 1) {
        self.direction = direction
        self.direct = direct
        self.ambient = ambient
        self.horizon = horizon
        self.zenith = zenith
        self.windows = windows
        self.streetlights = streetlights
        self.vehicles = vehicles
        self.signals = signals
        self.buildings = buildings
        self.airfields = airfields
        self.brakeLights = brakeLights
    }

    public static let daylight = Self()
    public static let dusk = Self(direction:SIMD3(0.94,0.105,-0.32),
        direct:SIMD3(0.98,0.55,0.29), ambient:SIMD3(0.462,0.381,0.388),
        horizon:SIMD3(0.975,0.666,0.486), zenith:SIMD3(0.176,0.267,0.498),
        windows:0.45,streetlights:0.56,vehicles:0.85,buildings:0.42,airfields:0.75)
    public static let night = Self(direction:SIMD3(-0.35,0.63,-0.69),
        direct:SIMD3(0.045,0.066,0.105), ambient:SIMD3(0.081,0.108,0.167),
        horizon:SIMD3(0.087,0.121,0.198), zenith:SIMD3(0.009,0.018,0.055),
        windows:1,streetlights:1,vehicles:1,buildings:1,airfields:1)

    /// Interpolate presets, including light channels. Hosts with an ephemeris
    /// can override direction on the result to follow their own clock.
    public func blended(with other: Self, fraction: Float) -> Self {
        let t = fraction.isFinite ? min(1,max(0,fraction)) : 0
        if t == 0 { return self }
        if t == 1 { return other }
        func mix(_ a: SIMD3<Float>,_ b: SIMD3<Float>) -> SIMD3<Float> { a+(b-a)*t }
        func gain(_ a:Float,_ b:Float) -> Float { a+(b-a)*t }
        return Self(direction:mix(direction,other.direction), direct:mix(direct,other.direct),
                    ambient:mix(ambient,other.ambient),horizon:mix(horizon,other.horizon),
                    zenith:mix(zenith,other.zenith), windows:gain(windows,other.windows),
                    streetlights:gain(streetlights,other.streetlights),vehicles:gain(vehicles,other.vehicles),
                    signals:gain(signals,other.signals),buildings:gain(buildings,other.buildings),
                    airfields:gain(airfields,other.airfields),brakeLights:gain(brakeLights,other.brakeLights))
    }

    // Same aligned layout in both Metal pipelines. Guard against a host
    // supplying non-finite data, a zero vector or a light below the horizon.
    struct Uniforms {
        var direction, direct, ambient, horizon, zenith, emit, accent: SIMD4<Float>
    }

    var uniforms: Uniforms {
        let length = simd_length(direction)
        let axis = length.isFinite && length > 0.00001 ? direction/length : simd_normalize(Self.daylight.direction)
        func bounded(_ x:Float) -> Float { x.isFinite ? max(0,min(8,x)) : 0 }
        func color(_ v:SIMD3<Float>) -> SIMD4<Float> { SIMD4(bounded(v.x),bounded(v.y),bounded(v.z),0) }
        let light = color(direct)*min(1,max(0,axis.y*25))
        return Uniforms(direction:SIMD4(axis,0),direct:light,ambient:color(ambient),
                        horizon:color(horizon),zenith:color(zenith),
                        emit:SIMD4(bounded(windows),bounded(streetlights),bounded(vehicles),bounded(signals)),
                        accent:SIMD4(bounded(buildings),bounded(airfields),0,bounded(brakeLights)))
    }
}
