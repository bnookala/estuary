import Foundation
import Metal
import simd
@testable import EstuaryKit

/// Run like FlightBench from the repository root. Check the compositing depth
/// directly so haze or a matching clear colour cannot hide a gap in the mesh.
@main enum FlightContinuity {
    static let width = 1920, height = 1080

    static func inspect(_ z: UnsafePointer<Float>, _ frame: EstuaryFlight.Frame,
                        _ camera: WorldCamera) -> Bool {
        let focal = Float(height) / (2 * tan(camera.fov * .pi / 360))
        let right = camera.right, up = simd_cross(right, camera.forward)
        // Every ray already below curved sea level at 99% range must hit.
        // Allow a metre for raster precision and the sag of the 512 m mesh.
        let sea = Float(Alignment.sea), diameter: Float = 12_742_000
        let r = 0.99 * frame.fadeEnd
        let drop = camera.eye.y - sea + r*r/diameter + 1
        var required = 0, holes = 0, invalid = 0, sky = 0
        for y in 0..<height {
            let row = camera.forward + up * ((Float(height)/2 - Float(y) - 0.5) / focal)
            for x in 0..<width {
                let ray = row + right * ((Float(x) + 0.5 - Float(width)/2) / focal)
                let horizontal = hypot(ray.x, ray.z)
                let mustHit = -ray.y * r >= drop * horizontal
                if mustHit { required += 1 }
                let d = z[y * width + x]
                if d == 0 {
                    if mustHit {
                        if holes < 3 { print("  hole at", x, y) }
                        holes += 1
                    } else { sky += 1 }
                    continue
                }
                // Reverse Z stores inverse forward distance, not inverse slant.
                // Reconstruct the height above datum for every non-sky pixel.
                let forward = frame.depthScale / d
                let distance = forward * horizontal
                let h = camera.eye.y + forward * ray.y + distance*distance/diameter
                let limit = mustHit ? r : frame.fadeEnd
                if !(d > 0 && d <= 1 && distance <= limit + 1 && h >= sea - 1 && h <= 3500) {
                    if invalid < 3 { print("  invalid at", x, y, "depth", d, "range", distance, "height", h) }
                    invalid += 1
                }
            }
        }
        print("  required", required, "holes", holes, "invalid", invalid, "clear sky", sky)
        return required > 0 && sky > 0 && holes == 0 && invalid == 0 && frame.depthScale == 5
    }

