import simd

extension StreetNetworkMap {
    struct BridgeAlignment {
        let slot, segment, collector, approach:Int
        let landing, junction:Point
    }

    /// A bridge arriving along a park boundary can inherit two forced
    /// turns from the old lot survey. Continue its bearing to the existing
    /// approach tee when there is vacant land outside the park. Retain
    /// every cross street and the original edge as a public footpath.
    func bridgeAlignments(_ survey:CitySurvey, graph:CitySurvey.Graph, parks:Set<Int>,
                          clear:(Point,Point)->Bool) -> [BridgeAlignment] {
        guard !parks.isEmpty, !connectorWidths.isEmpty else { return [] }
        let node = ApproachIndex.node
        var landings = [Point:[Point]]()
        for (i,w) in connectorWidths where w>=9.5 {
            let e = edges[i]
            landings[e.a,default:[]].append(e.b)
            landings[e.b,default:[]].append(e.a)
        }
        var edits = [BridgeAlignment](), used = Set<Point>()
        for id in parks.sorted() {
            let block = survey.blocks[id], outline = block.outline
            for j in outline.indices {
                let u = node(outline[(j+outline.count-1)%outline.count].p)
                let v = node(outline[j].p)
                guard landings[u] != nil || landings[v] != nil else { continue }
                let c = landings[u] != nil ? u:v, b = c==u ? v:u
                guard let spans = landings[c], spans.count==1, landings[b]==nil,
                      !used.contains(c), !used.contains(b), simd_distance(c,b)>55,
                      simd_distance(c,b)<240, survey.roads[outline[j].incoming].width<9 else { continue }
                let axis = simd_normalize(c-spans[0]), along = simd_normalize(b-c)
                let outward = Point(along.y,-along.x)
                // Reject continuations into the public space, nearly
                // parallel routes and cross streets before scanning slots.
                guard simd_dot(axis,outward)*simd_dot(block.center-c,outward)<0,
                      (0.30...0.98).contains(simd_dot(axis,along)),
                      let slot = edges.firstIndex(where:{
                          $0.kind == .metro && (($0.a==b && $0.b==c) || ($0.a==c && $0.b==b))
                      }) else { continue }
                func segment(_ a:Point,_ b:Point) -> Int? {
                    graph.segments.firstIndex { s in
                        !s.footpath && ((node(s.a)==a && node(s.b)==b) || (node(s.b)==a && node(s.a)==b))
                    }
                }
                guard let lane = segment(b,c), !reservedApproach(lane) else { continue }
                func exits(_ p:Point) -> [(Point,Kind)] {
                    edges.compactMap { e in
                        if e.a==p { return (e.b,e.kind) }
                        if e.b==p { return (e.a,e.kind) }
                        return nil
                    }
                }
                let arms = exits(b)
                guard arms.count==3, arms.allSatisfy({ $0.1 == .metro }) else { continue }
                for (a,_) in arms where a != c && !used.contains(a) {
                    let length = simd_distance(c,a)
                    guard simd_dot(a-c,outward)*simd_dot(block.center-c,outward)<0,
                          max(abs(a.x),abs(a.y),abs(c.x),abs(c.y))<CruiseColumn.width/2-240,
                          length<270, length<0.84*(simd_distance(c,b)+simd_distance(b,a)),
                          simd_dot(axis,(a-c)/length)>0.965,
                          let road = segment(a,b),
                          (9.5...11.5).contains(survey.roads[graph.segments[road].road].width),
                          clear(c,a) else { continue }
                    let tee = exits(a)
                    guard (2...3).contains(tee.count), let lead = tee.first(where:{ p,k in
                        k == .metro && simd_dot(axis,simd_normalize(p-a))>0.66 &&
                        exits(p).contains(where:{ $0.1 == .regional })
                    }), let approach = segment(a,lead.0) else { continue }
                    // All other carriageways, including the two old
                    // approaches and the new tee, must fit at full width.
                    let tangent = (a-c)/length
                    guard !turningCourts.contains(where:{ head in
                        let x = max(0,min(length,simd_dot(head.center-c,tangent)))
                        return simd_distance(head.center,c+tangent*x)<head.radius+9
                    }), !edges.enumerated().contains(where:{ i,e in
                        i != slot && Self.conflicts(c,a,with:e,clearance:14)
                    }), !graph.segments.contains(where:{ s in
                        s.footpath && Self.conflicts(c,a,with:Edge(s.a,s.b,.metro),clearance:8)
                    }), !edits.contains(where:{ e in
                        Self.conflicts(c,a,with:Edge(e.landing,e.junction,.metro),clearance:14)
                    }) else { continue }
                    edits.append(.init(slot:slot,segment:lane,collector:road,approach:approach,
                                       landing:c,junction:a))
                    used.formUnion([a,b,c])
                    break
                }
            }
        }
        return edits
    }
}

