import Foundation
import simd

/// Shared vertical profile for both carriageways, both tracks, the
/// parapets and bearings. All distances and heights are in metres above
/// the airport datum. The rail alignment sets the maximum approach grade.
struct AirportBridge {
    let length: Double
    let lift = 16.0
    var ramp: Double { min(590,length/2) }
    var joints: [Double] { [0,ramp,length-ramp,length] }
    func level(_ s:Double) -> Double {
        0.24 + lift*min(1,min(s,length-s)/ramp)
    }
}

extension Airfield {
    func islandWorks(_ project:AirportReclamation) {
        guard let shore = plan.shoreline else { return }
        let sea = Alignment.sea-plan.elevation
        for polygon in shore.contours {
            reclaim(polygon)
            seawall(polygon, sea:sea, shoreline:shore)
        }
        if !shore.crossings.isEmpty { taxiBridges(sea) }
        // A protected maintenance landing and an angled rubble arm keep
        // vessels out of the bridge's clear span.
        let end = AirportShoreline.dock
        let concrete = 0x999a91
        for j in 0..<3 {
            let x = -635-Double(j)*79
            box(Point(x,end+61),sea-2,16,5.8,126,concrete)
            for z in [36.0,70,104] {
                box(Point(x,end+z),sea+3.8,5,1,6,white)
            }
        }
        box(Point(-713,end+30),sea-2,214,5.8,18,concrete)
        box(Point(-718,end+36),sea+3.8,79,6,19,glass)
        box(Point(-718,end+36),sea+9.8,82,0.8,21,white)
        box(Point(-725,end-25),0,199,0.15,34,concrete)
        for i in 0...2 {
            let p = Point(-955+Double(i)*110,end+165+Double(i)*9)
            box(p,sea-3,117,5,24,0x787975,0.08)
            box(p,sea+2,117,1.2,7,concrete,0.08)
            if i == 2 {
                part("drum",p,sea+3.2,6,10,6,white)
                part("drum",p,sea+13.2,7,3,7,0xaf4234)
            }
        }
        box(Point(-1010,end+83),sea-3,24,5,166,0x787975)
        box(Point(-1010,end+83),sea+2,7,1.2,166,concrete)
        islandBridge(AirportBridge(length:project.bridgeLength),sea)
        if plan.crossingLayout == .parallel { islandDistrict() }
    }

    /// All abutments break the raised wave return. A continuous submerged
    /// foundation still closes the vertical face beneath the deck.
    private func seawall(_ polygon: [Point], sea: Double, shoreline: AirportShoreline) {
        var a = polygon.last!
        for b in polygon {
            let u = simd_normalize(a-b), n = Point(-u.y,u.x)
            let yaw = atan2(u.y,u.x), length = simd_distance(a,b)
            box((a+b)/2,sea-2,length+3,2-sea,5,0x83847f,yaw)
            line(a-n*22,b-n*22,11,asphalt,0.15)
            var cuts = [(Double,Double)]()
            if a.y == b.y {
                if a.y == plan.halfSize.y { cuts.append((-24,38)) }
                for deck in shoreline.crossings where a.y == deck.start || a.y == deck.end {
                    let extent = deck.width/2 + 6
                    cuts.append((deck.x-extent,deck.x+extent))
                }
            }
            if cuts.isEmpty {
                retainingWall((a+b)/2,length,yaw,sea)
            } else {
                var start = min(a.x,b.x)
                let end = max(a.x,b.x)
                for (lo,hi) in cuts + [(end,end)] {
                    if lo > start {
                        retainingWall(Point((start+lo)/2,a.y),lo-start,yaw,sea)
                    }
                    start = hi
                }
            }
            a = b
        }
        // Close short gaps on the inside of the patrol road at bends.
        for i in polygon.indices {
            let p = polygon[i], prev = polygon[(i+polygon.count-1)%polygon.count]
            let next = polygon[(i+1)%polygon.count]
            let u = simd_normalize(p-prev), v = simd_normalize(next-p)
            line(p+Point(-u.y,u.x)*22,p+Point(-v.y,v.x)*22,11,asphalt,0.15)
        }
    }

