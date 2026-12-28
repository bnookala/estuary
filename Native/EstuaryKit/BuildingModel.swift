import Foundation

extension BuildingUse {
    /// A neutral shell holds the structure constant across material studies.
    /// Volumes use the same bay grid and frontage parts as surveyed parcels.
    func model(style:FacadeStyle?) -> SiteModel {
        let width, depth: Double
        let floors: Int
        switch self {
        case .apartment: (width,depth,floors) = (22.4,12,5)
        case .townhouse: (width,depth,floors) = (8.8,11,3)
        case .house: (width,depth,floors) = (12.8,9,2)
        case .shop: (width,depth,floors) = (15.8,12,3)
        case .office: (width,depth,floors) = (24,17,8)
        case .hotel: (width,depth,floors) = (19.2,14,7)
        case .school: (width,depth,floors) = (23,12,3)
        case .library: (width,depth,floors) = (17,14,3)
        case .university: (width,depth,floors) = (22,13,4)
        case .civic: (width,depth,floors) = (16,14,4)
        case .hospital: (width,depth,floors) = (25,16,6)
        case .fire: (width,depth,floors) = (12,13,2)
        case .police: (width,depth,floors) = (18,12,3)
        case .workshop: (width,depth,floors) = (24,16,2)
        }
        let storey = self == .workshop ? 4.0:3.25
        let height = Double(floors)*storey
        // Setbacks leave room for projecting entries. The side volumes
        // distinguish a public entrance court from an attached dwelling.
        let wing: Double
        switch self {
        case .house: wing = 4.1
        case .fire: wing = 14
        case .school,.university,.hospital: wing = 12
        case .civic,.library: wing = 8
        case .hotel,.police: wing = 9.6
        default: wing = 0
        }
        let paired = [.school,.university,.civic,.library].contains(self)
        let offset = paired ? 0:-wing/2
        let widthAll = width+wing*(paired ? 2:1)
        var site = SiteModel(width:widthAll+3,depth:depth+8,seed:style?.seed ?? 0)
        let footing = 0.19, front = -depth/2
        func volume(_ x:Double,_ z:Double,_ w:Double,_ d:Double,_ h:Double,
                    main:Bool = false,garage:Bool = false) {
            site.box(x,z,0,w+0.04,footing,d+0.05,0x998f81)
            let y = footing+h
            guard let style else {
                site.box(x,z,footing,w,h,d,0xd5cfc2)
                return
            }
            if garage {
                site.wall(x:x,z:z,y:footing,width:w,height:h,depth:d,style:style,entry:false,solid:true)
                let count = self == .fire ? 3:1, step = w/Double(count)
                for i in 0..<count {
                    let at = x-w/2+step*(0.5+Double(i)), door = h*0.78, face = z-d/2
                    site.box(at,face-0.05,footing,step-0.65,door,0.1,self == .fire ? 0xb24332:style.trim)
                    site.box(at,face-0.12,door*0.68,step-0.94,0.48,0.06,0x45626c)
                }
            } else {
                site.wall(x:x,z:z,y:footing,width:w,height:h,depth:d,style:style,entry:main)
                site.frontage(style,x:x,z:z-d/2,y:footing,width:w,height:h,projection:3.45,entry:main)
            }
            let cornice = 0.22
            site.box(x,z,y,w+0.24,cornice,d+0.26,style.trim)
            let eaves = main ? 0.48:0.15
            site.append(.roof(width:w+eaves,depth:d+eaves,seed:style.seed,
                              form:style.roof,color:style.roofColor,limit:min(4.2,h*0.35)),
                        at:x,z,y:y+cornice)
        }
        volume(offset,0,width,depth,height,main:true)
        if wing>0 {
            let garage = self == .house || self == .fire
            let h = garage ? (self == .fire ? 5.3:3.2):max(3.25,height-3.25*(paired ? 1:2))
            let run = garage && self == .house ? 7:depth-2.4
            for sign in paired ? [-1.0,1]:[1.0] {
                volume(offset+sign*(width+wing)/2,1.1,wing,run,h,garage:garage)
            }
        }
        site.plate(offset,front-2,min(3.8,width*0.24),4,0xc6b9a4,6,0.045)
        return site
    }
}
