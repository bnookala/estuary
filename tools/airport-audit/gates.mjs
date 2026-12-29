// Window Seat neutral GLB hulls, metres. The stand fixes the nose. The
// moving aircraft's 46%-length reference follows the entire lane segment.
// The signed SAT margin is the largest interval gap on a unit edge normal
// of either polygon. Negative = penetration (minimum translation to touch),
// zero = contact, positive = separated (a lower bound on Euclidean clearance).
// The lane result minimizes this over both travel directions and all segments.
// Turns between segments and simultaneous operation of different types are
// outside this test. Projected hulls include winglets and navigation lights.
const eps = 1e-8

function project(points, nx, nz) {
  let lo = Infinity, hi = -Infinity
  for (let i = 0; i < points.length; i += 2) {
    const d = nx * points[i] + nz * points[i+1]
    if (d < lo) lo = d
    if (d > hi) hi = d
  }
  return [lo, hi]
}

function profile({hull, reference}) {
  const points = Float64Array.from(hull.flat())
  let radius = 0
  for (let i = 0; i < points.length; i += 2) {
    points[i] -= reference
    radius = Math.max(radius, Math.hypot(points[i], points[i+1]))
  }
  const axes = []
  for (let i = 0; i < points.length; i += 2) {
    const j = (i + 2) % points.length
    const dx = points[j] - points[i], dz = points[j+1] - points[i+1]
    const length = Math.hypot(dx, dz)
    if (length <= eps) continue
    const nx = -dz/length, nz = dx/length
    const [lo, hi] = project(points, nx, nz)
    axes.push({nx, nz, lo, hi})
  }
  // Test near-longitudinal and near-lateral real edge normals first.
  if (axes.length < 3 || !Number.isFinite(radius)) throw Error('Invalid aircraft hull')
  axes.sort((a,b) => Math.abs(a.nx) - Math.abs(b.nx))
  axes.splice(1, 0, axes.pop())
  return {points, axes, radius, reference}
}

// Aft runs against the heading. Port is clockwise -90 degrees in east/south.
// A straight swept hull is the Minkowski sum of the starting polygon and the
// displacement segment. Its projections add, with just one extra normal.
function place(p, x, z, fx, fz, dx = 0, dz = 0) {
  const points = new Float64Array(p.points.length)
  let x0 = Infinity, z0 = Infinity, x1 = -Infinity, z1 = -Infinity
  for (let i = 0; i < points.length; i += 2) {
    const u = p.points[i], v = p.points[i+1]
    const a = points[i]   = x - u*fx + v*fz
    const b = points[i+1] = z - u*fz - v*fx
    x0 = Math.min(x0, a)
    x1 = Math.max(x1, a)
    z0 = Math.min(z0, b)
    z1 = Math.max(z1, b)
  }
  const axes = p.axes.map(({nx:u, nz:v, lo, hi}) => {
    const nx = -u*fx + v*fz, nz = -u*fz - v*fx
    const origin = nx*x + nz*z, sweep = dx*nx + dz*nz
    return {nx, nz, lo:origin + lo + Math.min(0,sweep), hi:origin + hi + Math.max(0,sweep)}
  })
  if (dx || dz) {
    const nx = fz, nz = -fx
    const [lo, hi] = project(points, nx, nz)
    axes.unshift({nx,nz,lo,hi})
  }
  return {points, axes, dx, dz, x0, x1, z0, z1}
}

// Early out only if this pair cannot improve on the current minimum.
function gap(axes, other, limit) {
  let best = -Infinity
  for (const {nx,nz,lo,hi} of axes) {
    const [a,b] = project(other.points, nx, nz)
    const sweep = nx*other.dx + nz*other.dz
    best = Math.max(best, a + Math.min(0,sweep) - hi, lo - b - Math.max(0,sweep))
    if (best > limit + eps) break
  }
  return best
}

function margin(a,b,limit) {
  const first = gap(a.axes,b,limit)
  return first > limit + eps ? first : Math.max(first, gap(b.axes,a,limit))
}

function segment([[x,z],[ex,ez]], index) {
  const dx = ex-x, dz = ez-z, length = Math.hypot(dx,dz)
  if (!(length > eps)) throw Error('Missing lane heading at segment ' + index)
  return {x,z,dx,dz,fx:dx/length,fz:dz/length,index}
}

// A disk containing the full aircraft, swept along the centerline, bounds
// both orientations. Use parked edge axes so pruning preserves SAT minima.
function diskGap({nx,nz,lo,hi}, s, radius) {
  const start = s.x*nx + s.z*nz
  const end = start + s.dx*nx + s.dz*nz
  return Math.max(Math.min(start,end)-hi,lo-Math.max(start,end)) - radius
}