    private func retainingWall(_ p:Point,_ width:Double,_ yaw:Double,_ sea:Double) {
        let u = Point(cos(yaw),sin(yaw)), n = Point(-u.y,u.x)
        // Low armour shelves, a wave return, a narrow perimeter road
        // and a line of joints at the precast caisson boundaries.
        box(p+n*8,sea-2,width+24,3.5,32,0x666d6a,yaw)
        box(p+n*4,sea+1.5,width+15,3.5,19,0x83847f,yaw)
        box(p,sea+5,width+10,1-sea-5,11,0xa6a699,yaw)
        box(p,1,width+11,0.82,12,metal,yaw)
        let count = Int(width/58)
        for i in 0..<count {
            let q = p+u*((Double(i)+0.5)*width/Double(count)-width/2)
            box(q+n*6,sea+1.5,2.9,0.5-sea,10,0x959990,yaw)
            box(q+n*17,sea+1.5,42,1.45,5,0x858981,yaw,0,1)
            if i%10 == 1 {
                box(q,1.82,1.5,5,1.5,white,yaw)
                box(q,6.82,2,1.3,2,0xde5532,yaw)
            }
        }
    }

    private func islandBridge(_ bridge:AirportBridge,_ sea:Double) {
        let z = plan.halfSize.y
        // The external road graph resumes at the mainland abutment.
        // The two trains disappear into portals on either shore.
        for (a,b) in zip(bridge.joints,bridge.joints.dropFirst()) where b>a {
            let p = z+(a+b)/2, length = b-a
            let ya = bridge.level(a), yb = bridge.level(b), rise = yb-ya, y = (ya+yb)/2
            model.box(7,p,y-2.9,43,2.84,length,0x989f9e,rise:rise)
            for side in [-1.0,1] {
                model.part("surface",side*7,p,y,13.6,1,length,asphalt,6,rise:rise)
                model.part("surface",21+side*3,p,y,4.8,1,length,0x656964,7,rise:rise)
            }
            for x in [-14.0,0,14,28] { model.box(x,p,y,0.8,1.45,length,metal,rise:rise) }
            for x in [-12.0,26] { model.box(x,p,y-4.1,2.3,1.2,length,0x458088,rise:rise) }
            for i in 0..<Int(length/20) {
                let s = a+Double(i)*20+10
                for x in [-7.0,7] {
                    model.part("surface",x,z+s,bridge.level(s)+0.07,0.4,1,9,white,6,1,rise:9*rise/length)
                }
            }
        }
        let spans = Int((bridge.length-190)/66)
        for i in 0...spans {
            let s = 95+Double(i)*(bridge.length-190)/Double(spans)
            let h = bridge.level(s)-4.5
            box(Point(7,z+s),sea-2,41,3.4,10,0x868880)
            for x in [-5.0,19] {
                box(Point(x,z+s),sea+1.4,5,h-sea-1.4,5,0xb0b3ac)
            }
            box(Point(7,z+s),h,40,1.6,5,metal)
            box(Point(14,z+s),h+4.5,0.52,9,0.52,metal)
            box(Point(20,z+s),h+13.5,13,0.55,0.62,metal)
        }
        for (s,direction) in [(0.0,1.0),(bridge.length,-1.0)] {
            let p = Point(21,z+s)
            box(p,0.24,13.9,7.8,19,0x949c91)
            box(p,8.04,15,1.2,21,0x738653)
            for lane in [-3.0,3] {
                box(p+Point(lane,9.6*direction),0.24,5.6,6.8,0.8,0x202c31)
            }
        }
        // The two carriageways fan out to the mainland distributor
        // around a small planted median. Both meet the road at +90 m.
        let foot = Point(0,z+bridge.length)
        for side in [-1.0,1] {
            let split = foot + Point(42*side,45)
            let join = foot + Point(0,90)
            let start = foot + Point(7*side,0)
            for (a,b) in [(start,split),(split,join)] {
                let u = simd_normalize(b-a)
                line(a-u*4,b+u*4,14,asphalt,0.29)
                for i in 0..<5 {
                    let p = a+u*(Double(i)*11+4)
                    line(p,p+u*4.5,0.4,white,0.35)
                }
            }
            for s in [0.0,1.0] {
                let p = foot+Point(side*(9+s*6),45)
                part("crown",p,0,10,10+s*7,10,0x577d3f,0,9)
            }
        }
        for j in 0..<8 {
            let p = Point(18,z+bridge.length/2+(Double(j)-3.5)*20.5)
            part("railcar",p,bridge.level(bridge.length/2)+0.08,3,3.74,20,0x26858c)
        }
        for i in 0..<49 {
            let s = 62+(bridge.length-124)*(Double(i)+Double(bits(9))*0.06)/49
            let side = bits(2) == 0 ? -1.0:1
            let bus = i%11==0
            let q = Point(side*(bits(2)==0 ? 4.2:9.4),z+s)
            part(bus ? "coach":"saloon",q,bridge.level(s)+0.08,bus ? 2.6:1.95,bus ? 3.2:1.55,
                 bus ? 11.5:4.6,bits(3)==1 ? white:liveries[bits(7)],side<0 ? .pi:0)
        }
    }

