import Foundation

extension SiteModel {
    /// A processional walk links the gate to the chapel. Group the graves
    /// into family plots on either side of the cross path. Larger grounds
    /// have wider grass aisles between plots, keeping the stones human scale.
    static func cemetery(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        var rng = CitySurvey.Random(state:seed)
        let hedge = 0x435b33, gravel = 0xc8bda4, masonry = 0xd7c8a9
        let roof = seed & 1 == 0 ? 0x525960:0x954e39
        let length = min(17,d*0.26), span = min(10,w*0.15)
        let rear = d/2-2.5, front = rear-length
        site.plate(0,(front-d/2)/2,3.6,d/2+front,gravel)
        site.plate(0,0,w-5,2.4,gravel,6,0.08)
        site.plate(0,front-1.6,span+2,3.4,gravel,52,0.10)
        site.box(0,rear-length/2,0,span,5.7,length,masonry,1)
        site.part("gable",0,rear-length/2,5.7,length+0.52,3.2,span+0.54,roof,3,0,.pi/2)
        site.box(0,front+0.65,0,3.7,9.1,3.6,masonry)
        site.box(0,front-1.17,0,1.94,3.15,0.12,0x514037)
        site.box(0,front+0.65,9.1,3.3,1.6,3.2,0x635c50,1)
        site.part("spire",0,front+0.65,10.7,4,6,4,roof)
        site.box(0,d/2-0.6,0,w,1.42,1.2,hedge)
        for side in [-1.0,1] {
            site.box(side*(w/2-0.6),0,0,1.2,1.42,d-2.4,hedge)
            site.box(side*(w/2+2.6)/2,-d/2+0.6,0,w/2-2.6,1.42,1.2,hedge)
            site.box(side*2.6,-d/2+0.6,0,0.96,2.56,1.2,masonry)
            let count = min(7,Int((front+d/2)/5))
            for i in 0..<count {
                let z = -d/2+3+(front+d/2-6)*Double(i)/Double(count-1)
                if abs(z)<2.6 { continue }
                site.part("spruce",side*4.2,z,0,2.45,7+rng.draw()*4,2.45,0x2c5337,9)
            }
            let width = w/2-10
            for end in [-1.0,1] {
                // A gap in the line of stones marks an unused family plot.
                let rows = min(4,Int((d/2-4.5)/3))
                let interval = (d/2-4.5)/Double(rows)
                for row in 0..<rows {
                    let z = end*(2+interval*(Double(row)+0.5))
                    let cluster = min(2.25,width/6)
                    for i in -2...2 where rng.draw()>0.09 {
                        let offset = Double(i)*cluster
                        let group = width>24 ? (i<0 ? -0.22:0.14)*width:0
                        let x = side*(7+width/2+group+offset)
                        let stone = rng.draw()>0.37 ? 0xd9d4c8:0x8b877f
                        site.box(x,z,0,0.87,0.77+0.57*rng.draw(),0.35,stone,0,1)
                    }
                }
            }
        }
        return site
    }
}
