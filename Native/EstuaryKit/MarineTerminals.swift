import Foundation

/// A straight quay runs along X. The deck extends inland (+Z) from the
/// coping, leaving a wet margin for the *actual*, metre-authored ship mesh.
enum MarineTerminal: String, CaseIterable {
    case feeder, intermodal, deepwater, cruise, cruisePair

    struct Plan {
        let width, depth, water: Double
        let sheds, tracks: Int
        let berths: [Berth]
        var apron: Double { depth-water }
        var quay: Double { water-depth/2 }
    }

    struct Berth {
        let center: Double
        let ship: Ship
        let cranes: [Double]
    }

    enum Ship {
        case coaster, regional, ocean, liner
        // Only the hull stretches. Fill additional holds with whole boxes.
        var scale: SIMD3<Double> {
            switch self {
            case .coaster,.liner: return SIMD3(1,1,1)
            case .regional: return SIMD3(1.4,1.15,1.8)
            case .ocean: return SIMD3(1.8,1.3,2.35)
            }
        }
        var length: Double { (self == .liner ? 238:129)*scale.z }
        var beam: Double { (self == .liner ? 36:22.1)*scale.x }
    }

    var plan: Plan {
        switch self {
        case .feeder:
            return Plan(width:248,depth:222,water:57,sheds:1,tracks:0,
                        berths:[.init(center:0,ship:.coaster,cranes:[-22,15])])
        case .intermodal:
            return Plan(width:448,depth:326,water:72,sheds:2,tracks:2,
                        berths:[.init(center:-32,ship:.regional,cranes:[-54,-7,40])])
        case .deepwater:
            return Plan(width:680,depth:382,water:93,sheds:3,tracks:3,
                        berths:[.init(center:-157,ship:.ocean,cranes:[-76,-18,47]),
                                .init(center:170,ship:.regional,cranes:[-40,31])])
        case .cruise:
            return Plan(width:326,depth:268,water:80,sheds:0,tracks:0,
                        berths:[.init(center:0,ship:.liner,cranes:[])])
        case .cruisePair:
            return Plan(width:626,depth:294,water:85,sheds:0,tracks:0,
                        berths:[.init(center:-154,ship:.liner,cranes:[]),
                                .init(center:154,ship:.liner,cranes:[])])
        }
    }

    func model(seed:UInt32) -> SiteModel {
        let layout = plan
        let top = 4.2
        var scene = SiteModel(width:layout.width,depth:layout.depth,seed:seed)
        scene.box(0,layout.water/2,0,layout.width,top,layout.apron,0x999890,6)
        scene.box(0,layout.quay+0.6,top,layout.width,0.22,1.2,0xd6d0bb)
        let posts = Int(layout.width/13)
        for i in 0..<posts {
            let x = layout.width*((Double(i)+0.5)/Double(posts)-0.5)
            scene.box(x,layout.quay-0.52,0.45,2,3.64,1.2,0x353e40)
            scene.part("drum",x,layout.quay+0.63,top+0.2,0.68,0.75,0.68,0xe79a32)
        }
        for (i,berth) in layout.berths.enumerated() {
            let key = seed &+ UInt32(i)
            let hull = berth.ship, scale = hull.scale
            let off = hull.beam/2+3
            let tint = i==0 ? 0xb14c36:0x23697c
            scene.part(hull == .liner ? "liner":"coaster",berth.center,layout.quay-off,0,
                       scale.x,scale.y,scale.z,tint,0,0,-.pi/2)
            if hull == .liner {
                let hall = SiteModel.cruiseHall(pair:self == .cruisePair,seed:key)
                scene.append(hall,at:berth.center,layout.quay+hall.depth/2,y:top)
            } else {
                let cargo = SiteModel.deckLoad(ship:hull,seed:key)
                scene.append(cargo,at:berth.center,layout.quay-off,y:8.02*scale.y)
                for x in berth.cranes {
                    let crane = SiteModel.quayCrane(large:self != .feeder,outreach:off)
                    scene.append(crane,at:berth.center+x,layout.quay,y:top)
                }
            }
        }
        var apron = SiteModel(width:layout.width,depth:layout.apron,seed:seed)
        if layout.sheds>0 {
            apron.freightYard(layout)
        } else {
            apron.passengerAccess(layout)
        }
        scene.append(apron,at:0,layout.water/2,y:top)
        return scene
    }
}