    /// In the parallel configuration the land beyond the charter apron
    /// can take support facilities. Keep it vacant under crosswind strips.
    private func islandDistrict() {
        func street(_ a:Point,_ b:Point,_ width:Double = 15) {
            line(a,b,width+5,0xa5a89c,0.19)
            line(a,b,width,asphalt,0.23)
            line(a,b,0.6,white,0.27,1)
        }
        street(Point(-1130,770),Point(-2640,770),18)
        street(Point(-1230,195),Point(-1230,1880))
        street(Point(-1230,1880),Point(-1880,1880))
        street(Point(-1230,195),Point(-1650,195))
        street(Point(-2520,195),Point(-2520,1880))
        street(Point(-2520,1350),Point(-1230,1350))
        street(Point(-1875,770),Point(-1875,1350))
        // A long catering and cargo court, with service strips on both
        // sides of the cold stores and container stands near the docks.
        for i in 0..<4 {
            let x = -2349+Double(i)*320
            let p = Point(x,499)
            pad(p,292,422,0x959990,0.16)
            let length = 183+Double(i%3)*22
            for side in [-1.0,1] {
                let u = x+side*124
                street(Point(u,310),Point(u,770),10)
                let q = p+Point(0,side*103)
                box(q,0.2,length,15,105,0xb4b9b6,0,13)
                box(q,15.2,length+4,1.4,111,i%2==0 ? roof:0x9fb3bd)
                for k in -5...5 {
                    let offset = Double(k)*15
                    box(q+Point(offset,0),16.6,3.5,0.63,98,0x5c7e88)
                    box(q+Point(offset,-side*53),0.2,6.7,7.5,2,0x59666c)
                    if (k+i)%3 != 0 {
                        box(q+Point(offset,-side*61),1.16,3,3.3,15,white)
                        part("van",q+Point(offset,-side*71),0.23,2.7,3.36,5,0x356481)
                    }
                }
            }
            for k in 0..<19 {
                let q = Point(x+Double(k-9)*10,691)
                box(q,0.25,7.6,3,12,[0x477381,0x934638,0xc9b596][(k+i)%3])
            }
            for j in -7...7 {
                part("elm",Point(x+Double(j)*15,735),0.2,10,15,10,0x54783d,0,9)
            }
        }
        // The rainwater cells have stepped banks and a dividing berm.
        // Pump houses drain the field below the outer seawall.
        for (i,x) in [-2200.0,-1550].enumerated() {
            let p = Point(x,1060)
            pad(p,552,470,0x768557,0.15,0,4)
            for side in [-1.0,1] {
                let q = p+Point(0,side*109)
                part("drum",q,0.17,515,0.41,199,0xb5b7a2)
                part("drum",q,0.58,501,0.2,184,0x347782)
            }
            street(p-Point(295,0),p+Point(295,0),10)
            for side in [-1.0,1] {
                let q = p+Point(side*274,0)
                box(q,0.23,29,9,56,0x879290,0,13)
                box(q,9.23,32,1,60,roof)
            }
            for j in 0..<25 {
                let a = Double(j)*2*Double.pi/25
                part("crown",p+Point(281*cos(a),236*sin(a)),0.16,17,13,17,0x5e7943,0,9)
            }
            if i == 1 {
                street(Point(x,1350),Point(x,1880),12)
                for j in 0..<2 {
                    let q = Point(x+159,1478+Double(j)*219)
                    let lot = SiteModel.streetParking(width:240,depth:194,seed:plan.seed &+ UInt32(j))
                    model.append(lot,at:q.x,q.y,y:0.15)
                    street(q-Point(159,0),q-Point(117,0),11)
                }
            }
        }
        // An earth-coloured strip under the lights reads at flight height.
        for r in plan.runways {
            pad(Point(r.x,r.z),r.length+270,222,0x899558,0.038,0,4)
            for side in [-1.0,1] {
                let z = r.z+side*132
                line(Point(r.start-75,z),Point(r.end+75,z),6,0x697955,0.012)
            }
        }
    }
}
