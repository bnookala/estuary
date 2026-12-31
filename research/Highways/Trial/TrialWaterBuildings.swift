import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

extension TrialWater {
    private static func pile(_ site:Site,_ map:Landscape,_ x:Double,_ z:Double,
                             _ top:Double,_ width:Double,_ model:inout SiteModel) {
        let base=map.ground(site.at(x,z))-site.deck-1
        model.part("drum",x,z,base,width,max(0.2,top-base),width,0x544838)
    }

    // Arcade bays fit the usable frontage independently either side of the
    // street arrival. The clock belfry marks the passage to the slip gallery.
    static func terminal(_ s:Site,_ map:Landscape,_ left:Double,_ right:Double,
                         _ slips:[(x:Double,run:Double)],_ key:UInt32)->SiteModel {
        let width=left+right, mid=(right-left)/2
        var m=SiteModel(width:width,depth:(slips.map(\.run).max() ?? 0)+5.3,seed:key)
        let trim=0xf6e8cc,stone=0xddbc8d,glass=0x34505a,metal=0x3c807a
        m.box(mid,-15.35,-1.05,width,1.05,41.3,0xc6b79f,4)
        m.box(mid,2.2,0.01,width,0.05,0.72,0xb87759)
        for x in stride(from:-left+3,to:right,by:6) {
            for z in [2.0,-14,-33] {pile(s,map,x,z,-0.85,1.5,&m)}
        }
        let rise=9+floor(5*s.demand)
        for sign in [-1.0,1] {
            let span=(sign<0 ? left:right)-6
            guard span>0 else {continue}
            let x=sign*(6+span/2)
            m.box(x,-14,0,span,rise,16,stone)
            m.part("hip",x,-14,rise,span+0.6,3.5,19,metal,3)
            m.box(x,-14,rise-0.75,span+0.5,0.8,20,trim)
            m.box(x,-14,rise+2.6,span*0.85,1.9,4,glass)
            m.part("gable",x,-14,rise+4.5,span*0.85+1,0.85,5.5,0x67a298,3)
            for bay in 0..<Int(span/6) {
                let a=sign*(9+Double(bay)*6)
                for side in [-1.0,1] {
                    m.box(a,-14+side*8,0,4.8,rise-1.5,0.3,glass,40)
                    m.part("arcade",a,-14+side*9.2,0,6,rise-0.74,1.3,trim)
                    m.box(a,-14+side*8.9,4.7,5.4,0.28,3.9,metal)
                }
                if bay.isMultiple(of:2) {
                    m.part("lamp",a,3,0,1.9,5.5,2,0x45473c,0,1)
                    m.part("bench",a,-1,0,2.7,1.1,0.95,0x844828,0,1)
                }
                let k=planKey(s.at(a,-1),key)
                for i in 0..<(1+Int(k%5)) {
                    let offset=Double((k>>i)%30)/7-2
                    m.part("walker",a+offset,-25-Double(i)*2,0,0.65,1.8,0.62,
                           [0x185b8b,0xeac257,0x813638,0x3c3a36][Int((k>>i)%4)],0,1)
                }
            }
        }
        let h=rise+10+floor(width/13)
        for sign in [-1.0,1] {m.box(sign*4.5,-14,0,3,8,21,stone)}
        m.box(0,-14,8,12,h-8,21,stone)
        m.box(0,-14,8,12.5,1,22,trim)
        m.box(0,-14,h,13.8,1.1,23,trim)
        for sign in [-1.0,1] {
            m.box(0,-14+sign*10.5,11,6,h-13,0.35,glass)
            for x in [-3.5,0,3.5] {m.box(x,-14+sign*10.9,10,0.84,h-10,1.2,trim)}
        }
        m.box(0,-14,h+1.1,11,10,11,0xad7250)
        for turn in 0..<4 {
            let a=Double(turn)*Double.pi/2
            func dial(_ x:Double,_ y:Double,_ z:Double,_ w:Double,_ high:Double,_ color:Int) {
                m.box(x*cos(a)-z*sin(a),x*sin(a)+z*cos(a)-14,h+6+y-high/2,w,high,0.16,color,0,0,a)
            }
            for k in -7...7 {
                let y=Double(k)*0.49
                dial(0,y,5.59,sqrt(3.7*3.7-y*y)*2,0.5,trim)
            }
            for k in 0..<12 {
                let t=Double(k)*Double.pi/6
                dial(sin(t)*3,cos(t)*3,5.72,0.36,0.38,glass)
            }
            dial(-0.95,0,5.76,2.3,0.4,glass)
            dial(0,1.24,5.77,0.35,2.8,glass)
        }
        m.box(0,-14,h+11.1,12.4,1,12.4,trim)
        m.box(0,-14,h+12,8.4,4.2,8.4,glass)
        for x in [-4.2,4.2] {for z in [-18.2,-9.8] {m.box(x,z,h+12,1,4.2,1,trim)}}
        m.part("pyramid",0,-14,h+16.2,11.7,9.8,11.7,metal,3)
        m.part("drum",0,-14,h+25.5,0.4,4,0.4,0xe3aa49)

        for (i,slip) in slips.enumerated() {
            let x=slip.x, n=slip.run-36, z = -slip.run+22
            let color=[0xde7327,0x2e6989,0xa54038][(Int(key%3)+i)%3]
            for side in [-1.0,1] {
                let u=x+side*9.6
                m.box(u,-36-n/2,-0.82,4.6,0.82,n,0xb6875b,4)
                for a in stride(from:39.0,to:slip.run,by:7) {
                    pile(s,map,u,-a,-0.62,1.2,&m)
                    m.part("drum",u+side*1.8,-a,0,0.38,3.5,0.38,trim)
                    m.box(u-side*2.3,-a,-1.84,0.65,2,1.7,0x32393d)
                }
                m.box(u,-36-n/2,3.5,4.8,0.37,n,metal)
                m.box(u,-34,3.5,4.8,0.37,4,metal)
                m.box(u,-32,0,0.52,3.6,0.52,trim)
            }
            let water=map.waterLevel(s.at(x,z)) ?? s.water
            m.part("ferry",x,z,water-s.deck,1,1,1,color,0,0,.pi)
        }
        return m
    }
}

