import Metal

/// One repeating texture sampled at different physical scales by World.metal.
/// The four channels are independent scalar fields, including alpha.
enum AirportGrain {
    private static let side = 512
    private typealias Pixel = SIMD4<UInt8>
    private typealias Point = SIMD2<Float>

    private struct Random {
        var state: UInt32
        mutating func unit() -> Float {
            state ^= state << 13
            state ^= state >> 17
            state ^= state << 5
            return Float(state >> 8) * (1 / 16_777_216)
        }
        mutating func point() -> Point { Point(unit(), unit()) * Float(side) }
    }

    /// Each octave wraps its lattice, so even the coarsest features continue across the seam.
    private static func mottling() -> [Float] {
        var random = Random(state: 0x91a4d7b3)
        var field = [Float](repeating: 0, count: side * side)
        var amplitude: Float = 1
        for octave in 0..<6 {
            let cells = 8 << octave, span = side / cells
            let weights = (0..<span).map { i -> Float in
                let t = (Float(i) + 0.5) / Float(span)
                return t * t * (3 - 2 * t)
            }
            let lattice = (0..<(cells * cells)).map { _ in (random.unit() - 0.5) * amplitude }
            for y in 0..<side {
                let row = y / span * cells, next = (row + cells) % lattice.count
                let v = weights[y % span]
                var left = lattice[row] + (lattice[next] - lattice[row]) * v
                var i = y * side
                for x in 1...cells {
                    let c = x & (cells - 1)
                    let right = lattice[row + c] + (lattice[next + c] - lattice[row + c]) * v
                    for u in weights {
                        field[i] += left + (right - left) * u
                        i += 1
                    }
                    left = right
                }
            }
            amplitude *= 0.58
        }
        return field
    }

    private static func index(_ x: Int, _ y: Int) -> Int {
        (y & (side - 1)) * side + (x & (side - 1))
    }

    /// Several blades fan out from each root. Step along the longer axis,
    /// blending the blade into two adjacent texels as it tapers towards its tip.
    private static func grass() -> [Float] {
        var random = Random(state: 0xa105db2e)
        var field = (0..<(side * side)).map { _ in (random.unit() - 0.5) * 0.32 }
        for _ in 0..<16_000 {
            let root = random.point(), heading = random.unit() * 2 * .pi
            for _ in 0..<4 {
                let angle = heading + 1.7 * (random.unit() - 0.5)
                let d = Point(cos(angle), sin(angle))
                let vertical = abs(d.y) > abs(d.x)
                let scale = max(abs(d.x), abs(d.y))
                let step = d / scale
                let origin = root + Point(random.unit() - 0.5, random.unit() - 0.5) * 4
                let length = Int((4 + random.unit() * 8) * scale)
                let shade = (random.unit() - 0.5) * 1.32
                for i in 0..<length {
                    let p = origin + step * Float(i)
                    let major = Int((vertical ? p.y : p.x).rounded())
                    let minor = vertical ? p.x : p.y
                    let j = Int(minor.rounded(.down)), t = minor - Float(j)
                    let a = vertical ? index(j, major) : index(major, j)
                    let b = vertical ? index(j + 1, major) : index(major, j + 1)
                    let opacity = 1 - 0.8 * Float(i) / Float(length)
                    field[a] += (shade - field[a]) * (1 - t) * opacity
                    field[b] += (shade - field[b]) * t * opacity
                }
            }
        }
        return field
    }

    /// A drifting heading gives a fault its general course, with shorter
    /// angular changes and an occasional finer fracture branching from it.
    private static func cracks() -> [Float] {
        var random = Random(state: 0x123cb50e)
        var field = [Float](repeating: 0, count: side * side)
        func trace(_ start: Point, _ heading: Float, _ length: Int, _ radius: Float, fork: Bool) {
            var p = start, course = heading
            for i in 0..<length {
                if fork && i == length / 2 {
                    let turn: Float = random.unit() < 0.5 ? -0.85 : 0.85
                    trace(p, course + turn, length / 3, radius * 0.62, fork: false)
                }
                course += (random.unit() - 0.5) * 0.64
                let angle = course + (random.unit() - 0.5) * 1.5
                let step = Point(cos(angle), sin(angle))
                let width = radius * (0.65 + random.unit() * 0.55)
                for _ in 0..<(2 + Int(6 * random.unit())) {
                    let x = Int(p.x.rounded()), y = Int(p.y.rounded())
                    for j in (y - 2)...(y + 2) {
                        for k in (x - 2)...(x + 2) {
                            let dx = Float(k) - p.x, dy = Float(j) - p.y
                            let ink = width + 0.5 - (dx * dx + dy * dy).squareRoot()
                            let q = index(k, j)
                            field[q] = max(field[q], min(1, ink))
                        }
                    }
                    p += step
                }
            }
        }
        for i in 0..<19 {
            trace(random.point(), random.unit() * 2 * .pi, 22 + Int(random.unit() * 48),
                  0.7 + random.unit() * 0.7, fork: i.isMultiple(of: 3))
        }
        return field
    }

    private static func pixels() -> [Pixel] {
        var random = Random(state: 0xe609bc85)
        let grain = mottling(), blades = grass(), ink = cracks()
        return grain.indices.map { i in
            Pixel(UInt8(random.unit() * 256),
                  UInt8(clamping: Int(127 + 172 * grain[i])),
                  UInt8(clamping: Int(128 + 255 * blades[i])),
                  UInt8(ink[i] * 255 + 0.5))
        }
    }

    static func make(device: MTLDevice) throws -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,
                                                            width: side, height: side, mipmapped: true)
        desc.storageMode = .shared
        desc.usage = .shaderRead
        guard let map = device.makeTexture(descriptor: desc) else { throw WorldError.allocationFailed }
        var data = pixels()
        data.withUnsafeMutableBufferPointer { buffer in
            let p = buffer.baseAddress!
            var n = side
            for level in 0..<map.mipmapLevelCount {
                map.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: level,
                            withBytes: p, bytesPerRow: n * 4)
                let half = n / 2
                for y in 0..<half {
                    for x in 0..<half {
                        let a = p.advanced(by: (y * n + x) * 2)
                        let sum = SIMD4<UInt16>(truncatingIfNeeded: a[0]) &+ SIMD4<UInt16>(truncatingIfNeeded: a[1])
                            &+ SIMD4<UInt16>(truncatingIfNeeded: a[n]) &+ SIMD4<UInt16>(truncatingIfNeeded: a[n + 1])
                        p[y * half + x] = Pixel(truncatingIfNeeded: (sum &+ 2) &>> 2)
                    }
                }
                n = half
            }
        }
        return map
    }
}
