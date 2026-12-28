/// Fit out a surviving shop or apartment on the walk to a civic entrance.
/// Width, depth and roof height are those of the finished, clipped building.
/// The parcel RNG is independent of the street survey and its neighbours.
enum ShopFront {
    static func model(width w:Double,depth d:Double,height h:Double,ceiling:Double,
                      activity:Double,shop:Bool,joined:Bool,seed:UInt32) -> SiteModel? {
        guard activity>0.08, w>=8, d>=7.5, h>=5, h<=ceiling else { return nil }
        var rng = CitySurvey.Random(state:seed ^ 0x2af38c91)
        guard rng.draw()<min(0.96,0.21+activity*0.93) else { return nil }
        var site = SiteModel(width:w,depth:d,seed:seed)
        let front = -d/2
        if shop {
            // Separate tenancies under a shared lintel. Even where the
            // foundation has been pushed back by a diagonal road, the
            // canopies fit within the extra metre left by PavementSetbacks.
            let colors = [0x346861,0xa34e38,0xe0b85f,0x405873,0x695750]
            let n = min(3,max(1,Int(w/7)))
            let span = (w-2)/Double(n)
            let awning = 0.62+0.32*rng.draw()
            for i in 0..<n {
                let x = (Double(i)+0.5-Double(n)/2)*span
                let tint = colors[Int(rng.draw()*Double(colors.count))]
                site.box(x,front-0.055,0.12,span-0.53,2.91,0.14,0x355261,2,1)
                site.box(x,front-awning/2,3.03,span-0.21,0.35,awning,tint,0,1)
            }
        }

        // Joined lots already have roof bays tracing the former titles.
        guard !joined, h+2.5<=ceiling else { return shop ? site:nil }
        let type = rng.draw()
        if type<0.34 && h<17 && min(w,d)<24 {
            let tile = rng.draw()<0.48 ? 0x995540:0x596061
            let along = w>=d
            site.part("hip",0,0,h-0.04,max(w,d)-0.15,2.45,min(w,d)-0.15,tile,3,0,along ? 0:.pi/2)
        } else if type<0.72 && w>=14 && d>=12 {
            // Roof garden with a small stair house and two planted strips.
            let side = rng.draw()<0.5 ? -1.0:1.0
            site.box(0,0,h-0.03,w-2,0.2,d-2,0xafa493,0,1)
            site.box(side*w*0.28,d*0.2,h+0.17,3.4,2.22,3.7,0x89786a,0,1)
            for z in [-0.31,-0.12] {
                site.box(0,z*d,h+0.17,w-4,0.58,1.45,0x718055,0,1)
            }
        } else {
            // A pair of roof lights stays well inside the parapet.
            for x in [-0.2,0.2] {
                site.box(w*x,0,h-0.03,min(3,w*0.2),0.61,d*0.57,0x72888f,0,1)
            }
        }
        return site
    }
}
