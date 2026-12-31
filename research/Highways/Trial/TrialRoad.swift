import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

/// Geometry for matched stills. Heights are the top of the carriageway.
/// The mainline axis is the median. Each ramp follows its own direction.
enum TrialRoad {
    private static let lane = 3.6
    private static let paint = 0xebe7d9, yellow = 0xecd078, asphalt = 0x454d52

    private struct Span {
        let id: Int
        let a, b, u, n: Point
        let length, station, y, rise, radius, m0, m1: Double
        var yaw: Double { atan2(u.y,u.x) }
        func point(_ t:Double) -> Point { a+(b-a)*t }

        /// Orient local X down the road. The kit's two shear terms can
        /// then cut both ends at the bisector of successive tangents.
        /// Adjoining slabs share a complete edge, including on a bend.
        func strip(_ x0:Double, _ x1:Double, _ shade:Int, _ kit:inout CivicBatch,
                   base:Double = 0, thickness:Double = 0, start:Double = 0, end:Double = 1,
                   material:Int = 29) {
            guard end > start else { return }
            let l = min(x0,x1), w = abs(x1-x0)
            let s = m0+(m1-m0)*start, e = m0+(m1-m0)*end
            let lo = length*start+l*s, hi = length*end+l*e
            let p = a + u*((lo+hi)*0.5) + n*(l+w*0.5)
            let h = y + (start+end)*0.5*rise
            kit.add(thickness>0 ? "block":"surface",p,h+base,yaw,hi-lo,max(0.01,thickness),w,
                    shade,material,bank:rise*(end-start),trim:SIMD2(Float(s*w),Float(e*w)))
        }

        /// Paint replaces a narrow band of asphalt. There are no
        /// millimetre-offset decals fighting for depth at flight altitude.
        func stripe(_ offset:Double, _ tint:Int, _ kit:inout CivicBatch, dashed:Bool = false) {
            let l = offset-0.12, r = offset+0.12
            if !dashed { strip(l,r,tint,&kit); return }
            var s = station
            while s<station+length {
                let base = floor(s/12)*12
                let shown = s<base+4.5
                let next = min(station+length,base+(shown ? 4.5:12))
                guard next>s else { break }
                strip(l,r,shown ? tint:asphalt,&kit,start:(s-station)/length,end:(next-station)/length)
                s = next
            }
        }
    }

    private struct Survey {
        typealias Cell = SIMD2<Int>
        var spans = [Span]()
        var bins = [Cell:[Int]]()
        var lengths = [Double]()
        static func cell(_ p:Point) -> Cell { Cell(Int(floor(p.x/40)),Int(floor(p.y/40))) }

        mutating func append(_ line:TrialLine) {
            let id = lengths.count
            lengths.append(0)
            guard line.points.count==line.heights.count, line.lanes>0 else { return }
            let width = Double(line.lanes)*lane
            let radius = line.kind=="main" ? width+4.4 : line.kind=="ramp" ? 3.65 : width+1.35
            var points = [Point](), heights = [Double]()
            for (p,y) in zip(line.points,line.heights) {
                if let last = points.last, simd_distance(last,p)<0.02 { continue }
                points.append(p)
                heights.append(y)
            }
            guard points.count>1 else { return }
            let vectors = zip(points,points.dropFirst()).map { simd_normalize($1-$0) }
            var previous = 0.0
            for i in vectors.indices {
                let a = points[i], b = points[i+1], u = vectors[i], n = Point(-u.y,u.x)
                let length = simd_distance(a,b)
                var next = 0.0
                if i+1<vectors.count {
                    let v = vectors[i+1]
                    let m = -simd_dot(n,v)/max(0.01,1+simd_dot(u,v))
                    // Bound very tight corners or truncated end segments.
                    let limit = 0.47*min(length,simd_distance(b,points[i+2]))/radius
                    next = min(limit,max(-limit,m))
                }
                let span = Span(id:id,a:a,b:b,u:u,n:n,length:length,station:lengths[id],
                    y:heights[i],rise:heights[i+1]-heights[i],radius:radius,m0:previous,m1:next)
                let margin = Point(repeating:radius+3)
                let lo = Self.cell(simd_min(a,b)-margin), hi = Self.cell(simd_max(a,b)+margin)
                for x in lo.x...hi.x {
                    for z in lo.y...hi.y { bins[Cell(x,z),default:[]].append(spans.count) }
                }
                spans.append(span)
                lengths[id] += length
                previous = -next
            }
        }

