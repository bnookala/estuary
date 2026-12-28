import Foundation

extension SiteModel {
    static func parking(width:Double,depth:Double,seed:UInt32) -> SiteModel {
        var lot = SiteModel(width:width,depth:depth,seed:seed)
        let verge = width >= 30 && depth >= 18 ? 3.0:0
        lot.plate(0,0,width,depth,0x555959,6)
        lot.parkingRows(width:width-2*verge,depth:depth,z:0,y:0.10,outdoors:true)
        if verge>0 {
            for sign in [-1.0,1] {
                let x = sign*(width-verge)/2
                lot.plate(x,0,verge,depth,0xbcb19d,52,0.11)
                let z = sign*depth*0.32
                lot.box(x,z,0.12,2.4,0.21,4.6,0x758753)
                lot.part("crown",x,z,0.31,2.9,5.4,2.9,0x59753f,9,1)
            }
        }
        return lot
    }

    /// Stripe whole 2.7 m bays. Leave a continuous throat from the
    /// street to every transverse aisle, including on the top deck.
    private mutating func parkingRows(width:Double,depth:Double,z:Double,y:Double,outdoors:Bool = false) {
        var rng = CitySurvey.Random(state:seed ^ 0xb6c93f03)
        let colors = [0xeadfca,0x416379,0x882f24,0xa9b1b4,0x34383e,0xf2f2e9]
        let pairs = max(1,min(outdoors ? 7:3,Int(depth/16)))
        let rows = depth<16 ? 1:2*pairs
        let bays = Int((width-6)/5.4)
        let run = Double(bays)*2.7
        guard bays>0 else { return }
        let occupancy = min(0.39+0.47*rng.draw(),(outdoors ? 56:8)/Double(2*bays*rows))
        for row in 0..<rows {
            let back = rows==1 || row%2==1
            let band = depth/Double(pairs)
            let center = z-depth/2+band*Double(row/2)+(back ? band-2.5:2.5)
            for sign in [-1.0,1] {
                let x = sign*(3+run/2)
                plate(x,center,run,5,0x575c5d,53,y)
                for bay in 0..<bays {
                    let along = x-run/2+2.7*(Double(bay)+0.5)
                    // Use the same bay in successive rows to shade both
                    // sides of a circulation aisle. Keep the roof clear.
                    if outdoors && bays>=9 && bay+1<bays && bay%10==5 {
                        box(along,center,y+0.01,2.63,0.19,4.8,0x798455)
                        part("crown",along,center,y+0.2,3.86,6.35,4.14,0x627d43,9,1)
                        continue
                    }
                    guard rng.draw()<occupancy else { continue }
                    let van = rng.draw()<0.10
                    let paint = colors[Int(rng.draw()*Double(colors.count))]
                    part(van ? "van":"saloon",along,center,y+0.02,van ? 2.1:1.91,
                         van ? 2.16:1.53,van ? 4.89:4.53,paint,0,1,back ? 0:.pi)
                }
            }
        }
    }

    static func garage(width:Double,depth:Double,seed:UInt32) -> SiteModel {
        // Additional land buys short-stay bays instead of a longer ramp.
        // The visitor aisle continues straight into the deck entrance.
        let w = min(width,64), d = min(depth,52)
        let deck = Self.parkingDeck(width:w,depth:d,seed:seed)
        guard width>w || depth>d else { return deck }
        var site = Self(width:width,depth:depth,seed:seed)
        if depth-d>=12 {
            let front = depth-d
            site.plate(0,-d/2,6,front,0x555959,6,0.04)
            let lot = Self.parking(width:min(width,106),depth:min(front,34),seed:seed)
            site.append(lot,at:0,(front-d-lot.depth)/2)
            site.append(deck,at:0,front/2)
        } else {
            site.append(deck,at:0,(d-depth)/2)
            if width-w>=36 {
                let lot = Self.parking(width:(width-w)/2-2,depth:d-7,seed:seed)
                site.plate(width/4,-depth/2+3.5,width/2,7,0x555959,6,0.09)
                site.append(lot,at:(width+w)/4,7+(lot.depth-depth)/2)
            }
        }
        return site
    }

    private static func parkingDeck(width:Double,depth:Double,seed:UInt32) -> SiteModel {
        var garage = SiteModel(width:width,depth:depth,seed:seed)
        let levels = 3+Int(seed%4), step = 3.25
        let roof = Double(levels)*step
        let concrete = 0xb4aea0, accent = seed & 4 == 0 ? 0x3e757d:0xaa5942
        let w = width-2, d = depth-10, z = depth/2-4
        let ramp = w-14
        garage.plate(0,0,width,depth,0x626361,6)
        // Open frames with the rear bay split into two landings. Stacked
        // one-way ramps arrive behind the next deck, clear of parked cars.
        for side in [-1.0,1] {
            let x = side*(w/2-3.5)
            let spans = Int(ceil((d-2)/18))
            for i in 0...spans {
                let row = -2+(d-2)*(Double(i)/Double(spans)-0.5)
                garage.box(side*(w/2-0.56),row,0,0.9,roof,1.2,concrete)
                garage.box(side*5,row,0,0.86,roof,1.1,concrete)
                if w>=46 {
                    garage.box(side*(w/4+2.5),row,0,0.86,roof,1.1,concrete)
                }
            }
            for floor in 1...levels {
                garage.box(x,z,Double(floor)*step-0.37,7,0.37,6,concrete)
            }
        }
        for floor in 1...levels {
            let y = Double(floor)*step
            garage.box(0,-2,y-0.37,w,0.37,d,concrete)
            garage.box(0,-2-d/2+0.15,y,w,0.82,0.3,concrete)
            garage.box(0,z,y-step/2-0.33,5.9,0.33,ramp,0x787a76,0,0,-.pi/2,rise:step)
            garage.box(0,z+2.85,y-step/2,0.23,0.91,ramp,concrete,0,0,-.pi/2,rise:step)
        }
        garage.parkingRows(width:w-14,depth:d-1,z:-2,y:roof+0.05)
        let core = -(w/2-3.4)
        garage.box(core,1-depth/2+3,0,5.6,roof+3.8,7,0x55707d,2)
        garage.box(core,1-depth/2-0.6,0,1.5,roof+3.9,0.65,accent)
        garage.box(0,1.7-depth/2,2.85,8.2,0.35,3.3,accent)
        return garage
    }
}
