import Foundation

extension SiteModel {
    enum SchoolStage { case elementary, middle, high }

    /// One spine serves the classroom wings, gym and a protected rear play
    /// area. A deeper parcel buys a bus loop and, eventually, a full pitch.
    static func school(width w:Double,depth d:Double,seed:UInt32,stage:SchoolStage,
                       streetFloors:Int = 0) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let primary = stage == .elementary, senior = stage == .high
        let walls = [0xb37755,0xcda778,0xb7937b,0xa75f46][Int(seed%4)]
        let trim = [0x396f82,0x425979,0x377665,0xa45837][Int((seed>>3)%4)]
        let front = -d/2, loop = d>=52 && w>=58
        let entry = front+(loop ? 17:7.5)
        let span = primary ? 10.0:senior ? 15.0:12.0
        let rear = entry+span
        let height = primary ? 4.3:senior ? 11.1:7.6
        // Fit a classroom extension behind the existing cornice on built-up
        // streets. Never chase the height of a neighbouring tower. Keep
        // lower classrooms facing the play yard and the neighbouring gardens.
        let original = primary ? 1:senior ? 3:2
        let added = max(0,min(2,streetFloors-original-1))
        let roof = height+3.35*Double(added)
        let wingHeight = height+(added==2 ? 3.35:0)
        let available = w-6, left = -available/2
        let gym = primary ? 0.0:min(28,available*0.37)
        let room = available-gym
        let deep = d/2-rear-3