        /// Open parapets where a ramp joins a carriageway. Preserve
        /// uninterrupted barriers at crossings on different levels.
        func overlaps(_ p:Point, except:Int, low:Double, high:Double, margin:Double) -> Bool {
            for j in bins[Self.cell(p)] ?? [] {
                let other = spans[j]
                if other.id==except { continue }
                let t = min(1,max(0,simd_dot(p-other.a,other.u)/other.length))
                let y = other.y+t*other.rise
                if y>=low && y<=high && simd_distance(p,other.point(t))<other.radius+margin { return true }
            }
            return false
        }
    }

    private static func pave(_ s:Span, _ line:TrialLine, _ survey:Survey, _ kit:inout CivicBatch) {
        let main = line.kind=="main", ramp = line.kind=="ramp", r = s.radius
        let w = Double(line.lanes)*lane, h = s.y+s.rise/2
        let edge = ramp ? lane/2 : main ? 1.7+w : w
        let thick = main ? 1.38 : ramp ? 0.94 : 0.58
        s.strip(-r,r,0xa5a297,&kit,base:-thick,thickness:thick-0.28,material:6)
        s.strip(-r+0.04,r-0.04,0x3b4145,&kit,base:-0.29,thickness:0.17)
        let split = main && survey.overlaps(s.point(0.5),except:s.id,low:h-2.1,high:h+2.1,margin:0.6)
        if main {
            s.strip(-1.58,1.58,split ? asphalt:0x636861,&kit)
            if !split {
                s.strip(-0.64,0.64,0xaaa99d,&kit,base:-0.15,thickness:0.51,material:6)
                s.strip(-0.34,0.34,0xd1cfc1,&kit,base:0.34,thickness:0.71,material:6)
            }
        } else if !ramp {
            s.stripe(0,yellow,&kit)
        }
        for sign in [-1.0,1.0] {
            let p = s.point(0.5)+s.n*(sign*(r-0.29))
            let merging = survey.overlaps(p,except:s.id,low:h-2.2,high:h+2.2,margin:2.5)
            let atEnd = min(s.station,survey.lengths[s.id]-s.station-s.length)<12
            if !ramp {
                let offset = main ? 1.7 : 0
                if main { s.stripe(sign*offset,yellow,&kit,dashed:split) }
                for i in 0..<line.lanes {
                    let l = offset+Double(i)*lane
                    if i>0 { s.stripe(sign*l,paint,&kit,dashed:true) }
                    s.strip(sign*(l+0.12),sign*(l+lane-0.12),asphalt,&kit)
                }
            } else {
                s.strip(0,sign*(edge-0.12),asphalt,&kit)
            }
            s.stripe(sign*edge,merging && ramp ? asphalt:paint,&kit,dashed:merging)
            s.strip(sign*(edge+0.12),sign*r,merging ? asphalt:0x53595b,&kit)
            if !merging && !atEnd && (ramp || main) {
                s.strip(sign*(r-0.54),sign*r,0xafa99f,&kit,base:-0.32,thickness:0.69,material:6)
                s.strip(sign*(r-0.40),sign*(r-0.08),0xc9c9bd,&kit,base:0.36,thickness:0.61,material:6)
            }
        }
        if main || ramp {
            // Underslung longitudinal girders carry the slab to the pier caps.
            for sign in [-1.0,1.0] {
                s.strip(sign*r*0.42,sign*r*0.71,0x777975,&kit,base:-thick-0.61,thickness:0.65,material:6)
            }
        }
    }

