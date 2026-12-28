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