extension TrialWater {
    static func wharf(_ s:Site,_ map:Landscape,_ run:Double,_ key:UInt32)->SiteModel {
        var m=SiteModel(width:24,depth:run+5.3,seed:key)
        let trim=0xe8dcbb, yellow=0xf6ae31, steel=0x364651
        let paint=[0x9c4a35,0x2f6269,0x577b91][Int(key%3)]
        m.box(0,(5.3-run)/2,-0.85,24,0.85,run+5.3,0xac885d,4)
        m.box(2,(5-run)/2,0,6.4,0.06,run+5,0x736e63)
        for z in stride(from:1.5,through:-run,by:-7) {
            for x in [-10.4,0,10.4] {pile(s,map,x,z,-0.72,1.15,&m)}
            m.box(12,z,-2.4,0.8,2.6,1.7,0x393c3b)
            m.part("drum",11.2,z,0,0.74,0.66,0.74,yellow)
            m.box(-0.7,z,0.06,0.21,0.03,4.2,0xf6eac0)
        }
        let bays=Int((run-18)/8), span=Double(bays)*8, mid = -5-span/2
        m.box(-6,mid,0,9,6.3,span,paint,19)
        m.part("gable",-6,mid,6.3,span+1,2.45,10.5,0xc7c4ae,3,0,.pi/2)
        for i in 0..<bays {
            let z = -9-Double(i)*8
            m.box(-1.5,z,0,0.23,4.8,4.5,steel)
            m.box(-1,z,4.8,1.5,0.24,5.5,trim)
            m.box(-6,z,8.25,2.2,0.55,4,0x91b8b6)
            if i.isMultiple(of:2) {m.part("lamp",-10.7,z,0,2,7,2,steel,0,1)}
            if z < -run+29 {continue}
            let k=planKey(s.at(8,z),key)
            for j in 0..<Int(k%5)+1 {
                let y=Double(j/2)*1.18
                let color=[0xb5412e,0xecba4e,0xf2e4ba,0x486b78][(i+j)%4]
                m.box(8,z+Double(j%2)*3-1.5,y,3.2,1.15,2.8,color)
                m.box(8,z+Double(j%2)*3-1.5,y+1,3.28,0.1,2.92,steel)
            }
        }
        m.part("van",2,-12,0.07,2.3,2.65,5.9,0xe6e1cf)
        // A short derrick on a rotating base slews over the after deck.
        let z = -run+22
        m.part("drum",8,z,0,5.1,1.35,5.1,steel)
        m.part("drum",8,z,1.3,2.6,9,2.6,yellow)
        m.box(8,z,10.3,4.7,3.2,4.7,yellow)
        m.box(8,z+2,11.1,3.5,1.6,0.9,0x345467,40)
        m.box(8,z,13.5,1.2,10,1.2,yellow)
        m.box(11,z,15,1.2,1.35,19,yellow,0,0,-.pi/2,rise:5.5)
        m.box(2.8,z,11,3,2.8,3.9,steel)
        m.box(14,z,20.6,0.26,0.26,12,steel,0,0,-.pi/2,rise:-5.5)
        m.box(19,z,14,0.23,3.6,0.23,steel)
        m.box(19,z,13.4,0.62,1.1,1.1,yellow)
        let boat = -run+14
        m.part("tug",19,boat,(map.waterLevel(s.at(19,boat)) ?? s.water)-s.deck,1,1,1,0xc64321)
        return m
    }