    /// Stage existing Estuary traffic models at a reproducible instant.
    /// Travel is left-handed. Only the outside lane admits long vehicles.
    private static func traffic(_ survey:Survey, _ lines:[TrialLine], _ kit:inout CivicBatch) {
        let palette = [0xf5f2e3,0x839196,0x273949,0xefece0,0xc3ccd1,0x363c3e,0xa73629,
                       0xdbcbaa,0x455157,0x327173,0x292c36,0x938d7f,0x4a6a9b]
        var next = [Double](), prior = -1, serial:UInt32 = 0
        for s in survey.spans {
            let line = lines[s.id], main = line.kind=="main", ramp = line.kind=="ramp"
            let count = ramp ? 1:2*line.lanes
            if prior != s.id {
                prior = s.id
                serial = line.seed
                next = (0..<count).map { 28+Double(planKey(s.a,line.seed &+ UInt32($0))%85) }
            }
            for i in 0..<count {
                while next[i]<s.station+s.length {
                    let t = (next[i]-s.station)/s.length
                    let k = i%line.lanes, sign = i<line.lanes ? 1.0 : -1.0
                    let shift = ramp ? 0 : (main ? 1.7:0)+(Double(k)+0.5)*lane
                    let p = s.point(t)-s.n*(shift*sign), y = s.y+s.rise*t
                    serial &+= 1
                    let seed = planKey(p,serial)
                    let spacing = main ? 42.0:ramp ? 84.0:100.0
                    let keep = next[i] < survey.lengths[s.id]-24
                    next[i] += spacing+Double((seed>>8)%108)
                    guard keep, !survey.overlaps(p,except:s.id,low:y-4,high:y+4,margin:2) else { continue }
                    let model = TrafficVehicle.pick(seed:seed,heavy:main && k==line.lanes-1)
                    let paint = model == .bus ? 0xc59a35:palette[Int((seed>>16)%UInt32(palette.count))]
                    let rise = sign*model.length*s.rise/s.length
                    let yaw = -atan2(sign*s.u.x,sign*s.u.y)
                    kit.add(model.mesh,p,y-rise/2+0.025,yaw,model.width,model.height,model.length,paint,76,1,rise:rise)
                }
            }
        }
    }

    /// Cantilevered lane arrows on the carriageway feeding an exit.
    /// Find the actual departure point and walk upstream on that line.
    private static func signs(_ survey:Survey, _ lines:[TrialLine], _ kit:inout CivicBatch) {
        for ramp in survey.spans where ramp.station==0 && lines[ramp.id].kind=="ramp" {
            var target:Span?
            var best = Double.infinity, along = 0.0, sign = 1.0
            for i in survey.bins[Survey.cell(ramp.a)] ?? [] {
                let s = survey.spans[i]
                guard lines[s.id].kind=="main", abs(simd_dot(ramp.u,s.u))>0.85 else { continue }
                let t = min(1,max(0,simd_dot(ramp.a-s.a,s.u)/s.length))
                let gap = simd_distance(ramp.a,s.point(t))
                guard gap<s.radius, gap<best, abs(ramp.y-s.y-s.rise*t)<1.6 else { continue }
                target = s
                best = gap
                sign = simd_dot(ramp.u,s.u)>0 ? 1:-1
                along = s.station+s.length*t-sign*117
            }
            guard let target, let s = survey.spans.first(where:{
                $0.id==target.id && $0.station<=along && along<$0.station+$0.length
            }) else { continue }
            let t = (along-s.station)/s.length
            let p = s.point(t), n = s.n*sign, u = s.u*sign, y = s.y+s.rise*t
            let lanes = lines[s.id].lanes
            let exit = best<5 ? 0:lanes-1
            let pole = p-n*(s.radius-0.28)
            guard !survey.overlaps(pole,except:s.id,low:y-1,high:y+10,margin:2),
                  !survey.overlaps(p-n*(s.radius*0.5),except:s.id,low:y,high:y+10,margin:5) else { continue }
            kit.add("block",pole,y,s.yaw,0.42,7.5,0.44,0x939a98,6,1)
            kit.add("block",p-n*(s.radius*0.5),y+6.86,s.yaw,0.43,0.48,s.radius,0x89918d,6,1)
            for i in 0..<lanes {
                let q = p-n*(3.5+Double(i)*lane)-u*0.34
                let yaw = atan2(u.y,u.x)
                kit.add("block",q,y+5.97,yaw,0.19,2.33,3.32,0xafb5ae,6,1)
                kit.add("block",q-u*0.11,y+6.04,yaw,0.05,2.19,3.16,0x0b6655,6,1)
                let face = q-u*0.16
                if i==exit {
                    let side = exit==0 ? 1.0:-1.0
                    kit.add("block",face,y+7.92,yaw,0.04,0.29,3.16,0xf0bc46,6,1)
                    kit.add("block",face,y+6.28+(side<0 ? 1.17:0),yaw,0.05,0.22,1.17,
                            paint,6,1,rise:1.17*side)
                    kit.add("block",face+n*(side*0.25),y+7.45,yaw,0.05,0.22,0.97,paint,6,1)
                    kit.add("block",face+n*(side*0.63),y+6.71,yaw,0.05,0.78,0.21,paint,6,1)
                } else {
                    kit.add("block",face,y+6.42,yaw,0.05,1.47,0.22,paint,6,1)
                    for side in [-1.0,1] {
                        kit.add("block",face+n*(side*0.31),y+(side<0 ? 7.14:7.73),
                                yaw,0.05,0.23,0.62,paint,6,1,rise:side * -0.59)
                    }
                }
            }
        }
    }

