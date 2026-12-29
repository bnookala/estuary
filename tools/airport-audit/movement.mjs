import assert from 'node:assert/strict'

const D = 180 / Math.PI
const sub = ([x,y],[a,b]) => [x-a,y-b]
const dot = ([x,y],[a,b]) => x*a+y*b
const norm = ([x,y]) => Math.hypot(x,y)
const unit = v => v.map(x=>x/norm(v))
const normal = ([x,y]) => [-y,x]
const vector = (p,q) => unit(sub(q,p))
const clamp = x => Math.max(-1,Math.min(1,x))
const angle = t => Math.atan2(Math.sin(t),Math.cos(t))
const dir = p => [Math.cos(p[2]),Math.sin(p[2])]
const range = a => [Math.min(...a),Math.max(...a)]
const edge = (a,b) => a+'|'+b

// Match each named turn with a physical arrow on the incoming approach.
// Tolerate the graph's coalesced entry point and check the resolved names.
function instructions(site) {
    const byEdge = new Map(), turns = []
    site.segments.forEach(([a,b],i)=>{
        const name = site.laneIDs[i]
        byEdge.set(edge(a,b),{a,b,name,forward:true})
        byEdge.set(edge(b,a),{a:b,b:a,name,forward:false})
    })
    for (const [index,f] of site.turns.entries()) {
        for (const [k,path] of f.paths.entries()) {
            let last
            const names = []
            for (let j=1;j<path.length;j++) {
                const a=path[j-1], b=path[j]
                let lane=byEdge.get(edge(a,b))
                if (!lane && (j===1 || j===path.length-1)) {
                    const near=[...byEdge.values()].filter(l=>norm(sub(l.a,a))+norm(sub(l.b,b))<1.1)
                    assert.equal(near.length,1)
                    lane=near[0]
                }
                assert(lane)
                if (names.at(-1)!==lane.name) names.push(lane.name)
                if (last && last.name!==lane.name) {
                    const u=vector(last.a,last.b), right=normal(u)
                    const sine=dot(right,vector(lane.a,lane.b))
                    const arrow=sine<0?'<'+lane.name:lane.name+'>'
                    const found=site.arrows.some(s=>{
                        const d=sub(lane.a,s.center)
                        return dot(s.forward,u)>.99 && dot(d,u)>0 && dot(d,u)<=120.01 &&
                            Math.abs(dot(d,right))<=40 && s.panels.includes(last.name) && s.panels.includes(arrow)
                    })
                    turns.push({family:site.family,seed:site.seed,index,inbound:k===0,from:last.name,
                        to:lane.name,point:lane.a,sine,forward:last.forward,found})
                }
                last=lane
            }
            assert.deepEqual(names,f.names[k])
        }
    }
    return turns
}

