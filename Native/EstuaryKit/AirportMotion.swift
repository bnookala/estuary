import Foundation
import simd

/// Work in metres along the main-gear path. Time and yaw are both functions
/// of station. The main axle cannot slide sideways or turn in place.
struct AirportPath {
    struct Sample {
        let p:Point
        let angle:Double
    }
    let points:[Sample]
    let stations:[Double]
    var length:Double { stations.last! }
    var worstRadius:Double {
        var r = Double.infinity
        for i in 1..<points.count {
            let yaw = abs(points[i].angle-points[i-1].angle)
            if yaw>1e-8 { r = min(r,(stations[i]-stations[i-1])/yaw) }
        }
        return r
    }

    // Uniform sampling removes the dependence of a fillet on chord count,
    // duplicate points, or the placement of other taxiway intersections.
    private static func resample(_ poly:[Point]) -> [Point] {
        var a = poly[0], remaining = 2.0, path = [a]
        for b in poly.dropFirst() {
            var d = simd_distance(a,b)
            if d<1e-8 { continue }
            let u = (b-a)/d
            while d>=remaining {
                a += u*remaining
                path.append(a)
                d -= remaining
                remaining = 2
            }
            remaining -= d
            a = b
        }
        if path.count>1 && simd_distance(path.last!,a)<1 { path.removeLast() }
        path.append(a)
        return path
    }

    /// Round tight corners locally using tangent circular fillets. Where
    /// surveyed chords already make a curve, relax only excessive curvature
    /// and keep the two terminal tangents fixed.
    init?(_ poly:[Point], radius:Double) {
        var raw = [Point]()
        for p in poly {
            if let b=raw.last,simd_distance(p,b)<0.1 { continue }
            if raw.count>1 {
                let a=raw[raw.count-2], b=raw.last!
                let dot=simd_dot(simd_normalize(b-a),simd_normalize(p-b))
                if dot < -0.99 { return nil }
                if dot>0.99999 { raw.removeLast() }
            }
            raw.append(p)
        }
        guard raw.count>=2 else { return nil }
        var path=[raw[0]]
        for j in 1..<(raw.count-1) {
            let a=raw[j-1], b=raw[j], c=raw[j+1]
            let u=simd_normalize(b-a), v=simd_normalize(c-b)
            let angle=atan2(u.x*v.y-u.y*v.x,simd_dot(u,v))
            let slope=tan(abs(angle)*0.5)
            if slope<0.0001 { path.append(b); continue }
            let cut=min(slope*radius,simd_distance(path.last!,b)*0.98,simd_distance(b,c)*0.97)
            let r=cut/slope, n=Point(-u.y,u.x)*(angle<0 ? -r:r)
            let anchor=b-u*cut+n
            let steps=max(1,Int(ceil(r*abs(angle)/2)))
            for i in 0...steps {
                let t=angle*Double(i)/Double(steps)
                path.append(anchor-Point(n.x*cos(t)-n.y*sin(t),n.y*cos(t)+n.x*sin(t)))
            }
        }
        path.append(raw.last!)
        var pts=Self.resample(path)
        guard pts.count>=3 else { return nil }
        let count=pts.count
        // Adaptively fair kinked junctions. Smooth over a short moving
        // window, preserving the entry and exit tangents by linear extension.
        // Preserve the exact end tangents even when two almost-collinear
        // segments were combined. Otherwise an offset reference point
        // creeps as responsibility transfers from the tug to the pilot.
        let first=simd_normalize(poly.first { simd_distance($0,raw[0])>=0.1 }!-raw[0])
        let last=simd_normalize(raw.last!-poly.last { simd_distance($0,raw.last!)>=0.1 }!)
        for pass in 0..<16 {
            var mask=[Bool](repeating:false,count:count)
            var needsWork=false
            var previous=first
            for i in 1..<count {
                let delta=pts[i]-pts[i-1], d=simd_length(delta)
                if d<0.0001 { return nil }
                let u=delta/d
                if simd_length(u-previous)>d/(radius*0.94) {
                    needsWork=true
                    for j in max(1,i-9)..<min(count-1,i+9) { mask[j]=true }
                }
                previous=u
            }
            if !needsWork { break }
            // The relaxation is weighted at both edges to avoid replacing
            // a sharp bend with two new corners just outside the window.
            let width=pass<2 ? 4:8
            var sum=[Point.zero]
            for p in pts { sum.append(sum.last!+p) }
            var weights=[Double](repeating:0,count:count)
            for j in 1..<(count-1) where mask[j] {
                for k in max(1,j-width)...min(count-2,j+width) {
                    weights[k]=max(weights[k],Double(width+1-abs(k-j))/Double(width+1))
                }
            }
            for i in 1..<(count-1) where weights[i]>0 {
                let w=min(width,i,count-1-i)
                let middle=(sum[i+w+1]-sum[i-w])/Double(w*2+1)
                pts[i] += (middle-pts[i])*(weights[i]*0.8)
            }
        }
        // Project the remaining curvature spikes onto the steering
        // envelope. A short chord between two pre-rounded links can
        // otherwise demand full lock for one sample.
        for _ in 0..<96 {
            var moved=false
            for i in 1..<(count-1) {
                let a=pts[i]-pts[i-1], b=pts[i+1]-pts[i]
                let da=simd_length(a), db=simd_length(b)
                guard min(da,db)>1e-5 else { return nil }
                let delta=b/db-a/da
                let curvature=simd_length(delta)*2/(da+db)
                if curvature>1/(radius*0.90) {
                    let scale = (1.0-1.0/(radius*0.92*curvature)) * da * db / (da+db)
                    pts[i] += delta*scale
                    moved=true
                }
            }
            if !moved { break }
        }
        var samples=[Sample](), s=[0.0], yaw=atan2(first.y,first.x)
        for i in pts.indices {
            let u=i==0 ? first:i==count-1 ? last:pts[i+1]-pts[i-1]
            let delta=atan2(u.y,u.x)-yaw
            yaw += atan2(sin(delta),cos(delta))
            samples.append(Sample(p:pts[i],angle:yaw))
            if i>0 { s.append(s.last!+simd_distance(pts[i],pts[i-1])) }
        }
        points=samples
        stations=s
    }