function lane(parked, paths, p, cache, initial) {
  if (!paths.length) return [null,null]
  let index = -1, best = Infinity
  const [u,v] = parked.axes
  // Probe the segment starting nearest the entry first for a tight bound.
  for (let k = -1; k < paths.length; k++) {
    if (k === initial) continue
    const s = paths[k < 0 ? initial : k]
    if (diskGap(u,s,p.radius) > best + eps || diskGap(v,s,p.radius) > best + eps) continue
    const pair = cache[s.index] ??= [
      place(p,s.x,s.z, s.fx, s.fz,s.dx,s.dz),
      place(p,s.x,s.z,-s.fx,-s.fz,s.dx,s.dz)
    ]
    for (const swept of pair) {
      const g = margin(parked,swept,best)
      if (g < best - eps || (Math.abs(g-best) <= eps && s.index < index)) {
        best = g
        index = s.index
      }
    }
  }
  return index === -1 ? [null,null] : [index, Math.abs(best) <= eps ? 0 : best]
}

function contact({gate,scale,nose:[x,z],entry:[ex,ez]},paths) {
  const depth = Math.hypot(x-ex,z-ez)
  if (!(depth > eps)) throw Error('Missing stand heading at gate ' + gate)
  let nearest = Infinity, initial = -1
  for (const s of paths) {
    const d = (s.x-ex)**2 + (s.z-ez)**2
    if (d < nearest) { nearest = d; initial = s.index }
  }
  const row = {gate,spanLimit:40.6*scale,depth,scale,byID:{}}
  return {row,x,z,fx:(x-ex)/depth,fz:(z-ez)/depth,initial}
}

export function gates(sites, fleet) {
  const models = fleet.map(plane => ({plane, p:profile(plane)}))
  return sites.map(site => {
    const paths = site.segments.map(segment)
    const stands = site.stands.filter(s => s.gate != null).map(s => contact(s,paths))
    for (const {plane,p} of models) {
      const cache = []
      const parked = stands.map(({row,x,z,fx,fz,initial}) => {
        const shape = place(p,x-p.reference*fx,z-p.reference*fz,fx,fz)
        row.byID[plane.id] = {
          adjacent:[], lane:lane(shape,paths,p,cache,initial),
          bridge:plane.portDoors[0].sill[0] - 4.7*row.scale
        }
        return shape
      })
      for (let i = 0; i < parked.length; i++) {
        const a = parked[i]
        for (let j = i+1; j < parked.length; j++) {
          const b = parked[j]
          if (a.x0 >= b.x1 || b.x0 >= a.x1 || a.z0 >= b.z1 || b.z0 >= a.z1) continue
          if (margin(a,b,0) >= -eps) continue
          const left = stands[i].row, right = stands[j].row
          left.byID[plane.id].adjacent.push(right.gate)
          right.byID[plane.id].adjacent.push(left.gate)
        }
      }
    }
    return stands.map(s => s.row)
  })
}

// Interpolate at tenths of a second between Estuary's half-second keyframes.
function at(f,t) {
  const sample = t/5-f.start, i = Math.floor(sample), u = sample-i
  const a = f.frames[i], b = f.frames[i+1], delta = b[2]-a[2]
  return [a[0]+u*(b[0]-a[0]), a[1]+u*(b[1]-a[1]),
          a[2]+u*Math.atan2(Math.sin(delta),Math.cos(delta))]
}