    // The submerged joints and pile heights follow the bed. Erosion spreads
    // across neighbouring bents, leaving stretches of bare and broken piles.
    static func relic(_ s:Site,_ map:Landscape,_ run:Double,_ key:UInt32)->SiteModel {
        var m=SiteModel(width:12,depth:run,seed:key)
        var rng=CitySurvey.Random(state:key)
        let count=Int(run/4), pitch=run/Double(count)
        let width=8+3*rng.draw()
        var loss=0.05
        for i in 0...count {
            let z = -Double(i)*pitch
            loss=min(1,max(0,loss*0.64+0.38*rng.draw()+0.21*Double(i)/Double(count)-0.10))
            let intact=loss<0.47
            for x in [-width/2,0,width/2] {
                if !intact && rng.draw()<0.23 {continue}
                let h=intact ? -0.53:rng.draw()*1.9-1.5
                pile(s,map,x,z,h,0.73+0.45*rng.draw(),&m)
                if !intact && h > -1.2 {m.part("drum",x,z,h,0.84,0.09,0.84,0xb3a48f)}
            }
            if intact {m.box(0,z,-0.68,width+1.2,0.47,0.69,0x6b5744)}
            if i==count {break}
            let wood=[0x987d60,0x7d6d59,0x6d614d,0x917059]
            for j in 0..<7 where rng.draw()>loss*1.35 {
                let x=width*(Double(j)-3)/6
                let y = intact ? -0.22:-0.55-rng.draw()*0.47
                m.box(x,z-pitch/2,y,width/6-0.04,0.26,pitch,wood[Int(rng.draw()*4)],0,0,
                      intact ? 0:(rng.draw()-0.5)*0.3,rise:loss*(rng.draw()-0.5))
            }
        }
        // Block entry to the decayed deck.
        for x in [-5.0,0,5] {pile(s,map,x,-5.55,1.65,0.42,&m)}
        for y in [0.65,1.38] {m.box(0,-5.55,y,10.4,0.3,0.27,0xb35f38)}
        return m
    }
}
