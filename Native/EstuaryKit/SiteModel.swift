import Foundation
import simd

/// A reusable assembly in metres. Frontage is at -Z, with +X along the
/// street. A child keeps its own orientation and elevation in its parent.
/// The same plan can be inspected or instanced on a surveyed parcel.
struct SiteModel {
    struct Part: Equatable {
        let mesh: String
        var position: Point
        var y: Double
        let width, height, depth: Double
        var color: Int
        let kind, level: Int
        var wall: SIMD2<Float> = .zero
        var yaw: Double
        let rise: Double
        var platform: Int?
        // The host animates these assets, including bridge arms and apron carts.
        var apronActor = false
        // On a directed taxi centreline the paint axis is the travel direction.
        var oneWay = false

        var axis: Point { Point(cos(yaw),sin(yaw)) }
        var extent: Point {
            let u = simd_abs(axis)
            return (u*width + Point(u.y,u.x)*depth)*0.5
        }

        mutating func transform(_ p:Point,_ u:Point,_ v:Point,_ lift:Double,_ angle:Double) {
            position = p+u*position.x+v*position.y
            y += lift
            yaw += angle
        }
    }

    let width, depth: Double
    let seed: UInt32
    private(set) var parts = [Part]()
    // Keep the original centrelines only for airports where paint is
    // interrupted at a crossing. Taxi traffic still traverses the gap.
    private(set) var taxiSurvey = [Part]()
    private(set) var surveyedEnd = 0
    var garageX: Double?
    var entryX = 0.0
    var airportPavement: AirportPavement?
    var airportLayers = [Part]()

    init(width:Double,depth:Double,seed:UInt32) {
        self.width = width
        self.depth = depth
        self.seed = seed
    }

    mutating func part(_ mesh:String,_ x:Double,_ z:Double,_ y:Double,_ w:Double,_ h:Double,_ d:Double,
                       _ color:Int,_ kind:Int = 0,_ level:Int = 0,_ yaw:Double = 0, rise:Double = 0,
                       oneWay:Bool = false) {
        parts.append(Part(mesh:mesh,position:Point(x,z),y:y,width:w,height:h,depth:d,
                          color:color,kind:kind,level:level,yaw:yaw,rise:rise,oneWay:oneWay))
    }

    mutating func box(_ x:Double,_ z:Double,_ y:Double,_ w:Double,_ h:Double,_ d:Double,
                      _ color:Int,_ kind:Int = 0,_ level:Int = 0,_ yaw:Double = 0, rise:Double = 0) {
        part("block",x,z,y,w,h,d,color,kind,level,yaw,rise:rise)
    }

    mutating func plate(_ x:Double,_ z:Double,_ w:Double,_ d:Double,_ color:Int,
                        _ kind:Int = 6,_ y:Double = 0.06,_ yaw:Double = 0) {
        part("surface",x,z,y,w,1,d,color,kind,0,yaw)
    }

    /// Join two measured half-widths of a symmetric landscaped court.
    mutating func forecourtPanel(_ a:Point, _ b:Point, _ tint:Int) {
        plate(0,(a.y+b.y)/2,2*a.x,b.y-a.y,tint,4,0.26)
        let flare = Float(b.x-a.x)
        parts[parts.count-1].wall = SIMD2(-flare,flare)
    }

    /// The first part is the solid deck. Its coping, water and equipment
    /// must all travel with its level top when the parent lot is graded.
    mutating func levelOnFirstPart() {
        for i in parts.indices { parts[i].platform = 0 }
    }

    /// Reposition one assembled group without changing its platform indices.
    mutating func translate(from start:Int, by offset:Point) {
        for i in start..<parts.count { parts[i].position += offset }
    }

    mutating func append(_ child:SiteModel, at x:Double,_ z:Double, y:Double = 0, yaw:Double = 0) {
        let u = Point(cos(yaw),sin(yaw)), v = Point(-u.y,u.x)
        let start = parts.count
        for var part in child.parts {
            if let deck = part.platform { part.platform = start+deck }
            part.transform(Point(x,z),u,v,y,yaw)
            parts.append(part)
        }
    }

    mutating func wall(x:Double,z:Double,y:Double,width:Double,height:Double,depth:Double,
                       style:FacadeStyle,entry:Bool,solid:Bool = false,level:Int = 0) {
        box(x,z,y,width,height,depth,style.color.rgb,19,level)
        parts[parts.count-1].wall = style.encoded(door:entry,rails:false,solid:solid)
    }

    /// Only full occupied wings receive the finish. Keep glazed doors,
    /// apparatus bays, signs, rooftop equipment and courtyards intact.
    mutating func finishWalls(_ style:FacadeStyle, paint:Int? = nil, includingGlass:Bool = true) {
        for i in parts.indices {
            let p = parts[i]
            guard p.level==0, p.height>=2.4, min(p.width,p.depth)>=3 else { continue }
            if !includingGlass && p.kind==2 { continue }
            if p.mesh=="residence" && p.kind==41 {
                parts[i].wall = style.encoded(door:false,rails:false,hip:true)
                if let paint { parts[i].wall.y = Float(paint) }
            } else if p.mesh=="block" && [1,2,12,13,19,40].contains(p.kind) {
                parts[i].color = paint ?? style.color.rgb
                parts[i].wall = style.encoded(door:false,solid:p.kind==13)
            }
        }
    }

