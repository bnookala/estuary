import Foundation
import simd

/// Physical envelopes drive both the traffic planner and the mesh transform.
/// Coordinates are normalized, tyres on y=0, forward along local +z.
enum TrafficVehicle: UInt8, CaseIterable {
    case sedan, hatchback, suv, minivan, van, delivery, truck, bus

    private var dimensions: (width:Double, height:Double, length:Double) {
        switch self {
        case .sedan:     return (1.82,1.46,4.66)
        case .hatchback: return (1.75,1.48,4.05)
        case .suv:       return (1.93,1.80,4.82)
        case .minivan:   return (1.90,1.78,5.00)
        case .van:       return (2.02,2.42,5.70)
        case .delivery:  return (2.24,3.14,7.25)
        case .truck:     return (2.48,3.98,15.80)
        case .bus:       return (2.47,3.19,11.90)
        }
    }
    var width: Double { dimensions.width }
    var height: Double { dimensions.height }
    var length: Double { dimensions.length }
    var mesh: String {
        switch self {
        case .sedan: return "trafficSedan"
        case .hatchback: return "trafficHatch"
        case .suv: return "trafficSUV"
        case .minivan: return "trafficMinivan"
        case .van: return "trafficVan"
        case .delivery: return "trafficDelivery"
        case .truck: return "trafficTruck"
        case .bus: return "trafficBus"
        }
    }

    var mediumMesh: String { mesh+"Medium" }

    static func pick(seed:UInt32, heavy:Bool) -> Self {
        let n = seed % 100
        switch n {
        case 0..<31: return .sedan
        case 31..<52: return .hatchback
        case 52..<70: return .suv
        case 70..<78: return .minivan
        case 78..<85: return .van
        case 85..<91: return heavy ? .delivery:.van
        case 91..<96: return heavy ? .truck:.sedan
        default: return heavy ? .bus:.hatchback
        }
    }

    static func installMeshes(to data:inout Data, directory d:inout Directory) {
        for model in allCases {
            model.geometry().install(model.mesh,to:&data,directory:&d)
            model.mediumGeometry().install(model.mediumMesh,to:&data,directory:&d)
        }
    }

    /// Distant traffic keeps the characteristic roofline and front/rear
    /// cues. Flat lamp faces are easier to resolve than subpixel clusters.
    func mediumGeometry() -> RoadMesh {
        typealias V = RoadMesh.V
        var m = RoadMesh()
        let roof: (rear:Float,front:Float,low:Float,high:Float)
        switch self {
        case .sedan:     roof = (-0.24,0.20,0.61,1)
        case .hatchback: roof = (-0.43,0.20,0.61,1)
        case .suv:       roof = (-0.44,0.21,0.61,1)
        case .minivan:   roof = (-0.44,0.32,0.61,1)
        case .van:       roof = (-0.45,0.31,0.49,1)
        case .bus:       roof = (-0.49,0.46,0.46,0.94)
        case .delivery:  roof = (0.19,0.46,0.46,0.90)
        case .truck:     roof = (0.33,0.46,0.46,0.83)
        }
        let w:Float = 0.48, z = roof
        m.box(0,z.low/2,0,w*2,z.low,0.99,0)
        if self == .delivery || self == .truck {
            m.box(0,0.66,(z.rear-0.52)/2,0.98,0.68,z.rear+0.46,self == .truck ? 0:2)
        }
        let a = z.rear, b = z.front, c = z.high
        m.face([V(-w,c,b),V(w,c,b),V(w,c,a),V(-w,c,a)],0)
        m.face([V(-w,z.low,b),V(w,z.low,b),V(w,c,b),V(-w,c,b)],11)
        let back:Float = self == .van ? 0:11
        m.face([V(w,z.low,a),V(-w,z.low,a),V(-w,c,a),V(w,c,a)],back)
        m.face([V(-w,z.low,a),V(-w,z.low,b),V(-w,c,b),V(-w,c,a)],back)
        m.face([V(w,z.low,b),V(w,z.low,a),V(w,c,a),V(w,c,b)],back)
        let y = Float(0.65/height), h = Float(0.18/height)
        for x:Float in [-0.30,0.30] {
            m.face([V(x-0.16,y-h,0.50),V(x+0.16,y-h,0.50),
                    V(x+0.16,y+h,0.50),V(x-0.16,y+h,0.50)],23)
            m.face([V(x+0.16,y-h,-0.50),V(x-0.16,y-h,-0.50),
                    V(x-0.16,y+h,-0.50),V(x+0.16,y+h,-0.50)],24)
        }
        return m
    }

