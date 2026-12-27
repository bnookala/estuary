import Foundation
import simd

/// The port was authored before the regional survey. Read the footprints of
/// its road and parcel surfaces so new planting can use the actual edge of
/// the town, including its hamlets, independent of the asset's bounding box.
struct PortGround {
    var occupied = Clearing()
    var mainLine = [Point]()
    var platforms = [Point]()
    var railLevel = 0.0
    var lanes = [(Point,Point)]()
    var streets = [(Point,Point)]()

    init() {}

    init(directory: Directory, data: Data) throws {
        var pairs = [Double:[(Point,Point)]]()
        let stride = 16*MemoryLayout<Float>.stride
        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for batch in directory.draws where batch.mesh=="surface" && batch.level==0 && !batch.global {
                guard batch.offset>=0, batch.offset<=raw.count, batch.count>=0,
                      batch.count <= (raw.count-batch.offset)/stride else { throw WorldError.invalidScene }
                for i in 0..<batch.count {
                    let at = batch.offset+i*stride
                    func read(_ k: Int) -> Double {
                        Double(raw.loadUnaligned(fromByteOffset:at+4*k,as:Float.self))
                    }
                    let kind = read(7)
                    if kind==7 {
                        let mid = Point(read(0),read(2)), yaw = read(3)
                        let half = Point(-sin(yaw),cos(yaw))*read(6)/2
                        pairs[mid.y,default:[]].append((mid-half,mid+half))
                        railLevel = read(1)
                        continue
                    }
                    guard kind==5 || kind==4 || kind==8 || kind==6 else { continue }
                    let center = Point(read(0),read(2))
                    let w = read(4), d = read(6), yaw = read(3)
                    guard abs(center.x)<5000, abs(center.y)<5000,
                          w>0, w<5000, d>0, d<5000, yaw.isFinite else { throw WorldError.invalidScene }
                    if kind==5 {
                        let half = Point(-sin(yaw),cos(yaw))*d/2
                        let n = Int(ceil(d/12))
                        for j in 0...n {
                            occupied.reserve(center+half*(2*Double(j)/Double(n)-1),w/2+6)
                        }
                        if center.y < -2100 { lanes.append((center-half,center+half)) }
                        if w<9 && d>60 && simd_length(center)>1350 {
                            streets.append((center-half,center+half))
                        }
                    } else if yaw==0 && w>52 && d>52 {
                        // Port land grants are trapezoids anchored on the
                        // northern boundary with independent southern offsets.
                        let l = read(12), r = read(13)
                        guard abs(l)<5000,abs(r)<5000 else { throw WorldError.invalidScene }
                        let n = Int(ceil(d/14))
                        for j in 0...n {
                            let t = Double(j)/Double(n)
                            let x0 = center.x-w/2+t*l, x1 = center.x+w/2+t*r
                            for x in Swift.stride(from:x0,through:x1,by:14.0) {
                                occupied.reserve(Point(x,center.y+(t-0.5)*d),9)
                            }
                        }
                    }
                }
            }
        }
        // Pair the authored strips by chainage. This leaves the interchange
        // exactly on the original structure even when its plan changes.
        let keys = pairs.keys.sorted()
        guard keys.count==30 else { return }
        for (i,z) in keys.enumerated() {
            guard let pair = pairs[z], pair.count==2 else { throw WorldError.invalidScene }
            let a = (pair[0].0+pair[1].0)/2, b = (pair[0].1+pair[1].1)/2
            mainLine.append(a)
            if [1,13,21,28].contains(i) { platforms.append((a+b)/2) }
            if i==keys.count-1 { mainLine.append(b) }
        }
    }
}