export function movement(sites,fleet) {
    const turns=[],crossings=[],choices=[],guidance=sites.flatMap(instructions)
    for (const field of sites) {
        const runways=field.strips.map(({start,end,names},i)=>{
            const u=vector(start,end)
            return {start,u,n:normal(u),length:norm(sub(start,end)),names,
                active:field.turns.some(f=>f.inbound===i || f.outbound===i)}
        })
        for (const [i,stand] of field.stands.entries()) {
            if (!stand.gate) continue
            const lead=vector(stand.nose,stand.entry)
            for (const [k,p] of field.nextSteps[i].entries()) {
                const turn=Math.acos(clamp(-dot(lead,vector(stand.entry,p))))*D
                choices.push({family:field.family,seed:field.seed,gate:stand.gate,
                    end:runways[k>>1].names[k%2],turn})
            }
        }
        for (const [index,f] of field.turns.entries()) {
            const {changes:c,frames:p}=f
            const id={family:field.family,seed:field.seed,index,stand:f.stand,gate:field.stands[f.stand].gate,
                bay:field.stands[f.stand].scale*40.6}
            const h=p[c.holdShort], u=dir(h), runway=runways[f.outbound]
            const d=dot(sub(h,runway.start),runway.n)
            const forward=(75*Math.sign(d)-d)/dot(u,runway.n)
            const bars=field.stopBars.filter(b=>b.panels[1].split('-').includes(runway.names[0]) &&
                dot(u,b.forward)>.95 && Math.abs(dot(sub(b.center,h),normal(u)))<12.5 &&
                Math.abs(dot(sub(b.center,h),u)-forward)<2)
            const marker=bars[0]
            const hold=marker ? dot(sub(marker.center,h),marker.forward)/dot(u,marker.forward):forward
            const a=p[c.pushback], b=p[c.taxiOut], side=normal(vector(a,b))
            turns.push({...id,hold,marker:!!marker,park:norm(sub(p[c.parked],field.stands[f.stand].nose)),
                wait:(c.lineUp-c.holdShort)/2,queue:(c.advance-c.queue)/2,
                pushAngle:D*Math.abs(angle(a[2]-b[2])),
                lateral:Math.max(...p.slice(c.pushback,c.taxiOut+1).map(x=>Math.abs(dot(sub(x,a),side)))),
                lineup:(c.takeoff-c.lineUp)/2, displacement:norm(sub(p[c.takeoff],p[c.lineUp])),
                roll:(c.climb-c.takeoff)/2, run:norm(sub(p[c.climb],p[c.takeoff])),
                available:runway.length-Math.abs(dot(sub(p[c.takeoff],field.west ? field.strips[f.outbound].end : runway.start),runway.u))})
            // Count other runway centrelines actually crossed during taxi.
            for(const [start,end,inbound] of [[c.taxiIn,c.parked,true],[c.taxiOut,c.holdShort,false]]) {
                for (let t=start+1;t<=end;t++) {
                    for(const [k,r] of runways.entries()) {
                        if(inbound && k===f.inbound) continue
                        const q=sub(p[t],r.start), prev=dot(sub(p[t-1],r.start),r.n), cur=dot(q,r.n)
                        if((prev<0)===(cur<0)) continue
                        const along=dot(q,r.u)
                        if(along<0 || along>r.length) continue
                        crossings.push({...id,inbound,active:r.active,runway:r.names[Number(field.west)],tick:t,
                            speed:2*norm(sub(p[t-1],p[t])),point:p[t].slice(0,2)})
                    }
                }
            }
        }
    }
    const bends=guidance.filter(g=>Math.abs(g.sine)>.5)
    return {turns,crossings,choices,guidance,summary:{
        turns:turns.length,unmatchedHolds:turns.filter(t=>!t.marker).length,
        ranges:Object.fromEntries(['park','hold','wait','queue','lineup','displacement','roll','run','available']
            .map(key=>[key,range(turns.map(t=>t[key]))])),
        reversals:turns.filter(t=>t.pushAngle>175),
        contacts:choices.length,above120:choices.filter(t=>t.turn>120).length,
        above175:choices.filter(t=>t.turn>175).length,below5:choices.filter(t=>t.turn<5).length,
        highFamilies:[...new Set(choices.filter(t=>t.turn>175).map(t=>t.family))],
        crossings:crossings.length,activeCrossings:crossings.filter(c=>c.active).length,
        changes:guidance.length,bends:bends.length,backwards:bends.filter(t=>!t.forward).length,
        withArrow:bends.filter(t=>t.found).length,
        fleet:fleet.map(p=>{
            const flights=p.id==='a388'?turns.filter(t=>t.bay>=p.full.span+8):turns
            return {id:p.id,count:flights.length,overruns:flights.filter(t=>p.reference>t.hold).length,
                nose:range(flights.map(t=>p.reference-t.hold)),park:range(flights.map(t=>p.reference-t.park))}
        })
    }}
}

// Mirror only the explicit runway intervals of Reservations.protected.
// Check entire hulls extending into the 75 m strip while the reference
// point is still outside. Count each aircraft only once per layout.
export function runwayMargins(sites,fleet) {
    const results=Object.fromEntries(fleet.map(p=>[p.id,new Map()]))
    const at=(f,key)=>f.start+f.changes[key]
    for(const {family,seed,turns,strips,west,stands} of sites) {
        for(const [i,p] of turns.entries()) for(const [j,q] of turns.entries()) {
            if(i===j) continue
            const start=Math.max(at(q,'landing')-148,at(p,'taxiIn'))
            const end=Math.min(at(q,'climb')+88,at(p,'lineUp'))
            for(let t=start;t<end;t++) {
                if(t>=at(q,'taxiIn') && t<at(q,'lineUp')) continue
                const incoming=t<at(q,'taxiIn')
                const r=strips[incoming?q.inbound:q.outbound]
                const u=vector(r.start,r.end), n=normal(u)
                const pose=p.frames[t-p.start], v=sub(pose,r.start)
                const across=dot(v,n), along=dot(v,u)
                if(Math.abs(across)>125 || along<100 || along>norm(sub(r.end,r.start))-100) continue
                const facing=dir(pose), ahead=dot(facing,n), port=-dot(normal(facing),n)
                for(const m of fleet) {
                    if(m.id==='a388' && stands[p.stand].scale*40.6<m.full.span+8) continue
                    const nearest=Math.min(...m.hull.map(([a,b])=>Math.abs(across)+
                        (ahead*(m.reference-a)+port*b)*Math.sign(across)))
                    if(nearest>=75) continue
                    const phase=incoming?(t<at(q,'landing')?'final':'landing'):
                        t<at(q,'takeoff')?'lineUp':t<at(q,'climb')?'takeoff':'climb'
                    const key=[family,seed,i,j,phase].join('/')
                    const events=results[m.id]
                    if(!events.has(key) || events.get(key).nearest>nearest) {
                        events.set(key,{family,seed,i,j,phase,runway:r.names[Number(west)],
                            time:t/2,distance:Math.abs(across),nearest,pose})
                    }
                }
            }
        }
    }
    return Object.fromEntries(Object.entries(results).map(([id,map])=>[id,[...map.values()]]))
}
