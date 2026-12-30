import Foundation
import simd

extension RegionalRail {
    func emitApproach(_ lane:Approach,kit:inout CivicBatch,regional:Bool = false) {
        let path = lane.route.samples
        for (a,b) in zip(path,path.dropFirst()) {
            let step = b.point-a.point
            let fill = max(0.65,max(a.level-a.ground,b.level-b.ground)+0.4)
            let yaw = -atan2(step.x,step.y), run = simd_length(step), mid = a.point+step/2
            let lip = lane.passenger && run<6 ? 1.45:0.2
            // Stretch the foundation at the same slope as the asphalt.
            // Otherwise the top of a downhill kerb pokes through the bend.
            let grade = (b.level-a.level)/run
            kit.add("block",mid,a.level-fill-grade*lip/2,yaw,lane.passenger ? 12:9,fill,run+lip,
                    0xa19d93,6,rise:grade*(run+lip))
            kit.add("surface",mid,a.level+0.05,yaw,7.3,1,run+0.1,0x525456,5,rise:b.level-a.level)
            if regional {
                // Keep the asphalt continuous but end all three stripes
                // before the receiving street, including on short chords.
                let remaining = lane.route.length-b.distance
                let mouth = min(run,8-remaining)
                if mouth>0 {
                    let u = step/run
                    kit.add("surface",b.point-u*(mouth/2),b.level+0.084-grade*mouth,
                            yaw,7.36,1,mouth+0.07,0x53565a,6,rise:grade*mouth)
                    if mouth+remaining>=7.95 {
                        let right = Point(u.y,-u.x)
                        kit.add("surface",b.point-u*(7.5-remaining)+right*1.75,
                                b.level+0.106-grade*(7.5-remaining),yaw,3.1,1,0.38,0xe6e4d0,6)
                    }
                }
            }
        }
        for i in 1..<(path.count-1) {
            let a = path[i-1], b = path[i], c = path[i+1]
            let slope = (c.level-a.level)/(c.distance-a.distance)
            StationStreets.bend(a.point,b.point,c.point,b.level+0.05,slope,kit:&kit)
        }
    }