        let stone = 0xd0bfa1
        let shade = seed&16==0 ? 0x547744:0x65853e
        if loop {
            let lot = w>=80 ? min(32.0,w*0.26):0
            let road = w-4-lot
            site.plate(-lot/2,front+7,road,14,0x616262)
            site.plate(-lot/2,front+7,road-12,4.4,0x758c4c,4,0.10)
            // Two marked crossings share a planted refuge. Keep the
            // mouth of the street drive and the bus bay clear of trees.
            for offset in [0.6,1.8,3.0,4.2,9.8,11.0,12.2,13.4] {
                site.part("surface",0,front+offset,0.22,3.3,1,0.61,0xf1ecd9,6,1)
            }
            site.plate(0,front+7,3.3,4.4,stone,52,0.21)
            for sign in [-1.0,1] {
                let length = w/2-8-(sign>0 ? lot:0)
                let count = Int(length/10)
                for i in 0..<count {
                    let x = sign*(3.2+(Double(i)+0.5)*(length-3.2)/Double(count))
                    site.part("crown",x,front+7.55,0.12,3.0,4.8,2.8,shade,9)
                    // Low shrubs between trees stop before the crossing,
                    // the end turns and the six-metre visitor-lot aisle.
                    if i>0 && (i+Int(seed & 1))%2==1 {
                        let bay = (length-3.2)/Double(count)
                        let mid = x-sign*bay/2
                        site.box(mid,front+7.65,0.10,bay-3.8,0.69,2.6,shade,4,1)
                    }
                }
            }
            site.part("coach",-10,entry-5.4,0.10,2.6,3.1,11,0xe6ab39,0,1,.pi/2)
            if lot>0 {
                let x = (w-lot)/2-2
                if streetFloors>=3 && w>d {
                    // A broad urban frontage can put a two-storey reading
                    // room beside the gate instead of a row of parked cars.
                    // Keep the first six metres clear for the side access
                    // serving a wider site's visitor bays or sports courts.
                    let width = lot-3, z = front+10.25
                    site.box(x,z,0,width,4.3,7,0x537586,2)
                    site.box(x,z,4.3,width,3.35,7,walls,19)
                    if seed & 64 == 0 {
                        site.part("hip",x,z,7.65,width+0.4,2.2,7.4,trim,3)
                    } else {
                        site.box(x,z,7.65,width+0.4,0.38,7.4,stone)
                        site.box(x,z,8.03,width-2,0.28,5.2,shade)
                        site.box(x-width/4,z,8.31,4.5,0.6,3,0x597884,0,1)
                    }
                    // Join the first-floor classrooms above the covered
                    // walk. The primary school's upper floor steps back
                    // one metre further than its ground-floor wall.
                    let run = 3.25+(primary ? 1:0)
                    let link = front+13.75+run/2
                    site.box(x-2,link,4.3,6,3.35,run,0x517385,2)
                    site.box(x-2,link,7.65,6.3,0.3,run,trim)
                } else {
                    site.append(.parking(width:lot,depth:14,seed:seed),at:x,front+7)
                }
            }
        }
        site.plate(0,entry-1.6,w-4,3.2,0xc9b795,52,0.12)
        if !loop && w<120 {
            // Meet the pedestrian approach at +7 cm, then the crosswalk at
            // +12 cm. Stop at its near edge instead of stacking two slabs.
            let run = entry-3.2-front
            // Carry the walk across the lowered verge with a solid edge.
            site.part("block",0,front+run/2,0.095-0.36,3.1,0.36,run,stone,52,rise:0.05)
        } else if !loop {
            site.plate(0,(entry+front)/2,3.4,entry-front,stone,52,0.15)
        }
        // The wall side of the entrance walk doubles as a waiting area.
        // Keep two metres free across its whole length, including the
        // approach to the playing fields. The shelter faces the bus stop.
        let waiting = loop ? -1.0:(seed & 32 == 0 ? -1.0:1.0)
        let bench = waiting*9
        site.part("bench",bench,entry-0.62,0.12,2.6,1,0.84,0x835837,0,1)
        if loop {
            site.box(bench,entry-1.15,2.84,6.6,0.25,2.3,trim,0,1)
        }
        func planter(_ x:Double,_ length:Double) {
            site.box(x,entry-0.62,0.12,length,0.42,1.04,stone,0,1)
            site.box(x,entry-0.62,0.54,length-0.24,0.63,0.8,shade,4,1)
        }
        for offset in [-2.5,2.5] { planter(bench+offset,1.7) }
        let bed = min(9,w*0.11)
        planter(-waiting*(5.8+bed/2),bed)
        // A compact school without a bus loop can have shade trees
        // beside the gate. Wider compound sites share this strip with
        // a cross drive to the visitor lot.
        if !loop && w<120 {
            for side in [-1.0,1] {
                let x = side*min(16,w*0.25)
                site.part("crown",x,front+2.15,0,3.6,5.8,3.6,shade,9)
            }
        }
        // Keep the front walk connected to the playing grounds around
        // the outside of the gym. The low screen faces adjoining gardens.
        let walk = -w/2+1.5
        let back = d/2
        site.box(0,back-0.35,0,w-1,1.24,0.5,0x536c40,0,1)
        for side in [-1.0,1] {
            site.box(side*(w/2-0.32),(entry+back)/2,0,0.43,1.1,back-entry,0x587542,0,1)
        }
        var endWalk = back-1
        site.box(gym/2,(entry+rear)/2,0,room,height,span,walls,19)
        if added>0 {
            let setback = min(room*0.11,8,(room-gym)/2-4.3)
            let width = room-2*setback
            let z = (entry+rear)/2
            let cap = seed & 32 == 0 ? 0xb0b2ab:0x8f9596
            site.box(gym/2,z,height,width,roof-height,span-2,walls,19)
            site.box(gym/2,z,roof,width+0.5,0.38,span-2,cap)
            // Break long roofs into teaching bays, with a planted band
            // alternating with pairs of short lights over the corridor.
            let banks = max(1,Int(width/16))
            let bay = width/Double(banks)
            for i in 0..<banks {
                let x = gym/2+(Double(i)+0.5)*bay-width/2
                if banks>=3 && i%2==Int(seed>>7 & 1) {
                    site.box(x,z,roof+0.38,bay-1.2,0.27,span-3.4,shade)
                } else {
                    for side in [-1.0,1] {
                        site.box(x+side*bay*0.16,z,roof+0.38,bay*0.23,0.55,3.2,0x597884,0,1)
                    }
                }
            }
            site.box(0,entry-0.3,height,7.6,roof-height+0.9,2.6,0x4f7179,2)
            site.box(0,entry-0.3,roof+0.9,8.1,0.3,3.1,trim)
            site.box(0,entry-0.5,0,8.2,height,2.2,0x4f7179,2)
        } else {
            // Keep the projecting entrance clear of the classroom roof.
            site.box(0,entry-0.8,0,8.2,height+0.8,1.6,0x4f7179,2)
        }
        site.box(0,entry-2.2,3.2,10,0.37,3.2,trim)
        let post = entry-(added>0 ? 2.85:3.4)
        for x in [-4.3,4.3] { site.box(x,post,0,0.35,3.2,0.35,0xdcd5bc,0,1) }

