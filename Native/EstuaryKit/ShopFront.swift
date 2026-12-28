/// Fit out a surviving shop or apartment on an active street.
/// Width, depth and roof height are those of the finished, clipped building.
/// The parcel RNG is independent of the street survey and its neighbours.
enum ShopFront {
    /// Joined titles keep one volume per original roof. The two or three
    /// bays share a construction date, but vents, ridge heights and the
    /// rear wall of the setback floor can differ between owners.
    struct RoofBay {
        let width, depth, height, shift:Double
        let color:Int
        let pitched:Bool
    }

    static func roofBay(width w:Double,depth d:Double,height h:Double,ceiling:Double,
                        seed:UInt32,index:Int,industrial:Bool) -> RoofBay {
        if industrial {
            return RoofBay(width:w*0.83,depth:d*0.62,height:1.45,shift:0,color:0x898985,pitched:false)
        }
        var rng = CitySurvey.Random(state:seed ^ 0xb0d67b31)
        let vintage = rng.draw()
        let side = rng.draw()<0.5 ? -1.0:1.0
        rng.state &+= UInt32(index) &* 0x569ca0e5
        let rise = min(ceiling-h,2.7+0.86*rng.draw())
        // A long shared ridge reads as a factory shed. Limit pitched
        // roofs to shorter houses and let some joined bays be rebuilt.
        if h<21 && min(w,d)<24 && max(w,d)<28 && vintage<0.42 && rng.draw()<0.74 {
            let clay = [0x8a5848,0x985f4a,0x825449]
            let color = vintage<0.15 ? clay[Int(rng.draw()*3)]:0x545c62
            return RoofBay(width:w-0.32,depth:d-0.45,height:rise,shift:0,color:color,pitched:true)
        }
        if vintage>0.66 && min(w,d)>12 && rise>2.65 {
            // A recessed top storey leaves an open terrace above the street.
            let deep = d*(0.4+0.22*rng.draw())
            return RoofBay(width:w*0.84,depth:deep,height:rise,shift:(d-deep)*0.31,
                           color:vintage>0.84 ? 0x87796d:0x727b7c,pitched:false)
        }
        // Small screened rooftop plant leaves the older parapet visible.
        let wide = min(w*0.71,6+6*rng.draw()), deep = min(d*0.58,5+7*rng.draw())
        return RoofBay(width:wide,depth:deep,height:0.84+0.83*rng.draw(),
                       shift:side*d*0.16,color:vintage<0.38 ? 0xa9a294:0x777978,pitched:false)
    }

