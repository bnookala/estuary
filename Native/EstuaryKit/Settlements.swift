import Foundation
import simd

private struct Tile: Hashable {
    let mesh: String
    let i, j, level: Int
}
private struct Gates {
    let west, east, north, south: Point
}
private struct Survey {
    var cols, rows: Int
    var w, d: Double
    var offset = 0.0
    init(_ n: Int,_ m: Int,_ pitch: Double,_ depth: Double,_ shift: Double = 0) {
        cols = n; rows = m; w = pitch; d = depth; offset = shift
    }
}
private func offset(_ p: Point,_ angle: Double,_ x: Double,_ z: Double) -> Point {
    p + Point(x*cos(angle)-z*sin(angle),x*sin(angle)+z*cos(angle))
}
private func lerp(_ a: Point,_ b: Point,_ t: Double) -> Point { a+(b-a)*t }
private let linen = 0xe1dbc6, iron = 0x45545a, asphalt = 0x565a5e, light = 0xd4c7ad

/// Survey and develop each site as a graph of shared street corners. Avoid
/// order dependence between districts by restarting their random streams.
final class Settlements {
    let map: Landscape
    private var s: Directory.Stop
    private var state: UInt32 = 0
    private var batches: [Tile:[Float]] = [:]
    private var order = [Tile]()
    private var drives = [(Point,Point,Double,Double)]()
    private var links = [Point:Set<Point>]()
    private var id: String { s.family }
    private var snow: Bool { s.geo=="snow" }
    private var sand: Bool { s.geo=="desert" }
    private var steep: Bool { s.geo=="mountains" }
    private(set) var buildings = 0
    private(set) var streets = 0
    private(set) var waterSpans = 0

