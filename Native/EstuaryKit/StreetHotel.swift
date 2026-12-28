import Foundation

extension SiteModel {
    /// A hotel built into a shopping street. Guest rooms bridge the coach
    /// entrance, so the public face of the block stays on the building line
    /// even when the operator needs a motor court behind the lobby.
    static func streetHotel(width w:Double,depth d:Double,seed:UInt32,floors:Int) -> Self {
        var hotel = Self(width:w,depth:d,seed:seed)
        let stone = [0xd9cbb2,0xc6b093,0xd0c7b5,0xb7684f][Int(seed & 3)]
        let trim = 0xe6dec8, glass = 0x466576, brass = 0xbd9558
        let accent = [0x356662,0x8a493e,0x505a69,0x416579][Int(seed>>2 & 3)]
        let paving = 0xc5bca9, asphalt = 0x585b5b
        let front = -d/2, wall = front+4
        let span = min(112,w-5), run = min(18,d-17)
        let center = wall+run/2, rear = wall+run
        let arcade = 4.8, height = arcade+3.3*Double(floors-1)
        let pitched = floors<=5 && seed & 16 != 0
        let longSide = seed & 32 == 0 ? 1.0:-1.0
        let court = d/2-rear-1
        let wing = span>=54 && court>=19 ? min(16,span*0.2):0
        let inside = span-2*wing
        let lot = min(31,inside-12), depth = min(court,court>=36 ? 16:21)
        let garden = court-depth

        // Split the glazed shopfront under the room bar. Two raised walks
        // flank a 6.1 m carriageway under an eight metre opening.
        hotel.plate(0,front+2,span+2,4,paving,52)
        hotel.plate(0,front+(run+4)/2,6.1,run+4,asphalt,6,0.085)
        for side in [-1.0,1.0] {
            let lobby = span/2-4
            let x = side*(4+lobby/2)
            hotel.box(x,center,0,lobby,arcade,run,glass,2)
            hotel.plate(side*3.55,center,0.9,run,paving,52,0.1)
            let shops = max(1,Int((lobby-2)/10))
            let shop = (lobby-2)/Double(shops)
            for i in 0..<shops {
                let bay = side*(6+shop*(Double(i)+0.5))
                hotel.box(bay,wall-1.12,3.55,shop-0.45,0.4,2.24,i%2==0 ? accent:trim)
            }
            hotel.box(side*4.37,wall-0.35,0,0.67,arcade,0.7,trim)
            hotel.box(side*4.37,wall-2.94,0,0.51,arcade,0.51,brass,0,1)
        }
        hotel.box(0,wall-1.72,arcade-0.42,12,0.42,3.44,accent)
        hotel.box(0,wall-3.44,arcade-0.25,12,0.12,0.17,brass,0,1)
        // A short inn can occupy a single title. A longer frontage reads
        // as adjoining buildings, each with its own cornice and wall plane.
        // Keep the original building line and the passage beneath the lobby.
        let sides = span<64 ? 0 : span<90 ? 1:2
        let entry = sides==0 ? span:min(26,span*0.28)
        let bay = (span-entry)/Double(max(1,2*sides))
        let roofPool = sides>0 && !pitched && garden<16
        func rooms(_ x:Double,_ width:Double,_ inset:Double,_ top:Double,_ finish:Int) {
            let z = center+inset/2, length = run-inset
            hotel.box(x,z,arcade,width,top-arcade,length,finish,19)
            hotel.box(x,z,top,width,0.46,length+0.4,trim)
            if pitched {
                let pieces = width>46 ? 2:1
                let size = width/Double(pieces)
                for i in 0..<pieces {
                    let c = x+(Double(i)+0.5)*size-width/2
                    hotel.part("hip",c,z,top+0.46,size,3.2,length+0.4,accent,3)
                    hotel.box(c,z+length*0.24,top+1.4,1.8,2.8,1.35,finish,0,1)
                }
            } else {
                hotel.box(x,z,top+0.46,width-2,0.16,length-2,0x8d8982)
            }
        }
        rooms(0,entry,0,height,stone)
        if sides>0 {
            hotel.box(0,wall-0.46,arcade,8,height-arcade,0.92,glass,2)
            hotel.box(0,wall-0.7,height,9.6,0.46,1.0,trim)
            for side in [-1.0,1] {
                hotel.box(side*4.37,wall-0.56,arcade,0.74,height-arcade,1.12,trim)
                for i in 0..<sides {
                    let outer = i==sides-1
                    let x = side*(entry/2+bay*(Double(i)+0.5))
                    let inset = i==0 ? 1.65:0.0
                    let z = center+inset/2
                    let lower = side != longSide && outer
                    let lounge = roofPool && side==longSide && i==0
                    let step = lower ? -3.3 : lounge ? 3.3:0
                    let top = height+step
                    let masonry = stone==0xb7684f ? 0xc6a58c:0xb79c84
                    rooms(x,bay,inset,top,outer ? masonry:stone)
                    if inset>0 {
                        hotel.box(x,wall+inset/2,arcade,bay,0.26,inset,trim)
                    }
                    // A shallow motor court leaves no space for a garden
                    // pool. Its deck sits on the lower wing beside the rooms
                    // and a recessed rooftop lounge faces it across the lobby.
                    if roofPool && lower {
                        hotel.append(.pool(width:min(18,bay-4),depth:8,seed:seed),at:x,z,y:top+0.62)
                    } else if lounge {
                        hotel.box(x,z,top+0.62,bay-5,3.1,run-inset-5,glass,40)
                        hotel.box(x,z,top+3.72,bay-4.3,0.4,run-inset-4.3,accent)
                    }
                }
            }
        }
        if !pitched {
            hotel.box(0,center+2,height+0.62,10,2.9,6,glass,40)
            hotel.box(0,center+2,height+3.52,10.6,0.34,6.6,trim)
            for i in 0..<min(4,Int((entry/2-7.5)/4)) {
                hotel.box(longSide*(7.5+4*Double(i)),center,height+0.62,2.7,1.3,4,0xbdbcb3,0,1)
            }
        }

        // Step down towards the back of the block. The shorter wing leaves
        // an opening towards the neighbouring garden on deep parcels.
        if wing>0 {
            for side in [-1.0,1] {
                let x = side*(span-wing)/2
                let length = min(62,court)*(side==longSide ? 1:0.72)
                let z = rear+length/2, top = height-(side==longSide ? 3.3:6.6)
                hotel.box(x,z,0,wing,top,length,stone,19)
                hotel.box(x,z,top,wing+0.4,0.41,length,trim)
                if pitched {
                    hotel.part("hip",x,z,top+0.41,length,2.4,wing+0.4,accent,3,0,.pi/2)
                } else {
                    hotel.box(x,z,top+0.41,wing-2,0.16,length-2,0x8d8982)
                }
            }
        }

        hotel.append(.parking(width:lot,depth:depth,seed:seed),at:0,rear+depth/2)
        for side in [-1.0,1] {
            let edge = inside/2, border = lot/2+2.4
            hotel.plate(side*(lot/2+1.2),rear+court/2,2.4,court,paving,52)
            hotel.plate(side*(edge+border)/2,rear+court/2,edge-border,court,0x80985c,4)
            let diameter = min(6.6,edge-border-0.4)
            let rows = max(1,min(8,Int(court/10)))
            for i in 0..<rows {
                let z = rear+court*(Double(i)+0.5)/Double(rows)
                hotel.part("crown",side*(edge+border)/2,z,0.08,diameter,diameter*1.45,diameter,0x597744,9)
            }
        }
        if garden>=16 {
            let terrace = rear+depth+garden/2
            hotel.plate(0,terrace,lot,garden,0x849962,4)
            hotel.plate(0,terrace,lot,11,paving,52,0.09)
            hotel.append(.pool(width:lot-4,depth:10,seed:seed),at:0,terrace,y:0.10)
        }
        let strip = (w-span)/2
        if strip>=8 {
            for side in [-1.0,1] {
                let x = side*(w+span)/4
                hotel.plate(x,0,strip-1,d-2,0x7e955d,4)
                let rows = min(9,Int(d/9))
                for i in 0..<rows {
                    let z = front+d*(Double(i)+0.5)/Double(rows)
                    hotel.part("crown",x,z,0.08,6.2,9.4,6.2,0x526f40,9)
                }
            }
        }
        return hotel
    }
}
