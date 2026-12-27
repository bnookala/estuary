import AppKit
import Foundation
import simd

/// Plan view of the metropolitan instances accepted by the native generator.
/// Compile against either revision with the same seed for a direct comparison.
@main struct StreetPlan {
    static func main() throws {
        let data = try Data(contentsOf:URL(fileURLWithPath:"Native/Assets/Port.esk"))
        let end = 8 + data.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset:4,as:UInt32.self)) }
        let base = try JSONDecoder().decode(Directory.self,from:data[8..<end])
        let seed:UInt32 = 1847
        for plan in MetroScale.destinations(seed:seed) where [0,3,4,8].contains(plan.profile) {
            let k = EstuaryCruise.index(plan.center)
            for attempt in 0...3 {
                var d = base
                d.seed = Int(seed)
                let tile = CruiseColumn(k.x,row:k.y,revision:attempt,directory:&d)
                let terrain = Landscape(directory:d,cruise:tile)
                let profiles = Dictionary(uniqueKeysWithValues:terrain.activeSites.map {
                    ($0.name,SettlementProfile.defaults($0,seed:tile.seed))
                })
                let builder = Settlements(map:terrain,profiles:profiles)
                var bytes = Data()
                do { try builder.corridor(tile,to:&bytes,directory:&d) }
                catch WorldError.invalidScene where attempt<3 { continue }
                let start = d.draws.count
                _ = UrbanFabric.emit(tile,terrain,roads:builder.roads,addresses:builder.addresses,to:&bytes,directory:&d)
                let center = plan.center-tile.origin
                let w = 1536
                let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:w,bitsPerSample:8,
                    samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
                let context = NSGraphicsContext(bitmapImageRep:bitmap)!
                let g = context.cgContext
                func fill(_ rgb:Int) {
                    g.setFillColor(red:CGFloat(rgb>>16)/255,green:CGFloat(rgb>>8 & 255)/255,
                                   blue:CGFloat(rgb&255)/255,alpha:1)
                }
                fill(0x0f232b)
                g.fill(CGRect(x:0,y:0,width:w,height:w))
                g.translateBy(x:768,y:768)
                g.scaleBy(x:0.5,y:-0.5)
                for roads in [false,true] {
                    for group in d.draws[start...] where roads ? group.mesh=="surface":
                        (group.mesh=="block" || group.mesh=="residence") {
                        bytes.withUnsafeBytes { raw in
                            let a = raw.baseAddress!.advanced(by:group.offset).assumingMemoryBound(to:Float.self)
                            for j in stride(from:0,to:group.count*16,by:16) {
                                let p = Point(Double(a[j]),Double(a[j+2]))-center
                                if abs(p.x)>1610 || abs(p.y)>1610 { continue }
                                let width = Double(a[j+4]), depth = Double(a[j+6])
                                g.saveGState()
                                g.translateBy(x:p.x,y:p.y)
                                g.rotate(by:Double(a[j+3]))
                                fill(roads ? (a[j+7]==43 ? 0xffcf85:0xc6ede3):0x38515a)
                                g.fill(CGRect(x:-width/2,y:-depth/2,width:width,height:depth))
                                g.restoreGState()
                            }
                        }
                    }
                }
                context.flushGraphics()
                let output = URL(fileURLWithPath:CommandLine.arguments[1]+"-\(plan.profile).png")
                try bitmap.representation(using:.png,properties:[:])!.write(to:output)
                print(plan.reference,output.lastPathComponent)
                break
            }
        }
    }
}
