import Foundation
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

/// All distances are relative to the surveyed quay face. Fit berth lengths,
/// landside roads and container lanes to the same deck before placing props.
struct TrialPortYard {
    struct Berth {
        let hull: MarineTerminal.Ship
        let center: Double
    }
    struct Block {
        let center: Point
        let cross: Bool
        let rows, bays: Int
        var length: Double { Double(bays)*13 }
        var width: Double { Double(rows)*2.9+10 }
    }
    let berths: [Berth]
    let roads: [Double]
    let blocks: [Block]
    let front, back: Double

    init(span: Double, depth: Double, gate: Double, demand: Double) {
        // Score mixed fleets by throughput, discounting long calls where
        // there is little room for staging freight on land. Use the kit's
        // hull dimensions and never stretch a hull to fill the frontage.
        let feeder = MarineTerminal.Ship.coaster, regional = MarineTerminal.Ship.regional
        let unit = feeder.length+24, longer = regional.length+24
        let pressure = max(0,min(1,0.6*demand+0.4*(depth-136)/156))
        var best = 0.0, fleet = [MarineTerminal.Ship]()
        for n in 0...Int(span/longer) {
            let m = Int((span-Double(n)*longer)/unit)
            let value = Double(m) + Double(n)*(1.12+pressure*0.99)
            if value>best {
                best = value
                fleet = Array(repeating:regional,count:n)+Array(repeating:feeder,count:m)
            }
        }
        // The longer calls get the shorter run to the truck gate.
        if gate>0 { fleet.reverse() }
        let spare = (span-fleet.reduce(0) { $0+$1.length })/Double(fleet.count)
        let half = span/2
        var links = [-half+8,gate,half-8]
        var west = -half, slots = [Berth]()
        for ship in fleet {
            let reach = ship.length+spare
            slots.append(Berth(hull:ship,center:west+reach/2))
            west += reach
            if links.allSatisfy({abs($0-west)>68}) { links.append(west) }
        }
        berths=slots
        front = fleet.contains(.regional) ? 38:33
        back = depth-51
        // A long uninterrupted quay requires shortcuts between the gate
        // road and the quay. Keep these off the ship-to-shore crane rails.
        links.sort()
        var lanes = [links[0]]
        for (a,b) in zip(links,links.dropFirst()) {
            let count = Int(ceil((b-a)/(197-32*pressure)))
            for i in 1...count { lanes.append(a+(b-a)*Double(i)/Double(count)) }
        }
        roads=lanes
        var parcels = [Block]()
        for (a,b) in zip(lanes,lanes.dropFirst()) {
            // Each competing packing must fit whole container bays, a
            // drive-through transfer lane and both gantry wheel tracks.
            let dx=b-a-16, dz=back-front-16
            let center = Point((a+b)/2,(front+back)/2)
            var score=0.0, winner=[Block]()
            for cross in [false,true] {
                let span = cross ? dz:dx
                let across = cross ? dx:dz
                let bays = Int(span/13)
                if bays<2 { continue }
                for rows in 3...7 {
                    let pitch = Double(rows)*2.9+10
                    let n = Int(across/pitch)
                    if n<1 { continue }
                    let slots = Double(n*rows*bays)
                    let direct = cross ? 1+0.13*pressure:1
                    let value = slots*direct-Double(n)*1.5
                    if value<=score { continue }
                    score=value
                    winner=(0..<n).map { i in
                        let offset=(Double(i)-Double(n-1)/2)*(across/Double(n))
                        return Block(center:center+(cross ? Point(offset,0):Point(0,offset)),
                                     cross:cross,rows:rows,bays:bays)
                    }
                }
            }
            parcels += winner
        }
        blocks=parcels
    }
}

extension TrialPortYard {
    static let paint = [0xa94734,0x416074,0x35808b,0xba8b3f,0xbebba8,0x823d33,0x507461]

    /// A tractor and a single loaded forty-foot chassis. Local +X is forward.
    static func hauler(_ key: UInt32) -> SiteModel {
        var rig=SiteModel(width:16.5,depth:2.6,seed:key)
        rig.box(0,0,0.45,16.1,0.55,2.43,0x3f4246)
        rig.box(6.42,0,1,3.2,2.65,2.46,0xeeeeea)
        rig.box(6.58,0,2.03,3.12,0.82,2.48,0x275069)
        rig.part("container",-1.68,0,1,12.16,2.59,2.44,paint[Int(key)%paint.count])
        for axle in [-6.9,-5.5,3.7,6.9] {
            rig.box(axle,0,0,1.12,1.07,2.59,0x2f3438,0,1)
        }
        return rig
    }

    /// A through lane runs beside the stacks. Leave a wheel strip on either
    /// side and put the spreader above the actual cargo or waiting vehicle.
    static func handling(_ block: Block, key: UInt32, demand: Double) -> SiteModel {
        let w=block.length, d=block.width
        var model=SiteModel(width:w,depth:d,seed:key)
        var rng=CitySurvey.Random(state:key)
        let lane=d/2-4.4
        model.plate(0,0,w,d-0.5,0x716f68,6)
        model.plate(0,lane,w,4.6,0x50565a,0,0.09)
        let lifted=Int(Double(block.bays)*rng.draw())
        let x=(Double(lifted)-Double(block.bays-1)/2)*13
        let truckX=min(w/2-9,max(9-w/2,x))
        let staffed=rng.draw()<0.46+0.45*demand
        let loading=staffed || rng.draw()<0.38
        if loading {
            model.append(hauler(key),at:truckX,lane,y:0.11,yaw:rng.draw()<0.5 ? .pi:0)
        }
        let load=0.46+0.30*demand+0.18*rng.draw()
        for bay in 0..<block.bays {
            let u=(Double(bay)-Double(block.bays-1)/2)*13
            let tint=Int(rng.draw()*Double(paint.count))
            let high=2+Int(rng.draw()*3)
            for row in 0..<block.rows where rng.draw()<load {
                let z=3.6-d/2+Double(row)*2.9
                let count=1+Int(Double(high)*rng.draw())
                for k in 0..<count {
                    let color = rng.draw()<0.54 ? tint:Int(rng.draw()*Double(paint.count))
                    model.part("container",u,z,0.09+Double(k)*2.61,12.16,2.59,2.44,paint[color])
                }
            }
        }
        for z in [1.08-d/2,d/2-1.08] {
            model.plate(0,z,w,0.35,0xe5c27b,0,0.13)
            if !staffed { continue }
            model.box(x,z,0.14,9.2,1.52,1.45,0x363d42)
            for sign in [-1.0,1] {
                model.box(x+3.3*sign,z,1.66,1.25,13.6,1.18,0x337989)
            }
        }
        if staffed {
            for sign in [-1.0,1] {
                model.box(x+3.3*sign,0,15.25,1.52,1.65,d-0.66,0x4390a0)
                model.box(x+2.9*sign,lane,6.8,0.19,7.6,0.22,0x343b41)
            }
            model.box(x,lane,14.25,8.4,1.84,3.6,0xe5dfc4)
            model.box(x,lane,6.33,11.9,0.73,2.39,0xf2b14a)
        }
        return model
    }
}