    /// Rotate the site's two slopes into each part's frame. The shader
    /// measures rise at the near end and bank about the centre line.
    func emit(to out:inout CivicBatch, center:Point, yaw:Double, datum:Double,
              gradeX:Double = 0, gradeZ:Double = 0, minimumLevel:Int = 0) {
        let u = Point(cos(yaw),sin(yaw)), v = Point(-u.y,u.x)
        let grade = Point(gradeX,gradeZ)
        for p in airportLayers {
            let q = center+u*p.position.x+v*p.position.y
            out.add(p.mesh,q,datum+p.y,yaw+p.yaw,p.width,p.height,p.depth,p.color,p.kind,
                    max(minimumLevel,p.level),phase:Float(yaw))
        }
        for (i,p) in parts.enumerated() {
            let q = center+u*p.position.x+v*p.position.y
            if let index = p.platform {
                let deck = parts[index], axis = deck.axis
                let across = abs(simd_dot(grade,axis))*deck.width
                let along = abs(simd_dot(grade,Point(-axis.y,axis.x)))*deck.depth
                let lift = (across+along)/2
                let y = datum+simd_dot(grade,deck.position)+lift+p.y
                let footing = index==i ? lift*2:0
                out.add(p.mesh,q,y-footing,yaw+p.yaw,p.width,p.height+footing,p.depth,
                        p.color,p.kind,max(minimumLevel,p.level),trim:p.wall)
                continue
            }
            let a = p.axis, b = Point(-a.y,a.x)
            let rise = p.rise+simd_dot(grade,b)*p.depth
            let bank = simd_dot(grade,a)*p.width
            let y = datum+p.y+simd_dot(grade,p.position)-rise*0.5
            let material = airportPavement == nil ? p.kind : p.airportMaterial
            if material == AirportGround.paint.rawValue, p.rise == 0, grade == .zero,
               let pavement = airportPavement {
                let angle = yaw+p.yaw
                let axis = Point(cos(angle),sin(angle))
                p.paintRuns(on:pavement) { mid, length, height in
                    out.add(p.mesh,q+axis*mid,datum+height,angle,length,p.height,p.paintWidth,
                            p.color,material,max(minimumLevel,p.level),trim:p.wall,phase:Float(yaw))
                }
                continue
            }
            out.add(p.mesh,q,y,yaw+p.yaw,p.width,p.height,p.depth,p.color,material,max(minimumLevel,p.level),
                    rise:rise,bank:bank,trim:p.wall,phase:airportPavement != nil && material >= 80 ? Float(yaw):0)
        }
    }
}

extension SiteModel {
    /// Remove the parked copies of aircraft assigned to moving tracks,
    /// preserving indices of graded platforms elsewhere on the site.
    mutating func vacate(_ centers: [Point]) {
        guard !centers.isEmpty else { return }
        removeApronParts { p in
            p.mesh == "airliner" && centers.contains { simd_distance_squared($0,p.position)<49 }
        }
    }

    mutating func apronActors(from start: Int) {
        for i in start..<parts.count { parts[i].apronActor = true }
    }

    mutating func hostApron() {
        removeApronParts { $0.apronActor || $0.mesh == "airliner" || $0.mesh == "van" }
    }

    // A deck always precedes the assets placed on it. Remap its index in
    // the same linear pass as the taxi survey boundary and actor removal.
    private mutating func removeApronParts(where omit:(Part)->Bool) {
        var dst = 0, decks = [Int:Int]()
        let boundary = surveyedEnd
        for src in parts.indices {
            let p = parts[src]
            if omit(p) {
                if src < boundary { surveyedEnd -= 1 }
                continue
            }
            if p.platform == src { decks[src] = dst }
            if src != dst { parts[dst] = p }
            if let deck = p.platform { parts[dst].platform = decks[deck] }
            dst += 1
        }
        parts.removeLast(parts.count-dst)
    }

    private mutating func preserveTaxiLines() {
        for p in parts[surveyedEnd...] where p.mesh == "surface" && p.color == 0xffc548 {
            taxiSurvey.append(p)
        }
    }

    mutating func turf(_ outline:[Point],color:Int) {
        let surface = Part(mesh:"surface",position:.zero,y:0.30,width:1,height:1,depth:1,
                           color:color,kind:4,level:0,yaw:0,rise:0)
        surface.fillConvex(outline,into:&parts)
    }

    /// Group the pavement with its paint, lights, taxiways and turnoffs.
    /// Rotation uses a separate basis from the overall airport orientation.
    mutating func placeRunway(_ r:AirportPlan.Runway, from:Int, taxiways:Int,
                              markings:Int, strips:[AirportPlan.Runway]) {
        let u = r.axis, v = r.normal
        let pivot = Point(r.x,r.z) - u*r.x - v*r.z
        // Same deck height on both headings. The aircraft roll along this
        // datum, including where an oblique runway crosses the main pair.
        for i in from..<parts.count {
            parts[i].transform(pivot,u,v,i < markings ? 0:0.12,r.angle)
        }
        let crossing = strips.filter { $0.isCrosswind != r.isCrosswind }
        guard !crossing.isEmpty else { return }
        preserveTaxiLines()
        // The first marking layer is the asphalt itself. Retain a single
        // continuous base on the main heading and cut both sets of paint.
        trimPavement((markings+1)..<parts.count, against:crossing, setback:6)
        if r.isCrosswind { trimPavement(markings..<(markings+1), against:crossing) }
        trimPavement(taxiways..<markings, against:strips)
        trimPavement(from..<taxiways, against:crossing)
        surveyedEnd = parts.count
    }

    mutating func trimTaxiways(from:Int, strips:[AirportPlan.Runway]) {
        guard strips.contains(where: { $0.isCrosswind }) else { return }
        preserveTaxiLines()
        trimPavement(from..<parts.count, against:strips)
        surveyedEnd = parts.count
    }

    private mutating func trimPavement(_ range:Range<Int>, against strips:[AirportPlan.Runway],
                                      setback:Double = 0) {
        var result = [Part]()
        for index in range {
            parts[index].trim(against:strips,setback:setback,into:&result)
        }
        parts.replaceSubrange(range,with:result)
    }
}