extension SiteModel {
    /// Origin at the seawall with -Z over the ship. The small version uses
    /// the same rail centres and boom limits as the surveyed 175 m wharf.
    static func quayCrane(large:Bool,outreach:Double) -> SiteModel {
        let h = large ? 38.0:26.0, tail = large ? 39.0:35.0, tip = large ? -56.0:-39.0
        let back = large ? 27.0:21.0, color = large ? 0xd55430:0xe58332
        let steel = 0x39474a, span = large ? 9.0:7.0
        var crane = SiteModel(width:2*span+4,depth:tail-tip,seed:0)
        for side in [-1.0,1] {
            let x = span*side
            for z in [8.0,back] {
                crane.box(x,z,0,5.2,1.9,2.46,steel)
                crane.box(x,z,1.9,2.1,h-2,1.9,color)
            }
            crane.box(x,(8+back)/2,h-3,2.1,2.8,back-6,color)
            crane.box(x,(8+back)/2,8,1.25,1.65,back-6,color)
            crane.box(x,8,h-1,1.3,22,1.4,color)
            // Cable stays from the mast cap to front and rear beams.
            for end in [tip+2,tip*0.47,tail-1] {
                let rise = end<8 ? 18.0:-18.0
                crane.box(x,(8+end)/2,h+11,0.44,0.64,abs(end-8),steel,0,0,0,rise:rise)
            }
            crane.box(x,(tail+tip)/2,h,1.5,2.4,tail-tip,color)
        }
        for z in [tip+0.6,8,back,tail-0.6] {
            crane.box(0,z,h,span*2,2.4,1.2,color)
        }
        crane.box(0,8,h+20,span*2,1.1,1.6,color)
        crane.box(0,back+1,h+2.4,span*1.52,4.4,11,0xefe6cd)
        crane.box(0,-outreach,h-1,span*2+1,1.9,4.1,steel)
        crane.box(span-2,-outreach,h-3.5,2.7,2.6,3.2,0x538090,40)
        for x in [-4.8,4.8] {
            crane.box(x,-outreach,h-9,0.27,8,0.27,steel)
        }
        crane.box(0,-outreach,h-10,12.1,1.1,2.55,0xe9ad34)
        return crane
    }

    private static let freightColors = [0xb74934,0x325977,0x247980,0xd89c40,0x8e3f34,0xd4d0bf,0x487766]
    private mutating func stack(_ x:Double,_ z:Double,tiers:Int,color:Int) {
        for layer in 0..<tiers {
            let paint = Self.freightColors[(color+layer)%Self.freightColors.count]
            part("container",x,z,0.08+Double(layer)*2.61,12.19,2.59,2.44,paint)
        }
    }

    fileprivate static func deckLoad(ship:MarineTerminal.Ship,seed:UInt32) -> SiteModel {
        let columns = Int(6*ship.scale.z), rows = Int(7.4*ship.scale.x)
        var load = SiteModel(width:ship.length,depth:ship.beam,seed:seed)
        var rng = CitySurvey.Random(state:seed ^ 0xc52b179f)
        for i in 0..<columns {
            let x = (Double(i)-Double(columns-1)/2)*12.65-4*ship.scale.z
            let height = 2+Int(rng.draw()*(ship == .coaster ? 2:4))
            for j in 0..<rows {
                let z = (Double(j)-Double(rows-1)/2)*2.61
                load.stack(x,z,tiers:height-Int(rng.draw()*2),color:Int(rng.draw()*7))
            }
        }
        return load
    }

