import Foundation
import simd

// Exercise the real placement and mesh code, entirely outside the gallery.
typealias Edge = PublicSpace.Edge
func boundary(_ p:[Point],_ offsets:[Double])->[Edge] {
    p.indices.map { Edge(a:p[$0],b:p[($0+1)%p.count],margin:offsets[$0%offsets.count]) }
}
func circle(_ walls:[Edge])->(Point,Double) {
    let (p,r)=TrialPlaces.inscribe(walls)!
    var active=0
    for e in walls {
        let u=simd_normalize(e.b-e.a)
        let gap=simd_dot(Point(-u.y,u.x),p-e.a)-e.margin-r
        precondition(gap >= -1e-7)
        if gap<1e-7 {active+=1}
    }
    precondition(active>=3)
    return (p,r)
}
func checkBlocks() {
    let square=[Point.zero,Point(100,0),Point(100,100),Point(0,100)]
    precondition(TrialPlaces.inscribe(boundary(square,[1])) == nil)
    precondition(TrialPlaces.inscribe(boundary([.zero,.zero,Point(50,40)],[0])) == nil)
    precondition(TrialPlaces.inscribe(boundary(Array(square.prefix(3)),[40])) == nil)
    let wedge=[Point.zero,Point(155,0),Point(49,70),Point(0,70)]
    let (c0,r0)=circle(boundary(wedge,[4,7,6,8]))
    var rng=CitySurvey.Random(state:0x668bb2c4)
    for _ in 0..<1000 {
        let angle=rng.draw()*2*Double.pi
        let u=Point(cos(angle),sin(angle)),v=Point(-u.y,u.x)
        let base=Point(2*rng.draw()-1,2*rng.draw()-1)*14900
        func move(_ p:Point)->Point {base+u*p.x+v*p.y}
        let scale=3+30*rng.draw(), setback=scale*0.89*rng.draw()
        let triangle=[Point.zero,Point(3*scale,0),Point(0,4*scale)]
        var canopy=Clearing()
        TrialPlaces.excludeTimber(triangle.map(move),from:&canopy)
        for q in triangle+[Point(scale,scale)] { precondition(canopy.contains(move(q))) }
        precondition(!canopy.contains(move(Point(-90,-90))))
        let (c,r)=circle(boundary(triangle.map(move),[setback]))
        precondition(simd_distance(c,move(Point(scale,scale)))<1e-7)
        precondition(abs(scale-setback-r)<1e-7)
        let (other,s)=circle(boundary(wedge.map(move),[4,7,6,8]))
        precondition(simd_distance(other,move(c0))<1e-7 && abs(s-r0)<1e-7)
    }
    print("2,000 rotated/translated setbacks and three rejection cases passed")
}

func checkModels(_ dir:Directory) {
    typealias Use = TrialPlaces.Use
    let cases:[(Use,Double,Double,Double)] = [
        (.drum,15.2,15.2,9),(.hall,49,36,36),(.deck,44,31,25),(.post,63,44,17),
        (.transfer,63,44,17),(.midway,85,60,63),(.zoo,107,76,19)
    ]
    precondition(Set(cases.map{$0.0})==Set(Use.allCases))
    var rng=CitySurvey.Random(state:0x40c212a3), count=0
    for (use,minW,minD,budget) in cases {
        var silhouettes=Set<Int>()
        for i in 0..<256 {
            let a=i<2 ? Double(i):rng.draw(),b=i<2 ? Double(i):rng.draw()
            let circle=use == .drum
            let w=minW+((circle ? 64:198)-minW)*a
            let d=circle ? w:min(w,minD+(124-minD)*b)
            let h=circle ? 9+196*b:budget
            let site=TrialPlaces(use:use, center:.zero, u:Point(1,0), level:10,
                                 gx:0,gz:0,w:w,d:d,h:h,gap:5,curb:10,seed:rng.state)
            let parts=site.architecture().parts
            precondition(parts==site.architecture().parts)
            precondition(!parts.isEmpty)
            silhouettes.insert(parts.count)
            let meshes=Set(parts.map(\.mesh))
            precondition(meshes.allSatisfy{dir.meshes[$0] != nil},"Missing assets \(meshes.filter{dir.meshes[$0]==nil})")
            switch use {
            case .hall: precondition(meshes.contains("lantern"))
            case .deck: precondition(parts.filter{$0.rise>3}.count>=3)
            case .zoo:
                precondition(meshes.contains("hip") && meshes.contains("roundHouse"))
                precondition(parts.contains{$0.mesh=="surface" && $0.color==0x555959})
            case .post: precondition(meshes.contains("barrel"))
            case .transfer: precondition(meshes.contains("sawtooth"))
            case .midway:
                precondition(meshes.contains("wheelTruss") && meshes.contains("barrel"))
                precondition(parts.filter{$0.mesh=="roundHouse" && $0.color==0xc74737}.count==1)
            case .drum: precondition(meshes.contains("roundHouse"))
            }
            for part in parts {
                precondition([part.y,part.yaw,part.rise,part.width,part.height,part.depth,
                              part.position.x,part.position.y].allSatisfy(\.isFinite))
                precondition(min(part.width,part.height,part.depth)>0)
                let top=part.y+part.height+abs(part.rise)/2
                precondition(top <= h+(circle ? 3:0)+1e-5,"\(use) top \(top) vs \(h)")
                // Decorative eaves and the projecting drum entrance are
                // allowed into the setback. Floorplates must fit the grant.
                if circle {
                    if part.mesh=="roundHouse" {
                        precondition(simd_length(part.position)+part.width/2 <= w/2+1e-6)
                    } else {
                        precondition(simd_length(simd_abs(part.position)+part.extent) <= w/2+2.6)
                    }
                } else {
                    let overhang=part.mesh=="hip" ? 0.16:0
                    // A wheel is an upright truss, not a filled cube. Use
                    // every rendered vertex, including the support struts.
                    let half=part.mesh=="wheelTruss" ? wheelReach*Point(part.width,part.depth):part.extent
                    let r=simd_abs(part.position)+half
                    precondition(r.x<=w/2+overhang+1e-5 && r.y<=d/2+overhang+1e-5,
                                 "\(use) \(part.mesh) extends to \(r), plot \(w) x \(d)")
                }
                count+=1
            }
        }
        precondition(silhouettes.count>1)
    }
    print(cases.count*256,"models,",count,"parts passed bounds, assets and repeatability")
}

