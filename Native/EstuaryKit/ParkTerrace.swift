import simd

/// Shaded seating on the main walk through a garden or civic square.
/// Positions and grades are in the frame of the surveyed public lot.
struct ParkTerrace: Equatable {
    let center: Point
    let sheltered: Bool
    static let width = 9.6, depth = 6.0

    static func fit(_ park:PublicSpace, blocked:(Point)->Bool) -> [Self] {
        guard park.use == .garden || park.use == .square,
              hypot(park.gradeX,park.gradeZ)<=0.036 else { return [] }
        // The painted path is 2.12 m wide and the perimeter walk is
        // centred 3 m inside the edge. Keep the central basin clear.
        let x = park.width/2-10, z = 1+depth/2
        let basin = min(park.depth*0.33,16)*0.5
        guard x-width/2>=basin+2, park.depth/2-z-depth/2>=5 else { return [] }
        let a = park.seed & 1 == 0 ? x : -x
        let b = park.seed & 2 == 0 ? z : -z
        var sites = [Self]()
        for p in [Point(a,b),Point(-a,-b),Point(a,-b),Point(-a,b)] {
            // A second destination faces the opposite end of the walk.
            if let other = sites.first, p != -other.center { continue }
            var clear = true
            for i in -3...3 {
                for j in -2...2 {
                    let q = park.point(p.x+Double(i)*width/6,p.y+Double(j)*depth/4)
                    if blocked(q) { clear = false; break }
                }
                if !clear { break }
            }
            guard clear else { continue }
            sites.append(Self(center:p,sheltered:sites.isEmpty))
            if park.width<72 || park.seed & 4 == 0 || sites.count==2 { break }
        }
        return sites
    }

    func intersectsTree(_ p:Point, diameter:Double) -> Bool {
        let gap = simd_abs(p-center)-Point(Self.width,Self.depth)*0.5
        let radius = diameter*0.59+0.2
        return gap.x<radius && gap.y<radius
    }

    func model(_ park:PublicSpace) -> SiteModel {
        var site = SiteModel(width:Self.width,depth:Self.depth,seed:park.seed)
        let timber = park.seed & 8 == 0 ? 0x875d3e : 0x996c49
        let frame = park.use == .square ? 0x44565a : timber
        let stone = park.use == .square ? 0xccc2ae : 0xc2ad89
        // The apron overlaps the walk by 6 cm. Posts and planting sit
        // behind the open edge where a pedestrian can turn into the bay.
        site.plate(0,0,site.width,site.depth,stone,52,0.045)
        for sign in [-1.0,1.0] {
            site.part("bench",sign*1.68,1.26,0.045,2.65,1.04,0.91,timber,0,1)
            site.part("planter",sign*4,0,0.045,1.18,0.55,3.9,0xafa186,0,1)
            let leaf = park.snowy ? 0x8a9979 : park.arid ? 0x8f933b : 0x617f36
            for i in -1...1 {
                site.part("crown",sign*4,Double(i)*1.18,0.49,1.33,
                          i==0 ? 1.35:0.98,1.48,leaf,9,1)
            }
            if sheltered {
                for z in [-1.55,2.23] {
                    site.box(sign*3.22,z,0.045,0.18,2.81,0.18,frame,0,1)
                }
            }
        }
        guard sheltered else { return site }
        for z in [-1.55,2.23] {
            site.box(0,z,2.855,7.24,0.24,0.21,frame,0,1)
        }
        if park.snowy || park.arid || park.seed & 16 != 0 {
            let roof = park.snowy ? 0xdde2de : park.seed & 32 == 0 ? 0x597878 : 0xaa6442
            site.box(0,0.34,3.095,7.3,0.17,4.5,roof,0,1)
        } else {
            for i in -5...5 {
                site.box(Double(i)*0.68,0.34,3.095,0.34,0.16,4.5,timber,0,1)
            }
        }
        return site
    }

    func emit(_ park:PublicSpace,to batch:inout CivicBatch) {
        let sign = center.y>0 ? 1.0 : -1.0
        model(park).emit(to:&batch,center:park.point(center.x,center.y),
                         yaw:park.yaw+(sign>0 ? 0:.pi),datum:park.height(center.x,center.y),
                         gradeX:sign*park.gradeX,gradeZ:sign*park.gradeZ,minimumLevel:1)
    }
}