    func geometry() -> RoadMesh {
        var m = RoadMesh()
        let axles: [Float]
        let sill: Float
        let wheel: Float
        switch self {
        case .hatchback,.sedan,.suv,.minivan,.van:
            // A continuous raked glasshouse sits between the belt and roof.
            let hatch = self == .hatchback || self == .minivan || self == .van
            let long = self == .minivan || self == .van
            let tail:Float = self == .sedan ? -0.31 : -0.46
            let brow:Float = long ? 0.39 : 0.28
            let belt:Float = self == .van ? 0.49 : 0.61
            axles = hatch ? [-0.34,0.31] : [-0.31,0.31]
            wheel = self == .suv || self == .van ? 0.375 : 0.315
            sill = Float(0.63/height)
            m.box(0,0.22,0,0.84,0.15,0.92,1)
            m.box(0,(belt+0.21)/2,0,0.94,belt-0.21,0.98,0)
            m.cabin(rear:tail,front:brow,low:belt,high:0.95,
                    rake:hatch || self == .suv ? 0.044:0.148,
                    panes:long || self == .suv ? 3:2,van:self == .van)
            if self == .suv {
                for x:Float in [-0.32,0.32] { m.box(x,0.984,-0.09,0.033,0.032,0.43,1) }
            }
        case .delivery,.truck:
            let big = self == .truck
            let split:Float = big ? 0.326:0.19
            let bed:Float = big ? 0.328:0.30
            let cab:Float = big ? 0.78:0.85
            axles = big ? [-0.425,-0.345,0.195,0.27,0.429] : [-0.27,0.365]
            wheel = big ? 0.51:0.41
            sill = Float(0.76/height)
            m.box(0,0.21,0,0.72,0.118,0.955,1)
            m.box(0,(bed+1)/2,(split-0.521)/2,0.96,1-bed,split+0.459,big ? 0:2)
            m.box(0,0.294,(0.49+split)/2,0.936,0.336,0.49-split,0)
            m.cabin(rear:split,front:0.49,low:0.46,high:cab,rake:0,panes:1,van:false)
            // A narrow gap between tractor and trailer, panel ribs and
            // twin rear doors distinguish freight from a city box body.
            m.box(0,(bed+1)/2,-0.494,0.018,1-bed,0.009,10)
            m.box(0,0.315,(split-0.50)/2,0.985,0.036,split+0.47,10)
            for z in stride(from:Float(-0.425),to:split-0.05,by:Float(big ? 0.072:0.23)) {
                m.box(0,(bed+1)/2,z,0.976,0.98-bed,0.011,big ? 0:10)
            }
        case .bus:
            axles = [-0.29,0.307]
            wheel = 0.47
            sill = 0.227
            m.box(0,0.28,0,0.948,0.36,0.98,0)
            m.cabin(rear:-0.49,front:0.49,low:0.46,high:0.88,rake:0,panes:8,van:false)
            m.box(0,0.963,-0.02,0.59,0.074,0.35,10)
            m.box(0,0.807,0.49,0.80,0.106,0.01,1)
            m.box(0,0.815,0.497,0.43,0.029,0.005,9)
            for z:Float in [0.419,-0.067] {
                m.box(0.472,0.461,z,0.028,0.705,0.103,1)
                m.box(0.49,0.461,z,0.01,0.69,0.011,10)
            }
        }
        for z in axles {
            m.axle(z,ry:wheel/Float(height),rz:wheel/Float(length))
        }
        // Independent head, running and brake lamps. Keep number plates
        // and radiator grilles diffuse even when the lights are on.
        let h = Float(0.15/height)
        m.box(0,sill,0.493,0.45,h*1.2,0.013,1)
        m.box(0,sill,-0.493,0.23,h,0.013,2)
        for x:Float in [-0.35,0.35] {
            m.box(x,sill,0.493,0.185,h,0.014,23)
            m.box(x,sill,-0.493,0.171,h,0.014,24)
            m.box(x,sill+h,-0.493,0.171,h*0.74,0.014,25)
        }
        return m
    }
}

private extension RoadMesh {
    mutating func cabin(rear:Float,front:Float,low:Float,high:Float,rake:Float,panes:Int,van:Bool) {
        let back = rear+rake, nose = front-(panes > 3 ? 0.005:min(0.14,(front-rear)*0.15))
        let w:Float = panes > 3 || panes == 1 || van ? 0.452:0.39
        face([V(-0.45,low,front),V(0.45,low,front),V(w,high,nose),V(-w,high,nose)],11)
        face([V(0.45,low,rear),V(-0.45,low,rear),V(-w,high,back),V(w,high,back)],van ? 0:11)
        for sign:Float in [-1,1] {
            for j in 0..<panes {
                let t = Float(j)/Float(panes), u = Float(j+1)/Float(panes)
                let a = rear + t*(front-rear), b = rear + u*(front-rear)
                let c = back + t*(nose-back), d = back + u*(nose-back)
                let glass = !van || j == panes-1
                let panel = [V(sign*0.45,low,a), V(sign*w,high,c), V(sign*w,high,d), V(sign*0.45,low,b)]
                face(sign > 0 ? panel:Array(panel.reversed()),glass ? 11:0)
                // The pillars lean with the glass instead of floating
                // vertically over a swept windshield or rear hatch.
                let base = sign*0.457, top = sign*(w+0.007)
                let pillar = [V(base,low,a), V(top,high,c), V(top,high,c+0.015), V(base,low,a+0.015)]
                face(sign > 0 ? pillar:Array(pillar.reversed()),0)
            }
        }
        let top = min(1,high+0.05)
        box(0,(top+high)/2,(back+nose)/2,w*2+0.017,top-high,nose-back,0)
    }

    mutating func axle(_ z:Float,ry:Float,rz:Float) {
        // Tyre tread and both sidewalls use the same octagonal profile.
        let edge = (0..<8).map { j -> V in
            let a = Float(j)*(.pi/4)
            return V(0,(1+cos(a))*ry,z+sin(a)*rz)
        }
        for sign:Float in [-1,1] {
            let rim = edge.map { $0+V(0.497*sign,0,0) }
            for i in edge.indices {
                let next = (i+1)%edge.count
                let inset = V(sign*0.134,0,0)
                let face = [rim[i],rim[i]-inset,rim[next]-inset,rim[next]]
                self.face(sign > 0 ? face:Array(face.reversed()),1)
            }
            face(sign > 0 ? rim:Array(rim.reversed()),1)
            let hub = edge.map { $0*0.54+V(sign*0.5,ry*0.46,z*0.46) }
            face(sign > 0 ? hub:Array(hub.reversed()),10)
        }
    }
}
