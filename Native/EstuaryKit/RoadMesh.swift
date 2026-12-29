import Foundation
import simd

/// Small, rigid objects are baked once and travel as single instances.
/// Face winding points out of the solid, with slot zero reserved for tint.
struct RoadMesh {
    typealias V = SIMD3<Float>
    private(set) var vertices = [Float]()

    mutating func face(_ points:[V], _ slot:Float) {
        let a = points[0]
        let n = simd_normalize(simd_cross(points[1]-a,points[2]-a))
        for i in 2..<points.count {
            for p in [a,points[i-1],points[i]] {
                vertices.append(contentsOf:[p.x,p.y,p.z,n.x,n.y,n.z,slot])
            }
        }
    }

    mutating func box(_ x:Float,_ y:Float,_ z:Float,_ w:Float,_ h:Float,_ d:Float,_ slot:Float) {
        let a = x-w/2, b = x+w/2, c = y-h/2, e = y+h/2, f = z-d/2, g = z+d/2
        face([V(a,c,g),V(b,c,g),V(b,e,g),V(a,e,g)],slot)
        face([V(b,c,f),V(a,c,f),V(a,e,f),V(b,e,f)],slot)
        face([V(a,c,f),V(a,c,g),V(a,e,g),V(a,e,f)],slot)
        face([V(b,c,g),V(b,c,f),V(b,e,f),V(b,e,g)],slot)
        face([V(a,e,g),V(b,e,g),V(b,e,f),V(a,e,f)],slot)
        face([V(a,c,f),V(b,c,f),V(b,c,g),V(a,c,g)],slot)
    }

    func install(_ name:String, to data:inout Data, directory d:inout Directory) {
        d.meshes[name] = .init(offset:data.store(vertices),count:vertices.count/7)
    }
}

extension TrafficJunctions {
    static func installMeshes(to data:inout Data, directory d:inout Directory) {
        signalMesh().install("trafficSignal",to:&data,directory:&d)
        stopMesh().install("stopSign",to:&data,directory:&d)
    }

    static func signalMesh() -> RoadMesh {
        typealias V = RoadMesh.V
        var m = RoadMesh()
        // Plinth, steel post, backplate, housing and individual sun shades.
        m.box(0,0.07,0,0.30,0.54,0.30,1)
        m.box(0,3.17,0,0.14,6.24,0.14,10)
        // Integrated crossing light, angled in plan toward the zebra.
        // Reach over the first lane without obscuring the three lenses.
        let u = V(2.08,0,-1.26), side = V(0.033,0,0.055), top = V(0,0.11,0)
        let a = V(0,6.12,0), b = a+u+V(0,0.36,0)
        m.face([a-side,b-side,b+side,a+side],10)
        m.face([a+side,a+top+side,b+top+side,b+side],10)
        m.face([a-side,a+top-side,b+top-side,b-side].reversed(),10)
        m.face([a+top-side,a+top+side,b+top+side,b+top-side],10)
        m.box(2.26,6.53,-1.32,0.84,0.15,0.42,1)
        m.box(2.26,6.434,-1.32,0.72,0.068,0.34,28)
        m.box(0,3.29,0.10,0.53,1.32,0.08,1)
        m.box(0,3.29,0.22,0.41,1.22,0.19,0)
        for i in 0..<3 {
            let height = 3.68-Float(i)*0.39
            let disc = (0..<16).map { j -> V in
                let a = Float(j)*(.pi/8)
                return V(0.15*cos(a),height+0.15*sin(a),0.321)
            }
            m.face(disc,Float(20+i))
            for j in 0..<8 {
                let a = disc[j], b = disc[j+1], depth = V(0,0,0.20)
                m.face([a,b,b+depth,a+depth],0)
            }
        }
        // White walker and orange hand face pedestrians across the street.
        // Their slots use the same clock as the three traffic lenses.
        m.box(0.17,2.06,0,0.23,0.39,0.38,0)
        func stroke(_ z:Float,_ y:Float,_ end:Float,_ top:Float,_ size:Float,_ slot:Float) {
            let u = V(0.291,y,z), v = V(0.291,top,end)
            let side = simd_normalize(V(0,z-end,top-y)) * (size/2)
            m.face([u-side,v-side,v+side,u+side],slot)
        }
        stroke(0.083,2.158,0.083,2.20,0.043,26)
        stroke(0.077,2.061,0.083,2.15,0.038,26)
        stroke(0.022,2.083,0.083,2.136,0.019,26)
        stroke(0.083,2.136,0.136,2.067,0.019,26)
        stroke(0.025,1.946,0.077,2.069,0.029,26)
        stroke(0.077,2.069,0.137,1.946,0.029,26)
        stroke(-0.074,1.968,-0.074,2.075,0.112,27)
        stroke(-0.113,2.003,-0.162,2.084,0.028,27)
        for j in 0..<4 {
            let z = -0.119+Float(j)*0.03
            stroke(z,2.07,z,2.18-abs(1-Float(j))*0.018,0.023,27)
        }
        return m
    }

    static func stopMesh() -> RoadMesh {
        typealias V = RoadMesh.V
        var m = RoadMesh()
        m.box(0,1.13,0,0.078,2.66,0.078,10)
        func octagon(_ radius:Float,_ z:Float) -> [V] {
            (0..<8).map { j in
                let a = (Float(j)+0.5)*(.pi/4)
                return V(radius*cos(a),2.24+radius*sin(a),z)
            }
        }
        m.face(octagon(0.433,0.04).reversed(),10)
        m.face(octagon(0.433,0.052),2)
        m.face(octagon(0.40,0.057),0)
        // Raised white block lettering is still legible close to the kerb.
        let glyphs = [[7,4,7,1,7],[7,2,2,2,2],[7,5,5,5,7],[7,5,7,4,4]]
        for (i,rows) in glyphs.enumerated() {
            for (j,bits) in rows.enumerated() {
                for k in 0..<3 where (bits & (4>>k)) != 0 {
                    let x = Float(4*i+k-7)*0.038, y = 2.24+Float(2-j)*0.048
                    m.face([V(x-0.019,y-0.024,0.062),V(x+0.019,y-0.024,0.062),
                            V(x+0.019,y+0.024,0.062),V(x-0.019,y+0.024,0.062)],2)
                }
            }
        }
        return m
    }
}
