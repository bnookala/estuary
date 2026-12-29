import Foundation

extension SiteModel {
    /// The caller supplies a clear strip in front of one wall. The first
    /// floor can already have a lobby, fire bays or an attached wing.
    /// Window and balcony centres share the grid in World.metal.
    mutating func frontage(_ style:FacadeStyle, x:Double, z:Double, y:Double = 0,
                           width:Double, height:Double, projection:Double,
                           entry:Bool = true, sparse:Bool = false, entryRise:Double = 0) {
        let w = min(width,self.width-2*abs(x)), d = min(projection,z+depth/2)
        guard w>=1.8, height>=2.2, d>=0.18, z<=depth/2, y>=0 else { return }
        let bays = max(1,Int((w/3.2).rounded())), floors = max(1,Int((height/3.25).rounded()))
        let pitch = w/Double(bays), storey = height/Double(floors)
        let near = sparse ? 2:1
        let occupied = entry ? entrance(style,x:x,z:z,y:y,width:w,storey:storey,
                                        depth:d,sparse:sparse,entryRise:entryRise):w
        if !sparse && style.accent == .trim {
            let reach = min(d,0.29)
            box(x,z-reach/2,y+height-0.2,w,0.19,reach,style.trim,0,near)
            if floors>2 {
                box(x,z-reach/2,y+storey-0.07,w,0.13,reach,style.trim,0,near)
            }
        }

        // A balcony is one or more whole window bays. Juliet guards are
        // shallow enough to fit where a projecting deck would meet the curb.
        let juliet = style.balconies == .juliet || d<0.75
        let gallery = style.balconies == .continuous && !juliet
        let glass = !juliet && (gallery || style.material == .glass || style.material == .panel)
        let reach = min(d,juliet ? 0.36:gallery ? 1.84:1.45)
        let leafy = style.accent == .shutters && d>0.44
        let shades = style.accent == .awnings && d>0.6
        let stack = style.balconies != .none && floors>1
        guard stack || (!sparse && (leafy || shades)) else { return }
        // Limit repeated parts on towers. A distant urban block keeps one
        // stack, the street door and its cover at close range.
        let rowStep = max(1,Int(ceil(Double(floors-1)/(sparse ? 3:12))))
        let group = gallery ? min(3,bays):1
        let centre = (bays-group)/2
        for j in stride(from:0,to:floors,by:rowStep) {
            let floor = y+Double(j)*storey
            for i in 0..<bays {
                let dx = pitch*(Double(i)+0.5)-w/2
                if j==0 && abs(dx)<(occupied+pitch)/2 { continue }
                let selected = sparse ? i==centre:gallery ? i%group==0:
                    abs(i-centre)%max(2,(bays+4)/5)==0
                let balcony = stack && j>0 && selected
                if balcony {
                    let count = min(group,bays-i)
                    let span = Double(count)*pitch
                    let at = x+dx+(span-pitch)/2
                    let width = gallery ? span-0.04:min(3.65,pitch*(juliet ? 0.71:0.89))
                    let h = min(1.24,storey*0.41)
                    part(glass ? "glassDeck":"railedDeck",at,z-reach/2,floor,width,h,
                         reach,style.trim,0,near)
                    if !sparse {
                        let door = min(2.16,pitch*0.65)
                        let jamb = min(reach*0.44,0.19)
                        part("glazedPair",x+dx,z-jamb/2,floor+h*0.145,door,
                             storey*0.80-h*0.145,jamb,style.trim,0,2)
                    }
                }
                if sparse { continue }
                if shades {
                    let shade = min(d*0.97,1.2)
                    part("awning",x+dx,z-shade/2,floor+storey*0.68,pitch*0.85,storey*0.15,
                         shade,style.darkTrim ? 0x2c4c4d:0x833925,0,2,.pi)
                } else if leafy && !balcony && !gallery && (i+j+Int(style.seed%3))%3==0 {
                    part("planter",x+dx,z-0.21,floor+storey*0.16,min(1.65,pitch*0.56),
                         0.39,0.42,0x597447,0,2)
                }
            }
        }
    }