    /// A row of shopfronts can develop on an older busy street even
    /// without a major civic entrance. Don't give the same treatment to
    /// the quiet side of the block. Check the finished curb at both ends
    /// of the frontage so a projecting shade doesn't span a road bend.
    static func streetActivity(jobs:Double,walk:Double,corridor:Double,main:Bool,
                               width:Double,relief:Double,curb:(Double)->Double?) -> Double {
        guard width>=8, relief<=0.38 else { return 0 }
        let activity = max(walk*0.65, (main ? 0.55:0.25)*jobs+0.25*corridor)
        guard activity>=0.27 else { return 0 }
        let half = width/2-0.6
        guard let left = curb(-half), let right = curb(half),
              min(left,right)>=1.4, max(left,right)<=5.5, abs(left-right)<0.6 else { return 0 }
        return min(0.62,activity)
    }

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
            // A large shop with a common canopy can occupy two old titles.
            // Narrower businesses retain individual projecting shades.
            let arcade = w>=16 && rng.draw()<0.44
            let n = min(3,max(1,Int(w/(arcade ? 9:7))))
            let span = (w-2)/Double(n)
            let awning = 0.62+0.32*rng.draw()
            // The main shell gives up its centre door on fitted shops.
            // Give every independent tenancy a glazed entrance below
            // its shade. One detailed wall replaces each plain window.
            let windows = FacadeStyle.make(use:.shop,neighborhood:.downtown,seed:seed,
                overrides:.init(material:.glass,windows:.grid,entrance:.shopfront,accent:FacadeAccent.none))
            for i in 0..<n {
                let x = (Double(i)+0.5-Double(n)/2)*span
                let tint = colors[Int(rng.draw()*Double(colors.count))]
                site.wall(x:x,z:front-0.055,y:0.12,width:span-0.53,height:2.91,depth:0.14,
                          style:windows,entry:true,level:1)
                if !arcade {
                    site.box(x,front-awning/2,3.03,span-0.21,0.35,awning,tint,0,1)
                }
            }
            if arcade {
                site.box(0,front-awning/2,3.03,w-1,0.4,awning,0xe2d2b7,0,1)
                if h>10 {
                    // Two projecting glazed bays give the flats over the
                    // shared shop a different rhythm to the ground floor.
                    for x in [-w/4,w/4] {
                        site.box(x,front-0.25,3.43,min(5,w*0.24),h-4.2,0.58,0x75868b,40,1)
                    }
                }
            }
        }

        // Joined lots already have roof bays tracing the former titles.
        guard !joined, h+2.5<=ceiling else { return shop ? site:nil }
        let type = rng.draw()
        if type<0.38 && h<17 && min(w,d)<24 {
            let tile = rng.draw()<0.48 ? 0x995540:0x596061
            let along = w>=d
            site.part("hip",0,0,h-0.04,max(w,d)-0.15,2.45,min(w,d)-0.15,tile,3,0,along ? 0:.pi/2)
        } else if type<0.42 && h>=17 && w>=12 && d>=12 && h+3.6<=ceiling {
            let run = min(d*0.58,13)
            let z = d*0.36-run/2
            site.box(0,z,h-0.03,w-5,3.1,run,0x636f73,40,1)
            site.box(0,z,h+3.07,w-4,0.35,run+1,0x8d857a,0,1)
            site.box(0,-d*0.35,h-0.03,w-3,0.65,1.1,0x667854,0,1)
        } else if type<0.74 && w>=14 && d>=12 {
            terrace(&site,at:h,rng:&rng)
        } else {
            // A pair of roof lights stays well inside the parapet.
            for x in [-0.2,0.2] {
                site.box(w*x,0,h-0.03,min(3,w*0.2),0.61,d*0.57,0x72888f,0,1)
            }
        }
        return site
    }

    /// Leave the rear stair landing and its route to the centre open.
    /// Use the longer axis for planting. A split garden can put a seat
    /// beside a planted island, leaving a path clear to the street edge.
    static func terrace(_ site:inout SiteModel,at h:Double,rng:inout CitySurvey.Random) {
        let w = site.width, d = site.depth
        let side = rng.draw()<0.5 ? -1.0:1.0
        let deck = h+0.14
        let paving = [0xb7ab98,0x9b9991,0xb09c89][Int(3*rng.draw())]
        site.box(0,0,h-0.03,w-2.2,0.17,d-2.2,paving,52,1)
        let stair = FacadeStyle.make(use:.apartment,neighborhood:.residential,seed:site.seed,
            overrides:.init(material:.panel,balconies:BalconyStyle.none,entrance:.plain,accent:FacadeAccent.none))
        // Pull the stair house away from the end wall on wider buildings.
        let inset = max(0,w-16)*0.24*rng.draw()
        site.wall(x:side*(w/2-3.45-inset),z:d/2-3.2,y:deck,width:3.6,height:2.32,depth:3.4,
                  style:stair,entry:true,level:1)

        let edge = w/2-1.4, front = 1.4-d/2
        // Preserve a planted share on broad roofs as well as small ones.
        // The stair starts 4.9 m from the back and needs a clear 2 m landing.
        let deep = min(d-8.4,(d-2.8)*(0.26+0.12*rng.draw()))
        let green = [0x617c45,0x80944e,0x628157,0x89965f][Int(4*rng.draw())]
        let layout = rng.draw()
        if (d>=15 || w>=19) && layout<0.58 {
            // The freestanding bed sits across the walk from the stair.
            // Leave paving around both ends, even on shallow, wide decks.
            let width = (edge-2.25)*(0.75+0.22*rng.draw())
            let run = (-2*front-0.2)*(0.65+0.15*rng.draw())
            let offset = (-2*front-run)*(rng.draw()-0.5)*0.42
            site.box(-side*(2.25+width/2),offset,deck,width,0.75,run,green,4,1)
            let span = (edge-1.5)*0.90
            site.box(side*(1.5+span/2),front+deep*0.525,deck,span,0.44,deep*0.95,0x526f41,4,1)
            // Face the shorter bed, with more than two metres of walk
            // between it and the seat. Three-tenancy shops can omit it.
            if site.parts.count<10 {
                site.part("bench",-side*1.5,0,deck,2.5,1,0.8,0x805a40,0,1,side * .pi/2)
            }
            return
        }
        if d>=15 && (d>w || layout<0.80) {
            let span = 2*edge*(0.74+0.25*rng.draw())
            site.box(side*(span/2-edge),front+deep/2,deck,span,0.44,deep,green,4,1)
            let width = min(edge-1.2,2*edge*(0.19+0.16*rng.draw()))
            let run = (-2*front-deep-0.25)*(0.54+0.44*rng.draw())
            site.box(-side*(edge-width/2),front+deep+0.25+run/2,deck,width,0.8,run,0x526f41,4,1)
        } else {
            let span = 2*edge*(0.74+0.25*rng.draw())
            let x = -side*(edge-span/2)
            site.box(x,front+deep/2,deck,span,0.36,deep,0xd5c4a7,0,1)
            site.box(x,front+deep/2,deck+0.36,span-0.42,0.32,deep-0.42,green,4,1)
        }
        // Keep the same ten-part limit even on three-tenancy shops.
        if site.parts.count<10 && rng.draw()<0.7 {
            site.part("bench",0,front+deep+0.85,deck,2.5,1,0.8,0x805a40,0,1)
        }
    }
}
