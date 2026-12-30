import Foundation
import simd

/// A town can plant a garden before a metropolitan connector or railway
/// even exists. Check the *final* geometry once, before rasterizing the
/// distant city, so all levels of detail agree on the surviving trees.
enum RoadsideTrees {
    private struct Tree {
        let offset, next: Int32
        var room: Float
    }

    static let railFooting:Float = -6

    private static func isTree(_ mesh: String) -> Bool {
        mesh=="crown" || mesh=="spruce" || mesh=="fanpalm" || mesh=="conifer"
    }

    // The irregular Blender crown reaches 0.50845 units from its trunk.
    // Other native trees fit the nominal half-width.
    private static func radialScale(_ mesh: String) -> Float {
        mesh=="crown" ? 0.51 : 0.5
    }

    /// Return the adjusted start of the city after dropping empty batches.
    static func fit(_ draws: inout [Directory.Batch], cityStart: Int, bytes: inout Data) -> Int {
        var first = cityStart
        // Index points rather than road segments. Even an oblique viaduct
        // needs no extra storage. The linked lists are tile-local scratch.
        let side = Int(CruiseColumn.width/32)
        func cell(_ x: Float) -> Int { max(0,min(side-1,Int(floor(x/32))+side/2)) }
        var heads = [Int32](repeating:-1,count:side*side)
        var trees = [Tree]()
        trees.reserveCapacity(draws.reduce(0){ $0 + (isTree($1.mesh) ? $1.count : 0) })
        bytes.withUnsafeMutableBytes { (raw:UnsafeMutableRawBufferPointer) in
            guard let start = raw.baseAddress else { return }
            let data = start.assumingMemoryBound(to:Float.self)
            var reach: Float = 0
            for g in draws where !g.global && isTree(g.mesh) {
                let scale = radialScale(g.mesh)
                for i in 0..<g.count {
                    let offset = g.offset/4+i*16
                    let p = data.advanced(by:offset)
                    let key = cell(p[2])*side+cell(p[0])
                    let radius = max(p[4],p[6])*scale
                    reach = max(reach,radius)
                    trees.append(Tree(offset:Int32(offset),next:heads[key],room:radius))
                    heads[key] = Int32(trees.count-1)
                }
            }
            guard !trees.isEmpty else { return }
            for g in draws where !g.global && (g.mesh=="surface" || g.mesh=="block" || g.mesh=="residence") {
                for j in 0..<g.count {
                    let p = data.advanced(by:g.offset/4+j*16)
                    let kind = p[7]
                    // 42/43 pack sidewalk and carriageway into one strip.
                    // Allow a crown over the sidewalk, never over a lane.
                    let inset: Float
                    if g.mesh=="surface" {
                        if kind==42 || kind==43 || kind==59 || kind==60 { inset = 1.65 }
                        else if kind==5 || kind==7 || kind==64 || (28...33).contains(kind) { inset = 0 }
                        else { continue }
                    } else {
                        guard p[5]>2 else { continue }
                        inset = 0
                    }
                    let a = max(0,p[4]*0.5-inset), b = p[6]*0.5
                    let c = cos(p[3]), s = sin(p[3])
                    let dx = abs(c)*a+abs(s)*b+reach, dz = abs(s)*a+abs(c)*b+reach
                    let left = cell(p[0]-dx), right = cell(p[0]+dx)
                    for row in cell(p[2]-dz)...cell(p[2]+dz) {
                        for col in left...right {
                            var index = heads[row*side+col]
                            while index >= 0 {
                                let i = Int(index)
                                index = trees[i].next
                                let q = data.advanced(by:Int(trees[i].offset))
                                // A buried platform base supports the tree.
                                // Keep testing the hall, road and all other obstacles.
                                if kind==6 && p[11]==railFooting && p[1]+p[5]<q[1] { continue }
                                let x = q[0]-p[0], z = q[2]-p[2]
                                let u = max(0,abs(x*c+z*s)-a), v = max(0,abs(z*c-x*s)-b)
                                let squared = kind==64 ? pow(max(0,hypot(x,z)-a),2):u*u+v*v
                                if squared < trees[i].room*trees[i].room {
                                    trees[i].room = sqrt(squared)
                                }
                            }
                        }
                    }
                }
            }
            // A narrow street tree can stay. Reject roots on pavement and
            // trees which would need more than half their crown removed.
            // Compact within each batch to preserve every other byte offset.
            var index = 0
            for i in draws.indices {
                let g = draws[i]
                guard !g.global && isTree(g.mesh) else { continue }
                let scale = radialScale(g.mesh)
                var count = 0
                for _ in 0..<g.count {
                    let tree = trees[index]
                    index += 1
                    let src = data.advanced(by:Int(tree.offset))
                    let radius = max(src[4],src[6])*scale
                    // Low ornamental shrubs are already smaller than the
                    // minimum pruned tree. Keep their full footprint or
                    // drop them if a road or building clips any of it.
                    if radius<0.75 && g.level==2 && g.mesh=="crown" && src[5]<=1.5 {
                        guard radius>0, tree.room>=radius else { continue }
                    } else {
                        guard tree.room>=max(0.75,radius*0.5) else { continue }
                    }
                    let dst = data.advanced(by:g.offset/4+count*16)
                    if dst != src { dst.update(from:src,count:16) }
                    if tree.room<radius {
                        let ratio = tree.room/radius
                        dst[4] *= ratio
                        dst[6] *= ratio
                        dst[5] *= sqrt(ratio)
                    }
                    count += 1
                }
                if count==0 && i<cityStart { first -= 1 }
                if count != g.count {
                    draws[i] = .init(x:g.x,z:g.z,mesh:g.mesh,level:g.level,offset:g.offset,
                                     count:count,global:false,skyline:g.skyline)
                }
            }
        }
        draws.removeAll { $0.count==0 && !$0.global && isTree($0.mesh) }
        return first
    }
}