        if added==0 {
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
        }

        // Primary schools have short classroom wings around the
        // play court. Older pupils share a high clear-span sports hall.
        if primary {
            let wing = min(13,available*0.21)
            for side in [-1.0,1] {
                let x = side*(available-wing)/2
                let length = min(32,deep*0.85)
                site.box(x,rear+length/2,0,wing,wingHeight,length,walls,19)
                if added==2 {
                    site.box(x,rear+length/2,wingHeight,wing+0.3,0.38,length,trim)
                } else {
                    site.append(.roof(width:wing,depth:length,seed:seed,form:seed & 2 == 0 ? .hip:.gable,
                                      color:trim,limit:1.9),at:x,rear+length/2,y:wingHeight)
                }
            }
            let court = available-2*wing-3
            let playWidth = min(36,court), playDepth = min(deep,26)
            site.append(.playground(width:playWidth,depth:playDepth,seed:seed),at:0,rear+2+playDepth/2)
            let hoop = court>=34 && deep>=playDepth+21
            site.plate(0,rear+1,2.4,2,stone,52)
            // Deep plots get a shaded path from the classroom doors
            // around the play equipment to the rear basketball court.
            if hoop && court>=playWidth+12 {
                let lane = playWidth/2+3
                site.plate(0,rear+1,2*lane+2,1.9,stone,52,0.08)
                site.plate(0,back-20,2*lane+2,2,stone,52)
                for side in [-1.0,1] {
                    let dist = back-20-rear-1
                    site.plate(side*lane,rear+1+dist/2,2,dist,stone,52,0.09)
                    if court>=2*lane+18 {
                        let count = Int(dist/11)
                        for i in 0..<count {
                            let z = rear+1+dist*(Double(i)+0.5)/Double(count)
                            site.part("crown",side*(lane+5),z,0,6.2,8,6.2,shade,9)
                        }
                        site.part("bench",side*(lane+1.55),rear+dist/2,0,2.2,1,0.82,0x805a40,0,1,side * .pi/2)
                    }
                }
            }
            // A teaching garden fits between one classroom wing and the
            // play yard. Allow for the shaded path and its full tree crowns.
            let inner = hoop && court>=playWidth+12 ? playWidth/2+12:playWidth/2+1
            let outer = available/2-wing
            if outer-inner>=12 && deep>=25 {
                let side = seed & 256 == 0 ? 1.0:-1.0
                let x = (inner+outer)/2
                let start = hoop && court>=playWidth+12 ? playWidth/2+4:1.2
                site.plate(side*(start+x+1)/2,rear+1,x+1-start,1.9,stone,52,0.08)
                site.append(.teachingGarden(seed:seed,trim:trim),at:side*x,rear+12.95)
            }
            // Approach the side of the court from the street entrance.
            // A shallow garden finishes at a bench past the classroom wing.
            if hoop {
                endWalk = back-14
                site.plate((walk-16)/2,endWalk,-16-walk,2,stone,52)
                site.append(.basketball(width:32,depth:18,seed:seed),at:0,d/2-10)
            } else {
                endWalk = back-3
                site.part("bench",walk,back-2,0,1.7,0.95,0.75,0x815c3f,0,1)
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
                let center = back-1-run/2
                site.append(.football(width:length,depth:run,seed:seed),at:0,center)
                // Two teams share a paved exit from the changing rooms.
                // The awnings stop well behind the pitch and the full
                // central passage remains open from the school to the field.
                let gap = center-run/2-rear
                if gap>=9 {
                    let apron = rear+gap-4.5
                    site.plate(gym/2,apron,34,5,stone,52,0.08)
                    site.plate(gym/2,rear+gap/2,3.2,gap,stone,52,0.10)
                    for sign in [-1.0,1] {
                        let mid = gym/2+sign*9.5
                        site.box(mid,apron-0.6,2.76,12,0.24,3.1,trim)
                        site.box(mid,apron+0.93,2.73,12,0.15,0.12,stone,0,1)
                        for dx in [-5.65,0,5.65] {
                            site.box(mid+dx,apron-1.86,0.08,0.17,2.68,0.17,0x364856,0,1)
                        }
                        for dx in [-2.8,2.8] {
                            site.part("bench",mid+dx,apron-0.95,0.08,4.9,1,0.85,0x906247,0,1,.pi)
                        }
                    }
                }
                endWalk = center
                let margin = -length/2-walk
                site.plate(walk+margin/2,center,margin,2,stone,52,0.09)
                if margin>=7 {
                    for side in [-1.0,1] {
                        site.part("bench",walk+1.7,center+side*4,0,2.5,1,0.84,0x815c3f,0,1,.pi/2)
                        for k in [-1.0,1] {
                            site.part("crown",side*(length/2+3.6),center+k*run*0.29,0,5,7.4,5,shade,9)
                        }
                    }
                }
            } else {
                let tennis = senior && room>=40 && seed%2==0
                let court = tennis ? 36.0:32.0
                let count = min(2,Int((room-3)/court))
                let size = Double(count)*court
                let courts = tennis ? Self.tennis(width:size,depth:18,seed:seed)
                                    : Self.basketball(width:size,depth:18,seed:seed)
                let center = rear+deep/2+1
                site.append(courts,at:gym/2,center)
                // A shallow site can have a gym extending past the
                // courts. In that case the hall itself gives access.
                let aisle = back-1.9
                if aisle>max(entry+hallDepth,center+9)+1 {
                    endWalk = aisle
                    site.plate((walk+gym/2)/2,aisle,gym/2-walk,1.8,stone,52,0.09)
                    let run = aisle-center-9
                    site.plate(gym/2,aisle-run/2,1.8,run,stone,52)
                }
                if room>=size+23 {
                    let wing = min(deep,27)
                    site.box(-left-4.5,rear+wing/2,0,9,wingHeight-0.4,wing,walls,19)
                    site.append(.roof(width:9,depth:wing,seed:seed,form:.hip,color:trim,limit:1.8),
                                at:-left-4.5,rear+wing/2,y:wingHeight-0.4)
                }
            }
        }
        let startWalk = entry-2
        site.plate(walk,(startWalk+endWalk)/2,1.8,endWalk-startWalk+1.8,stone,52,0.08)
        return site
    }

    /// A sheltered work area opens onto pairs of raised beds. Leave
    /// the centre aisle clear for the whole length of the garden.
    private static func teachingGarden(seed:UInt32,trim:Int) -> Self {
        var yard = Self(width:10,depth:22,seed:seed)
        let timber = 0x89583d
        yard.plate(0,0,10,22,0xd1bd94,52,0.08)
        yard.box(0,-6.7,3.04,9.6,0.22,7.6,trim)
        for sign in [-1.0,1] {
            for z in [-10.1,-3.3] {
                yard.box(sign*4.4,z,0.08,0.2,2.96,0.2,timber,0,1)
            }
            let x = sign*2.65
            yard.box(x,-6.7,0.08,1.1,0.74,4.7,timber,0,1)
            for dx in [-1.0,1] {
                yard.part("bench",x+dx,-6.7,0.08,4.6,0.79,0.72,timber,0,1,-dx * .pi/2)
            }
            for i in 0..<4 {
                let z = -1.1+Double(i)*3.4
                let leaf = [0x527036,0x779441,0x987137,0x486840][(Int(seed>>10)+i+(sign<0 ? 2:0))%4]
                yard.box(x,z,0.08,3.3,0.46,1.7,timber)
                yard.box(x,z,0.54,3.0,0.31,1.4,leaf,4)
            }
        }
        return yard
    }
}

extension FacilitySite {
    var walkUpSchool:Bool {
        (use == .elementary || use == .middle || use == .high) &&
        pad.width<120 && use.driveWidth(pad)<4
    }

    /// Tie the first two metres of grass into the draped verge. Keep the
    /// original retaining edge if a single slope cannot safely span the gate.
    func schoolLawnDrop(ground:(Point)->Double) -> Double? {
        guard walkUpSchool else { return nil }
        let front = facing*pad.depth/2
        let drop = pad.height(0,front)-ground(pad.point(0,front))-0.08
        guard drop>0.03, drop<=0.24, abs(drop/2-facing*pad.gradeZ)<0.145 else { return nil }
        let steps = Int(ceil(pad.width/4))
        for i in 0...steps {
            let x = pad.width*(Double(i)/Double(steps)-0.5)
            let lip = pad.height(x,front)-ground(pad.point(x,front))-0.08
            let mid = front-facing
            guard abs(lip-drop)<0.035,
                  pad.height(x,mid)-drop/2>ground(pad.point(x,mid))+0.025 else { return nil }
        }
        return drop
    }
}