    /// Both static track and vehicle paths are emitted from the same pair
    /// of polylines. A goods service takes the outer loading road at yards.
    func emit(map:Landscape,crossings:RailCrossings,bytes:inout Data,directory d:inout Directory) {
        var kit = CivicBatch(), freight = Service(), express = Service()
        let offset = Self.gaugeOffset
        func strip(_ a:Node,_ b:Node,width:Double = 4.64,depth:Double = 0,color:Int = 0x726a61) {
            let v = b.p-a.p, yaw = -atan2(v.x,v.y)
            let distance = simd_length(v)
            if distance<0.01 { return }
            kit.add(depth==0 ? "surface":"block",(a.p+b.p)/2,a.y-depth,yaw,width,max(0.01,depth),
                    distance+0.2,color,depth==0 ? 7:6,rise:b.y-a.y)
        }
        // Metropolitan streets are surveyed later. Do not render a long
        // preliminary drive through the blocks those streets will serve.
        if map.cruise?.procedural != true {
            for lane in approaches { emitApproach(lane,kit:&kit) }
        }
        for shop in shops {
            guard let stop = stops.min(by:{ simd_distance_squared($0.p,shop)<simd_distance_squared($1.p,shop) }) else { continue }
            let yaw = atan2(stop.axis.y,stop.axis.x)
            let key = planKey(shop,map.seed)
            let shade = [0xbfae95,0xd8c9a7,0x997569,0xb6b0a1,0xa4867a][Int(key%5)]
            let datum = map.ground(shop), count = Double(3+key%5)
            let h = 3.2*count
            let base = stop.level-map.ground(stop.p)>7 ? datum+0.25:stop.level-0.04
            kit.add("block",shop+stop.side*6,datum-2,yaw,23,max(1,base-datum+2),39,0xb2ad9f,6)
            kit.add("block",shop,base,yaw,21,4,19,0x50676c,40)
            kit.add("block",shop,base+4,yaw,21.8,h,19.8,shade,19)
            kit.add("block",shop,base+4+h,yaw,22.4,0.66,20.4,0xd1c9bb)
            kit.add("chiller",shop,base+4.66+h,yaw,6,1.6,3.9,0xa0a5a1)
            kit.add("block",shop+stop.side*10.4,base+3.4,yaw,18,0.29,3.7,0x8f5439)
            kit.add("crown",shop+stop.side*19,base,yaw,7.4,10,7.6,0x57713e,9)
        }
        if let first = dock.first {
            for (a,b) in zip(dock,dock.dropFirst()) {
                strip(Node(p:a.p,y:a.y-0.1),Node(p:b.p,y:b.y-0.1),width:5.2,depth:0.66,color:0x918e83)
                strip(a,b)
                let n = max(1,Int(ceil(simd_distance(a.p,b.p)/36)))
                for i in 0..<n {
                    let t = Double(i)/Double(n)
                    let p = a.p+(b.p-a.p)*t, y = blend(a.y,b.y,t)
                    if y>1 { kit.add("block",p,0,0,2.2,y-0.72,2.2,0xa4a39c,6) }
                }
            }
            freight.add(first)
            freight.calls.append(126)
            for node in dock { freight.add(node) }
            let join = dock.last!
            for p in inherited.reversed() where p.y<join.p.y-0.5 {
                freight.add(Node(p:p-Point(offset,0),y:join.y))
            }
            // The original port's four platforms are between pairs of
            // cross streets. Use their actual midpoints as calling points.
            for i in inherited.indices.reversed() {
                express.add(Node(p:inherited[i]+Point(offset,0),y:join.y))
                if [1,13,21,28].contains(i) {
                    let last = express.run.count-1
                    express.calls.append((express.run[last-1]+express.run[last])/2)
                }
            }
        }

        for (index,stop) in stops.enumerated() {
            if stop.half>0 {
                let rail = stop.level
                func point(_ z:Double,_ x:Double) -> Node { Node(p:stop.at(z,x),y:rail) }
                let a = point(-stop.half,-offset), b = point(stop.half,-offset)
                strip(a,b)
                express.add(a)
                if stop.passenger { express.calls.append(express.run.last!+stop.half) }
                express.add(b)
                let c = point(-stop.half,offset), e = point(stop.half,offset)
                strip(c,e)
                freight.add(c)
                if stop.freight {
                    for lane in 1...4 {
                        let x = offset+Double(lane)*5.7
                        var previous = c
                        for sign in [-1.0,1] {
                            // A pair of ladders connects every siding at
                            // both ends. Keep the switch points staggered.
                            for j in 0...10 {
                                let k = sign<0 ? j:10-j
                                let t = Double(k)/10
                                let opening = Double(4-lane)*19
                                let z = sign*blend(225-opening,102,t)
                                let node = point(z,blend(offset,x,fade(0,1,t)))
                                if j != 0 || sign>0 { strip(previous,node) }
                                if lane==4 {
                                    freight.add(node)
                                    if k==10 && sign<0 { freight.calls.append(freight.run.last!+102) }
                                }
                                previous = node
                            }
                        }
                    }
                }
                freight.add(e)
                // A combined freight/passenger terminal can be a through
                // station. Only a physical end of the line needs buffers.
                let end = index==0 ? -1.0:index==stops.count-1 ? 1.0:0
                stop.build(map:map,kit:&kit,end:end)
            }
            guard index<links.count else { continue }
            let route = links[index].route, nodes = route.samples
            // Wet flags describe the preceding segment. Keep 114 m open
            // around mid-channel, including on the new inland rivers.
            // Short creeks need neither in-water piers nor deep trusses.
            let inland = map.cruise?.procedural == true
            var navigation = Set<Int>(), longRiver = Set<Int>(), first = 0
            for j in 1...nodes.count {
                if j<nodes.count && (nodes[j].water || (inland && nodes[j].creek)) { continue }
                if first<j-1 {
                    let center = (nodes[first].distance+nodes[j-1].distance)/2
                    if nodes[j-1].distance-nodes[first].distance>=90 {
                        for k in first+1..<j where nodes[k].creek { longRiver.insert(k) }
                    }
                    for k in first..<j where abs(nodes[k].distance-center)<57 { navigation.insert(k) }
                }
                first = j
            }
            var lastPier = -100.0
            var prevLeft:Node?, prevRight:Node?
            for i in nodes.indices {
                let node = nodes[i], p = node.point
                let delta = nodes[min(nodes.count-1,i+1)].point-nodes[max(0,i-1)].point
                let u = simd_normalize(delta), side = Point(u.y,-u.x)
                let yaw = -atan2(u.x,u.y)
                let l = Node(p:p+side*offset,y:node.level), r = Node(p:p-side*offset,y:node.level)
                freight.add(l); express.add(r)
                defer { prevLeft = l; prevRight = r }
                guard let left = prevLeft, let right = prevRight else { continue }
                let a = nodes[i-1]
                let cut = node.ground>node.level+4, buried = a.ground>a.level+4
                if cut && buried { continue }
                if cut != buried {
                    let entry = cut ? a:node
                    let q = entry.point
                    for x in [-6.0,6] { kit.add("block",q+side*x,entry.level-1,yaw,1.4,8,4.8,0x938e82,6) }
                    kit.add("block",q,entry.level+6.8,yaw,13.6,2.1,5,0x8c887e,6)
                    kit.add("block",q,entry.level-0.1,yaw,10.8,7.1,1,0x191c21)
                }
                strip(left,l); strip(right,r)
                let start = Node(p:a.point,y:a.level-0.1), end = Node(p:p,y:node.level-0.1)
                let gap = node.level-node.ground
                let depth = min(4.5,max(1.38,max(gap,a.level-a.ground)+0.22))
                let deck = depth>4.4
                strip(start,end,width:10.55,depth:deck ? 1.38:depth,color:deck ? 0x898b84:0x877f70)
                if deck {
                    for s in [-1.0,1] {
                        let q = (p+a.point)/2+side*(5.16*s)
                        kit.add("block",q,a.level-0.2,yaw,0.29,0.89,simd_distance(p,a.point)+0.25,
                                0xc9c5b9,rise:node.level-a.level)
                    }
                    if navigation.contains(i) && (node.water || longRiver.contains(i)) {
                        for sign in [-1.0,1] {
                            let beam = side*(sign*5.38)
                            let x = Node(p:a.point+beam,y:a.level+7.5), y = Node(p:p+beam,y:node.level+7.5)
                            strip(x,y,width:0.67,depth:0.69,color:0x565e5b)
                            kit.add("block",p+beam,node.level,yaw,0.52,7.12,0.6,0x57605c)
                            let high = i%2==0
                            let l = Node(p:a.point+beam,y:a.level+(high ? 7:0.6))
                            let r = Node(p:p+beam,y:node.level+(high ? 0.6:7))
                            strip(l,r,width:0.4,depth:0.49,color:0x616964)
                        }
                    }
                    let approach = longRiver.contains(i)
                    if gap>2 && node.distance-lastPier>((node.water || approach) ? 56:34) &&
                        !navigation.contains(i) && (!node.creek || approach) && crossings.deck(p)==nil {
                        kit.add("block",p,node.ground-1,yaw,3.8,gap-0.38,2.75,0x98998d,6)
                        kit.add("block",p,node.level-2.4,yaw,9.8,1,2.9,0xaea99c,6)
                        lastPier = node.distance
                    }
                }
            }
        }
        if let tile = map.cruise, tile.procedural, tile.railWest != nil || tile.railEast != nil {
            let branch = Branch(tile,seed:map.seed)
            branch.emit(express,freight:false,bytes:&bytes,directory:&d)
            branch.emit(freight,freight:true,bytes:&bytes,directory:&d)
            kit.write(to:&bytes,directory:&d)
            return
        }
        let through = stops.first?.role == .boundary && stops.last?.role == .boundary
        express.emit(freight:false,through:through,bytes:&bytes,directory:&d)
        freight.emit(freight:true,through:through,bytes:&bytes,directory:&d)
        kit.write(to:&bytes,directory:&d)
    }
    /// Survey just the neighbouring pass contracts. No neighbour's terrain mesh
    /// or population geometry is built or retained. A bidirectional train owns
    /// a single operating interval on each side of every pass.
    struct Branch {
        let west, east: Int

