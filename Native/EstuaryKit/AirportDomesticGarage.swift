import Foundation
import simd

extension AirportPlan {
    /// Four open-sided sectors. Keep radial shafts clear for the pedestrian
    /// galleries and a light well through the middle. An elliptic scale lets
    /// the same slab follow the terminal and the shuttle in plan.
    static func installGarage(to bytes:inout Data,directory d:inout Directory) {
        guard d.meshes["garageSectors"] == nil else { return }
        typealias V = SIMD3<Float>
        var vertices = [Float]()
        func face(_ a:V,_ b:V,_ c:V,_ e:V,_ slot:Float) {
            let normal = simd_normalize(simd_cross(b-a,e-a))
            for v in [a,b,c,a,c,e] { vertices += [v.x,v.y,v.z,normal.x,normal.y,normal.z,slot] }
        }
        for quarter in 0..<4 {
            func point(_ i:Int,_ radius:Double,_ y:Double) -> V {
                let gap = 0.056/radius
                let t = .pi*Double(quarter)/2 + gap + (.pi/2-2*gap)*Double(i)/24
                return V(Float(radius*sin(t)/2),Float(y),Float(-radius*cos(t)/2))
            }
            for deck in 0..<4 {
                let h = Double(deck)/4
                for i in 0..<24 {
                    for radius in [0.37,1.0] {
                        let a = radius==1 ? i+1:i, b = radius==1 ? i:i+1
                        face(point(a,radius,h),point(b,radius,h),point(b,radius,h+0.18),point(a,radius,h+0.18),3)
                        face(point(a,radius,h+0.18),point(b,radius,h+0.18),point(b,radius,h+0.25),point(a,radius,h+0.25),2)
                    }
                    if deck == 3 {
                        face(point(i,0.37,1),point(i+1,0.37,1),point(i+1,1,1),point(i,1,1),0)
                    }
                }
                for side in [0,24] {
                    let a = side == 0 ? 1.0:0.37, b = side == 0 ? 0.37:1.0
                    face(point(side,a,h),point(side,b,h),point(side,b,h+0.18),point(side,a,h+0.18),3)
                    face(point(side,a,h+0.18),point(side,b,h+0.18),point(side,b,h+0.25),point(side,a,h+0.25),2)
                }
            }
        }
        d.meshes["garageSectors"] = .init(offset:bytes.store(vertices),count:vertices.count/7)
    }
}

extension Airfield {
    func domesticGarage(_ center:Point) {
        let radii = Point(215,158)
        part("garageSectors",center,0.25,radii.x*2,14,radii.y*2,0x757d80)
        let walk = 0xc9c6b8
        part("drum",center,0.25,177,0.06,134,walk)
        func point(_ a:Double,_ r:Double) -> Point {
            center+radii*Point(sin(a),-cos(a))*r
        }
        for sector in 0..<4 {
            let origin = Double(sector)*Double.pi/2
            let direction = Point(sin(origin),-cos(origin))
            let outside = point(origin,1)
            line(point(origin,0.38),outside+direction*72,13,asphalt,0.30)
            for radius in [0.386,0.99] {
                let gap = 0.056/radius
                for i in 0..<20 {
                    let step = (.pi/2-2*gap)/20
                    let a = point(origin+gap+Double(i)*step,radius)
                    let b = point(origin+gap+Double(i+1)*step,radius)
                    box((a+b)/2,14.25,simd_distance(a,b)+0.3,1.17,0.86,white,atan2(b.y-a.y,b.x-a.x))
                }
            }
            // Rows remain tangent to the curved aisles. Keep them low
            // beneath the train and clear around each lift lobby.
            for row in 0..<6 {
                let r = 0.442+Double(row)*0.098
                let n = Int(r*64)
                let gap = 0.085/r
                for i in 0..<n where (i+row+sector)%5 != 0 {
                    let t = (Double(i)+0.5)/Double(n)
                    let a = origin+gap+t*(.pi/2-2*gap)
                    let q = point(a,r)
                    let heading = atan2(radii.y*sin(a),radii.x*cos(a))
                    let tint = i%2 == 0 ? white:liveries[(i+row+sector)%liveries.count]
                    part("saloon",q,14.26,1.95,1.53,4.6,tint,heading,0,1)
                }
            }
            let t = origin + .pi/4
            let entry = point(t,1.042)
            let angle = atan2(radii.y*sin(t),radii.x*cos(t))
            box(entry,0.24,26,16.5,15,glass,angle,40)
            box(entry,16.74,28,1.3,16,white,angle)
            for i in 0..<7 {
                let a = origin+0.164+Double(i)*0.207
                let q = point(a,0.699)
                let dir = atan2(radii.y*sin(a),radii.x*cos(a))
                let span = simd_length(Point(radii.y*sin(a),radii.x*cos(a)))*0.134
                box(q,14.25,1.2,4.3,1.2,white,dir)
                box(q,18.55,span,0.39,15,metal,dir)
                box(q,18.94,span-1,0.17,14,0x436276,dir)
            }
        }
    }
}
