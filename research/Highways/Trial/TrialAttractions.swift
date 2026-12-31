import Foundation
import simd

extension SiteModel {
    mutating func attractions(fair:Bool) {
        var rng=CitySurvey.Random(state:seed)
        let x=width/2,z=depth/2
        let paints=[0xcc543d,0xffc454,0x408e9b,0xf5ebcd,0x88608d]
        let mirror:Double=rng.draw()<0.5 ? -1:1
        plate(0,0,width,depth,0x719050,4)
        // The axes are also the two main walks. Visitor gates face the
        // surveyed footway. Subdivide each bank by the frontage available.
        plate(0,0,5,depth,0xd2ba91,52,0.16)
        let cross=(rng.draw()-0.5)*max(0,z-32)*0.59
        if fair {plate(0,cross,width-4,4.6,0xd2ba91,52,0.16)}
        for s in [-1.0,1] {
            plate(0,s*(z-5),width-7,3.7,0xd2ba91,52,0.16)
            plate(s*(x-5),0,3.7,depth-7,0xd2ba91,52,0.16)
            box(s*4.5,-z+2,0,3.7,4.4,3.8,0xbc784c,19)
            part("hip",s*4.5,-z+2,4.36,4.25,2,4.3,0x47695c)
            box(s*(x-0.9),0,0.1,1.3,1.4,depth-1,0x476432)
            box(s*(x+8)*0.5,-z+1,0.1,x-9,1.4,1.4,0x476432)
        }
        box(0,-z+2,4,7,1.76,1,0x376458)
        if fair {
            let end:Double=rng.draw()<0.5 ? 1:-1
            let front=z+end*cross, back=z-end*cross
            let dia=min(54,0.65*x,1.05*back), cx=x*0.46*mirror, cz=(cross+end*z)*0.5
            let lift=dia/12
            plate(cx,cz,x-12,back-12,0xbeb4a7,52,0.2)
            part("wheelTruss",cx,cz,lift,dia,dia,dia,0xfffbde)
            for k in 0..<16 {
                let t=Double(k)*Double.pi/8
                let px=cx+cos(t)*dia/2,py=lift+(sin(t)+1)*dia/2
                box(px,cz,py-1.56,2.35,1,2.8,paints[k%5])
                box(px,cz,py-0.56,2.14,1.1,2.6,0x415e63,2)
                box(px,cz,py+0.54,2.42,0.2,2.9,paints[k%5])
            }
            for s in [-1.0,1] {
                let px = -cx, pz=(cross+s*z)/2
                let r=min((z-s*cross-13)*0.48,x*0.33)*(0.73+0.22*rng.draw())
                if s<0 {
                    // A pavilion faces a fan of seats across the midway.
                    let wide=min(x-15,2.3*r), deep=min(z-s*cross-10,1.9*r)
                    plate(px,pz,wide,deep,0xbaaa92,52,0.20)
                    box(px,pz-deep*0.26,0.2,wide*0.76,0.95,deep*0.37,0x795241)
                    for side in [-1.0,1] {
                        box(px+side*wide*0.35,pz-deep*0.26,1.1,0.54,5.4,0.54,0xd7d6bd)
                    }
                    part("barrel",px,pz-deep*0.26,6.45,wide*0.83,2.9,deep*0.46,0xf2c056)
                    for row in 0..<Int(deep*0.23) {
                        let z=pz+Double(row)*1.65+0.6
                        for side in [-1.0,1] {
                            box(px+side*wide*0.23,z,0.2,wide*0.34,0.62,0.67,0x6c4741)
                        }
                    }
                    continue
                }
                part("roundHouse",px,pz,0,r*2,1.7,r*2,0xc74737)
                part("roundHouse",px,pz,1.68,r*1.99,0.25,r*1.99,0xf4d292)
                part("roundHouse",px,pz,1.8,1.3,9,1.3,0xe4dbbb)
                for i in 0..<16 {
                    let a=Double(i)*Double.pi/8
                    let dx=cos(a)*r*0.83,dz=sin(a)*r*0.83
                    part("roundHouse",px+dx,pz+dz,1.9,0.28,4.65,0.28,0xd6c897)
                    box(px+dx,pz+dz,2.1,1.41,1.1,1.6,paints[i%5],0,0,a)
                }
                part("lantern",px,pz,6.5,r*2.05,5.25,r*2.05,0x339ca0)
            }
            let market=(cross-end*z)*0.5
            let rows=max(1,Int((front-10)/14))
            for j in 0..<rows {
              let row=market+(Double(j)-(Double(rows)-1)/2)*14
              plate(cx,row-4.5,x-8,3.2,0xd2ba91,52,0.16)
              for i in 0..<Int((x-13)/7) {
                let px=mirror*(9.5+7*Double(i))
                box(px,row,0,5.8,3.5,7.1,0xe3cda8,19)
                part("gable",px,row,3.4,6.55,2.2,7.7,paints[i%5])
                box(px,row-3.5,2.8,6,0.28,2.2,0xf7edca)
              }
            }
        } else {
            for sx in [-1.0,1] {
                // Visitor paths branch at the habitat boundaries. Larger
                // parcels take more enclosures, each scaled to its land use.
                let habitable=depth-11
                let count=max(1,min(Int(habitable/23),Int((habitable/(24+13*rng.draw())).rounded())))
                let a=sx*(x-4)/2,w=x-12
                let habitat=Int(rng.draw()*Double(count))
                let spacing=(depth-11)/Double(count)
                for j in 0..<count {
                let b = -z+5.5+(Double(j)+0.5)*spacing
                let d=spacing-5.3
                let sz:Double=b>0 ? 1:-1
                if j>0 {plate(a,b-spacing/2,x-1,3.75,0xd2ba91,52,0.16)}
                let water=sx==mirror && j==habitat, grass=sx != mirror && j==habitat
                let r=min(w,d)*0.34
                plate(a,b,w,d,water ? 0xbeb59b:grass ? 0xb7b36a:0x89a354,4,0.14)
                for s in [-1.0,1] {
                    box(a,b+d*s/2,0.1,w,1.55,0.19,0x675a48)
                    box(a+w*s/2,b,0.1,0.19,1.55,d,0x675a48)
                }
                part("roundHouse",a-w*0.16,b,0.18,r*(water ? 1.92:1.28),0.18,r*(water ? 1.74:0.83),0x5eacb1)
                box(a+w*0.22,b+sz*d*0.26,0,11,grass ? 6:4,8,0x9e7154,19)
                part("hip",a+w*0.22,b+sz*d*0.26,grass ? 6:4,12,2.8,9,0x5b6852)
                for k in 0..<Int(w/4) {
                    let px=a+(rng.draw()-0.5)*(w-6)
                    let pz=b+(k%2==0 ? 1.0:-1.0)*(d/2-2.5)
                    if px>a && (pz-b)*sz>0 {continue}
                    part("crown",px,pz,0,4.5,5+rng.draw()*6,4.6,0x4d763b,9)
                }
                let herd=2+Int(rng.draw()*2)
                for i in 0..<herd {
                    let px=a+2+Double(i)*4.6,pz=b-sz*min(d*0.34,3+rng.draw()*4)
                    animal(px,pz,grass:grass,tint:grass ? 0xc19751:water ? 0x757b74:0x8b694a)
                }
            }}
        }
    }

    private mutating func animal(_ x:Double,_ z:Double,grass:Bool,tint:Int) {
        let leg=grass ? 1.75:0.94,neck=grass ? 2.37:0.47
        for i in [-1.0,1] {for j in [-1.0,1] {
            box(x+i*0.7,z+j*0.34,0.18,0.22,leg,0.22,tint,0,1)
        }}
        box(x,z,leg,2,1,1,tint,0,1)
        box(x+0.78,z,leg+0.94,0.43,neck,0.48,tint,0,1)
        box(x+0.98,z,leg+neck+0.8,0.91,0.44,0.5,tint,0,1)
    }
}