    /// Storage lanes are 6 containers across with a clear transfer strip
    /// beneath one cantilever. A yard crane runs on the two outer lines.
    private static func stackBlock(bays:Int,gantry:Bool,seed:UInt32) -> SiteModel {
        let run = Double(bays)*12.8
        var yard = SiteModel(width:run,depth:27,seed:seed)
        var rng = CitySurvey.Random(state:seed ^ 0x8f4b3453)
        yard.plate(0,-2,run,17.8,0x686961,6,0.05)
        for i in 0..<bays {
            let x = (Double(i)-Double(bays-1)/2)*12.8
            let limit = rng.draw()<0.27 ? 2:5
            let block = Int(rng.draw()*7)
            for j in 0..<6 {
                let z = Double(j)*2.84-9.1
                let tiers = Int(rng.draw()*Double(limit))
                let color = j<3 ? block:Int(rng.draw()*7)
                yard.stack(x,z,tiers:tiers,color:color)
            }
        }
        for z in [-12.0,12] {
            yard.plate(0,z,run,0.35,0xf1c16b,0,0.09)
        }
        if gantry {
            let x = (rng.draw()-0.5)*(run-17)
            for z in [-12.0,12] {
                yard.box(x,z,0.1,9,1.4,1.5,0x384043)
                for sign in [-1.0,1] {
                    yard.box(x+sign*3,z,1,1,14.2,1,0xdb7e30)
                    yard.box(x+sign*3,0,15,1.4,1.9,26,0xf2ae3b)
                }
            }
            yard.box(x,-4,14,6.3,1.5,3.7,0x41545e)
        }
        return yard
    }
}

