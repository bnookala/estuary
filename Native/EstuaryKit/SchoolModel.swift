import Foundation

extension SiteModel {
    enum SchoolStage { case elementary, middle, high }

    /// One spine serves the classroom wings, gym and a protected rear play
    /// area. A deeper parcel buys a bus loop and, eventually, a full pitch.
    static func school(width w:Double,depth d:Double,seed:UInt32,stage:SchoolStage) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let primary = stage == .elementary, senior = stage == .high
        let walls = [0xb37755,0xcda778,0xb7937b,0xa75f46][Int(seed%4)]
        let trim = [0x396f82,0x425979,0x377665,0xa45837][Int((seed>>3)%4)]
        let front = -d/2, loop = d>=52 && w>=58
        let entry = front+(loop ? 17:7.5)
        let span = primary ? 10.0:senior ? 15.0:12.0
        let rear = entry+span
        let height = primary ? 4.3:senior ? 11.1:7.6
        let available = w-6, left = -available/2
        let gym = primary ? 0.0:min(28,available*0.37)
        let room = available-gym
        let deep = d/2-rear-3

        if loop {
            let lot = w>=80 ? min(32.0,w*0.26):0
            let road = w-4-lot
            site.plate(-lot/2,front+7,road,14,0x616262)
            site.plate(-lot/2,front+7,road-12,4.4,0x758c4c,4,0.10)
            site.part("coach",-10,entry-5.4,0.10,2.6,3.1,11,0xe6ab39,0,1,.pi/2)
            if lot>0 {
                site.append(.parking(width:lot,depth:14,seed:seed),at:(w-lot)/2-2,front+7)
            }
        }
        site.plate(0,entry-1.6,w-4,3.2,0xc9b795,52,0.12)
        site.plate(0,(entry+front)/2,3.4,entry-front,0xe0d5bf,52,0.15)
        site.box(gym/2,(entry+rear)/2,0,room,height,span,walls,19)
        // Keep the projecting entrance clear of the classroom roof.
        site.box(0,entry-0.8,0,8.2,height+0.8,1.6,0x4f7179,2)
        site.box(0,entry-2.2,3.2,10,0.37,3.2,trim)
        for x in [-4.3,4.3] { site.box(x,entry-3.4,0,0.35,3.2,0.35,0xdcd5bc,0,1) }

        // Keep one finish across the campus. Wider classroom ranges can
        // support a solar array or daylighting above the circulation spine.
        let forms: [RoofForm]
        switch stage {
        case .elementary: forms = [.gable,.monitor,.garden,.hip]
        case .middle: forms = [.hip,.solar,.garden,.monitor]
        case .high: forms = [.monitor,.garden,.sawtooth,.solar]
        }
        site.append(.roof(width:room,depth:span,seed:seed,form:forms[Int((seed>>4)%4)],
                          color:trim,limit:2.5),at:gym/2,(entry+rear)/2,y:height)

        // Primary schools have single-storey pitched fingers around the
        // play court. Older pupils share a high clear-span sports hall.
        if primary {
            let wing = min(13,available*0.21)
            for side in [-1.0,1] {
                let x = side*(available-wing)/2
                let length = min(32,deep*0.85)
                site.box(x,rear+length/2,0,wing,height,length,walls,19)
                site.append(.roof(width:wing,depth:length,seed:seed,form:seed & 2 == 0 ? .hip:.gable,
                                  color:trim,limit:1.9),at:x,rear+length/2,y:height)
            }
            let court = available-2*wing-3
            let playWidth = min(36,court), playDepth = min(deep,26)
            site.append(.playground(width:playWidth,depth:playDepth,seed:seed),at:0,rear+2+playDepth/2)
            if court>=34 && deep>=playDepth+21 {
                site.append(.basketball(width:32,depth:18,seed:seed),at:0,d/2-10)
            }
        } else {
            let field = senior && deep>=46 && available>=79
            let hallDepth = min(32,span+(field ? min(13,deep-46):deep*0.84))
            let x = left+gym/2, z = entry+hallDepth/2
            site.box(x,z,0,gym,9.6,hallDepth,0xcac3ab)
            site.box(x,z,8.2,gym+0.2,1.1,hallDepth+0.2,0x547482,40)
            site.append(.roof(width:gym,depth:hallDepth,seed:seed,form:seed & 4 == 0 ? .gable:.barrel,
                              color:trim,limit:3.2),at:x,z,y:9.6)
            if field {
                let length = min(109,available), run = min(71,deep-(hallDepth-span))
                site.append(.football(width:length,depth:run,seed:seed),at:0,d/2-1-run/2)
            } else {
                let tennis = senior && room>=40 && seed%2==0
                let court = tennis ? 36.0:32.0
                let count = min(2,Int((room-3)/court))
                let size = Double(count)*court
                let courts = tennis ? Self.tennis(width:size,depth:18,seed:seed)
                                    : Self.basketball(width:size,depth:18,seed:seed)
                site.append(courts,at:gym/2,rear+deep/2+1)
                if room>=size+23 {
                    let wing = min(deep,27)
                    site.box(-left-4.5,rear+wing/2,0,9,height-0.4,wing,walls,19)
                    site.append(.roof(width:9,depth:wing,seed:seed,form:.hip,color:trim,limit:1.8),
                                at:-left-4.5,rear+wing/2,y:height-0.4)
                }
            }
        }
        return site
    }
}
