import Foundation
import simd

extension Airfield {
    /// The secure boundary comes all the way back to the terminal walls.
    /// Landscaped verges separate the public access roads from the slab.
    func coreRoads(_ c: TerminalCore) -> [Point] {
        let south = c.center.y + c.radius.y
        let path = (0..<128).map { c.at(Double($0) * .pi/64) } + [c.at(0)]
        let walk = 0xc6c2b3
        for (i,pair) in zip(path,path.dropFirst()).enumerated() {
            let (a,b) = pair
            let u = simd_normalize(b-a), n = Point(u.y,-u.x)
            // Keep the concrete below the asphalt even at plan-view
            // distances. The cars run just inside the divided drop-off.
            line(a-u*3,b+u*3,46,walk,0.235)
            line(a-u*2,b+u*2,35,asphalt,0.30)
            for side in [-1.0,1] {
                let p = a+n*side*8, q = b+n*side*8
                line(p,(p+q)/2,0.53,white,0.36,1)
            }
            line(a,b,0.58,white,0.36,1)
            if i%2 == 0 && abs(i-64)>6 {
                let p = a-n*30
                // Keep the garage exits and the hotel loop clear.
                let rel = simd_abs(p-c.center)
                let clear = c.international ? min(rel.x,rel.y)>16 :
                    c.faceted ? (rel.x<150 || (rel.y<88 && abs(rel.y-64)>12)):rel.y<130
                if clear { part("elm",p,0.25,10,12,10,0x4a733e,0,9) }
            }
        }
        let top = c.international ? 520.0 : south+15
        let spread = c.international ? 188.0 : c.faceted ? 146 : 116
        for side in [-1.0,1] {
            func p(_ x:Double,_ z:Double) -> Point { Point(side*x,z) }
            // A flared splitter connects the tangent of the ring to two
            // straight approaches. At the bay it passes below the hall.
            let limit = c.international ? 0.24 : c.faceted ? 0.56 : 0.66
            let join = c.at(.pi-side*limit)
            let tangent = simd_normalize(join-c.at(.pi-side*(limit-0.01)))
            let control = join - tangent*((abs(join.x)-12)/abs(tangent.x))
            let ramp = arc(p(12,control.y+(c.international ? 43:98)),control,join,16)
            let slip = arc(p(12,672),p(12,770),p(111,770),12)
            for route in [[p(12,770)] + ramp,slip] {
                let width = route.first == slip.first ? 10.0 : 18
                for (a,b) in zip(route,route.dropFirst()) {
                    let u = simd_normalize(b-a)
                    line(a-u*1.6,b+u*1.6,width+4,walk,0.23)
                    line(a-u*1.2,b+u*1.2,width,asphalt,0.30)
                    if width > 10 { line(a,b,0.49,white,0.35,1) }
                }
            }
            let toe = c.international ? p(spread,top) :
                c.edge(c.halls[side < 0 ? 0:2],side < 0 ? 0:1)
            let verge = [toe,p(spread,top+48),p(spread,605),p(205,650)]
            for (a,b) in zip(verge,verge.dropFirst()) {
                let u = simd_normalize(b-a)
                let q = (a+b)/2
                let angle = atan2(u.y,u.x)
                let length = simd_distance(a,b)
                box(q,0.18,length+1,2.6,1.9,0x728084,angle)
                box(q,2.78,length+1,0.24,2.1,metal,angle)
                let rows = Int(length/15)
                for j in 0..<rows {
                    let tree = a+u*(Double(j)*15+7)-Point(side*10,0)
                    part("crown",tree,0.245,11,12,11,0x577047,0,9)
                }
            }
            // Light towers at the entry throat and separated approach.
            for i in 0..<5 {
                let q = p(27,572+Double(i)*23)
                box(q,0.22,0.54,11,0.54,metal)
                box(q-Point(side*3,0),11.22,7.4,0.64,1,white)
            }
        }
        pad(Point(0,(top+650)/2),spread*2,650-top,0x859561,0.225,0,4)
        return path
    }
}

extension Airfield {
    /// A smaller return loop serves the hotel and the four short-stay
    /// garages. Connections at the ends keep through traffic on the curb.
    func hotelLoop(_ c: TerminalCore) {
        let path = circuit(-126,126,c.center.y-291,c.center.y+291,112)
        func drive(_ route: [Point]) {
            for (a,b) in zip(route,route.dropFirst()) {
                let u = simd_normalize(b-a)
                line(a-u,b+u,16,0xd0ccba,0.24)
                line(a-u,b+u,11,asphalt,0.30)
                line(a,(a+b)/2,0.5,white,0.35,1)
            }
        }
        drive(path)
        for sign in [-1.0,1] {
            let z = c.center.y+sign*291
            let end = c.at(sign > 0 ? .pi-0.31:-0.31)
            drive(arc(Point(-12*sign,z),Point(26*sign,z),end,8))
            // A pedestrian crossing marks each hotel entrance.
            for i in -3...3 {
                let q = c.center+Point(126*sign,Double(i)*1.73)
                pad(q,12,0.72,white,0.35,0,6,1)
            }
        }
    }
}

extension Airfield {
    /// The international span looks onto two local arrival courts. A
    /// through driver continues straight to the domestic loop underneath.
    func arrivalCourts() {
        for side in [-1.0,1] {
            func p(_ x:Double,_ z:Double) -> Point { Point(side*x,z) }
            var route = arc(p(200,770),p(145,770),p(145,702))
            route += arc(p(145,584),p(145,542),p(103,542))
            route += arc(p(94,542),p(52,542),p(52,584))
            route += arc(p(52,684),p(52,718),p(82,764))
            for (a,b) in zip(route,route.dropFirst()) {
                let u = simd_normalize(b-a)
                line(a-u*1.2,b+u*1.2,22,0xccc6b7,0.23)
                line(a-u,b+u,16,asphalt,0.3)
                line(a,b,0.48,white,0.35,1)
            }
            let curb = p(99,527)
            pad(curb,105,13,0xc8c2b2,0.25,0,52)
            box(curb,6.5,105,0.7,15,white)
            box(p(99,534),6.38,105,0.7,0.8,0x267987)
            for i in 0..<6 {
                let q = p(56+Double(i)*17,528)
                box(q,0.24,0.8,6.3,0.8,metal)
            }
            for x in [70.0,127] {
                part("saloon",p(x,540),0.3,2.0,1.45,4.68,white,.pi/2)
            }
            for j in 0..<9 {
                let z = 585+Double(j)*16
                for x in [73.0,124] {
                    part("fanpalm",p(x,z),0.25,10,14,10,0x4d7545,0,9)
                }
            }
            pad(p(99,642),28,128,0xc2bda8,0.25,0,52)
            pad(p(99,642),22,121,0x849b58,0.27,0,4)
            for j in 0..<6 {
                part("elm",p(99,592+Double(j)*20),0.28,14,15,14,0x527045,0,9)
            }
        }
    }
}
