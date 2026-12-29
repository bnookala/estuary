/// A small terrace on a stepped apartment wing. The building opens onto
/// the rear (+Z) edge. Keep that landing and the central aisle clear.
enum ShoulderGarden {
    static func model(width w:Double,depth d:Double,seed:UInt32) -> SiteModel? {
        guard w.isFinite, d.isFinite, w>=5, d>=4.5 else { return nil }
        var site = SiteModel(width:w,depth:d,seed:seed)
        var rng = CitySurvey.Random(state:seed ^ 0xb549ab23)
        let side = rng.draw()<0.5 ? -1.0:1.0
        let stone = rng.draw()<0.5 ? 0xb8ad99:0x9c9b94
        let coping = rng.draw()<0.5 ? 0xd5c8ac:0x807972
        let deck = 0.10, deckInset = 0.08
        site.box(0,0,0,w-2*deckInset,deck,d-2*deckInset,stone,52,1)
        site.box(0,0.18-d/2,deck,w-0.16,0.97,0.2,coping,0,1)
        for sign in [-1.0,1.0] {
            site.box(sign*(w/2-0.18),0.1,deck,0.2,0.97,d-0.36,coping,0,1)
        }

        // Leave 1.6 m inside the rear edge for access from either side.
        let front = 0.58-d/2, run = d-2.26
        let span = min(2.4,0.22*w)
        let x = side*(w/2-0.48-span/2)
        let length = max(2.1,run*(0.68+0.31*rng.draw()))
        let z = front+length/2
        let green = rng.draw()<0.5 ? 0x77914f:0x52734b
        site.box(x,z,deck,span,0.36,length,coping,0,1)
        site.box(x,z,deck+0.36,span-0.18,0.22,length-0.18,green,4,1)
        let diameter = min(span-0.24,length*0.38)
        let leaves = rng.draw()<0.5 ? 0x59753f:0x829751
        for sign in [-1.0,1.0] {
            site.part("crown",x,z+sign*length*0.24,deck+0.58,
                      diameter,0.55+0.33*rng.draw(),diameter,leaves,9,1)
        }
        let seat = min(2.5,run)
        site.part("bench",-side*(w/2-1),front+seat/2,deck,
                  seat,1,0.8,0x805a40,0,1,side * .pi/2)

        // Match buildingWall's window pitch. Replace one complete bay, on
        // the bench side for even counts, without slicing adjacent windows.
        let bays = Double((Float(w)/3.2).rounded(.toNearestOrEven))
        let bay = w/bays
        let entry = bays.truncatingRemainder(dividingBy:2)==0 ? -side*bay/2:0
        let wall = d/2, sill = wall-deckInset
        let reveal = 0.025, jamb = deckInset-reveal
        // Fill the gap between paving and wall flush with the deck. The
        // surround and both glazed leaves sit entirely on this threshold.
        site.box(entry,wall-deckInset/2,0,bay,deck,deckInset,stone,52,1)
        site.box(entry,wall-reveal/2,deck,bay,2.8,reveal,coping,0,1)
        site.part("glazedPair",entry,sill+jamb/2,deck,min(2.1,bay-0.72),
                  2.5,jamb,0x38454b,0,1)
        site.box(entry,wall-0.31,deck+2.8,min(bay,2.55),0.10,0.62,coping,0,1)
        return site
    }
}