    init(map: Landscape) {
        self.map = map
        s = map.sites[0]
    }
    private func rand() -> Double {
        state &+= 0x6d2b79f5
        var t = state
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14))/4294967296
    }
    private func color(_ a: [Int]) -> Int { a[Int(rand()*Double(a.count))] }
    private func part(_ mesh: String,_ p: Point,_ y: Double,_ w: Double,_ h: Double,_ d: Double,
                      _ tint: Int,_ kind: Int = 0,_ level: Int = 0,_ angle: Double = 0,
                      _ rise: Double = 0,_ left: Double = 0,_ right: Double = 0) {
        let tile = Tile(mesh:mesh,i:Int(floor(p.x/1024)),j:Int(floor(p.y/1024)),level:level)
        if batches[tile] == nil { order.append(tile) }
        let c = SIMD3<Float>(Float(tint >> 16),Float((tint >> 8)&255),Float(tint&255))/255
        let data: [Float] = [Float(p.x),Float(y),Float(p.y),Float(angle),Float(w),Float(h),Float(d),Float(kind),
                             c.x,c.y,c.z,Float(rand()),Float(left),Float(right),Float(rise),0]
        batches[tile,default:[]].append(contentsOf:data)
    }
    private func line(_ a: Point,_ b: Point,_ w: Double,_ y: Double,_ end: Double,_ tint: Int,
                      _ kind: Int,_ h: Double = 0,_ extra: Double = 0) {
        let dir = b-a
        part(h>0 ? "block":"surface",(a+b)/2,y,w,h>0 ? h:1,simd_length(dir)+extra,tint,kind,0,-atan2(dir.x,dir.y),end-y)
    }
    private func tree(_ p: Point,_ h: Double,_ level: Int = 1) {
        let y = map.ground(p)
        if y<0.12 || y>1330 { return }
        let conifer = snow || steep || (s.geo=="hills" && rand()<0.54)
        let palm = sand || (s.geo=="beach" && rand()<0.55)
        let mesh = conifer ? "spruce":palm ? "fanpalm":"crown"
        let leaves = snow ? [0xb6c7c7,0x8a9c96,0x537169] : conifer ? [0x2f5443,0x3a5941,0x234d40] :
                           [0x74894a,0x53763f,0x466338,0x36543b,0x657d47]
        let w = (conifer ? 0.42:0.72)*h
        part(mesh,p,y-0.34,w,h,w,color(leaves),9,level,rand() * .pi)
    }
    private func road(_ a: Point,_ b: Point,_ w: Double) {
        links[a,default:[]].insert(b)
        links[b,default:[]].insert(a)
        streets += 1
        let start = s.elevation(a), end = s.elevation(b), narrow = w<6
        let curb = snow ? 0xd6dbd9:sand ? 0xb2a07e:0xaca99c
        let lift = w>12 ? 0.24:narrow ? 0.174:0.205
        line(a,b,w+(narrow ? 1.1:4.5),start+0.128,end+0.128,curb,6,0,w)
        line(a,b,w,start+lift,end+lift,narrow ? 0x9d9081:asphalt,narrow ? 6:5,0,w*0.95)
        if narrow { return }
        if rand()<0.053 { drives.append((a,b,start+0.26,end+0.26)) }
        let yaw = atan2(b.y-a.y,b.x-a.x), length = simd_distance(a,b)
        if w>10 || rand()<0.45 {
            for k in stride(from:16.0,to:length-10,by:37) {
                let q = offset(a,yaw,k,w/2+1.3)
                part("lamp",q,s.elevation(q)+0.12,1.2,7,1.17,iron,0,2,yaw)
            }
        }
    }

    @discardableResult
    private func house(_ p: Point,_ angle: Double,_ w: Double,_ d: Double,_ floors: Int,
                       _ style: String,_ step: Double = 0,_ tint: Int? = nil) -> Double {
        let tower = style=="tower", home = style=="gable" || style=="hip"
        let walls = sand ? [0xf0d5ac,0xd6ac7c,0xc78655,0xe5b47d] :
            tower ? [0x63959a,0x6d8792,0x48727c,0x6e8eaf,0x456e86] :
            id=="lane_grid" ? [0xa05c42,0xbc7961,0x945d4c,0xc78d6f,0xa6725c] :
            [0xe4ddcc,0xc1b39e,0xe9d7bd,0xd5cfc8,0xbfaa99,0xc8c5b7,0xd9bfb1]
        let facade = tint ?? color(walls)
        let h = Double(floors)*(tower ? 3.5:3.19)
        let rise = abs(s.grade)*(abs(w*sin(angle))+abs(d*cos(angle)))
        let y = s.elevation(p)+0.17+rise/2+step
        let kind = tower ? 2:home ? 12:id=="lane_grid" ? 1:19
        buildings += 1
        if step==0 { part("block",p,y-rise-0.19,w+0.26,rise+0.19,d+0.26,0x968e82,6,0,angle) }
        part("block",p,y,w,h,d,facade,kind,0,angle)
        if home {
            let warm = sand || steep || s.geo=="islands" || s.geo=="beach"
            let roof = snow ? 0xe9edf1 : warm ? color([0xc16d4a,0x934a39,0xb45b42]) : color([0x655f5a,0x625c5c,0x82726b,0x595d62])
            part(style,p,y+h,w+0.86,snow ? 4:3.19,d+1,roof,3,0,angle)
            if rand()<0.61 { part("block",offset(p,angle,w/4,d*0.17),y+h,1,3.8,1.26,0x965f4e,1,1,angle) }
        } else {
            part("block",p,y+h,w+0.44,0.51,d+0.44,snow ? 0xe8eff4:sand ? 0xdfbd93:linen,6,0,angle)
            if w>9 && d>9 { part("roofplant",p,y+h+0.51,w-0.4,1.5,d-0.4,facade,0,1,angle) }
            if tower && floors>23 {
                part("block",p,y+h+0.51,w*0.64,4.9,d*0.67,iron,2,0,angle)
                if rand()<0.4 { part("spire",p,y+h+5.4,1.7,15,1.7,linen,0,0,angle) }
            }
        }
        func front(_ depth: Double) -> Point { offset(p,angle,0,d/2+depth) }
        if style=="shop" || style=="podium" {
            part("block",front(0.12),y,w-0.23,3.2,0.36,0x4d6a71,14,1,angle)
            part("awning",front(1.2),y+2.9,w*0.85,0.76,2.2,color([0x28746f,0xb45232,0xd99f46]),0,2,angle)
        } else if style=="arcade" {
            part("arcade",front(1.4),y,w,4.3,2.6,facade,0,1,angle)
        } else if step==0 && w>5 {
            part(home ? "porch":"lobby",front(0.75),y,min(4.2,w*0.55),2.98,1.55,linen,0,2,angle)
        }
        if style=="slab" || steep || (tower && s.geo=="coast") {
            for j in stride(from:2,to:floors,by:tower ? 3:2) {
                part("balustrade",front(0.83),y+Double(j)*3.19,w*0.82,1.8,1.7,linen,0,1,angle)
            }
        }
        return h
    }
    private func park(_ c: Point,_ w: Double,_ d: Double,_ plaza: Bool = false) {
        let y = s.elevation(c)
        if s.grade==0 {
            let tint = snow ? 0xe1ebea:plaza ? 0xc9bda9:sand ? 0xb69d61:0x859c61
            part("surface",c,y+0.089,w,1,d,tint,plaza ? 6:4)
            for k in [-1.0,1] {
                line(c-Point(w/2,d*0.4*k),c+Point(w/2,d*0.4*k),2.76,y+0.105,y+0.105,light,6)
            }
            if plaza {
                part("drum",c,y+0.117,11,1.17,11,0xe6dac0)
                part("drum",c,y+1.29,9,0.12,9,0x4c9b9c)
                part("spire",c,y+1.4,1.4,5,1.4,linen)
            }
        }
        for _ in 0..<(plaza ? 8:19) {
            let p = c+Point((rand()-0.5)*w*0.88,(rand()-0.5)*d*0.88)
            if simd_distance(p,c)>7 { tree(p,6+rand()*9) }
        }
    }

    private func frontage(_ poly: [Point],_ index: Int,_ density: Double,_ shops: Bool) {
        let a = poly[index], b = poly[(index+1)%4], yaw = atan2(b.y-a.y,b.x-a.x)
        let lanes = id=="lane_grid", length = simd_distance(a,b)
        let pitch: Double = steep ? 12:lanes ? 10:shops ? 15:density>0.59 ? 26:21
        let count = max(1,Int((length-18)/pitch)), lot = (length-18)/Double(count)
        let detached = !shops && density<0.54 && !lanes
        let margin = lanes ? 8.0:10
        let xAxis = Point(cos(yaw),sin(yaw)), zAxis = Point(-sin(yaw),cos(yaw))
        for i in 0..<count {
            if !shops && rand()>0.85+0.14*density { continue }
            let w = min(42,lot*(detached ? 0.68:steep ? 0.98:0.94))
            let d = (lanes ? 13.0:steep ? 14:21)*(0.72+0.27*rand())
            let p = offset(a,yaw,9+(Double(i)+0.5)*lot,margin+2+d/2+(detached ? 2:0))
            // Keep all four corners of the rotated lot inside the block.
            let fits = poly.indices.allSatisfy { j in
                let side = poly[(j+1)%4]-poly[j]
                let n = simd_normalize(Point(-side.y,side.x))
                let span = abs(simd_dot(xAxis,n))*w/2 + abs(simd_dot(zAxis,n))*d/2
                return simd_dot(n,p-poly[j])-span >= margin-0.2
            }
            if !fits { continue }
            let tower = density>0.81 && ["station_chain","survey_grid","stitched_grids","basin_corridors"].contains(id) && rand()<0.36
            var floors = detached ? 1+Int(rand()*2):Int(2+density*4+rand()*3)
            if tower { floors = Int(7+density*(5+rand()*(id=="stitched_grids" ? 13:25))) }
            let style = tower ? "tower":shops ? "shop":detached || snow ? (rand()<0.5 ? "gable":"hip"):steep ? "slab":"flat"
            house(p,yaw + .pi,w,d,floors,style)
            if detached || rand()<0.55 { tree(offset(p,yaw,w*0.32,d/2+3.4),6+7*rand()) }
            if detached && w>11 {
                let drive = offset(p,yaw,w*0.27,-d/2-3.5)
                part("saloon",drive,s.elevation(drive)+0.1,1.9,1.5,4.3,color([iron,linen,0xb46e44]),0,2,yaw)
            }
        }
    }

    private func develop(_ q: [Point],_ plan: Survey,_ col: Int,_ row: Int) {
        let a = q[0], b = q[1], c = q[2], d = q[3], w = plan.w, depth = plan.d
        let p = (a+c)/2, rel = p-s.center
        let chain = ["station_chain","high_streets","basin_corridors"].contains(id)
        let spacing = id=="high_streets" ? 1120.0:id=="basin_corridors" ? 1470:990
        let dx = chain ? rel.x-spacing*min(1,max(-1,(rel.x/spacing).rounded())):rel.x
        let distance = hypot(dx,rel.y*(chain ? 1.65:1))
        let density = min(1,max(0.12,1.09-distance/(chain ? 608:850)+(rand()-0.5)*0.16))
        if a.y==b.y && c.y==d.y {
            let urban = density>0.52 || id=="lane_grid" || id=="terraced_towers"
            let base = snow ? color([0xd4dee6,0xebece8]):sand ? color([0xc7a779,0xccb287]) :
                urban ? color([0xa49f94,0xa09d94,0x9d998f]):color([0x78875b,0x81905b,0x8c9b67])
            part("surface",Point((a.x+b.x)/2,p.y),s.elevation(a)+0.055,b.x-a.x,1,d.y-a.y,base,6,0,0,
                 s.elevation(d)-s.elevation(a),d.x-a.x,c.x-b.x)
        }
        switch id {
        case "courtyard_blocks":
            if rand()<0.1 { park(p,w-22,depth-22,true); return }
            let x = w/2-19, z = depth/2-19, f = 3+Int(rand()*4)
            house(p-Point(0,z),.pi,2*x+12,14,f,"arcade")
            for k in [-1.0,1] {
                house(p+Point(k*(x/2+5),z),0,x-1,14,f,"arcade")
                house(p+Point(k*x,0),-k * .pi/2,2*z-15,14,f-1,"flat")
            }
            park(p,2*x-20,2*z-20,rand()<0.23)
            return
        case "garden_estates":
            park(p,w-26,depth-26)
            if (col==0 && row==0) || rand()<0.2 {
                house(p,0,w*0.69,34,3,"arcade")
            } else {
                let tint = color([0xe5e2d5,0xe9dabb,0xc7d6cc,0xe6c7b4])
                for k in [-1.0,1] {
                    house(p+Point(k*(w/2-28),0),k * .pi/2,depth*0.52,24,8+Int(rand()*19),"slab",0,tint)
                    let n = rand()<0.5 ? 2:1
                    for i in 0..<n {
                        let x = (Double(i)-Double(n-1)/2)*43
                        house(p+Point(x,k*(depth/2-30)),k>0 ? .pi:0,29,27,9+Int(rand()*17),"slab",0,tint)
                    }
                }
            }
            return
        case "terraced_towers":
            if rand()<0.18 { park(p,w*0.72,depth*0.69); return }
            let weight = exp(-pow(Double(col)*0.23,2)-pow(Double(row)*0.41,2))
            if rand()>weight+0.39 {
                for k in [-39.0,0,39] { house(p+Point(k,0),0,28,46,3+Int(rand()*7),"slab") }
            } else {
                let h = house(p,0,w-27,depth-26,2+Int(rand()*4),"podium")
                let n = rand()<0.63 ? 3:2
                let tint = color([0xa9bbc1,0xbfc8c4,0x7797a2,0xe2d6cb,0x64909a])
                for i in 0..<n {
                    let x = (Double(i)-Double(n-1)/2)*(w-35)/Double(n)
                    let f = 12+Int(rand()*23+weight*27)
                    let base = h+0.56+abs(s.grade)*(depth*0.54-26)/2
                    house(p+Point(x,0),0,min(21+12*rand(),(w-49)/Double(n)),depth*0.46,f,
                          rand()<0.48 ? "tower":"slab",base,tint)
                }
            }
            return
        default: break
        }
        let boulevard = id=="boulevard_cuts", survey = id=="survey_grid"
        if ((boulevard || survey) && col==row) || (boulevard && col == -row-1) {
            let u = col==row ? a:b, v = col==row ? c:d
            road(u,v,boulevard ? 27:16)
            let yaw = atan2(v.y-u.y,v.x-u.x)
            for k in [-1.0,1] {
                let center = offset(p,yaw,0,25*k)
                house(center,yaw+(k>0 ? .pi:0),boulevard ? 53:31,14,4+Int(4*rand()),"arcade")
                for r in [-12.0,12] { tree(offset(center,yaw,r,k*14),9) }
            }
            return
        }
        let middle = row==0 || row == -1
        if (survey && col == -2 && abs(row)<3) || rand()<0.057 ||
            (id=="high_streets" && distance>762 && rand()<0.75) ||
            (id=="station_chain" && middle && abs(dx)<95) {
            park(p,w*0.69,depth*0.63,density>0.63)
            return
        }
        if id=="basin_corridors" && abs(row)>3 && rand()<0.42 {
            let plant = p-Point(0,9)
            let h = house(plant,0,w*0.69,depth*0.41,2,"flat",0,0xaab1bc)
            part("sawtooth",plant,s.y+h+0.59,w*0.69,3.1,depth*0.41,0x889192,13)
            for k in -3...3 {
                part("container",p+Point(Double(k)*6,depth/4),s.y+0.2,12,2.6,2.48,color([0x965448,0x456081]),0,1,.pi/2)
            }
            return
        }
        if id=="lane_grid" {
            frontage(q,0,density,row%2==0)
            frontage(q,2,density,row%2 != 0)
            let u = (a+d)/2, v = (b+c)/2
            line(u,v,3.2,s.y+0.18,s.y+0.18,0x968b7f,6)
            for k in 1..<8 where rand()<0.55 {
                house(lerp(u,v,Double(k)/8)+Point(0,6),.pi,14,7,1+Int(rand()*2),"flat")
            }
        } else {
            let retail = (middle && (id=="high_streets" || id=="harbour_fingers")) || density>0.68
            frontage(q,0,density,retail)
            frontage(q,2,density,retail)
            if steep {
                for k in 12...22 {
                    let pos = lerp((a+b)/2,(d+c)/2,0.17+0.66*Double(k)/34)
                    part("block",pos,s.elevation(pos)-0.23,3.4,0.52,3.2,0xbdb5a4,6,1)
                }
            }
            for _ in 0..<4 { tree(lerp((a+d)/2,(b+c)/2,0.16+rand()*0.68),6+rand()*9) }
        }
    }

    private func survey(_ plan: Survey) -> Gates {
        let n = plan.cols, m = plan.rows, phase = rand() * .pi, skew = blend(0.21,0.36,rand())
        func corner(_ i: Int,_ j: Int) -> Point {
            let x = Double(i-n/2)*plan.w, z = Double(j-m/2)*plan.d
            let v: Point
            switch id {
            case "stitched_grids": v = Point(x+max(0,x/1190)*z*skew,z-max(0,x)*skew*0.56)
            case "hillside_steps": v = Point(x+z*0.115,z+55*sin(x*0.0028+phase))
            case "high_streets": v = Point(x+z*0.09,z+152*sin(x*0.0027+phase)+34*sin(x*0.0069+phase))
            case "station_chain": v = Point(x+sin(z*0.007)*46,z+sin(x*0.006+phase)*38*min(1,abs(z)/115))
            case "basin_corridors": v = Point(x+55*sin(z*0.005+phase),z)
            default: v = Point(x+plan.offset,z)
            }
            return s.center+v
        }
        func settled(_ i: Int,_ j: Int) -> Bool {
            if i<0 || j<0 || i>=n || j>=m { return false }
            if i==n/2 || i==n/2-1 || j==m/2 || j==m/2-1 { return true }
            let x = (2*Double(i)+1)/Double(n)-1, z = (2*Double(j)+1)/Double(m)-1
            let rim = 0.09*cos(Double(i)*1.23+phase)+0.084*sin(Double(j)*2.09+phase*2)
            switch id {
            case "high_streets","station_chain","basin_corridors":
                return abs(z)<0.37+0.56*abs(cos(x*4.59))+rim-0.18*x*x
            case "terraced_towers": return z>0.26*sin(x*6+phase)-0.68 && z<0.84+rim
            default: return x*x+z*z<0.94+rim+0.12*cos(phase+x*4+z*2)
            }
        }
        // Grow from the central crossing. Eroded outliers with no access stay fields.
        var used = Set<SIMD2<Int>>(), pending = [SIMD2(n/2,m/2)]
        let directions = [SIMD2(1,0),SIMD2(-1,0),SIMD2(0,1),SIMD2(0,-1)]
        while let p = pending.popLast() {
            if settled(p.x,p.y) && used.insert(p).inserted {
                for dir in directions { pending.append(p &+ dir) }
            }
        }
        func occupied(_ i: Int,_ j: Int) -> Bool { used.contains(SIMD2(i,j)) }
        for j in 0...m {
            for i in 0...n {
                let a = corner(i,j)
                if occupied(i-1,j) || occupied(i-1,j-1) {
                    var width = j==m/2 || j%6==0 ? 16.0:8
                    if id=="lane_grid" && j%2==1 { width = 5 }
                    road(corner(i-1,j),a,width)
                }
                if occupied(i,j-1) || occupied(i-1,j-1) { road(corner(i,j-1),a,i==n/2 || i%5==0 ? 15:8) }
            }
        }
        for j in 0..<m {
            for i in 0..<n where occupied(i,j) {
                develop([corner(i,j),corner(i+1,j),corner(i+1,j+1),corner(i,j+1)],plan,i-n/2,j-m/2)
            }
        }
        if id=="station_chain" {
            let a = corner(0,m/2), b = corner(n,m/2)
            line(a,b,10.6,s.y+7.32,s.y+7.32,iron,6,1.4)
            for k in [-2.4,2.4] {
                line(a+Point(0,k),b+Point(0,k),4.71,s.y+8.77,s.y+8.77,0x63605c,7)
            }
            for i in 0..<n {
                for t in [0.25,0.75] {
                    part("block",lerp(corner(i,m/2),corner(i+1,m/2),t),s.y,3,7.46,3,light)
                }
            }
            for i in [4,12,20] {
                let q = corner(i,m/2)
                for k in [-11.0,11] { part("block",q+Point(0,k),s.y,98,9.2,11,0x727676,14) }
                part("trainhall",q,s.y+9.2,127,13,35,0xadc9ca)
            }
        } else if id=="boulevard_cuts" {
            for i in [3,7,11] {
                let q = corner(i,i)
                part("drum",q,s.y+0.28,27,0.42,27,light)
                part("drum",q,s.y+0.72,16,0.48,16,0x5c894b)
                part("spire",q,s.y+1.2,3.5,22,3.5,linen)
            }
        } else if id=="stitched_grids" || id=="terraced_towers" {
            var promenade = [Point]()
            for i in 1..<n {
                guard let a = (0...m).reversed().map({corner(i,$0)}).first(where:{links[$0] != nil}) else { continue }
                let z = id=="stitched_grids" ? 820.0:555
                let b = Point(a.x,s.z+z+12*sin(Double(i)))
                promenade.append(b)
                line(a,b,4,s.elevation(a)+0.27,s.elevation(b)+0.3,light,6)
                if i%2==0 { part("bench",b,s.elevation(b)+0.4,2,1,0.7,linen,0,1) }
            }
            for (a,b) in zip(promenade,promenade.dropFirst()) {
                line(a,b,6,s.elevation(a)+0.3,s.elevation(b)+0.3,light,6,0,1)
                for k in 1...6 { tree(lerp(a,b,Double(k)/7)-Point(0,5),9+rand()*6) }
            }
        }
        return Gates(west:corner(0,m/2),east:corner(n,m/2),north:corner(n/2,0),south:corner(n/2,m))
    }

    private func town() throws -> Gates {
        let gates: Gates
        switch id {
        case "survey_grid": gates = survey(Survey(14,18,min(159,110+140*rand()),min(93,72+38*rand())))
        case "basin_corridors": gates = survey(Survey(22,12,147,126))
        case "courtyard_blocks": gates = survey(Survey(14,12,120,116))
        case "station_chain": gates = survey(Survey(24,12,123,107))
        case "hillside_steps": gates = survey(Survey(18,10,117,94))
        case "high_streets": gates = survey(Survey(26,10,123,102))
        case "boulevard_cuts": gates = survey(Survey(14,14,143,132))
        case "lane_grid": gates = survey(Survey(12,16,164+27*rand(),85))
        case "garden_estates": gates = survey(Survey(12,8,208,196))
        case "stitched_grids": gates = survey(Survey(18,10,132,101))
        case "terraced_towers": gates = survey(Survey(16,10,151,96))
        case "harbour_fingers":
            let west = survey(Survey(8,8,110,93,-810)), east = survey(Survey(8,8,110,93,810))
            for (a,k) in [(west.east,-1.0),(east.west,1.0)] {
                let dock = s.center+Point(k*95,0), hall = s.center+Point(k*128,0)
                let access = s.center+Point(k*238,0)
                line(a,access,12,8.21,8.21,asphalt,5,1)
                line(access,hall,12,8.21,-0.78,asphalt,5,1)
                line(hall,dock,17,-2.68,-2.68,light,6,1.9)
                part("block",hall,-0.77,24,5,15,0x588292,14)
                part("trainhall",hall,4.22,29,3,21,linen)
            }
            links[west.east,default:[]].insert(east.west)
            links[east.west,default:[]].insert(west.east)
            gates = west
        default: throw WorldError.invalidScene
        }
        var visited = Set<Point>(), queue = [gates.west]
        while let p = queue.popLast() {
            if visited.insert(p).inserted { queue.append(contentsOf:links[p] ?? []) }
        }
        guard visited.count==links.count, links.values.allSatisfy({$0.count>=2}),
              [gates.north,gates.east,gates.south].allSatisfy({visited.contains($0)})
        else { throw WorldError.invalidScene }
        if id=="survey_grid" || snow {
            for j in 0..<4 {
                let y = (j%2==0 ? 1.0 : -1)*(s.d+140+Double(j/2)*306)
                for k in -94...94 where rand()>0.1 {
                    tree(s.center+Point(Double(k)*15,y),8+7*rand())
                }
            }
        }
        for i in 0..<950 {
            let u = (rand()-0.5)*5570, v = (rand()-0.5)*5290
            if abs(u)<s.w+50 && abs(v)<s.d+60 { continue }
            let p = s.center+Point(u,v), h = map.ground(p)
            if h > -2.95 && h<3 && (s.geo=="wetland" || s.geo=="estuary") {
                part("reeds",p,h-0.47,9,3.3,8,0x939849,9,1,rand() * .pi)
            }
            if h<0.1 || (sand && i%13 != 0) || (s.geo=="plains" && i%4 != 0) { continue }
            for j in 0..<4 { tree(p+Point(rand()*48,rand()*43),8+12*rand(),j==0 ? 0:1) }
        }
        return gates
    }

    // Grade limits propagate from both ends and across the approaches to
    // each viaduct. Sample along the entire span, including both banks.
    private func connect(_ a: Point,_ b: Point) {
        let len = simd_distance(a,b), n = Int(ceil(len/32)), angle = atan2(b.y-a.y,b.x-a.x)
        var points = [Point](), height = [Double](), level = [Double]()
        let step = len/Double(n)*0.113
        func surface(_ p: Point) -> Double {
            if abs(p.x)<3300 && abs(p.y)<2960 { return -0.03 }
            return map.ground(p)
        }
        for i in 0...n {
            let t = Double(i)/Double(n)
            let bend = pow(sin(t * .pi),2)*(148*sin(6.28*t+map.phase)+60*cos(12.56*t))
            let p = i==0 ? a:i==n ? b:offset(a,angle,t*len,bend)
            let h = surface(p)
            points.append(p)
            height.append(h)
            level.append(h+(i==0 || i==n ? 0.24:0.62))
        }
        for i in 1...n {
            let remaining = step*Double(n-i)
            let proposed = min(level[i-1]+step,max(level[i-1]-step,level[i]))
            level[i] = min(level[n]+remaining,max(level[n]-remaining,proposed))
        }
        for i in 1...n {
            let wet = (0...4).contains { j in surface(lerp(points[i-1],points[i],Double(j)/4)) < -1 }
            if wet {
                waterSpans += 1
                for j in max(0,i-2)...min(n,i+1) { level[j] = max(24,level[j]) }
            }
        }
        for i in 1...n { level[i] = max(level[i],level[i-1]-step) }
        for i in (0..<n).reversed() { level[i] = max(level[i],level[i+1]-step) }
        for i in 1...n {
            let u = points[i-1], v = points[i], y = level[i-1], end = level[i]
            if height[i-1]>y+4 && height[i]>end+4 { continue }
            if (height[i-1]>y) != (height[i]>end) {
                let p = (u+v)/2
                part("block",p,(y+end)/2,14,7.8,3.6,0x85847c,6,0,angle + .pi/2)
                part("block",p,(y+end)/2,10.4,6.1,3.9,0x27282b,0,0,angle + .pi/2)
            }
            line(u,v,11.9,y-1.66,end-1.66,0x8e8e80,6,1.64,0.55)
            line(u,v,9.3,y,end,asphalt,5,0,0.24)
            if y-height[i-1]>5 && i%3==1 {
                let low = max(-5,height[i-1]-2)
                part("block",u,low,3.1,y-low-0.7,5,light,6,0,angle)
            }
        }
    }

    func generate(to bytes: inout Data,directory d: inout Directory) throws {
        var towns = [Gates]()
        for site in map.sites.dropFirst() {
            s = site
            state = map.seed ^ UInt32(site.i*21859)
            links.removeAll(keepingCapacity:true)
            towns.append(try town())
        }
        func port(_ i: Int) -> Point { Point(d.gates[i][0],d.gates[i][1]) }
        connect(port(0),towns[0].east)
        connect(port(1),towns[11].north)
        connect(port(2),towns[6].west)
        for i in 0..<9 {
            let p = towns[i], q = towns[i+1]
            switch i {
            case 0: connect(p.west,q.south)
            case 1: connect(p.north,q.south)
            case 5: connect(p.east,q.north)
            case 6,7: connect(p.south,q.north)
            case 8: connect(p.west,q.east)
            default: connect(p.east,q.west)
            }
        }
        for tile in order {
            guard let values = batches[tile], d.meshes[tile.mesh] != nil else { throw WorldError.invalidScene }
            d.draws.append(.init(x:Float(tile.i*1024+512),z:Float(tile.j*1024+512),mesh:tile.mesh,
                                 level:tile.level,offset:bytes.store(values),count:values.count/16,global:false))
        }
        func motion(_ name: String,_ size: SIMD3<Float>,_ tint: Int,_ period: Double,_ count: Int,
                    _ transform: (Double)->(Point,Double,Double)) {
            var data = [Float]()
            for j in 0..<count {
                let (p,y,yaw) = transform(Double(j)/Double(count))
                data += [Float(p.x),Float(y),Float(p.y),Float(yaw)]
            }
            d.tracks.append(.init(mesh:name,tint:tint,offset:bytes.store(data),count:count,
                                  w:size.x,h:size.y,d:size.z,period:Float(period)))
        }
        let island = map.sites[11], station = map.sites[4]
        motion("ferry",SIMD3(1,1,1),0xd58023,2 * .pi/0.071,360) { t in
            (island.center-Point(75*cos(t*2 * .pi),0),-3.18,.pi/2)
        }
        for k in -3...3 {
            motion("railcar",SIMD3(3.17,3.8,19.74),0x276471,2 * .pi/0.021,720) { t in
                let x = Double(k)*20.1-1357.92*cos(t*2 * .pi)
                return (station.center+Point(x,2.4),station.y+8.82,.pi/2)
            }
        }
        for (a,b,y,end) in drives {
            let angle = atan2(b.x-a.x,a.y-b.y), phase = rand()
            motion("saloon",SIMD3(1.9,1.54,4.49),color([0xdcd7bb,0x325676,0xa4432e]),simd_distance(a,b)/5,96) { t in
                let f = t+phase-floor(t+phase), u = f<0.5 ? f*2:2-2*f
                let yaw = angle+(f<0.5 ? 0:Double.pi)
                return (lerp(a,b,u)+Point(cos(yaw),sin(yaw))*1.7,blend(y,end,u),yaw)
            }
        }
    }
}