func checkPaths(_ source:Directory) {
    var d=source
    let tile=CruiseColumn(0,directory:&d)
    let map=Landscape(directory:d,cruise:tile)
    // Move the entire route as one unit to find an active, dry district.
    let anchor=stride(from:-1000.0,through:1000,by:50).first { x in
        let p=Point(x,110)
        let f=tile.metro.sample(p+tile.origin,elevation:map.ground(p))
        return 0.54*f.density+0.31*f.jobs>0.12
    }!
    let a=Point(anchor-140,0),b=Point(anchor-140,110)
    let c=Point(anchor+140,110),e=Point(anchor+140,0)
    var network=StreetNetworkMap(regional:[])
    for (p,q) in [(a,b),(b,c),(c,e)] {network.append(p,q,.metro)}
    let graph=CitySurvey.Graph(segments:[
        .init(a:a,b:b,road:0,component:0,footpath:false),
        .init(a:b,b:c,road:1,component:0,footpath:false),
        .init(a:c,b:e,road:2,component:0,footpath:false),
        .init(a:a,b:e,road:3,component:0,footpath:true)
    ],occupied:[],components:[])
    for (width,skip,taper) in [(12.8,false,false),(10.0,false,false),(12.8,true,false),
                               (17.2,false,false),(12.8,false,true)] {
        let side=taper ? 7.5:width
        let widths=[side,width,side,2.7]
        let mouths=StreetMouths(graph,widths:widths,network:network)
        var motor=widths, views=[TrialPlan.View]()
        let paths=TrialPaths(tile,map,graph,widths,streets:network,mouths:mouths,
            skip:skip ? [1]:[], access:{_ in 1},motor:&motor,views:&views)
        let lane=width==12.8 && !skip && !taper
        precondition(paths.cycleways.count==(lane ? 1:0))
        precondition(abs(motor[1]-width+(lane ? 4.2:0))<1e-6)
        precondition(paths.footways.count==1 && network.edges.count==3)
        precondition(paths.route(a,e,streets:network)==[a,e])
        precondition(paths.route(a,e,streets:network,cycling:true)==[a,b,c,e])
        precondition(network.route(from:a,to:e)==[a,b,c,e])
    }
    print("Five road cross-sections passed pedestrian shortcut, driving and cycling checks")
}
var (directory,bytes)=try Directory.cruiseAssets(url:URL(fileURLWithPath:"Native/Assets/Port.esk"),seed:28037)
// In cruise the renderer always addresses mesh vertices in this shared
// asset buffer, and only instance data in the tile. Test the actual offsets.
precondition(directory.meshes["bedPlant"]?.offset==directory.meshes["crown"]?.offset)
var wheelReach=Point.zero
for name in ["roundHouse","lantern","wheelTruss"] {
    let mesh=directory.meshes[name]!
    precondition(mesh.count>0 && mesh.count%3==0)
    bytes.withUnsafeBytes { raw in
        let values=raw.baseAddress!.advanced(by:mesh.offset).assumingMemoryBound(to:Float.self)
        for i in 0..<mesh.count {
            let p=values.advanced(by:i*7)
            if name=="wheelTruss" {
                wheelReach=simd_max(wheelReach,simd_abs(Point(Double(p[0]),Double(p[2]))))
            }
            precondition((0..<7).allSatisfy{p[$0].isFinite})
            let n=SIMD3<Float>(p[3],p[4],p[5])
            precondition(abs(simd_length(n)-1)<1e-5)
        }
    }
}
checkBlocks()
checkModels(directory)
checkPaths(directory)

func checkLandings() {
    for i in 0..<128 {
        let a=Double(i)*0.19, u=Point(cos(a),sin(a)), v=Point(-u.y,u.x)
        let p=Point(Double(i)*42-3100,Double(i)*7-820), shore=p-v*105
        let edge=Waterfront.Reach(a:shore-u*25,b:shore+u*25,coast:shore,inland:v,axis:u,length:50)
        let bid=TrialWater.Site(edge:edge,water:0,demand:1,priority:1,curbs:[p])
        var net=StreetNetworkMap(regional:[])
        net.append(p-u*61,p+u*61,.metro)
        net.append(p-u*100,p-u*61,.metro)
        func serves()->Bool {TrialWater.Streets(net,shore:[bid]).through(p)}
        precondition(!serves())
        net.append(p+u*61,p+u*110,.metro)
        precondition(serves())
        precondition(!TrialWater.Streets(net,shore:[bid]).through(p+v*40))
    }
    print("Through streets and dead ends distinguished on 128 rotated coastlines")
}
checkLandings()