    static func main() throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue()
        else { throw WorldError.deviceUnavailable }
        let assets = URL(fileURLWithPath: "Native/Assets", isDirectory: true)
        let scene = try EstuaryScene(device: gpu, cruiseAssets: assets.appendingPathComponent("Port.esk"),
                                     seed: 93_180_043)
        let flight = try EstuaryFlight(scene: scene, shader: assets.appendingPathComponent("Flight.metal"),
                                       output: .surface)
        print(gpu.name, width, height, "seed", scene.seed)
        func texture(_ format: MTLPixelFormat) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width,
                                                            height: height, mipmapped: false)
            d.usage = .renderTarget
            d.storageMode = .private
            guard let t = gpu.makeTexture(descriptor: d) else { throw WorldError.allocationFailed }
            return t
        }
        let depth = try texture(.depth32Float), bytes = width * height * 4
        guard let data = gpu.makeBuffer(length: bytes, options: .storageModeShared)
        else { throw WorldError.allocationFailed }
        let target = MTLRenderPassDescriptor()
        target.colorAttachments[0].texture = try texture(.bgra8Unorm)
        target.colorAttachments[0].storeAction = .dontCare
        target.depthAttachment.texture = depth
        target.depthAttachment.storeAction = .store
        var passed = true
        func render(_ camera: WorldCamera, at eye: Point) throws -> Int {
            try autoreleasepool {
                let origin = eye - Point(Double(camera.eye.x), Double(camera.eye.z))
                try flight.prepare(east: origin.x, south: origin.y, camera: camera)
                guard let cmd = queue.makeCommandBuffer(),
                      let info = try flight.encode(command: cmd, target: target, east: origin.x,
                                                   south: origin.y, camera: camera),
                      let blit = cmd.makeBlitCommandEncoder() else { throw WorldError.renderFailed }
                blit.copy(from: depth, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
                          sourceSize: MTLSize(width: width, height: height, depth: 1),
                          to: data, destinationOffset: 0, destinationBytesPerRow: width * 4,
                          destinationBytesPerImage: bytes)
                blit.endEncoding()
                cmd.commit()
                cmd.waitUntilCompleted()
                if let error = cmd.error { throw error }
                guard cmd.status == .completed else { throw WorldError.renderFailed }
                let triangles = info.triangles - info.towers * 10
                print("eye", eye.x, eye.y, "altitude", camera.eye.y, "FOV", camera.fov,
                      "radius", info.fadeEnd, "terrain triangles", triangles)
                if !inspect(data.contents().assumingMemoryBound(to: Float.self), info, camera) { passed = false }
                return triangles
            }
        }

        // Opening at 35,000 ft, shifted to straddle the first east seam.
        var camera = WorldCamera(eye: SIMD3(-9.220224, 10673.05, 3.7492633), azimuth: 2.888849,
                                 tilt: 0.42448628, fov: 66)
        for fov: Float in [40, 66] {
            camera.fov = fov
            for east in [16_383.0, 16_385.0] {
                _ = try render(camera, at: Point(east, 3.7492633))
            }
        }
        // Look due east. Move 2 m across each projected-size switch with the
        // changing tile in the middle of the view. Verify topology did change.
        camera.azimuth = .pi / 2
        let focal = Float(height) * (1 / tan(camera.fov * .pi / 360)) / 2
        let z = data.contents().assumingMemoryBound(to: Float.self)
        for (edge, slant, pitch): (Float, Float, Int) in [(49_152, 32*focal, 128), (81_920, 64*focal, 256)] {
            func threshold(_ altitude: Float) -> Double {
                let vertical = altitude - 2500
                return Double(edge - sqrt(slant*slant - vertical*vertical))
            }
            // Two quadrants straddle the centreline and each halve their pitch.
            let n = 16384 / pitch
            let delta = 4 * (n*n - (n/2)*(n/2))
            camera.eye.y = 10673.05
            let east = threshold(camera.eye.y)
            let before = try render(camera, at: Point(east - 1, 0))
            let after = try render(camera, at: Point(east + 1, 0))
            if after - before != delta { print("  missed LOD switch"); passed = false }

            // Both centres round to the same 1/64 m projection origin. The 2 cm
            // altitude adjustment puts both thresholds inside a rounding interval.
            // Changes in forward depth now isolate the effect of retessellation.
            camera.eye.y = 10673.07
            let centre = (threshold(camera.eye.y) * 64).rounded(.toNearestOrEven) / 64
            let coarse = try render(camera, at: Point(centre - 0.0075, 0))
            let reference = Array(UnsafeBufferPointer(start: z, count: width * height))
            let fine = try render(camera, at: Point(centre + 0.0075, 0))
            if fine - coarse != delta { print("  missed fixed-projection LOD switch"); passed = false }
            var flips = 0, overOne = 0, overTen = 0
            var maxDelta: Float = 0
            for (i, d) in reference.enumerated() where d != z[i] {
                if d == 0 || z[i] == 0 { flips += 1; continue }
                let change = abs(5/d - 5/z[i])
                if change > 1 { overOne += 1 }
                if change > 10 { overTen += 1 }
                maxDelta = max(maxDelta, change)
            }
            print("  fixed projection hit flips", flips, "over 1 m", overOne, "over 10 m", overTen,
                  "max forward change", maxDelta)
            // Allow small interpolation differences on long, grazing rays.
            if flips > 0 || overTen > 0 { passed = false }
        }
        // Cross the common corner of four tiles at either end of the cruise envelope.
        camera.azimuth = 2.888849
        for altitude: Float in [6405.849, 12192] {
            camera.eye.y = altitude
            for offset in [-1.0, 1.0] {
                _ = try render(camera, at: Point(repeating: 16_384 + offset))
            }
        }
        if !passed { exit(EXIT_FAILURE) }
    }
}