    /// Return the width occupied on the ground floor so independent window
    /// dressings never project through a porch or across its door.
    private mutating func entrance(_ style:FacadeStyle,x:Double,z:Double,y:Double,width w:Double,
                                   storey h:Double,depth d:Double,sparse:Bool,entryRise:Double) -> Double {
        let trim = style.trim, stone = 0xe3d9c6, near = sparse ? 2:1
        let type: EntranceStyle = d>=0.65 ? style.entrance:.plain
        let domestic = type == .porch || ((w<=4.5 || (type == .plain && w<12))
                                         && style.material != .glass && type != .shopfront)
        let door = min(w*0.63,domestic ? 1.34:2.63)
        let cover = min(h*0.91,3.48), jamb = min(d-0.05,0.23)
        let paint = style.darkTrim ? 0x2c4c4d:0x833925
        var head = min(h*0.80,domestic ? 2.36:2.72)
        var width = door, sill = 0.0, recess = 0.0
        // Urban shells start below grade. Raise the door over a solid
        // threshold without moving balcony bays or the roof. Porches and
        // arcades already supply their own floor or piers.
        if sparse && w>4.5 && d>=0.75 && entryRise>0 && entryRise<=0.9 &&
            type != .porch && type != .portico && entryRise+2.03<=cover-0.28 {
            sill = entryRise
            head = max(head,sill+2.03)
            width = min(w,door+(domestic ? 0.64:1.15))
            let paving = style.darkTrim ? 0xb1a797:0xc6bcaa
            // Keep the door swing flat. Ease the outer edge toward the
            // street when the approved frontage has enough depth.
            let run = d>=1.55 ? d-0.95:0
            if run>0 {
                let drop = min(0.06,run*0.06,sill/2)
                box(x,z-d+run/2,y+drop/2,width,sill-drop,run,paving,52,near,rise:drop)
            }
            box(x,z-(d-run)/2,y,width,sill,d-run,paving,52,near)
        }
        if domestic && w<=4.5 && type != .porch && d>=0.65 {
            // This landing bridges the reserved porch strip on homes with
            // a short walk and a garage or cross wing alongside the door.
            width = min(w,1.73)
            box(x,z-d/2,y,width,0.105,d,stone,0,near)
            sill = 0.105
        }
        switch type {
        case .plain:
            if domestic && !sparse && d>=0.85 && sill==0 {
                width = min(w,door+0.6)
                let run = min(d,1.45)
                box(x,z-run/2,y,width,0.13,run,0xb6a893,0,2)
                box(x,z-(run-0.33)/2,y+0.13,width-0.22,0.13,run-0.33,stone,0,2)
                sill = 0.26
            }
        case .porch:
            width = min(w,4.52)
            let run = min(d,2.22)
            part("porch",x,z-run/2,y,width,cover,run,style.roofColor,0,near,.pi)
            sill = cover*0.08
            head = cover*0.79
        case .canopy:
            width = min(w,6.5)
            let run = min(d,2.52)
            box(x,z-run/2,y+cover-0.21,width,0.21,run,trim,0,near)
            if !sparse {
                box(x,z-run+0.16,y+cover-0.31,width*0.94,0.10,0.19,stone,0,2)
                for sign in [-1.0,1] {
                    box(x+sign*(width/2-0.19),z-0.21,y,0.22,cover-0.21,0.42,trim,0,2)
                }
            }
        case .shopfront:
            width = w
            let run = min(d*0.97,2.24), span = min(w,27)
            box(x,z-0.07,y,span,head,0.14,0x45616c,14,near)
            if !sparse {
                box(x,z-0.12,y,span,0.29,0.24,trim,0,2)
                let panels = max(2,Int(ceil(span/2.3)))
                for i in 0...panels {
                    let dx = (span-0.11)*(Double(i)/Double(panels)-0.5)
                    if abs(dx)>door/2 { box(x+dx,z-0.1,y,0.11,head,0.2,trim,0,2) }
                }
            }
            part("awning",x,z-run/2,y+head,span*0.98,cover-head,run,paint,0,near,.pi)
            recess = 0.14
        case .portico:
            let run = min(d,3.2)
            if w>=13 && style.seed & 1 == 0 {
                // Both central openings get doors, clear of the middle pier.
                let span = min(w*0.95,23)
                part("arcade",x,z-run/2,y,span,cover,run,trim,0,near)
                box(x,z-0.07,y,span*0.95,cover*0.86,0.14,0x45616c,14,near)
                for sign in [-1.0,1] {
                    part("glazedPair",x+sign*span*0.12,z-0.14-jamb/2,y,min(door,span*0.16),
                         min(head,cover*0.76),jamb,trim,0,2)
                }
                return span
            }
            width = min(w,8.4)
            box(x,z-run/2,y+cover-0.26,width,0.26,run,trim,0,near)
            let diameter = min(0.43,width*0.085)
            for sign in [-1.0,1] {
                part("drum",x+sign*width*0.413,z-run+diameter*0.65,y,diameter,
                     cover-0.26,diameter,stone,0,near)
            }
        }
        if type != .shopfront {
            // A shallow surround covers the original glazing at a new
            // doorway, including when a wing offsets it from the bay grid.
            let casing = min(w,door+0.39)
            recess = 0.05
            box(x,z-recess/2,y,casing,min(cover,head+0.16),recess,trim,0,2)
            width = max(width,casing)
        }
        part(domestic ? "entryLeaf":"glazedPair",x,z-recess-jamb/2,y+sill,
             door,head-sill,jamb,domestic ? paint:trim,0,2)
        return width
    }

