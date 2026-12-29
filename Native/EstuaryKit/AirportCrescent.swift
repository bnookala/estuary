import Foundation
import simd

/// One arc sets the stationing for the curtain wall, air bridges and
/// taxi lane. The wing is deeper at the station and tapers at the tips.
private enum Crescent {
    static let radius = 1048.5
    // Deepen the apron around the two widebody gates. Keep the
    // original end connections and the same continuous arc.
    static func reach(_ i:Int) -> Double {
        let j=Double(abs(i))
        return 112.5 + 70*min(1,max(0,(13-j)/7))
    }

    static func bearing(_ i:Int) -> Point {
        let j=abs(i)
        let shift = [0.0,-0.04,-0.08,-0.12,0,0.12,0.08,0.04]
        let offset = j<shift.count ? shift[j]:0
        return direction(Double(i)+(i<0 ? -offset:offset))
    }
    static let pivot = Point(0,1096)
    static let center = Point(0,270)
    static let size = SIMD3<Double>(1640,36,480)
    static let step = 0.161/3

    static func direction(_ index:Double) -> Point {
        Point(sin(index*step),-cos(index*step))
    }

    static func depth(_ index:Double) -> Double {
        let t = abs(index/16.5)
        return 46 + 20*(1-t) + 66*exp(-16*t*t)
    }

    static func section(_ index:Double) -> [(SIMD3<Float>,Float)] {
        let outward = direction(index)
        let t = abs(index/16.5)
        let shoulder = exp(-16*t*t)
        let depth = Self.depth(index)
        let h = 11.5+5*(1-t)+4*shoulder
        var row = [(SIMD3<Float>,Float)]()
        func vertex(_ offset:Double,_ height:Double,_ material:Float) {
            let p = pivot+outward*(radius-offset)-center
            row.append((SIMD3<Float>(SIMD3(p.x,height,p.y)/size),material))
        }
        vertex(0,0,3)
        vertex(0,0.44*h,2)
        vertex(0,0.52*h,10)
        vertex(0,h,2)
        vertex(-2,h,2)
        // Asymmetric vault, with two continuous ribbons of roof glass.
        for j in 0...24 {
            let u = Double(j)/24
            let rise = (9+5*shoulder)*sin(Double.pi*u)*(1.3-0.6*u)
            let glass = (5...6).contains(j) || (15...17).contains(j)
            vertex((depth+4)*u-2,h+1+rise,glass ? 10:0)
        }
        vertex(depth+2,h,2)
        vertex(depth,h,10)
        vertex(depth,0.52*h,2)
        vertex(depth,0.44*h,3)
        vertex(depth,0,3)
        return row
    }
}

extension AirportPlan {
    func traceCompactTerminal(_ stroke:(Point,Point,Double)->Void) {
        let layout = self.layout
        for t in layout.terminals { stroke(Point(t.left,418),Point(t.right,418),97) }
        for pier in layout.piers { stroke(Point(pier.x,pier.tip),Point(pier.x,377),48) }
        if family == .satellites {
            let half = Double(layout.satelliteBays)*34+5
            for x in [-443.0,443] { stroke(Point(x-half,-78),Point(x+half,-78),61) }
        } else if family == .crescent {
            let n = layout.primaryStands/2
            for i in -n...n {
                let width = Crescent.depth(Double(i))
                let r = Crescent.radius-width/2
                let p = Crescent.pivot + Crescent.direction(Double(i)-0.5)*r
                let q = Crescent.pivot + Crescent.direction(Double(i)+0.5)*r
                stroke(p,q,width)
            }
            stroke(Point(0,159),Point(0,379),136)
            for side in [-1.0,1] { stroke(Point(side*327,165),Point(side*216,393),32) }
        }
    }

    static func installCrescent(to bytes:inout Data,directory d:inout Directory) {
        guard d.meshes["crescentWing"] == nil else { return }
        typealias V = SIMD3<Float>
        var data = [Float]()
        func tri(_ a:V,_ b:V,_ c:V,_ material:Float) {
            let cross = simd_cross(b-a,c-a)
            guard simd_length_squared(cross)>1e-16 else { return }
            let n = simd_normalize(cross)
            for p in [a,b,c] { data += [p.x,p.y,p.z,n.x,n.y,n.z,material] }
        }
        // One narrow rib per half-bay.
        var previous = Crescent.section(-16.5)
        for k in 0..<66 {
            for fraction in [0.04,0.52,1.0] {
                let next = Crescent.section(-16.5+(Double(k)+fraction)/2)
                for j in 0..<(previous.count-1) {
                    let a = previous[j].0, b = previous[j+1].0
                    let c = next[j+1].0, e = next[j].0
                    let material:Float = fraction == 0.04 ? 2 : previous[j].1
                    tri(a,b,c,material)
                    tri(a,c,e,material)
                    if k==0 && fraction==0.04 { tri(previous[0].0,b,a,3) }
                    if k==65 && fraction==1 { tri(next[0].0,e,c,3) }
                }
                previous = next
            }
        }
        d.meshes["crescentWing"] = .init(offset:bytes.store(data),count:data.count/7)
    }
}

extension Airfield {
    func crescentWing(junction:Double) {
        let size = Crescent.size
        part("crescentWing",Crescent.center,0.21,size.x,size.y,size.z,0xd9dcd7)
        let end = layout.primaryStands/2
        for i in -end...end {
            let v = Crescent.bearing(i)
            gate(Crescent.pivot+v*Crescent.radius,v,0.98,Crescent.reach(i),heavy:abs(i)==4)
        }
        let lane = (-(end+1)...(end+1)).map { Crescent.pivot+Crescent.bearing($0)*(Crescent.radius+Crescent.reach($0)) }
        for i in 0..<(lane.count-1) {
            let paired = (-8..<8).contains(i-end-1)
            pavement([lane[i],lane[i+1]],36,oneWay:paired)
        }
        // Leave the arc on its normal so aircraft can turn in from
        // either side. Each exit crosses the apron lane and continues
        // to the independent parallel on the runway side.
        for i in [-13,-8,0,8,13] {
            let p = lane[end+1+i]
            let bend = p+Crescent.direction(Double(i))*70
            let exit = Point(bend.x,junction)
            if abs(i)==8 {
                // Arrive square to the return lane so a widebody can turn
                // onto it in either wind direction.
                let pivot = Point(i<0 ? -740:740,p.y-90)
                pavement(arc(p,pivot,pivot-Point(0,90),8)+[Point(pivot.x,junction)],36)
            } else if i == 0 {
                pavement([p,exit],36)
            } else {
                pavement(arc(p,bend,bend-Point(0,70),6)+[exit])
            }
        }
        for side in [-1.0,1] {
            let p = lane.last!
            line(Point(side*p.x,p.y),Point(side*922,207),1.5,yellow,0.39)
            let a = Point(side*327,165), b = Point(side*216,393)
            let run = simd_distance(a,b), yaw = atan2(b.y-a.y,b.x-a.x)
            hall((a+b)/2,run,32,12,yaw)
            part("drum",Point(side*334,141),21.5,48,4,48,glass)
            part("drum",Point(side*334,141),25.5,51,1,51,white)
        }
        hall(Point(0,272),249,136,20,.pi/2)
        for j in -2...2 {
            part("barrel",Point(Double(j)*27,268),25,247,5,26.5,white,.pi/2)
        }
    }
}