extension SiteModel {
    fileprivate mutating func freightYard(_ plan:MarineTerminal.Plan) {
        let edge = -depth/2, rear = depth/2
        let cross = rear-57, front = edge+34
        let rearRail = plan.tracks == 0 ? 21.0:27.0
        for z in [8.0,rearRail] {
            box(0,edge+z,0.02,width-5,0.16,0.38,0x525453)
        }
        plate(0,edge+(8+rearRail)/2,width,8,0x646465)
        for z in [front,cross] {
            plate(0,z,width,10,0x565b5b)
            for x in stride(from:12-width/2,through:width/2-12,by:9) {
                plate(x,z,4,0.24,0xe7dfbe,0,0.13)
            }
        }
        for side in [-1.0,1] {
            let x = side*(width/2-5)
            let lane = edge+(8+rearRail)/2
            plate(x,(lane+cross)/2,9,cross-lane,0x565b5b,6,0.09)
            for z in [front,cross] {
                let pole = x-side*7
                box(pole,z+6,0,0.72,24,0.72,0x455556)
                box(pole,z+6,24,4.2,1.4,0.6,0xece9d5)
            }
            let truck = Self.drayage(seed:seed &+ (side<0 ? 5:16))
            append(truck,at:side*width*0.32,front+side*2.5,yaw:side<0 ? .pi:0)
            append(truck,at:side*width*0.24,cross+side*2.5,yaw:side<0 ? .pi:0)
        }
        // Short feeder stacks run parallel to the quay. Deep-water cranes
        // instead work long perpendicular blocks from ship to transfer rail.
        let long = plan.tracks==3
        let across = long ? 18:plan.tracks==0 ? 3:4
        let rows = long ? 1:plan.tracks==0 ? 2:3
        let pitch = (width-20)/Double(across)
        for i in 0..<across {
            let x = pitch*(Double(i)-Double(across-1)/2)
            for j in 0..<rows {
                let row = plan.tracks==0 ? 56+28*Double(j):58+34*Double(j)
                let z = edge+(long ? 103:row)
                let key = seed &+ UInt32(19*j+i)
                let block = Self.stackBlock(bays:long ? 9:plan.tracks==0 ? 5:7,
                                            gantry:(i+j)%3 != 1,seed:key)
                append(block,at:x,z,yaw:long ? .pi/2:0)
            }
        }
        if plan.tracks>0 {
            // Loading tracks enter from the left. Stop blocks leave a
            // road open around the right-hand end of the apron.
            let rail = cross-29
            let run = width-40
            for i in 0..<plan.tracks {
                let z = rail+Double(i-1)*5.9
                plate(-20,z,4.9,run,0x716f67,7,0.15,.pi/2)
                box(run/2-21,z,0.16,1,1.34,3.6,0xb44731)
                if i==1 { continue }
                let cars = Int(run/22)-i
                for j in 0..<cars {
                    let x = 16*Double(j)-run*0.4+Double(i)*7
                    let tint = j==0 ? 0xdd933c:Self.freightColors[(j+i)%7]
                    part(j==0 ? "diesel":"flatcar",x,z,0.21,1,1,1,tint,0,0,.pi/2)
                }
            }
            plate(-20,rail+14,run,9,0x666c6b)
            for side in [-1.0,1] {
                let x = side*run*0.23-20
                for z in [rail-11,rail+20] {
                    box(x,z,0.1,11.4,1.3,1.88,0x3a4442)
                    box(x,z,1.4,2.3,12,1.85,0x36848b)
                }
                box(x,rail+4.5,13.4,3.1,1.9,35,0x3f9294)
                box(x,rail,11.5,4.9,1.9,4,0x465759)
                append(.drayage(seed:seed),at:x,rail+14)
            }
        }
        // Checkpoint, customs office and transfer sheds face one truck court.
        let entry = width/2-32
        plate(entry,rear-26,40,52,0x606567)
        for i in -2...2 {
            let x = entry+Double(i)*7.6
            box(x,rear-20,0.09,1.75,0.23,18,0xc8bfab)
            box(x,rear-20,0.32,1.5,3.1,4,0x355d6f,40)
            box(x,rear-20,3.42,0.65,2.45,1,0x506163)
            box(x,rear-11.8,0.31,1.25,0.96,0.46,0xeab044)
        }
        box(entry,rear-20,5.85,34,1.05,10,0xf1e9d5)
        box(entry,rear-15,5.62,34,0.52,0.3,0xcd663c)
        for i in 0..<2 {
            let truck = Self.drayage(seed:seed &+ UInt32(i))
            append(truck,at:entry+Double(i*15)-11.4,rear-31,yaw:-.pi/2)
        }
        let office = 24-width/2
        box(office,rear-15,0,36,11.9,21,0x5a777c,40)
        box(office,rear-15,11.9,37,0.86,22.5,0xe0dfd5)
        part("chiller",office-10,rear-17,12.76,6,2.1,4,0x959d94)
        append(.parking(width:38,depth:20,seed:seed),at:office,rear-39)
        let space = (width-116)/Double(plan.sheds)
        for i in 0..<plan.sheds {
            let x = 48-width/2+space*(Double(i)+0.5)
            let w = space-12
            box(x,rear-18,0,w,10,30,0xb4a793,6)
            box(x,rear-18,10,w+2,0.72,31,0xe0dfd8)
            part("sawtooth",x,rear-18,10.72,w-2,3.3,29,i==1 ? 0x55828c:0x99aaa7,13)
            let bays = Int(w/10)
            for j in 0..<bays {
                let center = x+10*(Double(j)-Double(bays-1)/2)
                box(center,rear-33,0.1,4.4,4.9,0.48,0x404a4c)
                if j%4==1 {
                    part("van",center,rear-37,0.12,2.3,2.7,6.4,0xede9d7,0,1)
                } else if j%4==3 {
                    append(.drayage(seed:seed &+ UInt32(j)),at:center,rear-42,yaw:-.pi/2)
                }
            }
        }
    }

    private static func drayage(seed:UInt32) -> SiteModel {
        var truck = SiteModel(width:16,depth:2.6,seed:seed)
        truck.box(0,0,0.44,15.8,0.62,2.43,0x393e41)
        truck.box(6.38,0,1.06,3,2.44,2.43,0xe7e6e1)
        truck.box(6.47,0,2.08,3,0.82,2.47,0x315570)
        truck.part("container",-1.6,0,1.06,12.19,2.59,2.44,freightColors[Int(seed%7)])
        for x in [-6.2,-4.7,3.6,6.6] {
            truck.box(x,0,0.08,1.06,0.95,2.57,0x30383b,0,1)
        }
        return truck
    }
}