    private struct Pier {
        let span:Span, p:Point, y:Double
        let candidates:[Point]
    }

    private static func supports(_ survey:Survey, _ lines:[TrialLine], _ terrain:Landscape,
                                 _ d:Directory, _ kit:inout CivicBatch) {
        var piers = [Pier](), near = [Survey.Cell:[Int]]()
        var next = 0.0, prior = -1
        for s in survey.spans {
            let line = lines[s.id], main = line.kind=="main"
            let spacing = main ? 48.0:36.0
            if prior != s.id {
                next = spacing*0.5
                prior = s.id
            }
            while next<s.station+s.length {
                let t = (next-s.station)/s.length
                next += spacing
                let p = s.point(t), y = s.y+s.rise*t
                guard y-terrain.ground(p)>3.8 else { continue }
                let offset = s.n*(s.radius*0.47)
                let feet = main ? [p+offset,p-offset]:[p]
                let margin = Point(repeating:22)
                let lo = Survey.cell(p-margin), hi = Survey.cell(p+margin)
                for x in lo.x...hi.x {
                    for z in lo.y...hi.y { near[Survey.Cell(x,z),default:[]].append(piers.count) }
                }
                piers.append(Pier(span:s,p:p,y:y,candidates:feet))
            }
        }
        guard !piers.isEmpty else { return }
        // Query the accepted streets only around possible columns. A road
        // under a span may continue through without becoming a ramp.
        var blocked = Set<Point>()
        for edge in d.streetNetwork?.edges ?? [] {
            let n = max(1,Int(ceil(simd_distance(edge.a,edge.b)/14)))
            for j in 0...n {
                let q = edge.a+(edge.b-edge.a)*(Double(j)/Double(n))
                guard let ids = near[Survey.cell(q)] else { continue }
                for id in ids {
                    for p in piers[id].candidates where simd_distance_squared(p,q)<14*14 {
                        blocked.insert(p)
                    }
                }
            }
        }
        for pier in piers {
            let s = pier.span, line = lines[s.id], main = line.kind=="main"
            let h = pier.y-(main ? 1.95:line.kind=="ramp" ? 1.5:0.55)
            let yaw = s.yaw
            let feet = pier.candidates.filter { p in
                let base = terrain.ground(p)-1.2
                return base<h-1.2 && !blocked.contains(p) && d.metroRail?.near(p) != true &&
                    d.regionalRail?.near(p) != true &&
                    !survey.overlaps(p,except:s.id,low:base-1,high:h+1.5,margin:2)
            }
            guard !feet.isEmpty else { continue }
            kit.add("block",pier.p,h-0.98,yaw,2.0,1.1,s.radius*1.62,0xa9a79c,6)
            for p in feet {
                let low = terrain.ground(p)-1.2
                kit.add("block",p,low,yaw,1.85,h-low-0.91,2.5,0xc0bbaf,6)
                kit.add("block",p,h-1.7,yaw,1.98,0.78,3.98,0xb2afa4,6)
            }
        }
    }

    static func emit(_ lines:[TrialLine], terrain:Landscape, to bytes:inout Data, directory d:inout Directory) {
        guard !lines.isEmpty else { return }
        var survey = Survey(), kit = CivicBatch()
        for line in lines { survey.append(line) }
        for s in survey.spans { pave(s,lines[s.id],survey,&kit) }
        supports(survey,lines,terrain,d,&kit)
        signs(survey,lines,&kit)
        traffic(survey,lines,&kit)
        kit.write(to:&bytes,directory:&d)
    }
}
