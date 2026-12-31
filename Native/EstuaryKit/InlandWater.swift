import Foundation

/// Water and land use exactly the same lattice, triangle diagonal and
/// sub-tile coordinates. At the shore the depth test clips the plane at the
/// zero of the interpolated depth, also used by the transport survey.
struct InlandWater {
    let vertices, instance, count: Int
    func valid(in bytes: Data) -> Bool {
        guard vertices>=0, instance>=0, count>0, count%3==0,
              vertices+28*count<=instance, instance+64<=bytes.count else { return false }
        return bytes.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
            let p = b.baseAddress!.advanced(by:vertices).assumingMemoryBound(to:Float.self)
            return WorldValidation.allFinite(p,count:7*count)
        }
    }

    static func emit(_ grid:[Float], side:Int, stages:[Float], coast:[UInt8], to bytes:inout Data) -> Self? {
        guard !stages.isEmpty else { return nil }
        var mesh = [Float]()
        func vertex(_ i:Int) {
            mesh.append(grid[i*7])
            mesh.append(stages[i])
            mesh.append(grid[i*7+2])
            // A water vertex has no authored normal. Keep its signed depth
            // and carry the same marine mask as the ground under it. The
            // shader expands the two materials before interpolation.
            mesh.append(contentsOf:[stages[i]-grid[i*7+1],1,Float(coast[i]),0])
        }
        func triangle(_ a:Int,_ b:Int,_ c:Int) {
            if stages[a]>grid[a*7+1] || stages[b]>grid[b*7+1] || stages[c]>grid[c*7+1] {
                vertex(a); vertex(b); vertex(c)
            }
        }
        for z in 0..<side-1 {
            for x in 0..<side-1 {
                let i = z*side+x, j = i+side
                triangle(i,j,i+1)
                triangle(i+1,j,j+1)
            }
        }
        guard !mesh.isEmpty else { return nil }
        let material:[Float] = [0,0,0,0,1,1,1,54,0.14,0.36,0.37,0,0,0,0,0]
        return Self(vertices:bytes.store(mesh),instance:bytes.store(material),count:mesh.count/7)
    }
}