extension SiteModel {
    /// Arrivals and baggage stay beneath a glazed departures floor. Each
    /// boarding bridge crosses the provision lane above the delivery vans.
    fileprivate static func cruiseHall(pair:Bool,seed:UInt32) -> SiteModel {
        var hall = SiteModel(width:290,depth:100,seed:seed)
        let white = 0xe7e8db, blue = 0x3d6d80
        let accent = seed & 1==0 ? 0xca683a:0x328480
        let span = pair ? 171.0:143.0
        hall.plate(0,3,span+9,57,0xc6c2b0,52)
        hall.box(0,2,0,span,6.6,47,0xb2ab96,6)
        hall.box(0,2,6.6,span+2,0.75,49,white)
        hall.box(0,2,7.35,span,7.2,47,blue,2)
        hall.box(0,2,14.55,span+4,0.8,51,white)
        let bays = pair ? 7:5
        let pitch = span/Double(bays)
        for i in 0..<bays {
            let x = pitch*(Double(i)-Double(bays-1)/2)
            let h = pair ? 5.4:8.6-abs(Double(i)-2)*1.6
            hall.part("trainhall",x,2,15.35,53,h,pitch-2,white,0,0,.pi/2)
            // The existing thin vault contains coincident inside and
            // outside faces. Cap it with a continuous skin and rooflight
            // strips, retaining its trusses and shade underneath.
            let radius = 0.49*(pitch-2)
            for j in 0..<12 {
                let a = Double(j) * .pi/12, b = Double(j+1) * .pi/12
                let left = radius*cos(a), right = radius*cos(b)
                let ya = h*(0.28+0.7*sin(a)), yb = h*(0.28+0.7*sin(b))
                let glass = (5...6).contains(j)
                let finish = glass ? blue:j%3==1 ? 0xc4d0cd:white
                hall.box(x+(left+right)/2,2,15.38+(ya+yb)/2,53.1,0.36,left-right+0.04,
                         finish,0,0,.pi/2,rise:yb-ya)
            }
            hall.box(x+pitch/2-1.1,2,15.35,1.6,0.36,47,blue)
            hall.box(x,25.6,0.2,pitch-2,6.15,0.6,blue,2)
            hall.box(x,26.2,6.7,pitch-2,0.65,0.4,accent)
        }
        hall.box(0,29,5.5,span-2,0.74,8,white)
        for x in stride(from:6-span/2,through:span/2-6,by:12) {
            hall.part("drum",x,31.8,0.1,0.6,5.4,0.6,0x697171)
        }
        for side in [-1.0,1] {
            let gate = side*38
            hall.box(gate,-37.5,7.35,5.6,3.9,32.6,blue,40)
            hall.box(gate,-37.5,11.25,6.2,0.48,32.6,white)
            hall.box(gate,-44,0,7.5,11.4,6,0x6c8c90,2)
            hall.box(gate,-44,11.4,8,0.7,6.5,accent)
            let x = side*(span/2+22)
            hall.box(x,0,0,43.9,7.3,33,0x918d81,6)
            hall.part("sawtooth",x,0,7.3,44,2.45,33,0xb5c7c7,13)
            for i in -2...2 {
                let bay = x+Double(i)*7
                hall.box(bay,-16.5,0,4.1,4.45,0.4,0x485152)
                if i%2==0 {
                    hall.part("van",bay,-21,0.08,2.2,2.43,5.8,white,0,1)
                }
            }
            // Staff and dock services occupy the ends of the loading court.
            let annex = side*136
            hall.box(annex,0,0,13.5,6.4,21,0x61858b,40)
            hall.box(annex,0,6.4,14.8,0.65,22,white)
            hall.part("chiller",annex,3.5,7.05,4,1.5,6,0x929795)
            hall.box(annex,-12,3.3,8,0.47,3,accent)
            hall.part("van",annex,-17.1,0.1,2.35,2.62,6,white,0,1)
            // A sheltered refuge separates taxis and coaches.
            hall.plate(side*48,45,83,6,0xcfc7b4,52,0.2)
            for i in 0..<4 {
                let stop = side*Double(18+i*19)
                hall.box(stop,45,3.85,14,0.43,4,white)
                for p in [-5.0,5] { hall.box(stop+p,45,0.2,0.4,3.65,0.4,blue) }
                hall.part("bench",stop,46,0.21,2.8,1.45,0.86,0x82644f,0,1)
                if i != 2 {
                    hall.part("coach",stop,50.3,0.18,2.52,3.56,12.5,i==1 ? accent:white,0,0,.pi/2)
                }
                hall.part("saloon",stop,35,0.18,1.88,1.6,4.6,0xe6a942,0,1,-.pi/2)
            }
            for i in 0..<6 {
                let x = side*Double(14+i*10)
                hall.part("walker",x,29,0.12,0.62,1.76,0.6,i%2==0 ? blue:accent,0,1)
            }
        }
        return hall
    }

