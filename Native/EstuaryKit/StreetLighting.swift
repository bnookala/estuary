import Foundation
import simd

/// Each graded strip owns its lights and markings. Keep the pools in the
/// pavement shader so they share its exact grade, wear, lane paint and LOD.
enum StreetLighting {
    // StreetMouths.Cut occupies bits 0...21. A Float represents the entire
    // 24-bit integer exactly. Bit 23 selects a lamp on the negative (start
    // word) or positive (end word) curb at the midpoint of this strip.
    // A painted crossing always interrupts the median. Repurpose its
    // continuation bit on those approaches for the mast downlight.
    static let stop = 1 << 16, downlight = 1 << 21, crosswalk = 1 << 22, lamp = 1 << 23

    static func paint(_ code:Float, for arm:TrafficApproach) -> Float {
        var bits = Int(code) & ~stop
        if arm.control != .priority { bits |= stop }
        if arm.crosswalk {
            bits = (bits & ~downlight) | crosswalk
            if arm.control == .signal { bits |= downlight }
        }
        return Float(bits)
    }

    struct Strip {
        let center, axis: Point
        let level, rise, bank, length, width: Double
        var side: Point { Point(axis.y,-axis.x) }

        func height(_ p: Point) -> Double {
            let delta = p-center
            return level+rise*simd_dot(delta,axis)/length+bank*simd_dot(delta,side)/width
        }

        func install(_ arm: TrafficApproach, in batch: inout CivicBatch) {
            arm.install(in:&batch,base:height(arm.pole))
            // Only animate crossings with a protected walk interval. Keep
            // the walker beside the signal mast, not through its centre.
            guard arm.control == .signal, arm.crosswalk else { return }
            let p = arm.center+arm.outward*(arm.stopLine-2.9)
            let curb = p+Point(-arm.outward.y,arm.outward.x)*(arm.width/2+0.92)
            let key = planKey(curb,0xd458632e)
            guard key % 3 == 0 else { return }
            let scale = 0.92+Double((key>>8)%15)*0.01
            let colors = [0xb95237,0x367580,0xb89745,0x37465a,0x5a733e,0x9b5268]
            let run = width-1.5
            // A walker travels along local X. The shader applies the
            // full bank over its walk, rather than shearing the figure.
            batch.add("pedestrian",p,height(p),atan2(side.y,side.x),scale,scale,scale,
                      colors[Int((key>>16)%UInt32(colors.count))],70,3,bank:bank*run/width,
                      trim:SIMD2(Float(run),0),phase:arm.offset)
        }

        /// Keep lights off corners, out of the zebra and clear of jogs in
        /// narrowing streets. The latter have no uniform-width lamp span.
        func light(index:Int, marked:Bool, cuts:inout SIMD2<Float>, in batch:inout CivicBatch) {
            let a = Int(cuts.x), b = Int(cuts.y)
            guard length>=20, ((a|b) & (15<<17)) == 0 else { return }
            let reach = max(a&255,(a>>8)&255,b&255,(b>>8)&255)
            let walkInset = ((a|b)&crosswalk) != 0 ? TrafficApproach.zebraInset : 0
            guard (length-1.3)/2 > Double(reach)/8+6.2+walkInset else { return }
            // Alternate sides on main streets. Residential streets carry
            // a single row at approximately half the density.
            let positive = index.isMultiple(of:2)
            if !marked && positive { return }
            if positive { cuts.y = Float(b|lamp) } else { cuts.x = Float(a|lamp) }
            let p = center+side*((width/2-1.06)*(positive ? 1.0:-1.0))
            let yaw = atan2(side.y,side.x)+(positive ? .pi:0)
            batch.add("streetLamp",p,height(p),yaw,1,marked ? 1:0.81,1,0xffe6bd,77,2)
        }
    }

    static func installMeshes(to bytes:inout Data,directory d:inout Directory) {
        guard let block = d.meshes["block"] else { return }
        let cube = bytes.withUnsafeBytes { raw in
            Array(UnsafeBufferPointer(start:raw.baseAddress!.advanced(by:block.offset)
                .assumingMemoryBound(to:Float.self),count:block.count*7))
        }
        var data = [Float]()
        func box(_ x:Float,_ y:Float,_ z:Float,_ w:Float,_ h:Float,_ depth:Float,
                 _ slot:Float, rise:Float = 0, taper:Float = 0) {
            for i in stride(from:0,to:cube.count,by:7) {
                let f = 1-taper*cube[i+1]
                let ny = cube[i+4]
                let n = simd_normalize(SIMD3(cube[i+3]-ny*rise/w,ny,cube[i+5]))
                data += [x+w*cube[i]*f,y+h*cube[i+1]+rise*cube[i],z+depth*cube[i+2]*f,
                         n.x,n.y,n.z,slot]
            }
        }
        // One instanced fitting, with an overhung lens 1.8 m inboard.
        // Only the inset diffuser uses the emissive material (slot 0).
        box(0,-0.06,0,0.31,0.48,0.31,1,taper:0.2)
        box(0,0.37,0,0.17,7.17,0.17,10,taper:0.52)
        box(0.72,7.75,0,1.53,0.09,0.09,10,rise:0.6)
        box(1.8,7.96,0,0.84,0.17,0.37,1,taper:0.21)
        box(1.8,7.89,0,0.7,0.08,0.3,0)
        d.meshes["streetLamp"] = .init(offset:bytes.store(data),count:data.count/7)
        data.removeAll(keepingCapacity:true)

        // Local +X is forward. Leave space between the two legs and
        // separate the sleeves so the vertex shader can swing each side.
        for z:Float in [-0.104,0.104] {
            box(0.045,0.01,z,0.255,0.105,0.136,1)
            box(0,0.097,z,0.167,0.785,0.145,11)
            box(0,0.825,z*2.37,0.132,0.57,0.102,0)
            box(0,0.743,z*2.37,0.105,0.105,0.09,15)
        }
        box(0,0.82,0,0.28,0.61,0.37,0)
        box(0,1.425,0,0.16,0.1,0.15,15)
        box(0.02,1.496,0,0.207,0.24,0.192,15)
        box(-0.009,1.668,0,0.233,0.094,0.207,5,taper:0.16)
        d.meshes["pedestrian"] = .init(offset:bytes.store(data),count:data.count/7)
    }
}
