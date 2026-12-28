import simd

/// A train stop can lie across a yard from an otherwise quiet subdivision.
/// Size destinations from the surviving blocks and street edges as well as
/// the regional employment field. Work in tile-local survey metres.
struct CivicStreet {
    struct Context {
        let density, jobs, exposure:Double
        let neighbours:Int
        let activeSides:Int

        var builtUp:Bool {
            neighbours>=2 && activeSides>=2 && exposure<0.63
        }
        var commercial:Bool {
            builtUp && density>=0.64 && jobs>=0.42
        }
        func supports(_ use:Facility, collector:Bool) -> Bool {
            switch use {
            case .hotel:
                guard neighbours>0, density>=0.4, jobs>=0.19 else { return false }
                // Small inns can occupy a shopping street in a low district.
                // A local lane needs evidence of a busy centre on both sides.
                return collector ? jobs>=0.24 || density>0.64 : builtUp && jobs>=0.35
            case .university,.stadium:
                return neighbours>=2 && activeSides>=2 && exposure<0.83
            case .hospital:
                return neighbours>=1 && exposure<0.9
            case .garage,.taxiDepot:
                return builtUp && (jobs>0.25 || density>0.64)
            default: return true
            }
        }
    }

    struct Face {
        let a,b:Point
        let block:Int
        // A public survey may span the city. Two faces have to share
        // actual street length and face each other to count as neighbours.
        func opposite(_ other:Face) -> Bool {
            let length = simd_distance(a,b)
            guard length>=14 else { return false }
            let axis = (b-a)/length, side = Point(-axis.y,axis.x)
            let x = simd_dot(other.a-a,axis), y = simd_dot(other.b-a,axis)
            return min(x,length)-max(0,y)>=14 &&
                abs(simd_dot(other.a-a,side))<1 && abs(simd_dot(other.b-a,side))<1
        }
    }

    private var fronts = [Int:[Face]]()

    init(_ survey:CitySurvey, _ graph:CitySurvey.Graph, parks:Set<Int>) {
        for id in graph.occupied where !parks.contains(id) {
            let block = survey.blocks[id]
            if block.park || block.industry { continue }
            let poly = block.outline
            for j in poly.indices {
                fronts[poly[j].incoming,default:[]].append(
                    Face(a:poly[(j+poly.count-1)%poly.count].p,b:poly[j].p,block:id))
            }
        }
    }

    func context(_ b:CitySurvey.Block, streets:[[PublicSpace.Edge]], exposure:Double) -> Context {
        var adjacent = Set<Int>(), sides = 0
        let v = b.outline
        for j in v.indices {
            let road = v[j].incoming
            guard let facing = fronts[road] else { continue }
            let face = Face(a:v[(j+v.count-1)%v.count].p,b:v[j].p,block:-1)
            let run = simd_length(face.b-face.a)
            guard run>=14 else { continue }
            let axis = (face.b-face.a)/run
            var shared = false
            // An undivided block may face several smaller ones. Retired
            // curbs on one frontage should not hide its occupied neighbours.
            for across in facing where face.opposite(across) {
                let hi = min(run,simd_dot(across.a-face.a,axis))
                let lo = max(0,simd_dot(across.b-face.a,axis))
                if streets[road].contains(where:{
                    let a = simd_dot($0.a-face.a,axis), b = simd_dot($0.b-face.a,axis)
                    guard min(hi,max(a,b))-max(lo,min(a,b))>=10 else { return false }
                    let n = Point(-axis.y,axis.x)
                    return max(abs(simd_dot($0.a-face.a,n)),abs(simd_dot($0.b-face.a,n)))<3
                }) {
                    adjacent.insert(across.block)
                    shared = true
                }
            }
            if shared { sides += 1 }
        }
        return Context(density:b.field.density,jobs:b.field.jobs,exposure:exposure,
                       neighbours:adjacent.count,activeSides:sides)
    }
}
