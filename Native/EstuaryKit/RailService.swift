import Foundation
import simd

extension RegionalRail {
    /// Compose the rolling stock once, using kit material slots. World-space
    /// dimensions below are metres. One transform moves the entire wagon.
    static func installMeshes(to bytes:inout Data,directory d:inout Directory) {
        d.meshes["express"] = d.meshes["railcar"]
        guard let block = d.meshes["block"] else { return }
        let cube = bytes.withUnsafeBytes { raw in
            Array(UnsafeBufferPointer(start:raw.baseAddress!.advanced(by:block.offset)
                .assumingMemoryBound(to:Float.self),count:block.count*7))
        }
        for engine in [true,false] {
            var data = [Float]()
            func box(_ x:Float,_ y:Float,_ z:Float,_ w:Float,_ h:Float,_ l:Float,_ slot:Float) {
                for k in stride(from:0,to:cube.count,by:7) {
                    data.append(contentsOf:[x+w*cube[k],y+h*cube[k+1],z+l*cube[k+2],
                                            cube[k+3],cube[k+4],cube[k+5],slot])
                }
            }
            box(0,0.61,0,2.9,0.46,15.5,1)
            for z:Float in [-5,5] { box(0,0.04,z,2.43,0.58,2.82,1) }
            if engine {
                box(0,1,0,2.82,0.31,15,2)
                box(0,1.3,0,2.23,2.45,13.7,0)
                for z:Float in [-5,5] {
                    box(0,1.3,z,2.9,1.32,3.7,0)
                    box(0,2.62,z,2.82,1.1,3.55,11)
                    box(0,3.72,z,3,0.32,3.83,0)
                }
                box(0,3.73,0,1.83,0.27,4.15,1)
            } else {
                box(0,1.07,0,2.44,2.59,12.19,0)
                for z in stride(from:Float(-5.9),through:5.95,by:0.6) {
                    box(0,1.12,z,2.5,2.48,0.09,0)
                }
            }
            d.meshes[engine ? "diesel":"flatcar"] = .init(offset:bytes.store(data),count:data.count/7)
        }
    }

    /// Centerlines have nonuniform subdivisions on the approaches. Keep
    /// physical car spacing through bends by interpolating in metres.
    struct Service {
        var path = [Node]()
        var run = [Double]()
        var calls = [Double]()
        mutating func add(_ node:Node) {
            let length = path.last.map { simd_distance($0.p,node.p) } ?? 0
            if !path.isEmpty && length<0.01 { return }
            path.append(node)
            run.append((run.last ?? 0)+length)
        }
        func sample(_ x:Double) -> SIMD4<Float> {
            var i = 0, j = run.count-1
            while j>i+1 {
                let k = (i+j)/2
                if run[k]>x { j = k } else { i = k }
            }
            let a = path[i], b = path[j], v = b.p-a.p
            let t = (x-run[i])/(run[j]-run[i])
            let p = a.p+v*t
            return SIMD4(Float(p.x),Float(blend(a.y,b.y,t)+0.12),Float(p.y),Float(-atan2(v.x,v.y)))
        }
        func emit(freight:Bool,through:Bool,bytes:inout Data,directory d:inout Directory) {
            guard through || calls.count>1, let length = run.last else { return }
            let step = freight ? 16.0:20.25
            let speed = freight ? 19.0:34.0
            var timetable = [Double]()
            if through {
                // Adjacent squares agree on the time, speed and heading
                // of each car at a world seam, even after an eviction.
                // A longer alignment has a faster cruise between calls.
                let period = freight ? 2220:1440, dwell = freight ? 48:24
                let stations = [0]+calls+[length]
                let available = period-calls.count*dwell
                var start = 0
                for i in 1..<stations.count {
                    let a = stations[i-1], b = stations[i]
                    let end = Int((Double(available)*b/length).rounded())
                    let duration = Double(end-start)
                    let ramp = min(16,duration/4)
                    let v0 = i==1 ? step:0, v1 = i==stations.count-1 ? step:0
                    let cruise = (b-a-0.5*ramp*(v0+v1))/(duration-ramp)
                    for j in start..<end {
                        let t = Double(j-start), r = duration-t
                        let position:Double
                        if t<ramp { position = a+v0*t+(cruise-v0)*t*t/(2*ramp) }
                        else if r<ramp { position = b-v1*r-(cruise-v1)*r*r/(2*ramp) }
                        else { position = a+v0*ramp/2+cruise*(t-ramp/2) }
                        timetable.append(position)
                    }
                    if i<stations.count-1 { timetable.append(contentsOf:repeatElement(b,count:dwell)) }
                    start = end
                }
            } else {
                for (a,b) in zip(calls,calls.dropFirst()) {
                    let duration = max(32,Int(ceil((b-a)/speed))+16)
                    for i in 0..<duration {
                        let t = Double(i), remaining = Double(duration-i)
                        let x = t<16 ? t*t/32:remaining<16 ? Double(duration-16)-remaining*remaining/32:t-8
                        timetable.append(blend(a,b,x/Double(duration-16)))
                    }
                    timetable.append(contentsOf:repeatElement(b,count:freight ? 42:21))
                }
                timetable.append(contentsOf:timetable.reversed())
            }
            let half = freight ? 5:3
            let colors = [0xaa4c32,0x457c87,0x957355,0x516379,0xe2d1a4,0x984230]
            for car in -half...half {
                let locomotive = abs(car)==half
                let mesh = freight ? (locomotive ? "diesel":"flatcar"):"express"
                let color = freight ? (locomotive ? 0xe5a138:colors[(car+half)%colors.count]):0xa93428
                let data = timetable.map { position -> SIMD4<Float> in
                    var x = position+Double(car)*step
                    if through {
                        if x<0 { x += length }
                        if x>=length { x -= length }
                    }
                    return sample(x)
                }
                d.tracks.append(.init(mesh:mesh,tint:color,offset:bytes.store(data),count:data.count,
                    w:freight ? 1:3.08,h:freight ? 1:3.7,d:freight ? 1:19.7,period:Float(data.count)))
            }
        }
    }
}