export function simultaneous(sites,fleet) {
  const types = fleet.map(p=>({...profile(p),id:p.id,span:p.full.span}))
  const maxRadius = Math.max(...types.map(p=>p.radius))
  const shapes = ([x,z,yaw])=>types.map(p=>place(p,x,z,Math.cos(yaw),Math.sin(yaw)))
  const hits = []
  let intervals = 0, samples = 0, minimum = Infinity
  for (const {family,seed,turns,stands} of sites) {
    for (const [i,a] of turns.entries()) for (const [j,b] of turns.slice(0,i).entries()) {
      const first = Math.max(a.start+a.changes.landing,b.start+b.changes.landing)*5
      const last = Math.min(a.start+a.changes.climb,b.start+b.changes.climb)*5
      if (last<=first) continue
      intervals++
      // Keep the original unrestricted 14 x 14 substitutions. A380
      // substitutions apply only to flights using the widened contact.
      const fits=(f,m)=>m.id!=='a388'||stands[f.stand].scale*40.6>=m.span+8
      const events = new Map()
      for (let t=first;t<last;t++) {
        samples++
        const p = at(a,t), q = at(b,t), d = Math.hypot(p[0]-q[0],p[1]-q[1])
        minimum = Math.min(minimum,d)
        if (d>2*maxRadius) continue
        const left = shapes(p), right = shapes(q)
        for (const [l,m] of types.entries()) for (const [r,n] of types.entries()) {
          if (d>m.radius+n.radius || !fits(a,m) || !fits(b,n)) continue
          const depth = -margin(left[l],right[r],0)
          if (depth<=eps) continue
          const key = m.id+'/'+n.id
          if (!events.has(key)) events.set(key,{family,seed,i,j,a:m.id,b:n.id,first:t/10,depth:0})
          const event = events.get(key)
          event.last = t/10
          if (depth>event.depth) Object.assign(event,{time:t/10,depth,p,q})
        }
      }
      hits.push(...events.values())
    }
  }
  return {intervals,samples,minimum,hits}
}

// A single heavy gate, with the other stands and through traffic occupied
// by one specified type. Deliberately isolate space that could be recovered
// by repainting or managing the neighbouring stands. This cannot approve a
// route, building clearance, pushback, bridge contact or support services.
export function heavyStudy(fields,fleet) {
  const heavy = fleet.find(m=>m.id==='b779')
  const p = profile(heavy), buffer = 4
  const traffic = ['a20n','b779'].map(id=>({id,p:profile(fleet.find(m=>m.id===id))}))
  return fields.map(field=>{
    const {family,layout,island,seed} = field
    const paths = field.segments.map(segment)
    const stands = field.stands.filter(g=>g.gate).map(g=>contact(g,paths))
    const parked = model=>stands.map(s=>place(model,s.x-model.reference*s.fx,
                                              s.z-model.reference*s.fz,s.fx,s.fz))
    const jets = parked(p)
    const rows = stands.map(({row})=>({gate:row.gate,width:row.spanLimit}))
    for (const {id,p:other} of traffic) {
      const neighbours = parked(other), cache = []
      for (const [i,a] of jets.entries()) {
        const guard = []
        for (const [j,b] of neighbours.entries()) {
          if (i===j || a.x0>b.x1+buffer || b.x0>a.x1+buffer ||
              a.z0>b.z1+buffer || b.z0>a.z1+buffer) continue
          if (margin(a,b,buffer)<buffer-eps) guard.push(rows[j].gate)
        }
        const [index,gap] = lane(a,paths,other,cache,stands[i].initial)
        rows[i][id] = {index,gap,guard,candidate:gap>=buffer-eps && guard.length===0}
      }
    }
    return {family,layout,island,seed,rows}
  })
}