    fileprivate mutating func passengerAccess(_ plan:MarineTerminal.Plan) {
        let edge = -depth/2
        // Continuous provisioning lane with return legs at both ends.
        plate(0,edge+17,width,9,0x6a6d68)
        plate(0,edge+94,width,26,0x545d5f)
        plate(0,edge+117,width,9,0x606767)
        if plan.berths.count==2 {
            // The link passes above the 9.75 m baggage roofs.
            box(0,edge+47,10.1,137,4.5,8,0x508189,40)
            box(0,edge+47,14.6,137,0.55,9,0xe5e1d5)
            for x in [-17.0,17] { box(x,edge+47,0,2,10.1,4,0x8b9391) }
        }
        for side in [-1.0,1] {
            plate(side*(width/2-7),edge+67.5,9,101,0x575e61,6,0.1)
        }
        for (index,berth) in plan.berths.enumerated() {
            let x = berth.center, key = seed &+ UInt32(index)
            for i in -5...5 {
                plate(x,edge+94+Double(i)*2,6,0.75,0xe7e1c8,0,0.2)
            }
            let street = depth-117
            plate(x,depth/2-street/2,14,street,0x575f61,5,0.1)
            let pair = plan.berths.count==2
            let hotel = Self.hotel(width:90,depth:pair ? 71:58,seed:key,streetFloors:pair ? 10:7)
            let sign = index==1 ? -1.0:1.0
            append(hotel,at:x+sign*66,edge+121.5+hotel.depth/2)
            let park = Self.streetParking(width:116,depth:pair ? 74:61,seed:key)
            append(park,at:x-sign*72,edge+121.5+park.depth/2)
            // A shaded walk leads from the hotel garden to the crossing,
            // with a second band of trees outside the long-stay lot.
            let run = depth-123
            let garden = x+sign*132, middle = depth/2-run/2
            plate(garden,middle,32,run,0x809657,4)
            plate(garden,middle,4,run,0xd6c9b3,52,0.15)
            plate(x-sign*141,middle,14,run,0x809657,4)
            let trees = Int(run/9)
            for i in 0..<trees {
                let row = edge+123+(Double(i)+0.5)*run/Double(trees)
                let size = 6.8+Double(i%3)
                part("crown",x-sign*141,row,0.1,size,9,size,0x577642,9)
                for dir in [-1.0,1] {
                    part("crown",garden+dir*8,row,0.1,size,10,size,i%2==0 ? 0x668343:0x587c46,9)
                }
                if i%2==1 { part("bench",garden+3,row,0.11,2.8,1.36,0.86,0x86644f,0,1,.pi/2) }
            }
            for dir in [-1.0,1] {
                let garden = x+dir*113
                plate(garden,edge+73,39,12,0x849953,4)
                for i in 0..<4 {
                    let at = garden+Double(i)*9-13.5
                    part("fanpalm",at,edge+73,0.12,7,10.2,7,0x577c40,9)
                }
                for i in 0..<12 {
                    let at = x+dir*Double(13+i*11)
                    part("fanpalm",at,edge+109.6,0.1,5.5,7+Double(i%3),5.5,0x58844a,9)
                }
            }
        }
    }
}
