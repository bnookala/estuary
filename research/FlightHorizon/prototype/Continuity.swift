import Foundation
import Metal
import simd
@testable import EstuaryKit

/// Exercise only the distant surface. Keep the 35,000 ft Opening seat height,
/// southing and look direction. East is the eye position, including at the seam.
@main enum Continuity {
    static let width = 1920, height = 1080, radius = 150_000.0
    static let count = width * height

    struct Frame {
        let data: MTLBuffer
        var color: UnsafePointer<SIMD4<UInt8>> {
            UnsafePointer(data.contents().assumingMemoryBound(to: SIMD4<UInt8>.self))
        }
        var depth: UnsafePointer<Float> {
            UnsafePointer(data.contents().advanced(by: count * 4).assumingMemoryBound(to: Float.self))
        }

        func inspect(_ camera: WorldCamera) {
            // If the ray has dropped below curved sea level at 90% range it
            // must have crossed a surface. Allow 1 m for triangle sag and roundoff.
            let r = Float(0.9 * radius)
            let drop = camera.eye.y - Float(Alignment.sea) + r*r/12_742_000 + 1
            let focal = Float(height) / (2 * tan(camera.fov * .pi / 360))
            let right = camera.right, up = simd_cross(right, camera.forward)
            let z = depth
            var expected = 0, holes = 0, invalid = 0
            for y in 0..<height {
                let row = camera.forward + up * ((Float(height)/2 - Float(y) - 0.5) / focal)
                for x in 0..<width {
                    let ray = row + right * ((Float(x) + 0.5 - Float(width)/2) / focal)
                    let horizontal = hypot(ray.x, ray.z)
                    guard -ray.y * r >= drop * horizontal else { continue }
                    expected += 1
                    let d = z[y * width + x]
                    if d == 0 { holes += 1 }
                    else if !(d > 0 && d <= 1 && 5/d * horizontal <= r + 1) { invalid += 1 }
                }
            }
            print("  required", expected, "clear holes", holes, "invalid or too far", invalid)
        }

        func compare(to first: Frame, label: String) {
            let a = first.depth, b = depth, c = first.color, d = color
            var depthChanges = 0, hitChanges = 0, rgbChanges = 0, overTwo = 0
            var maxMetres: Float = 0, maxRGB = 0, maxLight = 0
            for i in 0..<count {
                if a[i] != b[i] {
                    depthChanges += 1
                    if a[i] > 0 && b[i] > 0 { maxMetres = max(maxMetres, abs(5/a[i] - 5/b[i])) }
                    else { hitChanges += 1 }
                }
                let delta = simd_abs(SIMD4<Int>(clamping: c[i]) &- SIMD4<Int>(clamping: d[i]))
                let rgb = max(delta.x, delta.y, delta.z)
                if rgb > 0 { rgbChanges += 1 }
                if rgb > 2 { overTwo += 1 }
                maxRGB = max(maxRGB, rgb)
                maxLight = max(maxLight, delta.w)
            }
            func percent(_ n: Int) -> String { String(format: "%.6f%%", 100 * Double(n) / Double(count)) }
            print(" ", label, "hit flips", hitChanges, "depth changed", percent(depthChanges),
                  "max forward m", maxMetres, "RGB changed", percent(rgbChanges),
                  "RGB >2", percent(overTwo), "max RGB/light codes", maxRGB, maxLight)
        }
    }

    static func main() throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue()
        else { throw WorldError.deviceUnavailable }
        let assets = URL(fileURLWithPath: "Native/Assets/Port.esk")
        let scene = try EstuaryScene(device: gpu, cruiseAssets: assets, seed: 93_180_043)
        let horizon = try Horizon(scene: scene)
        _ = try horizon.nearPass(width: width, height: height) // Bind unused near inputs.
        func texture(_ format: MTLPixelFormat) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width,
                                                            height: height, mipmapped: false)
            d.usage = .renderTarget
            d.storageMode = .private
            guard let t = gpu.makeTexture(descriptor: d) else { throw WorldError.allocationFailed }
            return t
        }
        let color = try texture(.bgra8Unorm), depth = try texture(.depth32Float)
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = depth
        pass.depthAttachment.storeAction = .store
        func render(_ camera: WorldCamera, at eye: Point) throws -> Frame {
            guard let cmd = queue.makeCommandBuffer(),
                  let data = gpu.makeBuffer(length: count * 8, options: .storageModeShared)
            else { throw WorldError.allocationFailed }
            try horizon.encode(cmd, target: pass, camera: camera, eye: eye, farOnly: true)
            guard let blit = cmd.makeBlitCommandEncoder() else { throw WorldError.renderFailed }
            for (i, texture) in [color, depth].enumerated() {
                blit.copy(from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
                          sourceSize: MTLSize(width: width, height: height, depth: 1),
                          to: data, destinationOffset: i * count * 4, destinationBytesPerRow: width * 4,
                          destinationBytesPerImage: count * 4)
            }
            blit.endEncoding()
            cmd.commit()
            cmd.waitUntilCompleted()
            if let error = cmd.error { throw error }
            guard cmd.status == .completed else { throw WorldError.renderFailed }
            return Frame(data: data)
        }

        let south = 3.7492633
        print(gpu.name, width, height, "radius", radius, "east ±1 m from boundary")
        var reference = [Frame]()
        for phase in ["initial", "returned", "rebuilt"] {
            if phase == "returned" {
                // Retain upgraded tiles that were coarse on the initial visit.
                try horizon.prepare(eye: Point(49_152, 32_768), range: radius)
            } else if phase == "rebuilt" {
                // A short-radius remote request evicts the entire original footprint.
                try horizon.prepare(eye: Point(393_216, 0), range: 6000)
            }
            for (i, east) in [16_383.0, 16_385.0].enumerated() {
                let eye = Point(east, south)
                try horizon.prepare(eye: eye, range: radius)
                print(phase, "east", east, "built", horizon.baked, "resident", horizon.count)
                for (j, fov) in [Float(40), Float(66)].enumerated() {
                    try autoreleasepool {
                        let camera = WorldCamera(eye: SIMD3(-9.220224, 10673.05, Float(south)),
                                                 azimuth: 2.888849, tilt: 0.42448628, fov: fov)
                        let frame = try render(camera, at: eye)
                        print(" FOV", fov)
                        frame.inspect(camera)
                        if phase == "initial" {
                            if i == 1 { frame.compare(to: reference[j], label: "2 m motion") }
                            reference.append(frame)
                        } else {
                            frame.compare(to: reference[2*i+j], label: "same pose")
                        }
                    }
                }
            }
        }
    }
}
