import Foundation

extension SiteModel {
    /// A stand faces -Z. Keep the access tunnel on its centre line so a
    /// concourse or an entrance apron can meet either end of the assembly.
    static func grandstand(width:Double,depth:Double,seed:UInt32) -> Self {
        var stand = Self(width:width,depth:depth,seed:seed)
        let concrete = 0xb9b6a7, steel = 0x44545b
        let seats = [0x476888,0x2e787a,0xaf4936,0x587298][Int(seed%4)]
        let tiers = min(10,max(3,Int(depth/1.48)))
        let run = depth/Double(tiers), rise = run*0.52
        let top = 0.46+depth*0.52
        let tunnel = min(5,width*0.09)
        var rear = 0.0
        for i in 0..<tiers {
            let z = (Double(i)+0.5)*run-depth/2
            let h = 0.46+rise*Double(i+1)
            let color = i==0 || i==tiers-1 ? concrete:seats
            if h<3.6 {
                let span = (width-tunnel)/2
                for side in [-1.0,1] {
                    stand.box(side*(width-span)/2,z,0,span,h,run,color)
                }
            } else {
                // A lintel spans the passage under the upper rows.
                stand.box(0,z,3.1,width,h-3.1,run,color)
                rear += run
            }
        }
        if rear>0 {
            let span = (width-tunnel)/2
            for side in [-1.0,1] {
                stand.box(side*(width-span)/2,(depth-rear)/2,0,span,3.1,rear,concrete)
            }
        }
        // Aisles rise along the rake, with a clear path down to the pitch.
        let bays = max(2,2*Int(width/32))
        for i in 0..<bays {
            let x = width*((Double(i)+0.5)/Double(bays)-0.5)
            stand.box(x,0,top-depth*0.26,1.24,rise*0.56,depth,0xd5ceaf,0,1,rise:depth*0.52)
        }
        if depth>=7 && seed & 4 == 0 {
            let cantilever = depth*(seed & 8 == 0 ? 0.64:0.80)
            let z = (depth-cantilever)/2
            let lift = cantilever*0.13
            let eave = top+4.1
            stand.box(0,z,eave+lift/2,width,0.46,cantilever,0xd2d5cd,rise:-lift)
            stand.box(0,z-cantilever/2+0.15,eave+lift-0.45,width,0.96,0.30,seats)
            for i in 0...bays {
                let x = (width-1.2)*(Double(i)/Double(bays)-0.5)
                stand.box(x,depth/2-0.42,top,0.54,4.52,0.59,steel)
                stand.box(x,z,eave+lift/2+0.44,0.42,0.52,cantilever,0xf0ecdf,0,1,rise:-lift)
            }
        }
        return stand
    }

    static func stadium(width:Double,depth:Double,seed:UInt32) -> Self {
        var site = Self(width:width,depth:depth,seed:seed)
        // Leave a run-off strip and a public circulation ring before
        // spending the remainder of the grant on additional seating.
        let w = min(105,width-36), d = min(68,depth-30)
        let side = min(20,(depth-d)/2-7.5)
        let end = min(19,(width-w)/2-8)
        let steel = 0x3c484e, stone = 0xd0cab9
        site.plate(0,0,width,depth,0x98988e,52,0.03)
        site.plate(0,0,w+9,d+8,0x46704a,4,0.07)
        site.append(.football(width:w+0.5,depth:d+0.5,seed:seed),at:0,0,y:0.06)
        let roof = seed & ~UInt32(4)
        let goal = width>=151 && seed & 16 == 0 ? roof:seed | 4
        for sign in [-1.0,1] {
            let south = sign<0
            let stand = Self.grandstand(width:w+3,depth:side,seed:south ? roof:seed)
            site.append(stand,at:0,sign*(d/2+4+side/2),yaw:south ? .pi:0)
            let terrace = Self.grandstand(width:d,depth:end,seed:goal)
            site.append(terrace,at:sign*(w/2+4.5+end/2),0,yaw:-sign * .pi/2)
            let apron = (depth-d)/2-4-side
            let front = sign*(depth/2-apron/2)
            site.plate(0,front,12,apron,0xd7c6a9,6,0.09)
            for k in [-1.0,1] {
                site.box(k*4.4,front,0,2.3,3.25,3,0x647984,40)
                // The four open corners carry light towers outside both
                // banking rectangles. Each light bank faces the field.
                let x = k*(w/2+7.5), z = sign*(d/2+7)
                let h = 19+0.65*side
                site.box(x,z,0,1.04,h,1.04,steel)
                site.box(x,z,h,6.5,2.65,0.7,stone,72,0,-sign*k * .pi/4)
            }
            site.box(w/2+end+5.6,sign*6.6,0,0.76,18.7,0.76,steel)
        }
        let screen = w/2+end+5.6
        site.box(screen,0,16.4,1.1,8.2,19,steel)
        site.box(screen-0.58,0,16.96,0.14,7.1,17.9,0x172731)
        return site
    }
}
