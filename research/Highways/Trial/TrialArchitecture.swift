import Foundation
import simd

extension TrialPlaces {
    /// Two reusable round profiles and the observation wheel truss. Use
    /// physical meshes so silhouettes and shadows survive a change in view.
    static func install(_ bytes:inout Data,_ directory:inout Directory) {
        typealias V=SIMD3<Float>
        var mesh=[Float]()
        func tri(_ a:V,_ b:V,_ c:V,_ normal:V) {
            let n=simd_normalize(normal)
            for p in [a,b,c] {mesh += [p.x,p.y,p.z,n.x,n.y,n.z,0]}
        }
        func save(_ key:String) {
            directory.meshes[key] = .init(offset:bytes.store(mesh),count:mesh.count/7)
            mesh.removeAll(keepingCapacity:true)
        }
        let y=V(0,1,0)
        for top:Float in [1,0.33] {
            for i in 0..<36 {
                let a=Float(i)*Float.pi/18,b=Float(i+1)*Float.pi/18
                let l=V(cos(a),0,sin(a))/2,r=V(cos(b),0,sin(b))/2
                let p=l*top+y,q=r*top+y,n=l+r+y*((1-top)*0.5)
                tri(l,p,r,n);tri(r,p,q,n);tri(y,q,p,y);tri(.zero,l,r,-y)
            }
            save(top==1 ? "roundHouse":"lantern")
        }
        func strut(_ a:V,_ b:V,_ r:Float) {
            let u=simd_normalize(b-a)
            let cross=simd_normalize(simd_cross(u,abs(u.z)<0.95 ? V(0,0,1):y))*r
            let other=simd_cross(cross,u)
            let offsets=[cross,other,-cross,-other]
            for i in 0..<4 {
                let m=offsets[i],n=offsets[(i+1)%4]
                tri(a+m,a+n,b+n,m+n);tri(a+m,b+n,b+m,m+n)
            }
        }
        for s:Float in [-1,1] {
            let z=s*0.042, hub=V(0,0.5,z)
            for i in 0..<32 {
                func rim(_ k:Int)->V {
                    let t=Float(k)*Float.pi/16
                    return hub+V(cos(t),sin(t),0)*0.5
                }
                strut(rim(i),rim(i+1),0.009)
                strut(hub,rim(i),0.0038)
                strut(rim(i),rim(i)-V(0,0,2*z),0.005)
            }
            for t:Float in [-1,1] {strut(hub,V(t*0.20,-0.083,z*2.6),0.018)}
        }
        strut(V(0,0.5,-0.067),V(0,0.5,0.067),0.044)
        save("wheelTruss")
    }