    func at(_ distance:Double)->Sample {
        var lo=0,hi=stations.count-1
        while lo+1<hi {
            let m=(lo+hi)/2
            if stations[m]<=distance { lo=m } else { hi=m }
        }
        let t=max(0,min(1,(distance-stations[lo])/max(1e-8,stations[hi]-stations[lo])))
        let a=points[lo],b=points[hi]
        return Sample(p:a.p+(b.p-a.p)*t,angle:a.angle+(b.angle-a.angle)*t)
    }

    /// A motion includes the initial sample. The next motion or hold owns
    /// the final point, so no synthetic stop is introduced at a transition.
    func drive(_ phase:AirportTraffic.Phase, ground:Double, plane:AirportAircraft,
               from:Double=0,to:Double?=nil, start:Double=0) -> [AirportTraffic.Frame] {
        let d=(to ?? length)-from
        guard d>0 else { return [] }
        let tow=phase == .pushback
        let limit=tow ? 1.8:phase == .lineUp ? 4.5:8.0
        let acceleration=tow ? 0.26:plane.heavy ? 0.40:0.47
        let braking=tow ? 0.32:0.60

        // Bound speed by lateral acceleration through each bend. Look both
        // ways along the route so the pilot slows before a corner, and
        // walks the last few metres up to the marshaller.
        let n=max(2,Int(ceil(d/2))), step=d/Double(n)
        var v=[Double](repeating:limit,count:n+1)
        v[0]=start
        v[n]=0
        var heading=at(from).angle
        for i in 1..<n {
            let x=step*Double(i)
            let next=at(from+x).angle
            let bend=sqrt(0.51*step/max(1e-8,abs(next-heading)))
            heading=next
            let dock=phase == .taxiIn ? 1.35+0.09*max(0,d-x-10):limit
            v[i]=min(v[i],bend,dock,sqrt(v[i-1]*v[i-1]+2*acceleration*step))
        }
        for i in (1..<n).reversed() { v[i]=min(v[i],sqrt(v[i+1]*v[i+1]+2*braking*step)) }

        // Integrate the envelope in distance. Fit the end to a scheduler
        // tick, then ease acceleration changes over two seconds on the
        // original path, preserving the exact endpoints and hold times.
        var times=[0.0]
        for i in 1...n { times.append(times.last!+2*step/(v[i-1]+v[i])) }
        let duration=times[n], ticks=max(1,Int(ceil(duration*2)))
        let lead=start>0 ? 0:2
        var x=[Double](), segment=0
        for i in (-lead-2)...(ticks+4) {
            if i<=0 { x.append(Double(i)*start*duration/Double(ticks)); continue }
            if i>=ticks { x.append(d); continue }
            let t=Double(i)*duration/Double(ticks)
            while times[segment+1]<t { segment+=1 }
            let dt=t-times[segment]
            let fraction=dt/(times[segment+1]-times[segment])
            let mean=v[segment]+0.5*fraction*(v[segment+1]-v[segment])
            x.append(Double(segment)*step+mean*dt)
        }
        var result=[AirportTraffic.Frame]()
        for i in 0..<(ticks+lead+2) {
            let smooth=(x[i]+2*x[i+1]+3*x[i+2]+2*x[i+3]+x[i+4])/9
            result.append(pose(from+(i==0 ? 0:smooth),phase,ground,plane))
        }
        return result
    }

    func pose(_ s:Double,_ phase:AirportTraffic.Phase,_ ground:Double,_ plane:AirportAircraft)->AirportTraffic.Frame {
        let sample=at(s), yaw=sample.angle+(phase == .pushback ? Double.pi:0)
        let anchor=sample.p+Point(cos(yaw),sin(yaw))*(plane.mainGear-plane.reference)
        return .init(point:anchor,height:ground,yaw:yaw,phase:phase)
    }
}
