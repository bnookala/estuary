import simd

extension PublicSpace {
    /// The underlying park already connects all four gates. Keep both
    /// 2.12 m paths exposed between beds, with a narrow turf shoulder.
    func allotmentModel(_ field:Point,blocked:(Point)->Bool) -> SiteModel {
        var site = SiteModel(width:field.x,depth:field.y,seed:seed)
        let gap = 1.32
        let size = field*0.5-Point(repeating:gap)
        guard size.x>0, size.y>0 else { return site }
        let earth = [0x796246,0x896947,0x796749,0x735541,0x70513b,0x906b50]
        let key = Int(seed)
        for i in 0..<4 {
            let x = i & 1 == 0 ? 1.0 : -1.0
            let z = i & 2 == 0 ? 1.0 : -1.0
            let tint = earth[((key >> (4*i))+i) % earth.count]
            site.box(x*(gap+size.x/2),z*(gap+size.y/2),-0.03,size.x,0.11,size.y,tint,50)
        }

        // A small tool shed and an optional glasshouse sit opposite one
        // another. Their doors open onto the same cross path. Each slab
        // follows the grade of the existing garden beneath it.
        let side = seed & 1 == 0 ? 1.0 : -1.0
        let end = seed & 2 == 0 ? 1.0 : -1.0
        for glass in [false,true] {
            let w = glass ? 6.4:4.2, d = glass ? 4.1:3.35
            guard size.x>=w+2, size.y>=d+1,
                  !glass || (size.x>=17 && size.y>=10 && seed & 12 != 0) else { continue }
            let distance = min(size.x-w/2-0.5,Double(4+((key >> (glass ? 8:12)) & 7))+w/2)
            let x = (glass ? -side:side)*(gap+distance)
            let sign = glass ? -end:end
            let z = sign*(gap+d/2)
            var clear = true
            for ix in -3...3 {
                for iz in -2...2 {
                    if blocked(point(x+Double(ix)*w/6,z+Double(iz)*d/4)) { clear = false }
                }
            }
            guard clear else { continue }
            var hut = SiteModel(width:w,depth:d,seed:seed)
            hut.box(0,0,0.04,w,0.09,d,0xb4a181)
            let siding = glass ? 0x90b4b0 : seed & 64 == 0 ? 0x995941:0x617e69
            let roof = glass ? 0xaccac9 : seed & 128 == 0 ? 0x505b60:0x864938
            hut.box(0,0.2,0.13,w-0.62,2,d-1.04,siding)
            hut.part("gable",0,0.2,2.13,w-0.28,0.84,d-0.72,roof,3)
            hut.box(0,0.7-d/2,0.13,1.12,1.86,0.095,0x414c43,0,1)
            if glass {
                for i in -2...2 {
                    hut.box(Double(i)*1.38,0.2,0.13,0.085,2.03,d-0.98,0xe2e4d8,0,1)
                }
            }
            site.append(hut,at:x,z,yaw:sign>0 ? 0:.pi)
        }
        return site
    }
}