extension StreetNetworkMap {
    struct BridgeCurve {
        let segments,slots:[Int]
        let points:[Point]
        let inletWidth,deckWidth:Double

        /// The side street needs its own mouth. Split the change in
        /// bearing between the approach curve and the landing, leaving
        /// the final angle at the tee wide enough for turning traffic.
        static func approach(from a:Point,to b:Point,deck:Point,side:Point) -> [Point]? {
            let distance = simd_distance(a,b)
            guard (110...210).contains(distance) else { return nil }
            let chord = (b-a)/distance, exit = simd_normalize(deck-b)
            guard (0.40...0.91).contains(simd_dot(chord,exit)) else { return nil }
            let reach = min(30,0.18*distance)
            let control = b-simd_normalize(chord+exit)*reach
            let start = control-simd_normalize(control-a)*reach
            var route = [a,ApproachIndex.node(start)]
            for i in 1...5 {
                let t = Double(i)/5, s = 1-t
                let p = start*(s*s)+control*(2*s*t)+b*(t*t)
                route.append(ApproachIndex.node(p))
            }
            let arm = simd_normalize(route[route.count-2]-b)
            guard simd_dot(arm,simd_normalize(side-b))<0.55,
                  simd_dot(-arm,exit)>0.84 else { return nil }
            return route
        }
    }

