import simd

/// The corridor planner splits roads at junctions. A crossing in projection
/// (such as an overpass) is never a junction without a shared endpoint.
enum RouteContinuity {
    static func servesTowns(_ tile: CruiseColumn, roads: [RoadEdge]) -> Bool {
        guard let atlas = tile.metro.atlas else { return true }
        let entries = [tile.roadWest, tile.roadEast, tile.northPass, tile.southPass,
                       tile.airport?.access].compactMap { $0 }
        let centers = atlas.towns(around: tile.origin, revision: tile.revision).map {
            $0.location - tile.origin
        }
        return connected(entries: entries, centers: centers, roads: roads)
    }

    static func connected(entries: [Point], centers: [Point], roads: [RoadEdge]) -> Bool {
        guard !centers.isEmpty else { return entries.isEmpty && roads.isEmpty }
        // The closest local frontage anchors each town. A distributor at
        // the end of an otherwise isolated highway cannot fulfil this role.
        var destinations = entries
        for center in centers {
            var nearest: Point?
            var distance = Double.infinity
            for road in roads where road.form.tier == .local {
                let d = simd_distance_squared((road.a + road.b) * 0.5, center)
                if d < distance {
                    nearest = road.a
                    distance = d
                }
            }
            guard let nearest, distance < 2_000 * 2_000 else { return false }
            destinations.append(nearest)
        }
        var links = [Point: [Point]]()
        links.reserveCapacity(roads.count)
        for edge in roads {
            links[edge.a, default: []].append(edge.b)
            links[edge.b, default: []].append(edge.a)
        }
        var visited = Set<Point>()
        var queue = [destinations[0]]
        while let p = queue.popLast() {
            if visited.insert(p).inserted { queue.append(contentsOf: links[p] ?? []) }
        }
        return destinations.allSatisfy(visited.contains)
    }
}