    func architecture()->SiteModel {
        var m=SiteModel(width:w,depth:d,seed:seed)
        var random=CitySurvey.Random(state:seed)
        let stone=0xd9ceb6, bronze=0x44887e
        switch use {
        case .drum:
            let glass=[0x557888,0x7299aa,0x4c686f,0x898b87][Int(seed%4)]
            let rings=seed%3==0
            let base=min(6,h*0.4)
            m.part("roundHouse",0,0,-2,w,2+base,w,0x455764,2)
            let count=h>45 ? 3:1
            let step=(h-base)/Double(count)
            var diameter=w
            for i in 0..<count {
                let floor=base+Double(i)*step
                diameter=w*(0.91-Double(i)*(rings ? 0.02:0.061))
                m.part("roundHouse",0,0,floor,diameter,step,diameter,glass,2)
                for y in stride(from:floor,to:floor+step-0.35,by:rings ? 3.55:7.1) {
                    let r=diameter+(rings ? 1.35:0.35)
                    m.part("roundHouse",0,0,y,r,rings ? 0.46:0.23,r,rings ? 0xe8d8ba:0xb8c6cb)
                }
            }
            m.part("roundHouse",0,0,h,diameter+0.45,0.64,diameter+0.45,0xd0d3c8)
            m.part("roundHouse",0,0,h+0.63,w*0.46,2.3,w*0.46,0x79858a)
            m.box(0,-w*0.44,3.14,w*0.32,0.3,w*0.15,stone)
            if h<22 {
                // The short corner building is a cafe. Give the entrance
                // its own awning and a glazed shopfront below the offices.
                m.part("roundHouse",0,0,3.24,w,0.54,w,0xb44231)
                for i in -3...3 {
                    let awning=i.isMultiple(of:2) ? 0xf7e0bb:0xb44231
                    m.box(Double(i)*w*0.054,-w*0.489,3.06,w*0.054,0.33,2.0,awning)
                }
            }
        case .deck:
            let a=min(w-1,64),b=min(d-2,52)
            m.plate(0,0,w,d,0xb2ae9d,52)
            m.append(.garage(width:a,depth:b,seed:seed),at:0,(b-d)/2+1,y:0.12)
            if d-b>8 {m.garden(x:0,z:b-d/2+(d-b)/2,width:w*0.88,seed:seed)}
        case .hall:
            let l=min(90,w-6),depth=min(36,d*0.54),z=d*0.09
            let roof=10.8+3.1*floor(l/35),span=l*0.38
            m.plate(0,0,w,d,0xc6bda6,52)
            m.box(0,z,0,l,roof,depth,stone,19)
            m.box(0,z,roof,l+0.9,0.65,depth+1,0xf1e7d0)
            m.part("hip",0,z,roof+0.62,l,2.8,depth,0x62787a)
            let front=z-depth/2-2.5
            m.box(0,front,0,span+2,0.77,5.6,stone)
            for i in 0...6 {
                let x=span*(Double(i)/6-0.5)
                m.part("roundHouse",x,front-1.55,0.65,1.08,roof,1.08,0xf1e9db)
            }
            m.box(0,front,roof,span+2,1,5.8,0xeee4d0)
            m.part("gable",0,front,roof+1,span+2,3.45,5.8,bronze)
            let r=min(15,depth*0.68)
            m.part("roundHouse",0,z,roof,r,6,r,0xe7d9be,19)
            m.part("lantern",0,z,roof+6,r+1.2,5.7,r+1.2,bronze)
            m.part("roundHouse",0,z,roof+11.7,r*0.28,2,r*0.28,stone)
            m.part("lantern",0,z,roof+13.7,r*0.36,2,r*0.36,bronze)
            m.box(0,z,roof+15,0.28,3.5,0.28,0xe2b75c)
            for side in [-1.0,1] {
                let x=w*0.31*side
                m.garden(x:x,z:-d*0.408,width:w*0.29,seed:seed)
                m.box(x,-d*0.313,0.12,0.19,8,0.19,0xdcd5c9)
                m.box(x+1.2,-d*0.313,6.73,2.46,1.4,0.12,side<0 ? 0xb54e45:0x357d9b)
            }
        case .post,.transfer:
            let mail=use == .post
            let doors=max(3,Int((w-16)/7.6)), span=Double(doors)*7.6
            let z=d*(mail ? 0.21:0.257),depth=d*(mail ? 0.5:0.376)
            let paint=mail ? 0x305885:0x3c7160, lip=z-depth/2
            m.plate(0,0,w,d,0x727471)
            m.box(0,z,0,span,10,depth,0xb7bcb4,1)
            m.box(0,z,9.2,span+0.9,1.05,depth+1,paint)
            m.part(mail ? "barrel":"sawtooth",0,z,10.2,span,3.7,depth,0xcecebe)
            m.box(0,lip-1.5,5.6,span,0.37,3.3,0xe2dccb)
            for i in 0..<doors {
                let x=(Double(i)-Double(doors-1)/2)*7.6
                m.box(x,lip-0.13,0.18,4.4,4.92,0.38,0x424949)
                m.box(x,lip-0.36,3.7,4.15,1.34,0.16,0xb0b5ad)
                if mail {
                    m.plate(x+3,lip-5,0.15,9.5,0xf3dca7,6,0.14)
                    if random.draw()<0.66 {
                        m.part("van",x,lip-3.1,0.12,2.25,2.7,5.2,0xf0f0eb)
                        m.box(x,lip-2.8,1.2,2.32,0.43,4.2,paint)
                    }
                } else if abs(x)>6 {
                    let c=[0x33846a,0x426589,0xc59246,0x944631][i%4]
                    for dz in [0.0,7.2] {
                        m.box(x,lip-5-dz,0.16,5.8,2.15,3.4,c)
                        m.box(x,lip-5-dz,2.28,5.37,0.31,3.03,0x59594d)
                    }
                }
            }
            if mail {
                m.box(-span*0.32,-d/2+4,0,span*0.27,6.5,7,0x486176,2)
                m.box(-span*0.32,-d/2+4,6.48,span*0.29,0.47,7.65,0xf2ebda)
            } else {
                m.box(0,-d/2+5,0.1,5.2,0.22,9,0xc0beb5)
                m.box(5,-d/2+4,0,3.5,3.1,4,paint,2)
            }
        case .midway,.zoo:
            if use == .zoo {
                let lot=min(32,d*0.275)
                var park=SiteModel(width:w,depth:d-lot,seed:seed)
                park.attractions(fair:false)
                m.append(park,at:0,lot/2)
                let span=(w-6)/2
                m.plate(0,(lot-d)/2,6,lot,0xbeb198,52)
                for side in [-1.0,1] {
                    let cars=SiteModel.streetParking(width:span,depth:lot,seed:seed &+ (side>0 ? 1:0))
                    m.append(cars,at:side*(3+span/2),(lot-d)/2)
                }
            } else {m.attractions(fair:true)}
        }
        return m
    }
}

extension SiteModel {
    mutating func garden(x:Double,z:Double,width span:Double,seed:UInt32) {
        box(x,z,0.1,span,0.48,2.8,0xc0ae96)
        box(x,z+0.66,0.55,span-0.42,0.88,1.13,0x395832)
        box(x,z-0.57,0.53,span-0.4,0.28,1.07,0x6b863c)
        let count=max(1,Int(span/0.64))
        for i in 0..<count {
            let tint=[0xc94842,0xe69780,0xffcd4a,0xefe9d8,0xb488bd][(Int(seed%5)+i/4)%5]
            part("bedPlant",x+span*((Double(i)+0.5)/Double(count)-0.5),z-0.6,0.72,0.66,0.5,0.76,tint,0,1)
        }
    }
}