    /// A local path can be the former hypotenuse of a narrow triangle.
    /// If the bridge inherited both other legs, a short, unbranched link
    /// forces two successive turns. Follow the original path's frontage
    /// instead. Its pedestrians keep a sidewalk on each side.
    func bridgeCurves(_ survey:CitySurvey,graph:CitySurvey.Graph,parks:Set<Int>,
                      clear:(Point,Point)->Bool) -> [BridgeCurve] {
        guard !connectorWidths.isEmpty else { return [] }
        let node = ApproachIndex.node
        var tips = [Point:(next:Point,width:Double)](), repeated = Set<Point>()
        for (i,w) in connectorWidths where w>=9.5 && w<=11.5 {
            let e = edges[i]
            for (p,q) in [(e.a,e.b),(e.b,e.a)] {
                if tips.updateValue((q,w),forKey:p) != nil { repeated.insert(p) }
            }
        }
        let lines = graph.segments
        var edits = [BridgeCurve](), used = Set<Point>()
        for (walk,path) in lines.enumerated() where path.footpath {
            let p = node(path.a), q = node(path.b)
            guard tips[p] != nil || tips[q] != nil else { continue }
            let c = tips[p] != nil ? p:q, b = c==p ? q:p
            guard let span = tips[c], !repeated.contains(c), tips[b]==nil,
                  (85...155).contains(simd_distance(b,c)),
                  max(abs(c.x),abs(c.y),abs(b.x),abs(b.y))<CruiseColumn.width/2-320 else { continue }
            func other(_ i:Int,_ v:Point) -> Point? {
                let s = lines[i]
                if node(s.a)==v { return node(s.b) }
                if node(s.b)==v { return node(s.a) }
                return nil
            }
            guard let short = collectorApproaches.sorted().first(where:{ i in
                guard let v = other(i,c) else { return false }
                return (12...42).contains(simd_distance(v,c))
            }), let corner = other(short,c), !lines[short].footpath else { continue }
            let near = lines.indices.filter { i in
                other(i,c) != nil || other(i,corner) != nil || other(i,b) != nil
            }
            guard near.count==5, let trunk = near.first(where:{ other($0,corner)==b }),
                  let inlet = near.first(where:{ $0 != walk && $0 != trunk && other($0,b) != nil }),
                  let a = other(inlet,b), let branch = near.first(where:{ $0 != walk && $0 != short && other($0,c) != nil }),
                  let side = other(branch,c), !lines[branch].footpath,
                  lines[inlet].road==lines[trunk].road,
                  (12...48).contains(simd_distance(a,b)),
                  (10...13).contains(survey.roads[lines[inlet].road].width),
                  [trunk,inlet,short].allSatisfy({ !arterialApproaches.contains($0) && !lines[$0].footpath }),
                  [a,b,c,corner].allSatisfy({ !used.contains($0) }),
                  let route = BridgeCurve.approach(from:a,to:c,deck:span.next,side:side) else { continue }
            let last = simd_normalize(c-corner)
            guard simd_dot(last,simd_normalize(span.next-c))<0.65,
                  simd_dot(last,simd_normalize(corner-b))<0.65 else { continue }
            var slots = [Int](), blocked = false
            let old = [inlet,trunk,short]
            let pieces = Array(zip(route,route.dropFirst()))
            let length = pieces.reduce(0.0) { $0+simd_distance($1.0,$1.1) }
            guard length<simd_distance(a,b)+simd_distance(b,corner)+simd_distance(corner,c),
                  pieces.allSatisfy({ clear($0.0,$0.1) }) else { continue }
            // Lots facing the former walk inherit the new curbs. Keep
            // the old streets if any other address relies on them.
            func serves(_ id:Int) -> Bool {
                let block = survey.blocks[id], outline = block.outline
                for j in outline.indices {
                    let road = outline[j].incoming
                    if road != lines[inlet].road && road != lines[short].road { continue }
                    let x = outline[j].p, y = outline[(j+outline.count-1)%outline.count].p
                    let axis = survey.roads[road].axis
                    if abs(simd_dot(axis,block.direction))<0.999999 { continue }
                    let run = simd_dot(y-x,axis)
                    for i in old where lines[i].road==road {
                        let start = simd_dot(lines[i].a-x,axis), end = simd_dot(lines[i].b-x,axis)
                        if min(max(start,end),max(0,run))-max(min(start,end),min(0,run))>1 { return true }
                    }
                }
                return false
            }
            guard !graph.occupied.contains(where:serves) else { continue }
            for (i,e) in edges.enumerated() {
                if min(e.a.x,e.b.x)>c.x+260 || max(e.a.x,e.b.x)<c.x-260 ||
                   min(e.a.y,e.b.y)>c.y+260 || max(e.a.y,e.b.y)<c.y-260 { continue }
                if e.kind == .metro && old.contains(where:{ other($0,e.a)==e.b }) {
                    slots.append(i)
                    continue
                }
                if e.a==corner || e.b==corner || e.a==b || e.b==b ||
                   pieces.contains(where:{ Self.conflicts($0.0,$0.1,with:e,clearance:14) }) {
                    blocked = true
                    break
                }
            }
            guard !blocked, slots.count==3,
                  !edits.contains(where:{ e in
                      zip(e.points,e.points.dropFirst()).contains { u,v in
                          pieces.contains { Self.conflicts($0.0,$0.1,with:Edge(u,v,.metro),clearance:14) }
                      }
                  }), !turningCourts.contains(where:{simd_distance($0.center,c)<240}),
                  !parks.contains(where:{ id in
                      survey.blocks[id].outline.contains(where:{ node($0.p)==b || node($0.p)==corner })
                  }), !lines.indices.contains(where:{ i in
                      i != walk && lines[i].footpath && pieces.contains {
                          Self.conflicts($0.0,$0.1,with:Edge(lines[i].a,lines[i].b,.metro),clearance:9)
                      }
                  }) else { continue }
            edits.append(.init(segments:old+[walk],slots:slots,points:route,
                               inletWidth:survey.roads[lines[inlet].road].width,deckWidth:span.width))
            used.formUnion([a,b,corner,c])
        }
        return edits
    }
}