    /// Build each set of rails or door fittings once. One instance carries a
    /// complete assembly, including the side returns, into both render passes.
    /// These meshes face local -Z, with the back at +0.5 against the wall.
    static func installFacadeMeshes(to bytes:inout Data,directory d:inout Directory) {
        guard let block = d.meshes["block"] else { return }
        let cube = bytes.withUnsafeBytes { raw in
            Array(UnsafeBufferPointer(start:raw.baseAddress!.advanced(by:block.offset)
                .assumingMemoryBound(to:Float.self),count:block.count*7))
        }
        var data = [Float]()
        func box(_ x:Float,_ z:Float,_ y:Float,_ w:Float,_ h:Float,_ depth:Float,_ slot:Float) {
            for k in stride(from:0,to:cube.count,by:7) {
                data += [x+w*cube[k],y+h*cube[k+1],z+depth*cube[k+2],
                         cube[k+3],cube[k+4],cube[k+5],slot]
            }
        }
        func save(_ name:String) {
            d.meshes[name] = .init(offset:bytes.store(data),count:data.count/7)
            data.removeAll(keepingCapacity:true)
        }

        // Cream casing, painted timber and a brass letter plate. The public
        // door uses the same reveal, with paired leaves and a high transom.
        for pair in [false,true] {
            box(0,0.31,0,1,1,0.38,2)
            box(0,0.06,0,0.88,0.955,0.14,0)
            if pair {
                box(0,-0.06,0.83,0.8,0.095,0.12,3)
                for sign:Float in [-1,1] {
                    box(sign*0.211,-0.06,0.09,0.374,0.705,0.12,3)
                    box(sign*0.053,-0.31,0.29,0.021,0.24,0.38,9)
                }
            } else {
                box(0,-0.06,0.54,0.69,0.34,0.12,3)
                box(0,-0.15,0.54,0.048,0.34,0.06,0)
                box(0,-0.15,0.68,0.69,0.024,0.06,0)
                box(0,-0.1,0.36,0.34,0.04,0.18,9)
                box(0.337,-0.25,0.425,0.072,0.054,0.5,9)
            }
            save(pair ? "glazedPair":"entryLeaf")
        }

        // Side returns run all the way back to the jamb. The taller glass
        // infill is capped with a painted rail. The open metal rail casts a
        // broken shadow on the soffit and wall below.
        for glass in [false,true] {
            box(0,0,0,1,0.145,1,2)
            for sign:Float in [-1,1] {
                box(sign*0.47,0,0.145,0.026,0.785,0.89,glass ? 3:1)
                box(sign*0.47,0,0.93,0.048,0.07,1,0)
            }
            box(0,-0.455,0.93,0.892,0.07,0.09,0)
            if glass {
                box(0,-0.445,0.145,0.92,0.785,0.045,3)
                for x:Float in [-0.23,0,0.23] { box(x,-0.47,0.145,0.014,0.785,0.04,10) }
            } else {
                for x:Float in [-0.45,-0.30,-0.15,0,0.15,0.3,0.45] {
                    box(x,-0.44,0.145,0.017,0.785,0.05,1)
                }
                for y:Float in [0.29,0.61] { box(0,-0.47,y,0.936,0.04,0.044,0) }
            }
            save(glass ? "glassDeck":"railedDeck")
        }
    }
}