        init(_ tile:CruiseColumn, seed:UInt32) {
            func span(_ direction:Double,_ edge:Point?) -> Int {
                guard edge != nil else { return 0 }
                for count in 1...64 {
                    let p = tile.origin+Point(direction*Double(count)*CruiseColumn.width,0)
                    let atlas = SettlementAtlas(seed:seed,around:p)
                    let pass = WatershedRoutes(seed:seed,tile:p,atlas:atlas)
                    if (direction<0 ? pass.westRail:pass.eastRail)==nil { return count }
                }
                return 64
            }
            west = span(-1,tile.railWest)
            east = span(1,tile.railEast)
        }

        func emit(_ train:Service,freight:Bool,bytes:inout Data,directory d:inout Directory) {
            guard let run = train.run.last, run>200 else { return }
            let step = freight ? 16.0:20.25, cars = freight ? 5:3
            let duration = freight ? 1920:1260
            let cycle = 2*(west+east+1)*duration
            // Terminate at the centre of the station even when it is a
            // passenger-only terminus and this train has no loading call.
            let a = west == 0 ? max(99,train.calls.first.flatMap { $0<260 ? $0:nil } ?? 99) : 0
            let b = east == 0 ? min(run-99,train.calls.last.flatMap { run-$0<260 ? $0:nil } ?? run-99) : run
            let calls = [a]+train.calls.filter { $0>a+15 && $0<b-15 }+[b]
            let dwell = freight ? 36:20
            let travel = duration-dwell*(calls.count-2)-(west==0 ? dwell/2:0)-(east==0 ? dwell/2:0)
            var timetable = [Double]()
            if west==0 { timetable.append(contentsOf:repeatElement(a,count:dwell/2)) }
            var previous = 0
            for i in 1..<calls.count {
                let x = calls[i-1], y = calls[i]
                let end = Int((Double(travel)*(y-a)/(b-a)).rounded())
                let time = Double(end-previous)
                let ramp = min(20,time/4)
                let entering = i==1 && west>0, leaving = i==calls.count-1 && east>0
                let lead = entering ? Double(cars+1):0, tail = leaving ? Double(cars+1):0
                let speed = (y-x-step*(lead+tail+0.5*ramp*((entering ? 1:0)+(leaving ? 1:0))))/(time-lead-tail-ramp)
                func distance(_ t:Double,_ span:Double) -> Double {
                    let v = span==0 ? 0:step
                    let r = max(0,t-span)
                    return min(span,t)*v+v*r+0.5*(speed-v)*r*r/ramp
                }
                for j in previous..<end {
                    let t = Double(j-previous), left = time-t
                    if t<lead+ramp { timetable.append(x+distance(t,lead)) }
                    else if left<tail+ramp { timetable.append(y-distance(left,tail)) }
                    else { timetable.append(x+distance(lead+ramp,lead)+(t-lead-ramp)*speed) }
                }
                if i<calls.count-1 { timetable.append(contentsOf:repeatElement(y,count:dwell)) }
                previous = end
            }
            if east==0 { timetable.append(contentsOf:repeatElement(b,count:dwell/2)) }
            // Budget turnaround dwell only at termini.
            let actual = timetable.count
            timetable.append(b)
            let colors = [0xaa4c32,0x457c87,0x957355,0x516379,0xe2d1a4,0x984230]
            for car in -cars...cars {
                let locomotive = abs(car)==cars
                let mesh = freight ? (locomotive ? "diesel":"flatcar"):"express"
                let color = freight ? (locomotive ? 0xe5a138:colors[(car+cars)%colors.count]):0xa93428
                let first = west==0 ? 0:-car
                let last = east==0 ? actual:actual-car
                var data = [SIMD4<Float>]()
                for index in first...last {
                    let x = index<0 ? Double(index)*step : index>actual ? run+Double(index-actual)*step:timetable[index]
                    data.append(train.sample(x+Double(car)*step))
                }
                for back in [false,true] {
                    let departure = back ? cycle-west*duration-last:west*duration+first
                    if back { data.reverse() }
                    d.tracks.append(.init(mesh:mesh,tint:color,offset:bytes.store(data),count:data.count,
                        w:freight ? 1:3.08,h:freight ? 1:3.7,d:freight ? 1:19.7,period:Float(cycle),
                        departure:Float(departure)))
                }
            }
        }
    }

}