// Two B779 positions along one apron face. Compare the actual arrival and
// departure polylines against occupied contacts, one moving heavy at a time.
// Mark the intervening stand as flexible, and list every additional A320neo
// position to protect along either path. Avoid forcing a pair onto a short pier.
export function zones(fields,fleet) {
  const heavy=profile(fleet.find(p=>p.id==='b779'))
  const narrow=profile(fleet.find(p=>p.id==='a20n'))
  const buffer=4
  return fields.map(field=>{
    const paths=field.segments.map(segment)
    const cacheSmall=[]
    const stands=field.stands.filter(g=>g.gate).map(g=>contact(g,paths))
    const parked=model=>stands.map(s=>place(model,s.x-model.reference*s.fx,s.z-model.reference*s.fz,s.fx,s.fz))
    const large=parked(heavy), small=parked(narrow)
    const through=large.map((p,i)=>lane(p,paths,narrow,cacheSmall,stands[i].initial))
    const close=(a,b)=>!(a.x0>b.x1+buffer || b.x0>a.x1+buffer || a.z0>b.z1+buffer || b.z0>a.z1+buffer)
    const guard=large.map((a,i)=>small.flatMap((b,j)=>i!==j && close(a,b) && margin(a,b,buffer)<buffer ? [j]:[]))
    const cache=new Map()
    const transit=field.gatePaths.map(route=>route.map(path=>path.slice(1).map(([x,z],i)=>{
      const a=path[i],key=a+'|'+x+','+z
      if (!cache.has(key)) {
        const s=segment([a,[x,z]],i)
        const body=place(heavy,s.x,s.z,s.fx,s.fz,s.dx,s.dz)
        body.x0+=Math.min(0,s.dx); body.x1+=Math.max(0,s.dx)
        body.z0+=Math.min(0,s.dz); body.z1+=Math.max(0,s.dz)
        const conflicts=others=>others.flatMap((p,j)=>close(body,p) && margin(body,p,buffer)<buffer-eps?[j]:[])
        cache.set(key,{a,b:[x,z],narrow:conflicts(small),heavy:conflicts(large)})
      }
      return cache.get(key)
    })))
    let best
    for(const [i,a] of stands.entries()) for(const [j,b] of stands.slice(0,i).entries()) {
      const dx=b.x-a.x,dz=b.z-a.z,d=Math.hypot(dx,dz)
      if (d<80 || d>165 || a.fx*b.fx+a.fz*b.fz<0.86 ||
          Math.max(Math.abs(dx*a.fx+dz*a.fz),Math.abs(dx*b.fx+dz*b.fz))>0.34*d ||
          margin(large[i],large[j],buffer)<buffer) continue
      const blocked=new Set([...guard[i],...guard[j]]), flex=[], bottlenecks=new Map()
      for(const [k,c] of stands.entries()) {
        const x=c.x-a.x,z=c.z-a.z,t=(x*dx+z*dz)/(d*d)
        if(t>0 && t<1 && Math.abs(x*dz-z*dx)/d<24) flex.push(k)
      }
      for(const [moving,other] of [[i,j],[j,i]]) {
        for(const leg of transit[moving].flat()) {
          for(const k of leg.narrow) blocked.add(k)
          if(leg.heavy.includes(other)) bottlenecks.set(leg.a+'|'+leg.b,[leg.a,leg.b])
        }
      }
      for(const k of [i,j,...flex]) blocked.delete(k)
      const restricted=[i,j].filter(k=>through[k][1]<buffer-eps)
      const score=[bottlenecks.size,restricted.length,blocked.size,flex.length,d]
      if(best) {
        const pivot=score.findIndex((x,k)=>Math.abs(x-best.score[k])>eps)
        if(pivot<0 || score[pivot]>best.score[pivot]) continue
      }
      const numbers=ids=>[...ids].map(k=>stands[k].row.gate).sort((a,b)=>a-b)
      best={score,restricted:restricted.map(k=>({gate:stands[k].row.gate,
          lane:field.laneIDs[through[k][0]],gap:through[k][1]})),heavy:numbers([i,j]),flex:numbers(flex),blocked:numbers(blocked),
        inbound:field.strips[0].names[Number(field.west)],
        outbound:field.strips[field.turns[0].outbound].names[Number(field.west)],
        bottlenecks:[...bottlenecks.values()],paths:[field.gatePaths[i],field.gatePaths[j]]}
    }
    return best??null
  })
}

// Unlike the unrestricted substitution study, use the class actually
// permitted at each nose stop. Test both mixed neighbours and through lanes.
export function apronClearance(sites,fleet) {
  const models=fleet.map(m=>({model:m,p:profile(m),cache:[]}))
  const results=[]
  for(const site of sites) {
    const paths=site.segments.map(segment)
    const stands=site.stands.filter(s=>s.gate)
    const allowed=models.filter(({model:m})=>m.id!=='a388'||site.layout!=='compact')
    const shapes=stands.map(s=>{
      const {x,z,fx,fz,initial}=contact(s,paths)
      return allowed.filter(({model:m})=>(m.full.span>40)===s.heavy && m.full.span+8<=40.6*s.scale).map(({model:m,p})=>({
        shape:place(p,x-p.reference*fx,z-p.reference*fz,fx,fz),initial,id:m.id
      }))
    })
    for (const m of models) m.cache=[]
    for (const [i,group] of shapes.entries()) {
      const s=stands[i]
      let adjacent=Infinity,passing=Infinity
      for (const {shape:a,initial} of group) {
        for (const [j,other] of shapes.entries()) {
          if(i===j)continue
          if(Math.hypot(stands[j].nose[0]-s.nose[0],stands[j].nose[1]-s.nose[1])>175)continue
          for(const {shape:b} of other) adjacent=Math.min(adjacent,margin(a,b,adjacent))
        }
        for (const {model:m,p,cache} of allowed) {
          if(!s.heavy && m.full.span>40)continue // Mixed traffic uses time-separated reservations, checked by simultaneous().
          passing=Math.min(passing,lane(a,paths,p,cache,initial)[1])
        }
      }
      results.push({family:site.family,seed:site.seed,gate:s.gate,heavy:s.heavy,mainTerminal:s.mainTerminal,superjet:group.some(m=>m.id==='a388'),adjacent,passing})
    }
  }
  return results
}