extension RegionalRail.Stop {
    func build(map:Landscape,kit:inout CivicBatch,end:Double) {
        let angle = -atan2(axis.x,axis.y)
        let ground = map.ground(p)
        let elevated = level-ground>7
        let loadingLoop = map.cruise?.procedural == true && !elevated
        let colors = [0xa94d32,0x416074,0x35808b,0xb79158,0xc9c3ab,0x86463b]
        func add(_ mesh:String,_ run:Double,_ x:Double,_ y:Double,_ w:Double,_ h:Double,
                 _ len:Double,_ color:Int,_ material:Int = 0,_ lod:Int = 0,across:Bool = false) {
            kit.add(mesh,at(run,x),level+y,angle+(across ? .pi/2:0),w,h,len,color,material,lod)
        }
        if elevated {
            add("block",0,-5,-1.58,21,1.47,half*2,0x929486,6)
            // Pave the concourse in short sections, following the ground
            // independently of the level bridge above it.
            for i in -8...8 {
                let z = Double(i*10), center = at(z,-25)
                let a = map.ground(at(z-5,-25)), b = map.ground(at(z+5,-25))
                let cross = map.ground(at(z,-6))-map.ground(at(z,-44))
                kit.add("surface",center,a+0.19,angle,38,1,10.05,0xafa995,52,rise:b-a,bank:cross)
                if i%2==0 {
                    let q = at(z,-36)
                    kit.add("crown",q,map.ground(q)+0.12,angle,8,10,8,0x678036,9)
                    kit.add("bench",q+axis*4,map.ground(q)+0.27,angle,2.4,1.4,1.1,0x776454,0,1)
                }
            }
            for z in stride(from:-90.0,through:90,by:30) {
                let h = level-map.ground(at(z,-4))
                add("block",z,-4,-h-1,4,h,3,0xa7a394,6)
            }
        } else {
            // Retaining walls step with the surveyed ground. Keep their
            // tops level at loading height and their feet below the apron.
            let lo = passenger ? -32.0:-6, hi = freight ? 94.0:7
            let n = Int(ceil(half/15)), span = 2*half/Double(n)
            for k in 0..<n {
                let z = -half+(Double(k)+0.5)*span
                let h = max(1.0,level-min(map.ground(at(z,lo)),map.ground(at(z,hi)),map.ground(at(z)))+1.5)
                // This block supports the platform, including its trees.
                kit.add("block",at(z,(hi+lo)/2),level-h,angle,hi-lo,h-0.13,
                        span+0.01,0x89867e,6,phase:RoadsideTrees.railFooting)
            }
        }
        if passenger {
            let key = planKey(p,map.seed)
            let terminus = end != 0
            let width = (terminus ? 64.0:freight ? 52:38)+Double(key%4)*3
            // Local +Z faces the rails. The front of the hall meets the
            // inner edge of the drop-off lane at offset -22.5 metres.
            let yaw = angle-Double.pi/2
            let hall = SiteModel.station(width:width,depth:9.2,seed:key,terminus:terminus)
            // Bring the hall up to the train doors, with a stair inside
            // the street canopy. Leave the drop-off lane unobstructed.
            add("block",0,-16.9,-0.13,7.2,1.11,width,0xbab4a8,6)
            for i in 0..<6 {
                add("block",0,-22.5+(Double(i)+0.5)/3,-0.13,0.34,1.11*Double(i+1)/6,
                    width*(terminus ? 0.39:0.31),0xd0c7b1,6)
            }
            for sign in [-1.0,1] {
                add("block",sign*width*0.35,-21.17,-0.13,1.35,1.11,width*0.30,0xbab4a8,6)
            }
            hall.emit(to:&kit,center:at(0,-17.9),yaw:yaw,datum:level+0.98)
            if elevated {
                add("block",0,-17.9,-1.58,9.2,1.45,width,0x929486,6)
                for sign in [-1.0,1] {
                    let run = sign*(width/2-4)
                    let h = level-map.ground(at(run,-18))
                    add("block",run,-18,-h-0.5,7.5,max(1,h-0.7),6,0x637877,40)
                    add("block",run,-22.9,-h+3.4,3.3,0.38,7,0x45666a)
                }
            }
            add("block",0,-9,0,8.6,0.98,188,0xc4bfb0,6)
            add("surface",0,-5.12,1.01,0.42,1,187,0xffc854)
            let cover = terminus ? 12.8:8.35
            let roof = SiteModel.platformRoof(length:terminus ? 168:139,depth:cover,
                                              color:0x386c70,terminus:terminus)
            roof.emit(to:&kit,center:at(0,-13.15+cover/2),yaw:yaw,datum:level+0.98)
            for z in stride(from:-63.0,through:63,by:14) {
                add("bench",z+2,-11.8,1.03,2.4,1.38,0.86,0x5f442e,0,1,across:true)
                add("walker",z+4,-7.5,1.01,0.63,1.76,0.64,0x8c4c36,0,1)
            }
            if terminus {
                let run = end*(half-3)
                add("block",run,-RegionalRail.gaugeOffset,0,3.2,1.1,1.6,0x4d5354)
                add("block",run,-RegionalRail.gaugeOffset,1.1,3.4,0.45,1.7,0xc54b33)
            }
            if !elevated {
                let court = SiteModel.stationForecourt(hallWidth:width,seed:key)
                court.emit(to:&kit,center:at(0,-17.9),yaw:angle + .pi/2,datum:level)
                add("surface",0,-27,-0.05,9,1,177,0x605f5b,53)
                for i in 0..<12 where i%3 != 0 {
                    // Parallel drop-off queue at the station kerb. Leave
                    // the centre aisle and its ramp junction unobstructed.
                    add("saloon",Double(i*8-48),-24.5,0.04,1.88,1.5,4.7,colors[i%6],0,1)
                }
            }
        }
        guard freight else { return }
        if let edge = wharf {
            // Slope the service apron down to a level crane pad. Keep
            // the rail yard level and the quay lane under the road limit.
            let ramp = edge-140, drop = min(ramp*0.062,level-Alignment.sea-5)
            let middle = 94+ramp/2
            kit.add("block",at(0,middle),-20-drop/2,angle,ramp,20+level,175,0x908f86,6,bank:-drop)
            add("block",0,edge-23,-level-20,46,level+20-drop,175,0x9f9b91,6)
            kit.add("surface",at(18,middle),level-drop/2+0.06,angle,ramp,1,9,0x555752,53,bank:-drop)
            for row in stride(from:102.0,through:edge-53,by:4) {
                let index = Int((row-102)/4)
                if index%8>5 { continue }
                let base = -drop*(row-94)/ramp
                for lane in -5...5 where lane != 1 && lane != 2 {
                    let z = Double(lane)*13.4
                    let key = planKey(at(z,row),map.seed)
                    for tier in 0..<Int(key%5) {
                        let tint = colors[(Int(key/5)+tier)%6]
                        add("container",z,row,base+Double(tier)*2.61,12.12,2.6,2.44,tint,0,0,across:true)
                    }
                }
            }
            // Align local +X with the track and -Z with open water.
            let crane = SiteModel.quayCrane(large:false,outreach:15)
            for x in [8.0,21] {
                add("block",0,edge-x,-drop,0.38,0.16,170,0x525453)
            }
            // Stay over the holds, clear of the stern superstructure.
            for z in [-27.0,14] {
                crane.emit(to:&kit,center:at(z,edge),yaw:angle + .pi/2,datum:level-drop)
            }
            // The coaster mesh is authored in metres at the waterline.
            // Only berth it where its entire beam is in open water.
            let waterline = Alignment.sea-level
            let deep = stride(from:-65.0,through:65,by:10).allSatisfy { z in
                [3.0,15,27].allSatisfy { map.ground(at(z,edge+$0))<Alignment.sea-2.6 }
            }
            if deep {
                add("coaster",0,edge+15,waterline,1,1,1,0xaf5035)
                for hold in 0..<6 {
                    for row in -3...3 {
                        let z = 27-Double(hold)*12.78, x = edge+15+Double(row)*2.58
                        let key = planKey(at(z,x),map.seed)
                        for tier in 0...Int(key%3) {
                            let tint = colors[(Int(key/7)+tier)%6]
                            add("container",z,x,waterline+8.02+Double(tier)*2.61,12.1,2.59,2.44,tint,0,0,across:true)
                        }
                    }
                }
            }
            for i in -6...6 {
                add("container",Double(i)*12.6,edge-33,-drop,12,2.61,2.46,colors[(i+6)%6],0,0,across:true)
            }
        }
        add("surface",18,73,-0.04,42,1,9,0x595b5b,6)
        let seed = planKey(p,map.seed)
        // Park on the three inner sidings. The service follows the
        // fourth, with the crane and both switch ladders in the clear.
        let shop = SiteModel.railDepot(length:178,seed:seed,subway:false,color:colors[Int(seed%6)],tracks:false)
        shop.emit(to:&kit,center:at(0,RegionalRail.gaugeOffset+1.5*5.7),yaw:angle,datum:level)
        let n = 4+Int((seed>>3)%7)
        for k in 0..<n {
            let z = Double(16*k-8*n+8)-17
            add("flatcar",z,RegionalRail.gaugeOffset+3*5.7,0.1,1,1,1,colors[(k*5+3)%6])
        }
        // Transfer crane straddles the working siding and the first two
        // rows of stacks. A parallel service lane feeds the factory doors.
        for z in [-77.0,58] {
            for x in [22.5,48] {
                add("block",z,x,0,1.56,14.3,2.4,0xd69131)
                add("block",z,x,0,1.9,1.2,10,0x494b49)
            }
            add("block",z,36,14.1,33,1.8,2.2,0xf0ad33)
            add("block",z,29,11.6,4.7,2.5,2.7,0x526369,40)
        }
        for i in 0..<5 {
            for j in 0..<14 {
                let z = Double(j)*13.4-89, x = 31+Double(i)*3.35
                let key = planKey(at(z,x),seed)
                for k in 0..<Int(key%4) {
                    let color = colors[(Int(key/7)+k)%6]
                    add("container",z,x,Double(k)*2.62,12.2,2.59,2.46,color,0,0,across:true)
                }
            }
        }
        if !loadingLoop { add("surface",0,54,-0.02,9,1,410,0x555755,53) }
        // Change the shed spans, roofing and number of doors by tenant.
        for z in [-144.0,-39,76] {
            let key = planKey(at(z,77),seed)
            let h = Double(8+key%8)
            let bays = 2+Int((key>>6)%2)
            let span = Double(bays*22+19)
            let shade = [0x977e69,0x9da394,0x707d7b,0xaba89b][Int((key>>9)%4)]
            // Hold the front loading doors fixed and give the back of
            // each shed a second truck face within the existing apron.
            let center = loadingLoop ? 74.5:78.0, width = loadingLoop ? 22.0:29.0
            add("block",z,center,-0.04,width,h,span,shade,19)
            add("block",z,center,h,width+1,0.63,span+1,0xc7c5bd)
            if key%2==0 {
                add("sawtooth",z,center,h+0.62,width-1,2.5,span-1,0x839895,13)
            } else {
                for dx in [69.0,74,79] { add("block",z,dx,h+0.63,2.7,0.38,span-6,0xa7b9b8) }
            }
            for i in -bays...bays {
                let run = z+Double(i*11)
                add("block",run,63.2,0,0.85,4.9,4.5,0x484e4b)
                if key%2 != 0 { add("chiller",run,84,h+0.65,3,1.8,4,0x9a9990,0,1) }
                if loadingLoop { add("block",run,85.6,0,0.54,4.6,4.3,0x505554) }
                if i%2==0 { add("van",run,60.4,0,2.2,2.4,5.4,0xd9d5c4,0,1,across:true) }
            }
        }
        for sign in [-1.0,1] {
            add("block",sign*190,45,0,7,3.8,12,0x728583,19)
            add("block",sign*190,45,3.8,8.8,0.49,14,0xcac6bc)
            add("surface",sign*146,38,0,19,1,66,0x655f54,53)
            for j in 0..<8 {
                add("van",sign*Double(121+7*j),39,0,2.35,2.75,6.2,colors[j%6],0,1,across:true)
            }
        }
        for i in 0..<3 {
            let z = 139+Double(i*24)
            let x = loadingLoop ? 74.5:79.0
            add("drum",z,x,0,20,11.4,20,0xcac8ba,6)
            add("drum",z,x,10,20.2,0.96,20.2,0x914433)
        }
    }
}
