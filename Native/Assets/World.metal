#include <metal_stdlib>
using namespace metal;
// Matches EstuaryLighting.Uniforms. Emission channels are windows, street
// lamps, vehicle lights, signals, then architectural and airfield fixtures.
struct Lighting { float4 direction, direct, ambient, horizon, zenith, emit, accent; };
struct Camera {
    float4 eye, right, up, forward, shadow, pattern;
    Lighting lighting;
    float4 atlas, cityLOD;
    float4 turfFrame, turfBounds;
};
struct Instance { float4 origin, size, tint, skew; };
struct Vertex { packed_float3 point, normal; float slot; };
struct Varying {
    float4 clip [[position]];
    float3 p, n, local, size, color;
    float4 source [[flat]];  // emitted RGB, building seed or pavement flags
    uint kind [[flat]];
    uint facade [[flat]];
};

constant float3 paint[] = {
    float3(1),float3(.18,.20,.22),float3(.93,.91,.85),float3(.23,.33,.38),
    float3(.73,.685,.61),float3(.34,.26,.18),float3(.36,.47,.28),float3(.18,.28,.21),
    float3(.73,.24,.11),float3(1,.84,.56),float3(.59,.61,.60),float3(.088,.168,.25),
    float3(.978,.402,.116),float3(.25,.46,.64),float3(.18,.74,.78),float3(.69,.58,.433),
    float3(.156,.29,.362),float3(.224,.371,.432),float3(.106,.174,.234),float3(.826,.793,.689)
};
float2 turn(float2 p,float a) {
    return p*cos(a)+float2(-p.y,p.x)*sin(a);
}
// Marked building instances reuse the two plan-skew slots. Decode the
// marker in both passes so even steep grades keep a matching shadow.
uint facadeCode(Instance obj) {
    if(obj.skew.x> -1048576.) return 0u;
    uint k=uint(obj.size.w);
    bool building=k==1||k==2||k==12||k==13||k==14||k==19||k==40||k==41;
    return building ? uint(-obj.skew.x):0u;
}
float3 place(float3 p,Instance obj) {
    if(obj.size.w==39.) {
        // Local corners are A = origin, B = size.xz, C = skew.yz, D = skew.xw.
        float2 top=obj.size.xz*(p.x+.5);
        float2 bottom=mix(obj.skew.xw,obj.skew.yz,p.x+.5);
        float2 pt=mix(top,bottom,p.z+.5);
        // The survey supplies world-space corners, leaving yaw and
        // height available for the two components of the field gradient.
        float rise=dot(pt,float2(obj.origin.w,obj.size.y));
        return obj.origin.xyz+float3(pt.x,rise,pt.y);
    }
    float3 v=p*obj.size.xyz;
    // These road materials carry pavement cutbacks in the two unused
    // plan skew slots. Neither sun nor colour geometry may apply them.
    if(obj.size.w==4. && obj.tint.w==-9.) {
        // End cut of an oblique quay ramp. The two values carry full
        // width plan and elevation differences at the first edge only.
        float t=p.x*(.5-p.z);
        v.z+=t*obj.skew.x;
        v.y+=t*obj.skew.y;
    } else if(obj.size.w==52. && obj.tint.w==-2.) {
        // CourtEdge surveyed the extra depth of the two curb corners.
        // Continue the plane in the same frame in sun and colour passes.
        float lip=mix(obj.skew.x,obj.skew.y,p.x+.5)*(.5-p.z);
        v.z-=lip;
        v.y-=lip*obj.skew.z/obj.size.z;
    } else if(obj.size.w!=42. && obj.size.w!=43. && obj.size.w!=30. && obj.size.w!=31. && facadeCode(obj)==0u)
        v.x+=mix(obj.skew.x,obj.skew.y,p.x+.5)*(p.z+.5);
    // The old port kit supplied a full rectangular floodplain, material
    // 20. Keep its surveyed river edge and a short apron to cover the cut
    // in the 48 m terrain mesh. Both the sun and colour passes use this.
    if(obj.size.w==20.) {
        float bank=sign(obj.origin.x);
        float shift=bank>0. ? obj.skew.x : obj.skew.y;
        v.x=-bank*obj.size.x*.5+shift*(p.z+.5)+bank*164.*(.5+p.x*bank);
    }
    // Airport traffic stores nose-up pitch where ground-aligned
    // instances store vertical rise. The nose points along local +X.
    if(obj.size.w==69.) v.xy=turn(v.xy,obj.skew.z);
    else v.y+=obj.skew.z*(p.z+.5)+obj.skew.w*p.x;
    v.xz=turn(v.xz,obj.origin.w);
    return v+obj.origin.xyz;
}
// Keep the terrain coverage and both vertex passes on the same ramp.
// Automatic uses the original horizontal range. Custom bands use slant.
float proxyMix(float3 delta,constant Camera& cam) {
    if(cam.cityLOD.y<0.) return 0.;
    if(cam.cityLOD.y>0.) return smoothstep(cam.cityLOD.x,cam.cityLOD.y,length(delta));
    return smoothstep(cam.forward.w-1850.,cam.forward.w,length(delta.xz));
}
// Both passes spin the swept disc about its hub. Larger rotors turn
// more slowly at the same tip speed. Phase stays fixed to the site.
float rotorAngle(Instance obj,constant Camera& cam) {
    return 120.*cam.eye.w/obj.size.x+dot(obj.origin.xz,float2(.043,.035));
}
float3 cityPlace(float3 pt,Instance obj,constant Camera& cam) {
    if(obj.size.w==70.) {
        // Cross on the protected walk [30,44) of this arm's 60 s cycle.
        // Alternate the travel direction so no one teleports at the curb.
        float walk=cam.eye.w+obj.tint.w-30.;
        float leg=floor(walk/60.);
        float dir=fract(leg*.5)<.5 ? 1.:-1.;
        float run=obj.skew.x, duration=min(13.7,run/1.45);
        float progress=saturate((walk-leg*60.)/duration);
        float x=(progress-.5)*dir;
        float phase=progress*run*4.63;
        float stride=sign(pt.z)*smoothstep(0.,.06,min(progress,1.-progress));
        float feet=saturate(1.-pt.y/.82);
        float arms=abs(pt.z)>.19 ? saturate((1.4-pt.y)/.68):0.;
        pt.x=dir*(pt.x+.28*stride*sin(phase)*(feet-.58*arms));
        pt.y+=.094*feet*max(0.,-stride*cos(phase));
        obj.origin.xz+=turn(float2(x*run,0.),obj.origin.w);
        obj.origin.y+=x*obj.skew.w;
        obj.skew=0.;
    }
    if(obj.size.w==63.) {
        float2 hub=float2(0.,.5);
        pt.xy=turn(pt.xy-hub,rotorAngle(obj,cam))+hub;
    }
    if(cam.forward.w>0. && obj.tint.w==8. && obj.size.w<67.) {
        float keep=1.-proxyMix(obj.origin.xyz-cam.eye.xyz,cam);
        if(obj.size.w==42. || obj.size.w==43.) {
            // Keep adjoining endpoints fixed as coverage replaces the lane.
            obj.size.x*=keep;
            obj.skew.w*=keep;
        } else {
            obj.size.xz*=sqrt(keep);
            obj.size.y*=keep;
        }
    }
    float3 placed=place(pt,obj);
    if(cam.cityLOD.w>0.) {
        float t=smoothstep(cam.cityLOD.z,cam.cityLOD.w,length(obj.origin.xyz-cam.eye.xyz));
        placed=mix(placed,obj.origin.xyz,t);
    }
    return placed;
}
float3 lightSpace(float3 p,constant Camera& cam) {
    float3 sun=cam.lighting.direction.xyz;
    float3 axis=abs(sun.y)>.999 ? float3(0,0,1):float3(0,1,0);
    float3 r=normalize(cross(axis,sun)),u=cross(sun,r);
    float3 q=(p-cam.shadow.xyz)/cam.shadow.w;
    return float3(dot(q,r),dot(q,u),.5-.125*dot(q,sun));
}
// Taper both geometry and its shadow toward the narrower cross-section.
// Keep the same crossfall on the shorter edge of the trapezoid.
Instance streetProfile(Instance obj,float z) {
    if(obj.size.w==42. || obj.size.w==43.) {
        float2 taper=float2((uint2(obj.skew.xy)>>17u)&15u)*.25;
        float width=obj.size.x-2.*mix(taper.x,taper.y,z+.5);
        obj.skew.w*=width/obj.size.x;
        obj.size.x=width;
    }
    return obj;
}
vertex float4 sunVS(uint id [[vertex_id]],uint inst [[instance_id]],device const Vertex* verts [[buffer(0)]],
                    device const Instance* items [[buffer(1)]],constant Camera& cam [[buffer(2)]]) {
    // The roundabout is cut from a square in the fragment pass. Only
    // its physical island and monument should cast shadows.
    // Inset lamps use camera-facing quads with no physical shadow.
    if(items[inst].size.w==64. || items[inst].size.w==67.) return float4(0,0,2,1);
    float3 point=verts[id].point;
    return float4(lightSpace(cityPlace(point,streetProfile(items[inst],point.z),cam),cam),1);
}
float airfieldDusk(constant Lighting& light) {
    return 1.-smoothstep(.13,.535,light.ambient.y);
}
vertex Varying worldVS(uint id [[vertex_id]],uint inst [[instance_id]],device const Vertex* verts [[buffer(0)]],
                       device const Instance* items [[buffer(1)]],constant Camera& cam [[buffer(2)]]) {
    Vertex v=verts[id];
    Instance obj=streetProfile(items[inst],v.point.z);
    Varying o;
    o.source=float4(0.);
    o.size=obj.size.xyz;
    o.local=float3(v.point)*o.size;
    o.p=cityPlace(v.point,obj,cam);
    float3 n=float3(v.normal)/max(o.size,float3(.0001));
    if(obj.size.w==63.) n.xy=turn(n.xy,rotorAngle(obj,cam));
    if(obj.size.w==69.) n.xy=turn(n.xy,obj.skew.z);
    else {
        if(obj.size.w!=70.) n.x-=n.y*obj.skew.w/max(.001,o.size.x);
        n.z-=n.y*obj.skew.z/max(.001,o.size.z);
    }
    n.xz=turn(n.xz,obj.origin.w);
    o.n=obj.size.w==39. ? float3(0,1,0):normalize(n);
    uint slot=uint(abs(v.slot)),kind=uint(obj.size.w);
    // Only front gardens have a sidewalk at local -Z and a wall at +Z.
    if(kind==4 && (obj.tint.w==-1. || obj.tint.w==-7. || obj.tint.w==-8.)) o.source.w=obj.tint.w;
    if(kind==6 && (obj.tint.w==-4. || obj.tint.w==-5.)) {
        // Stable finish per walk, even for two houses facing the same way.
        o.source.w=obj.tint.w;
        o.local.y=fract(dot(obj.origin.xz,float2(.1349,.0783)));
    }
    if(kind==52 && obj.tint.w==-3.) {
        // A shared course grid survives unequal setbacks and a slight
        // offset between the two surveyed sidewalk edges.
        o.local.xz=turn(o.p.xz,-obj.origin.w);
        o.source.w=-3.;
    }
    if(kind==52 && obj.tint.w==-2.) {
        // One bond across all slope panels. Anchor it to the tile in
        // the lot's axes so each clipped piece picks up the same course.
        o.local.xz=turn(o.p.xz,-obj.origin.w);
        o.source.w=-2.;
    }
    if(kind>=80 && kind<=88) {
        // Use the same metre grid across clipped pieces and overlapping
        // pads. The tile origin stays fixed when the flight origin moves.
        float2 grid=turn(o.p.xz,-obj.tint.w);
        o.local.y=grid.x;
        o.size.y=grid.y;
        o.source.w=fract(dot(obj.origin.xz,float2(.0173,.0299)));
    }
    uint facade=slot==0 && abs(v.normal.y)<.01 ? facadeCode(obj):0u;
    // Horizontal strips only need XZ in the fragment shader.
    if(kind==42 || kind==43) {
        // Avoid interpolating 24-bit pavement codes. Keep only the two
        // short setbacks per end on the interpolators and send the
        // upper flags (including lights and crosswalks) as a flat word.
        uint2 code=uint2(obj.skew.xy);
        o.local.y=float(code.x&65535u);
        o.size.y=float(code.y&65535u);
        o.source.w=float((code.x>>16u)|((code.y>>16u)<<8u));
    } else if(kind==30 || kind==31) {
        o.local.y=obj.skew.x;
        o.size.y=obj.skew.y;
    }
    // Swift encodes blocked local +x/-x party walls in negative tint.w.
    // Leave legacy material seeds, roofs and exposed street faces alone.
    if(obj.tint.w<0. && abs(v.normal.x)>.9 && (kind==1||kind==2||kind==19||facade!=0u)) {
        uint side=v.normal.x>0. ? 1u:2u;
        if((uint(-obj.tint.w)&side)!=0) kind=6;
    }
    o.facade=kind==6 ? 0u:facade;
    // Only upward faces of marked blocks carry SteppedRoof's palette.
    // Keep the positive hip-wall RGB and the two slope components intact.
    if(slot==0 && v.normal.y>.9 && kind!=41 && obj.skew.y<0. && facadeCode(obj)!=0u)
        o.facade=0x80000000u | uint(-obj.skew.y);
    // Carry signed water depth explicitly. Distant water and bank
    // fragments can otherwise round to the same depth-buffer value.
    if(kind==54) {
        o.local.x=v.normal.x;
        o.local.yz=float2(v.normal.z==1. ? 1.:0.,v.normal.z==2. ? 1.:0.);
        o.n=float3(0,1,0);
    }
    if(kind==27) {
        o.color=float3((slot>>16)&255,(slot>>8)&255,slot&255)/255.;
        o.size.y=0;
        o.size.z=v.slot<0. ? 1.:0.;
        if(cam.turfBounds.x>0.) {
            // Use unfurled tile coordinates, just like the inset grass
            // and runway verges. Keep the shoreline flags in local.xy.
            float2 axis=cam.turfFrame.zw;
            o.local.z=dot(o.p.xz,axis);
            o.size.z=dot(o.p.xz,float2(-axis.y,axis.x));
        }
        if(abs(cam.pattern.w)>.5) {
            o.color=float3((slot>>18)&63,(slot>>13)&31,(slot>>8)&31)/float3(63,31,31);
            if(cam.right.w>.5) {
                o.color=float3((slot>>19)&7,(slot>>11)&15,(slot>>8)&7)/float3(7,15,7);
                o.size.x=float((slot>>15)&15)/15.;
                o.local.xy=float2((slot>>22)==1u?1.:0.,(slot>>22)==2u?1.:0.);
            }
            o.size.y=float(slot&255)/255.;
        }
        o.kind=27;
    } else {
        o.color=slot==0?obj.tint.xyz:paint[min(19u,slot)];
        o.kind=slot==0?kind:(slot>=16 && slot<=18?slot+7:0);
        // The single-mesh hip keeps its roof paint in tint. All wall
        // vertices terminate at the eaves, 74 percent of the overall rise.
        if(obj.size.w==41. && facade!=0u) {
            uint rgb=uint(obj.skew.y);
            o.color=float3((rgb>>16)&255,(rgb>>8)&255,rgb&255)/255.;
            o.size.y*=.74;
        }
    }
    if(kind==67) {
        // Share one lamp between reciprocal approaches. Its optical axis
        // faces the landing aircraft. Looking back shows the opposite lens.
        o.p=obj.origin.xyz;
        float3 eye=cam.eye.xyz-o.p;
        float along=dot(eye.xz,turn(float2(1,0),obj.origin.w));
        if(obj.size.y>=4.) {
            // Four PAPI sectors centred on a three-degree glide path,
            // from the light nearest the runway to the outermost light.
            float angle=(3.5-(obj.size.y-4.)/3.)*(M_PI_F/180.f);
            float slope=eye.y/max(length(eye.xz),.01);
            o.color=mix(float3(1.,.055,.015),o.color,
                        smoothstep(tan(angle)-.0004,tan(angle)+.0004,slope));
            if(along>0.) o.color*=.25;
        } else if(along>0.) {
            if(obj.size.y==2.) o.color=float3(1.,.08,.025);
            if(obj.size.y==3.) o.color=float3(1.,.72,.04);
        }
        o.local.xz=float2(v.point.xz)*2.;
    }
    // The colour slot is per triangle. A lens can glow without lighting
    // its housing, and an unlit signal remains a dark piece of glass.
    if(kind==75 && slot==28u) {
        o.color=float3(.78,.75,.62);
        o.source.rgb=float3(1.,.796,.497)*cam.lighting.emit.y;
    } else if(kind==75 && slot>=20u) {
        float clock=cam.eye.w+obj.tint.w;
        float phase=clock-60.*floor(clock/60.);
        bool walk=phase>=30. && phase<44.;
        uint active=phase<24. ? 22u:phase<27. ? 21u:20u;
        float3 lens=slot==20u ? float3(1.,.039,.011):slot==21u ? float3(1.,.57,.014):
                    slot==22u ? float3(.022,1.,.42):slot==26u ? float3(.83,1.,.91):float3(1.,.28,.028);
        bool on=slot==active || slot==(walk ? 26u:27u);
        o.color=lens*.085+.014;
        if(on) o.source.rgb=lens*cam.lighting.emit.w;
    } else if(kind==76 && slot>=23u && slot<=25u) {
        bool brake=obj.tint.w>.5;
        bool head=slot==23u;
        o.color=head ? float3(.75,.78,.78):float3(.44,.024,.016);
        float running=cam.lighting.emit.z;
        o.source.rgb=head ? float3(1.,.96,.82)*running:
            float3(1.,.021,.008)*(brake ? cam.lighting.accent.w : slot==24u ? .48*running:0.);
    } else if(kind==77 || (slot==9u && kind==0u && obj.size.y>4.5 && obj.size.z<=2.25)) {
        if(slot==0u || slot==9u) o.source.rgb=float3(1.,.796,.497)*cam.lighting.emit.y;
    } else if(kind==70) {
        // Walkers only appear under the signal mast's downlight. Carry a
        // small pavement bounce onto the sides and shade downward faces.
        float bounce=.45+.34*o.n.y;
        o.source.rgb=o.color*float3(1.,.86,.67)*bounce*cam.lighting.emit.y;
    } else if(kind==71) {
        o.source.rgb=obj.tint.rgb*cam.lighting.accent.y;
    } else if(kind==72 && abs(v.normal.z)>.9) {
        o.source.rgb=float3(.94,.968,1.)*cam.lighting.accent.x;
    } else if(kind==73 || kind==74) {
        // Moving legacy tracks use the kit's head, tail and cabin slots.
        if(slot==9u || (kind==73 && slot==8u)) o.source.rgb=o.color*cam.lighting.emit.z;
        if(slot==3u || (slot>=16u && slot<=18u))
            o.source.rgb=float3(.44,.34,.223)*cam.lighting.emit.z;
    } else if(o.facade!=0u || kind==1 || kind==2 || kind==12 || kind==14 || kind==19 || kind==40 || kind==41) {
        o.source.w=fract(dot(obj.origin.xz,float2(.0345,.0218))+dot(v.normal.xz,float2(.304,.117)))*83.;
    }
    float3 rel=o.p-cam.eye.xyz;
    float z=dot(cam.forward.xyz,rel),nearPlane=clamp(cam.eye.y*.016,.55,5.);
    // At whole-airport distances the old near plane quantizes the
    // reclaimed ground, concrete and paint to the same depth. Only the
    // model viewer has a clear foreground above the tallest exhibits.
    if(cam.up.w>0.) nearPlane=max(nearPlane,clamp((cam.eye.y-500.)*.1,0.,1500.));
    o.clip=float4(dot(cam.right.xyz,rel),dot(cam.up.xyz,rel),(z-nearPlane)*26000./(26000.-nearPlane),z);
    // Keep millimetre-thin decals ordered after depth quantisation at
    // oblique angles, without moving the ground towards the wheels.
    if(kind==85 || kind==86) o.clip.z-=min(1400.,max(0.,z))*(kind==85 ? 5.e-7:2.5e-7);
    if(kind==67) {
        // Keep a tiny lens visible at an oblique angle. Its apparent
        // size bottoms out at roughly two pixels in a 1080p exhibit.
        // Dusk adds a broader corona near the ground, tapering back to
        // pinpoints as the viewer pulls out to the entire airport.
        float2 scale=float2(length(cam.right.xyz),length(cam.up.xyz));
        float dusk=airfieldDusk(cam.lighting);
        float dark=dusk*(1.-smoothstep(1300.,4700.,z));
        float angular=mix(.0035,.0057,dusk)+.0073*dark;
        float diameter=max(obj.size.x*(1.6+2.7*dark),z*angular/scale.y);
        o.clip.xy+=float2(v.point.xz)*scale*diameter;
    }
    return o;
}
float random2(float2 st) {
    float3 a=fract(st.xyx*float3(.1031,.11369,.13787));
    a+=dot(a,a.yzx+19.19);
    return fract((a.x+a.y)*a.z);
}
float noise2(float2 p) {
    float2 v=floor(p),q=fract(p);
    q=q*q*(3.-2.*q);
    return mix(mix(random2(v),random2(v+float2(1,0)),q.x),
               mix(random2(v+float2(0,1)),random2(v+1.),q.x),q.y);
}
float3 skyColor(float3 ray,constant Lighting& light) {
    float3 sun=light.direction.xyz;
    float h=max(0.,ray.y);
    float3 sky=mix(light.horizon.rgb,light.zenith.rgb,1.-exp(-3.8*h));
    float v=max(0.,dot(ray,sun));
    return sky+light.direct.rgb*float3(1.16,1.031,.772)*(.21*pow(v,9.)+.35*pow(v,121.)+pow(v,1800.));
}
struct Screen { float4 p [[position]]; float2 uv; };
vertex Screen skyVS(uint i [[vertex_id]]) {
    float2 v=float2((i<<1)&2,i&2)*2.-1.;
    return {float4(v,1,1),v};
}
fragment float4 skyFS(Screen in [[stage_in]],constant Camera& cam [[buffer(2)]]) {
    float3 r=cam.right.xyz,u=cam.up.xyz;
    float3 ray=normalize(cam.forward.xyz+in.uv.x*r/dot(r,r)+in.uv.y*u/dot(u,u));
    if(cam.lighting.accent.z==0.) return float4(0.);
    if(cam.up.w>0.) return float4(cam.lighting.horizon.rgb*float3(1.067,1.034,.979),1.);
    float2 q=ray.xz*2./max(.04,ray.y);
    float cloud=smoothstep(.56,.81,noise2(q)*.64+noise2(q*3.)*.25+noise2(q*9.)*.11);
    return float4(mix(skyColor(ray,cam.lighting),cam.lighting.horizon.rgb*float3(1.16,1.07,.96),cloud*.76*smoothstep(.04,.22,ray.y)),1.);
}
// Atlas texels store coverage and material separately. Filter premultiplied
// colour to avoid bleeding opaque paint into roadsides and open courtyards.
constant float3 farRoofs[] = {
    float3(.43,.26,.21), float3(.58,.36,.26), float3(.29,.425,.36),
    float3(.295,.36,.42), float3(.38,.346,.31), float3(.528,.505,.46)
};
float4 cityInk(uchar texel) {
    uint index=uint(texel)&15u;
    float amount=float(texel>>4)/15.;
    float3 color;
    if(index<2u) color=index==0u ? float3(.314,.33,.34) : float3(.37,.38,.38);
    else if(index<4u) color=index==2u ? float3(.148,.224,.121) : float3(.219,.282,.15);
    else if(index<10u) color=float3(.369,.359,.344)+float(index-4u)*.052;
    else color=farRoofs[index-10u];
    return float4(color*amount,amount);
}
float2 cityLights(uchar texel) {
    uint index=uint(texel)&15u;
    float amount=float(texel>>4)/15.;
    // Atlas material 0/1 is pavement, 2/3 is tree cover, 4+ is built.
    return amount*float2(index<2u ? 1.:0.,index>=4u ? 1.:0.);
}
float4 citySample(float2 point,constant Camera& cam,device const uchar* data,thread float2& lights) {
    lights=0.;
    float2 pixel=point*(3072./32768.)+1535.5-cam.atlas.xy;
    if(any(pixel<-.5) || any(pixel>cam.atlas.zw-.5)) return float4(0);
    float2 coord=clamp(pixel,float2(0),cam.atlas.zw-1.);
    uint2 a=uint2(coord),b=min(a+1,uint2(cam.atlas.zw)-1);
    float2 f=fract(coord);
    uint width=uint(cam.atlas.z);
    uint top=a.y*width,bottom=b.y*width;
    lights=mix(mix(cityLights(data[top+a.x]),cityLights(data[top+b.x]),f.x),
               mix(cityLights(data[bottom+a.x]),cityLights(data[bottom+b.x]),f.x),f.y);
    return mix(mix(cityInk(data[top+a.x]),cityInk(data[top+b.x]),f.x),
               mix(cityInk(data[bottom+a.x]),cityInk(data[bottom+b.x]),f.x),f.y);
}
float4 citySample(float2 point,constant Camera& cam,device const uchar* data) {
    float2 unused;
    return citySample(point,cam,data,unused);
}
// Dimensions below are metres in the local frame of an accepted park.
float boxLine(float2 p,float2 halfSize) {
    float2 d=abs(p)-halfSize;
    return abs(max(d.x,d.y));
}
float3 hardscape(float2 p,float3 base,float meters) {
    float2 st=p/float2(1.52,.76);
    st.x+=floor(st.y)*.5;
    float2 seam=abs(fract(st)-.5);
    float tile=random2(floor(st))-.5;
    float joint=smoothstep(.46,.5,max(seam.x,seam.y));
    return base+(tile*.103-.085*joint)*(1.-smoothstep(.16,1.48,meters));
}
float3 courtStone(float2 p,float3 base,float2 pixel,float meters) {
    // Larger patches of weathering remain after the stones fall below
    // pixel size. The surrounding pavement shares the broader grain.
    if(meters>=2.) return base;
    base+=(noise2(p*.53)-.5)*.053*(1.-smoothstep(.56,2.,meters));
    if(meters>=.4) return base;
    float2 pitch=float2(.60,.30);
    float2 cell=p/pitch;
    cell.x+=fract(.5*floor(cell.y));
    float2 stone=floor(cell);
    float shade=random2(stone)-.5;
    float warmth=random2(stone+19.)-.5;
    // Integrate a 12 mm recessed joint over the pixel footprint on
    // each axis before fading the running bond at grazing angles.
    float2 edge=(.5-abs(fract(cell)-.5))*pitch;
    pixel=max(pixel,float2(.002));
    float2 grout=saturate(.5+(.006-edge)/pixel)-saturate(.5-(.006+edge)/pixel);
    float joint=1.-(1.-grout.x)*(1.-grout.y);
    float3 variation=.076*shade+float3(.030,.006,-.028)*warmth;
    return base+(variation-.142*joint)*(1.-smoothstep(.105,.40,meters));
}
float3 publicGround(uint k,float3 tint,float2 p,float2 size,float grain,float coarse) {
    float2 a=abs(p), e=size*.5-a;
    float edge=min(e.x,e.y);
    float aa=clamp(.52*length(fwidth(p)),.035,1.8);
    float mark=100.;
    float3 ground=tint;
    if(k==44 || k==45) {
        float walk=min(abs(edge-3.),min(a.x,a.y));
        float3 stone=hardscape(p,float3(.76,.68,.537),aa);
        if(k==45) {
            ground=hardscape(p,tint,aa);
            float band=min(abs(length(p)-min(size.y*.28,11.)),abs(edge-5.));
            ground*=.86+.14*smoothstep(.36,.52,band);
            stone*=.74;
        } else {
            ground+=.023*sin(p.x*.94)+.11*grain;
        }
        return mix(ground,stone,1.-smoothstep(1.06-aa,1.06+aa,walk))+.078*grain;
    }
    if(k==50) {
        // Each quarter has whole, individually tended plots. Split each
        // plot into parallel beds, leaving dirt paths between neighbours.
        float2 key=floor(tint.rg*255.+.5);
        float2 count=max(float2(1.),floor(size/float2(7.4,5.6)+.5));
        float2 span=size/count;
        float2 q=(p+size*.5)/span;
        float2 lot=floor(q)+key;
        float2 d=(fract(q)-.5)*span;
        float2 clear=span*.5-abs(d);
        float inner=min(clear.x,clear.y);
        float path=smoothstep(.38-aa,.38+aa,inner);
        float owner=random2(lot);
        float along=owner>.64 ? d.x:d.y;
        float breadth=owner>.64 ? span.x:span.y;
        float pitch=breadth/max(2.,floor(breadth/1.35+.5));
        float row=(along+.5*breadth)/pitch;
        float seed=random2(lot+float2(21.,floor(row)));
        float crop=mix(owner,seed,.42);
        float3 leaf=mix(float3(.15,.29,.117),float3(.63,.667,.25),crop);
        if(seed<.12) leaf=float3(.456,.245,.19);
        float planted=step(.115,owner)*step(.085,seed);
        float width=(.5-abs(fract(row)-.5))*pitch;
        float ridge=smoothstep(.145-aa,.145+aa,width);
        float3 plot=mix(tint,leaf,planted*ridge);
        float3 average=mix(tint,float3(.32,.443,.167),.59);
        plot=mix(plot,average,smoothstep(.11,.56,aa));
        float3 soil=mix(float3(.652,.543,.389),plot,path);
        return mix(soil,average,smoothstep(.46,1.72,aa))+.105*grain+.04*coarse;
    }
    if(k==46 || k==47) {
        float2 pitch=k==47 ? float2(52.5,34.):size*.5;
        float2 q=a/pitch;
        float stripe=sin(p.x*.76);
        ground+=.038*smoothstep(-.2,.2,stripe);
        if(k==47) {
            float r=length(float2(max(a.x-39.,0.),a.y));
            if(r>35.5) {
                float3 track=float3(.664,.294,.197)+.034*grain;
                float lane=abs(fract((r-35.5)/1.21)-.5);
                track+=.45*smoothstep(.43,.49,lane)*(1.-smoothstep(.2,1.,aa));
                return mix(track,float3(.38,.44,.23),smoothstep(42.4,42.7,r));
            }
        }
        if(max(q.x,q.y)<1.008) {
            float2 metres=q*float2(52.5,34.);
            mark=min(abs(length(metres)-9.15),metres.x);
            mark=min(mark,boxLine(metres-float2(52.5,0.),float2(16.5,20.16)));
            mark=min(mark,boxLine(metres-float2(52.5,0.),float2(5.5,9.16)));
            if(metres.x<36.) mark=min(mark,abs(length(metres-float2(41.5,0.))-9.15));
            mark=min(mark,abs(length(metres-float2(41.5,0.))-.19));
        }
        mark=min(mark,boxLine(p,pitch-.16));
    } else if(k==61) {
        // Distance from the plate, with foul lines at +/- 45 degrees.
        // Match the fence, warning track and dugouts on the CPU model.
        float s=size.x;
        float2 q=float2(a.x,p.y+.38*s);
        float r=length(q), foul=(q.y-q.x)*.707107;
        float2 bag=float2(.183,.183)*s;
        float diamond=abs(q.y-bag.y)+q.x;
        float mound=length(q-float2(0.,.176*s));
        float dirt=min(r-.048*s,max(r-.426*s,-foul-.026*s));
        dirt=max(dirt,.143*s-diamond);
        dirt=min(dirt,min(mound-.034*s,abs(r-.634*s)-.016*s));
        if(foul<0. && r>.53*s) dirt=1.;
        ground+=.037*cos(diamond*.79);
        ground=mix(ground,float3(.715,.438,.268),1.-smoothstep(-aa,aa,dirt));
        if(r<.65*s) mark=abs(foul);
        float bases=min(length(q-bag),min(r,length(q-float2(0.,.366*s))));
        if(bases<.007*s || mound<.004*s) ground=float3(.975,.933,.795);
    } else if(k==48) {
        if(a.x>11.89 || a.y>5.49) ground=float3(.18,.395,.306);
        mark=min(boxLine(p,float2(11.89,5.49)),boxLine(p,float2(11.89,4.115)));
        mark=min(mark,boxLine(p,float2(6.4,4.115)));
        if(a.x<6.4) mark=min(mark,a.y);
    } else if(k==49) {
        float2 q=float2(14.-a.x,a.y);
        float arc=length(q-float2(1.58,0.));
        if(q.x<5.8 && q.y<2.45 && q.x>0.) ground=float3(.18,.355,.457);
        mark=min(boxLine(p,float2(14.,7.5)),min(a.x,abs(length(p)-1.8)));
        mark=min(mark,boxLine(q,float2(5.8,2.45)));
        if(q.x>0.) mark=min(mark,min(abs(arc-6.75),abs(length(q-float2(5.8,0.))-1.8)));
    }
    float ink=(1.-smoothstep(max(.0,.097-aa),.116+aa,mark))*min(1.,.18/aa);
    return mix(ground+.073*grain+.035*coarse,float3(.976,.961,.84),ink);
}
// Wall detail is measured in metres. Integrate both edges of narrow
// strips so a muntin or mortar joint can cover a fraction of one pixel.
float fillEdge(float d,float px) { return saturate(.5-d/px); }
float strip(float d,float radius,float px) {
    return fillEdge(d-radius,px)-fillEdge(d+radius,px);
}
float rectFill(float2 p,float2 extent,float px) {
    float2 d=abs(p)-extent;
    return fillEdge(max(d.x,d.y),px);
}
float3 cladding(uint finish,float3 base,float2 p,float storey,float px) {
    if(finish==5u) return base*.82; // Curtain wall spandrels
    if(finish==1u) {
        float plaster=noise2(p*1.7)-.5;
        return base*(1.+.062*plaster*(1.-smoothstep(.14,.59,px)));
    }
    if(finish==2u) {
        float lap=fract(p.y/.18);
        float edge=strip((lap-.5)*.18,.012,px);
        float shade=.11*(.5-fract(lap+.5))-.18*edge;
        return base*(1.+shade*(1.-smoothstep(.04,.18,px)));
    }
    // Brick and ashlar use running bond. Panels line up with floor slabs.
    bool brick=finish==0u, panels=finish==4u;
    float2 unit=brick ? float2(.266,.092):panels ? float2(1.2,storey):float2(.89,.38);
    float fade=1.-smoothstep(.29,1.,px/min(unit.x,unit.y));
    if(fade<=0.) return base;
    float2 q=p/unit;
    if(!panels) q.x+=floor(q.y)*.5;
    float2 edge=(.5-abs(fract(q)-.5))*unit;
    float joint=strip(min(edge.x,edge.y),brick ? .008:.013,px);
    float grain=(random2(floor(q))-.5)*(panels ? .066:.156);
    float3 mortar=brick ? float3(.78,.72,.63):base*.41;
    return mix(base,mix(base*(1.+grain),mortar,joint*.64),fade);
}
float3 entryDoor(float3 wall,float3 frame,float3 glass,float2 p,float width,float px,bool glazed) {
    float2 q=p-float2(0.,1.125);
    float2 opening=float2(width,1.125);
    float3 paint=glazed ? glass*.74:mix(frame,float3(.134,.227,.221),.86);
    float2 leaf=glazed ? float2(abs(q.x)-width*.5,q.y):q;
    float w=glazed ? width*.5:width;
    float panel=rectFill(leaf-float2(0.,.33),float2(w-.109,.61),px);
    paint=mix(paint,glass,panel);
    float rail=glazed ? strip(q.x,.038,px):strip(q.y+.28,.038,px);
    paint=mix(paint,frame,rail);
    float handle=rectFill(float2(glazed ? abs(q.x):width-q.x,q.y+.1)-float2(.12,0.),float2(.029,.14),px);
    paint=mix(paint,float3(.91,.744,.46),handle);
    wall=mix(wall,frame,rectFill(q,opening+.125,px));
    return mix(wall,paint,rectFill(q,opening,px));
}
// The indices match the CPU style enums. Each bay ends on an entire
// storey, even for fractional building heights and setback volumes.
// Window occupancy is locked to each floor and bay, never to the camera
// or frame number. Blend toward mean radiance before individual panes alias.
float3 roomLight(float2 cell,float seed,bool commercial) {
    float floorUse=random2(float2(cell.y,seed));
    float random=random2(cell+float2(seed,51.));
    float threshold=commercial ? .29+.59*floorUse:.38+.24*floorUse;
    float3 tint=mix(float3(1.,.589,.285),float3(.843,.935,1.),
                    random2(cell+seed+7.)*(commercial ? .94:.46));
    return tint*step(threshold,random)*(.52+.35*random);
}
float3 buildingWall(uint code,float3 base,float2 wall,float2 span,bool front,float sky,
                    float seed,constant Lighting& light,thread float3& emission) {
    uint finish=code&7u, window=(code>>3)&7u, balcony=(code>>6)&3u;
    uint entry=(code>>8)&7u, accent=(code>>11)&3u;
    bool curtain=finish==5u, dark=(code&(1u<<15))!=0;
    float2 bay=span/max(float2(1.),round(span/float2(3.2,3.25)));
    float2 p=wall+float2(span.x*.5,0.);
    float2 footprint=fwidth(p);
    float px=max(.004,max(footprint.x,footprint.y));
    // Windowless machine rooms and service bays retain the cladding.
    if((code&(1u<<17))!=0) return cladding(finish,base,p,bay.y,px);
    float lod=max(footprint.x/bay.x,footprint.y/bay.y);
    // Sash, paired, ribbon, grid, tall arch and punched openings. All
    // share a head datum with the awnings and railings in the model.
    float2 ratio=window==0u ? float2(.406,.52):window==1u ? float2(.63,.51):
                 window==2u ? float2(.951,.389):window==3u ? float2(.782,.614):
                 window==4u ? float2(.411,.65):float2(.36,.356);
    if(curtain) ratio=mix(ratio,float2(.97,.783),.72);
    float3 glass=mix(float3(.119,.185,.239),float3(.442,.632,.738),sky);
    if(curtain) glass=mix(glass,base,.56);
    // At subpixel scale keep the integrated glass area. Do not sample a
    // moving sequence of individual rooms from the aircraft.
    float3 distant=mix(curtain ? base*.82:base,glass,ratio.x*ratio.y);
    float3 mean=float3(.298,.225,.142)*ratio.x*ratio.y*light.emit.x;
    if(lod>=.93) { emission=mean; return distant; }
    float2 cell=floor(p/bay);
    float2 local=p-(cell+float2(.5,0.))*bay;
    bool shop=front && cell.y==0. && entry==3u;
    bool door=front && cell.y==0. && (code&(1u<<14))!=0;
    bool rail=front && cell.y>0. && balcony!=0u;
    if(shop) ratio=float2(.887,.73);
    else if(accent==1u) ratio.x=min(ratio.x,.621);
    if(rail) {
        if((code&(1u<<16))!=0) ratio.y=.713;
        else {
            // The sparse frontage uses one stack of decks with up to
            // three stops. Lower the sill only at the matching door bay.
            float bays=round(span.x/bay.x);
            float group=balcony==3u ? min(3.,bays):1.;
            float stack=floor((bays-group)*.5);
            float stride=max(1.,ceil((round(span.y/bay.y)-1.)/3.));
            if(cell.x==stack && fmod(cell.y,stride)==0.) {
                ratio=float2(.54,.746);
                window=1u;
            }
        }
    }
    float2 extent=.5*bay*ratio;
    float head=bay.y*.8;
    float2 q=local-float2(0.,head-extent.y);
    float width=entry>=2u ? .97:.56;
    // Reserve the centre for the entrance. Split an even frontage into
    // two narrower lights flanking the door instead of slicing a window.
    float bayX=wall.x-local.x;
    if(door && abs(bayX)<bay.x) {
        float inset=max(0.,width+.19+extent.x-abs(bayX))*.5;
        extent.x-=inset;
        q.x-=sign(bayX)*inset;
        if(abs(bayX)<.1) extent.x=0.;
    }
    float3 c=cladding(finish,base,p,bay.y,px);
    float3 frame=dark ? float3(.208,.282,.325):float3(.953,.906,.812);
    float3 accentPaint=dark ? float3(.172,.299,.302):float3(.514,.224,.145);
    if(extent.x>.16) {
        bool arch=window==4u && !shop && !curtain;
        float d=max(abs(q.x)-extent.x,abs(q.y)-extent.y);
        if(arch) d=max(d,length(float2(q.x,max(0.,q.y-extent.y+extent.x)))-extent.x);
        float room=random2(cell+floor(span*.73));
        float3 pane=glass*(.72+.51*room)*(.75+.25*smoothstep(.0,.17,-d));
        float trim=accent==2u ? .126:curtain ? .032:.067;
        if(accent==1u && !shop) {
            float w=clamp((.46*bay.x-extent.x-trim)*.5,0.,.183);
            float shutter=rectFill(float2(abs(q.x)-extent.x-trim-w,q.y),float2(w,extent.y),px);
            c=mix(c,accentPaint,shutter);
        }
        c=mix(c,frame,fillEdge(d-trim,px));
        c=mix(c,float3(.104,.118,.121),fillEdge(d,px));
        float mullion=0.;
        if(window==0u || window==3u) mullion=strip(q.y,.03,px);
        if(window==1u || window==3u || window==4u || shop)
            mullion=max(mullion,strip(q.x,window==1u ? .072:.032,px));
        if(window==3u || window==2u) mullion=max(mullion,strip(abs(q.x)-extent.x*.53,.022,px));
        if(shop || arch) mullion=max(mullion,strip(q.y-extent.y*.48,.03,px));
        pane=mix(pane,frame,mullion*.85);
        c=mix(c,pane,fillEdge(d+.038,px));
        if(light.emit.x>0.) {
            float3 glow=shop ? float3(.84,.64,.394):roomLight(cell,seed,curtain);
            float blind=step(.73,room)*smoothstep(.12,.2,q.y/extent.y);
            float vertical=.87+.12*q.y/extent.y;
            emission=glow*fillEdge(d+.038,px)*(1.-mullion*.93)*light.emit.x
                     *clamp(vertical-.42*blind,.38,1.);
        }
        if(accent==2u && !arch) {
            float lintel=rectFill(q-float2(0.,extent.y+.123),float2(extent.x+.21,.061),px);
            c=mix(c,frame*.83,lintel);
        }
        if(accent==3u) {
            float shade=rectFill(local-float2(0.,head-.111),float2(.425*bay.x,.157),px);
            c=mix(c,accentPaint,shade);
            emission*=1.-shade;
        }
    }
    if(door) {
        c=entryDoor(c,frame,glass,wall,width,px,entry>=2u);
        float2 lightDelta=wall-float2(0.,2.43);
        float fixture=rectFill(lightDelta,float2(.295,.071),px);
        float falloff=exp(-dot(lightDelta,lightDelta)*.72);
        emission+=float3(1.,.701,.376)*(fixture+.24*falloff)*light.accent.x;
    }
    if(rail && (code&(1u<<16))!=0) {
        float edge=balcony==1u ? extent.x+.132:bay.x*(balcony==2u ? .432:.5);
        float cover=rectFill(local-float2(0.,.58),float2(edge,.493),px);
        float bars=strip((fract(p.x/.145)-.5)*.145,.016,px);
        float cap=strip(local.y-1.064,.038,px);
        float occlusion=max(cover*(.11+.89*bars),cap*fillEdge(abs(local.x)-edge,px));
        c=mix(c,float3(.15,.178,.19),occlusion);
        emission*=1.-occlusion;
        if(balcony!=1u) c=mix(c,frame,rectFill(local-float2(0.,.094),float2(edge,.094),px));
    }
    emission=mix(emission,mean,smoothstep(.22,.93,lod));
    return mix(c,distant,smoothstep(.22,.93,lod));
}
// AirportGround materials. The repeat tile packs aggregate, mineral
// mottling, cut grass and hairline fractures into a single mip chain.
constexpr sampler apronSample(coord::normalized,address::repeat,filter::linear,mip_filter::linear,max_anisotropy(4));

float3 airportGrass(float2 q,texture2d<float> tex,float mowing,float verge) {
    float across=max(fwidth(q.y),.001);
    float cloud=tex.sample(apronSample,q/156.).g-.5;
    float mottling=tex.sample(apronSample,q/29.+.25).g-.5;
    float3 fine=tex.sample(apronSample,q/2.8).rgb-.5;
    float clump=tex.sample(apronSample,turn(q,.64)/8.3).g-.5;
    // The mower tracks disappear first. Dry patches and individual
    // blades continue across the boundary into the surrounding fields.
    float vrow=q.y+.21*cloud;
    float stripe=clamp(3.*sin(vrow*.716),-1.,1.)*(1.-smoothstep(.7,3.8,across));
    float trail=abs(fract(vrow/4.39+.5)-.5)*4.39;
    float rut=(1.-smoothstep(.04,.17+across,abs(trail-1.28)))*(1.-smoothstep(.08,.5,across));
    float dry=.39-1.06*cloud+.72*mottling+.41*clump+.35*fine.b;
    dry+=.32*(1.-smoothstep(-1.,6.,verge+mottling*4.));
    float3 lush=mix(float3(.172,.269,.106),float3(.40,.495,.214),saturate(.64+cloud+.67*clump));
    float3 color=mix(lush,float3(.665,.592,.329),smoothstep(.36,1.09,dry));
    color*=1.+mowing*(.066*stripe-.085*rut)+.20*mottling+.15*fine.g+.61*fine.b+.18*fine.r;
    return color;
}

float3 turfColor(float2 q,texture2d<float> tex,float dist,float mowing,float verge,float3 distant) {
    if(dist>=3300.) return distant;
    return mix(airportGrass(q,tex,mowing,verge),distant,smoothstep(1200.,3300.,dist));
}

float3 airfieldGround(Varying v,texture2d<float> tex,float dist) {
    uint k=v.kind;
    float2 q=float2(v.local.y,v.size.y), local=v.local.xz;
    float2 pixel=max(fwidth(q),.001);
    float px=max(pixel.x,pixel.y);
    float nearDetail=1.-smoothstep(.10,.75,px);
    float3 base=v.color;
    float4 broad=tex.sample(apronSample,q/156.);
    float4 mid=tex.sample(apronSample,q/29.+.25);
    float cloud=broad.g-.5, mottling=mid.g-.5;
    float4 fine=tex.sample(apronSample,q/2.8);
    float speckle=fine.r-.5;
    float3 color;
    float4 grain=tex.sample(apronSample,turn(q,.72)/10.37);
    float powder=grain.g-.5;
    if(k==85) {
        float2 gap=v.size.xz*.5-abs(local);
        float edge=1.-smoothstep(.005,.07+px,min(gap.x,gap.y));
        float chips=.46*(fine.g-.5)+speckle*.44+edge*.15+mottling*.26+.43*powder;
        float loss=smoothstep(.19,.42,chips);
        return base*(1.+nearDetail*(-.048+.074*mottling+.12*powder+.18*speckle-.42*loss));
    }
    bool apron=k==80 || k==86;
    float4 cracks=tex.sample(apronSample,q/14.);
    float broken=cracks.a*smoothstep(-.09,.25,mottling+cloud*.42)
                 +grain.a*smoothstep(.08,.37,-cloud+.63*powder);
    float stain=powder*.046+cloud*.073+mottling*.078+(fine.g-.5)*.073;
    if(apron) {
        // Individually poured panels with a dark recessed seal and a
        // narrow, pale abraded lip. A few panels have been replaced.
        float2 spacing=float2(5.25,5.75);
        float2 grid=q/spacing;
        float2 d=(.5-abs(fract(grid)-.5))*spacing;
        float id=random2(floor(grid));
        float wear=random2(floor(grid)+81.);
        float show=1.-smoothstep(.37,2.1,px);
        float2 edge=max(0.,d-.025*powder-.012*speckle);
        float2 joint=(1.-smoothstep(max(float2(0.),.017-.5*pixel),.02+.65*pixel,edge))*min(1.,.05/pixel);
        float rim=(1.-smoothstep(.01,.105+px,min(edge.x,edge.y)))*min(1.,.2/px);
        float variation=(id-.5)*.058+(wear>.956 ? .079:0.);
        color=float3(.595,.584,.55)+float3(.054,.035,.009)*cloud;
        color+=(base-.59)*.32+show*(variation+.026*rim-.26*max(joint.x,joint.y));
        color+=stain+.166*speckle+.037*(grain.r-.5);
        color-=broken*(.21+.08*wear)*nearDetail;
        if(k==86) {
            // Nose strut, engine stations, main wheels and the tug path
            // are relative to this gate's actual stop and lead-in.
            float t=local.x+v.size.x*.5-5., z=local.y;
            float s=v.size.x>60. ? 1.65:1.;
            float seed=v.source.w;
            float2 r=float2(t,z)/s;
            float2 nose=(r-float2(4.3+.9*seed,.15))/float2(3.3,1.6);
            float2 engine=(float2(r.x,abs(r.y))-float2(12.+2.*seed,6.1+seed))/float2(4.,2.5);
            float2 gear=(float2(r.x,abs(r.y))-float2(20.,3.8))/float2(5.8,1.8);
            float pools=exp2(-dot(nose,nose))+.76*exp2(-dot(engine,engine))+.6*exp2(-dot(gear,gear));
            float leaks=saturate(pools*(1.+1.4*powder+1.2*(fine.g-.5)+mottling));
            float oil=.13*leaks+.22*smoothstep(.49,1.,leaks)+.145*leaks*smoothstep(.63,.79,fine.g);
            float rolling=smoothstep(14.,23.,r.x)*(1.-smoothstep(30.,42.,r.x));
            float tire=abs(abs(r.y+.09*powder)-3.9);
            float tracks=rolling*(1.-smoothstep(.25,1.06+px,tire))*(.075+.078*powder);
            color-=float3(.95,1.,1.01)*oil+tracks;
        }
    } else {
        // Different asphalt lifts, isolated saw-cut repairs and filled
        // meandering cracks. Break up the edges without moving the paint.
        color=base+stain+.23*speckle+.084*(grain.r-.5);
        float2 cell=q/float2(11.,7.);
        float2 block=floor(cell);
        float id=random2(block+74.);
        float2 offset=float2(random2(block),random2(block-14.))-.5;
        float2 cut=abs(fract(cell)-.5-offset*.41)*float2(11.,7.);
        float2 bound=cut-float2(1.4+id*1.4,.61+1.27*abs(offset.y));
        float sdf=max(bound.x,bound.y)+powder*.09+.024*speckle;
        float patch=step(.81,id)*(1.-smoothstep(-.015-px,.015+px,sdf));
        color-=(.065+.043*id)*patch*(1.-smoothstep(.36,1.8,px));
        color-=(.13*broken+.06*patch*(1.-smoothstep(.005,.09+px,abs(sdf))))*nearDetail;
        if(k==82 || k==83) {
            float z=abs(local.y),x=local.x;
            float2 wear=tex.sample(apronSample,float2(x*.014,local.y*.23)).gr;
            float rubber=0.;
            if(k==83) {
                // Both ends accumulate rubber. The long marks from repeated
                // landings break up into individual skids near the aiming bars.
                float station=v.size.x*.5-abs(x);
                float2 skid=tex.sample(apronSample,float2(x*.0027,local.y*.075)).gr;
                float run=station+56.*(skid.x-.5);
                float touch=smoothstep(90.,310.,run)*(1.-smoothstep(410.,1010.,run));
                float track=abs(z-4.7);
                float band=exp2(-track*track*.265);
                float lanes=.62*band+.24*exp2(-.029*z*z)+.17*(1.-smoothstep(6.,12.,z));
                float streak=smoothstep(.38,.72,skid.x+.42*(wear.x-.5));
                rubber=lanes*(.13+touch)*(.39+.64*streak+.7*wear.x+.43*(skid.y-.5));
                color+=.012*(1.-smoothstep(.005,.033,pixel.x))*sin(x*130.);
            } else {
                float trail=abs(z-4.25);
                rubber=.24*exp2(-trail*trail*.27)+.17*exp2(-.06*z*z);
                rubber*=smoothstep(6.,36.,v.size.x)*(.57+.81*wear.x);
            }
            color*=1.-.52*saturate(rubber);
        }
        if(k==87) {
            float d=v.size.z*.5-abs(local.y);
            float shoulder=1.-smoothstep(0.,1.25,d+powder*.66);
            color=mix(color,float3(.40,.357,.238)+stain,.65*shoulder);
        }
    }
    return mix(base,max(color,.045),1.-smoothstep(1150.,3300.,dist));
}

struct Beam { float4 origin, axis; };
fragment float4 worldFS(Varying v [[stage_in]],constant Camera& cam [[buffer(2)]],
                        constant Beam* beams [[buffer(4)]],
                        device const uchar* coverageMap [[buffer(3)]],
                        depth2d<float> shadow [[texture(0)]],
                        texture2d<float> airportTile [[texture(1)]]) {
    float3 p=v.p,n=normalize(v.n),c=v.color,rel=p-cam.eye.xyz;
    float dist=length(rel);
    float3 ray=rel/dist;
    float3 sun=cam.lighting.direction.xyz;
    float3 emission=v.source.rgb;
    // Keep PAPI and reciprocal threshold colours even in daylight. Fade
    // the halo continuously with the sky and honour the host's lamp gain.
    if(v.kind==67) {
        float gain=cam.lighting.accent.y;
        float r=length(v.local.xz);
        if(r>1. || gain<=0.) discard_fragment();
        float halo=exp(-2.8*r*r), hot=exp(-10.*r*r);
        float3 dim=c*(1.38*halo+.79*hot)+.38*hot*hot+float3(.12,.16,.21)*(1.-halo);
        float core=1.-smoothstep(.06,.56,r);
        float glow=1.-smoothstep(.34,1.05,r);
        float3 lens=c*(.6+.78*glow)+float3(.45*core);
        float3 bright=mix(float3(.38,.41,.43),lens,.36+.64*glow);
        return float4(gain*mix(bright,dim,airfieldDusk(cam.lighting)),1.);
    }
    // The same gain controls sign faces. At zero, rely on surface shading.
    if(v.kind==68 && cam.lighting.accent.y>0.) {
        float level=cam.lighting.accent.y;
        float3 fill=cam.lighting.ambient.rgb+cam.lighting.direct.rgb*max(0.,dot(sun,n));
        return float4(c*(fill*(1.-saturate(level))+level*(1.+.08*airfieldDusk(cam.lighting))),1.);
    }
    float lit=1.;
    if (!is_null_texture(shadow)) {
        float3 st=lightSpace(p+n*cam.shadow.w*.00043+sun*cam.shadow.w*.00057,cam);
        constexpr sampler ss(filter::linear,compare_func::less_equal,address::clamp_to_edge);
        lit=shadow.sample_compare(ss,st.xy*float2(.5,-.5)+.5,st.z);
        lit=mix(lit,1.,smoothstep(.86,1.,max(abs(st.x),abs(st.y))));
        lit=mix(lit,1.,saturate(-cam.up.w));
    }
    float streaming=abs(cam.pattern.w);
    if(streaming>.5) p.xz=p.xz*cam.pattern.zw+cam.pattern.xy;
    float coarse=noise2(p.xz/113.)-.5,grain=noise2(p.xz/9.)-.5;
    uint k=v.kind;
    if(k==54 && v.local.x<=0.) discard_fragment();
    if(k==65) {
        // The model stand blends into the backdrop at every orbit angle.
        float level=smoothstep(.0,1.2,-ray.y);
        float3 floor=mix(float3(.91,.933,.936),float3(.984,.982,.959),level);
        return float4(floor*(cam.lighting.horizon.rgb/float3(.853,.902,.956))*mix(float3(.66,.715,.747),float3(1.),lit),1.);
    }
    bool side=abs(v.local.x)*v.size.z>abs(v.local.z)*v.size.x;
    float2 wall=float2(side?v.local.z:v.local.x,v.local.y);
    float ao=1.;
    if(k==84 || k==88) {
        float verge=k==88 ? abs(v.size.z*.5-45.-abs(v.local.z)) : 100.;
        float3 distant=cam.turfBounds.x>0. ? float3(.366,.447,.212)+.084*coarse+.053*grain : c;
        c=turfColor(float2(v.local.y,v.size.y),airportTile,dist,1.,verge,distant);
    } else if(k>=80 && k<=88) {
        if(dist<3300.) c=airfieldGround(v,airportTile,dist);
    } else if(k==27) {
        float lush=c.r+coarse*.21+.18*(noise2(p.xz/442.)-.5);
        float2 farm=turn(p.xz,.188)/float2(288,181);
        // Keep the port's surveyed hedgerows aligned. Farther afield,
        // split long strips at different intervals on neighbouring farms.
        float deform=mix(smoothstep(4200.,6600.,length(p.xz)),1.,streaming);
        float2 bend=float2(noise2(p.xz/1030.),noise2(p.zx/743.))-.5;
        farm+=deform*float2(1.18,.93)*bend;
        float row=random2(float2(floor(farm.y),21.));
        farm.x+=deform*(row*1.86+.08*sin(farm.y*1.15));
        float2 border=abs(fract(farm)-.5);
        float strip=smoothstep(.475,.499,max(border.x,border.y));
        // Estimate the ground footprint before the survey jumps sideways
        // at a row boundary. Use the same fade on both sides of a hedge.
        float2 groundPixel=fwidth(p.xz);
        float metres=max(groundPixel.x,groundPixel.y);
        float nearField=1.-smoothstep(.34,1.15,max(metres,dist*.001));
        if(cam.right.w>.5) strip*=1.-smoothstep(2.,11.,metres);
        float3 crop=mix(float3(.36,.45,.234),float3(.79,.683,.392),random2(floor(farm)))*(1.-.24*strip);
        float roundField=1.-smoothstep(.426,.44,length(fract(farm)-.5));
        float pivot=step(.84,random2(floor(farm)+4.))*deform;
        // The irrigation arm turns in metres. Measuring its radius in
        // parcel fractions stretches every circle to fill a rectangle.
        if(cam.right.w>.5) {
            float radius=length((fract(farm)-.5)*float2(288.,181.));
            float reach=72.+11.*random2(floor(farm)+8.);
            float feather=2.+min(12.,metres);
            roundField=1.-smoothstep(reach-feather,reach+feather,radius);
        }
        crop=mix(crop,float3(.367,.48,.216),roundField*pivot*.67);
        float field=(1.-smoothstep(.006,.051,1.-n.y))*(1.-smoothstep(.49,.59,lush));
        // The cultivated floodplain straddles sea level. Mix the same
        // parcels into its meadows, independent of the port asset bounds.
        float reach=length(p.xz*float2(1.,1.1));
        float valley=(1.-streaming)*(1.-smoothstep(4370.,6030.,reach))*smoothstep(420.,1060.,abs(p.x));
        float tilled=smoothstep(8.,27.,p.y)*(1.-smoothstep(350.,580.,p.y));
        field*=max(tilled,valley);
        float group=noise2(p.xz/528.)+.24*coarse;
        field=max(field,valley*(1.-smoothstep(.29,.71,group))*.88*(1.-smoothstep(.009,.059,1.-n.y)));
        if(cam.right.w>.5) {
            // Arable lowlands break into pasture, winter grain, fallow strips
            // and riparian woodland. Farm edges follow a warped survey.
            float share=smoothstep(.17,.81,v.size.x+.34*(group-.5));
            float level=1.-smoothstep(.001,.018,1.-n.y);
            field=share*level*smoothstep(2.,11.,p.y)*(1.-smoothstep(300.,465.,p.y));
            float fallow=random2(floor(farm)-7.);
            crop=mix(crop,float3(.55,.412,.247),.67*smoothstep(.81,.94,fallow));
            // Adjoining plots can share an open margin. Retain stronger
            // green boundaries where the broad vegetation mask is high.
            float hedge=smoothstep(.21,.69,group+.24*coarse);
            crop=mix(crop,float3(.18,.277,.119),(.28+.36*hedge)*strip);
        }
        // Sowing follows the parcel, with a headland left for turning.
        // The footprint filter keeps rows from shimmering at cruise altitude.
        float2 plots=farm*float2(288.,181.);
        float2 footprint=fwidth(plots);
        float furrows=.038*sin(p.x*1.7+p.z*.32)*(1.-smoothstep(410.,1210.,dist));
        if(streaming>.5 && field>.01) {
            float key=random2(floor(farm)+17.);
            float lanes=key<.48?plots.x:plots.y;
            float px=key<.48?footprint.x:footprint.y;
            float2 gap=(.5-border)*float2(288.,181.);
            float edge=min(gap.x,gap.y);
            float turned=smoothstep(4.,8.,edge);
            float pitch=key>.78?6.:2.1;
            float rows=cos(lanes*6.283185/pitch)*(1.-smoothstep(.16,.44,px/pitch));
            float tracks=abs(fract(lanes/26.)-.5)*26.;
            float rut=(1.-smoothstep(.13,.48,abs(tracks-1.05)))*(1.-smoothstep(.24,.82,px));
            float irrigated=pivot*roundField;
            float woodlot=smoothstep(.81,.93,key)*smoothstep(.32,.61,group)*(1.-irrigated);
            crop=mix(crop,float3(.245,.369,.128),woodlot*turned*.73);
            float ditch=(1.-smoothstep(1.1,3.1,edge))*smoothstep(.30,.69,group+.4*coarse);
            crop=mix(crop,float3(.149,.266,.096),ditch*.76*nearField);
            // Retain the distant orchard colour, but let the rows, wheel
            // tracks and second layer of grain disappear together.
            furrows=nearField*(turned*(1.-irrigated)*(rows*(.053+.17*woodlot)-.117*rut)
                    +.095*grain-.067*(1.-turned));
        }
        crop*=1.+furrows;
        float3 meadow=mix(float3(.595,.597,.34),float3(.16,.32,.175),smoothstep(.28,.62,lush));
        float rock=smoothstep(.045,.34,1.-n.y+.139*coarse);
        c=mix(mix(meadow,crop,field),float3(.48,.447,.399)+.21*coarse+.10*grain,rock);
        c=mix(c,mix(float3(.876,.73,.49),float3(.68,.349,.19),rock+.13*sin(p.y*.27)),smoothstep(.12,.81,v.color.g));
        c=mix(c,float3(.84,.907,.962)*(1.-.16*strip*field),smoothstep(.18,.74,v.color.b+.25*coarse-.46*rock));
        // An unbroken canopy survives the transition to individual trees.
        float stands=noise2(p.xz/405.)*.55+noise2(p.xz/113.)*.29+noise2(p.xz/42.)*.16;
        float canopy=smoothstep(.39,.62,stands+.22*(lush-.42))*smoothstep(180.,425.,p.y);
        if(cam.right.w>.5) {
            float grove=smoothstep(.45,.71,stands+.14*(lush-.5));
            canopy=max(canopy,grove*(1.-field)*smoothstep(0.,25.,p.y)*.83);
        }
        canopy*=(1.-smoothstep(1090.,1680.,p.y+110.*coarse))*(1.-rock*.54)*(1.-smoothstep(.1,.6,v.color.g));
        float3 woodland=mix(float3(.113,.226,.142),float3(.254,.372,.179),stands);
        woodland+=v.color.b*float3(.22,.22,.31);
        float crowns=noise2(p.xz/16.)*.6+noise2(p.xz/7.)*.4;
        c=mix(c,woodland*(.7+.55*crowns),canopy);
        // Streets, yards and courtyards replace fields continuously.
        float district=noise2(p.xz/523.)-.5;
        float density=smoothstep(.24,.91,v.size.y+.17*coarse+.42*district);
        float3 garden=mix(float3(.20,.295,.15),float3(.453,.433,.376),density*.92+.16*grain);
        float3 urban=mix(garden,float3(.535,.516,.474),smoothstep(.80,1.,v.size.y+district*.32));
        // Stone, garden soil and patchy verge grass break up bare spaces
        // between buildings. Keep their scale independent of camera height.
        float2 local=turn(p.xz,.21);
        float wear=noise2(local/36.)+.22*grain;
        float3 verge=mix(float3(.23,.345,.182),float3(.518,.461,.331),wear);
        float3 paving=mix(float3(.359,.361,.352),float3(.57,.528,.466),wear);
        float cover=smoothstep(.29,.72,density+district*.46+.20*grain);
        urban=mix(urban,mix(verge,paving,cover),.56);
        // A planning catchment can include a steep hillside with no
        // streets. Retain the shade and colour of its underlying ground.
        float hillside=smoothstep(.027,.096,length(n.xz));
        float natural=0.;
        // Resolve the coarse zoning value against the roofs and roadbeds
        // that survived the survey. Sparse sites stay green. Fade the
        // correction inside the tile so touching squares share a boundary.
        if(cam.forward.w>0. && v.size.y>.06 && p.y>0. && cam.atlas.z>0.) {
            float2 pos=v.p.xz;
            float2 offset=float2(13.,0.);
            float occupied=2.*citySample(pos,cam,coverageMap).a;
            occupied+=citySample(pos+offset,cam,coverageMap).a;
            occupied+=citySample(pos-offset,cam,coverageMap).a;
            occupied+=citySample(pos+offset.yx,cam,coverageMap).a;
            occupied+=citySample(pos-offset.yx,cam,coverageMap).a;
            float openSpace=1.-smoothstep(.18,2.1,occupied);
            float borderFade=smoothstep(0.,86.,16384.-max(abs(pos.x),abs(pos.y)));
            float3 ground=mix(float3(.231,.344,.198),float3(.497,.537,.307),wear)+.073*grain;
            urban=mix(urban,ground,.88*openSpace*borderFade);
            natural=openSpace*borderFade;
        }
        if(cam.right.w>.5) {
            // Restore meadow and understory in gaps. Soil wetness and
            // aspect vary over a longer distance than ordinary yard grass.
            float coverLoss=max(.8*hillside,natural*(.25+.58*hillside));
            float margin=smoothstep(.24,.78,stands+.18*coarse);
            float3 understory=mix(float3(.416,.461,.239),woodland,margin)+.043*grain;
            float3 open=mix(c,understory,.68*(1.-smoothstep(.15,.65,max(v.color.g,v.color.b))));
            urban=mix(urban,open,coverLoss);
        }
        c=mix(c,urban,smoothstep(.06,.51,v.size.y+.16*coarse));
        if(cam.right.w>.5) {
            // Raking light from the same horizontal direction as the sun.
            // Limit the extra contrast on cliffs and leave flat ground alone.
            float facing=dot(n.xz,sun.xz/max(.001,length(sun.xz)))*saturate(cam.lighting.direct.r*2.);
            float shade=clamp(facing*2.9,-.26,.21);
            c*=1.+shade*smoothstep(.008,.055,length(n.xz));
        }
        if(cam.right.w>.5 && p.y<8.) {
            float tide=p.y+3.18+.68*grain+.94*(stands-.5);
            float shore=1.-smoothstep(.5,6.4,tide);
            float wet=1.-smoothstep(.1,1.6,tide);
            float3 beach=mix(float3(.849,.753,.558),float3(.523,.468,.346),wet);
            float3 ledge=mix(float3(.345,.337,.303),float3(.638,.603,.533),crowns);
            // Restrict strand lines and broken rock faces to the ocean
            // masks. Dry sand, wrack and tide-darkened ledges meet in
            // irregular bands instead of a uniform rim around every bay.
            float detail=1.-smoothstep(.19,1.2,length(fwidth(p.xz)));
            float grit=(noise2(p.xz*.54)-.5)*detail;
            float washed=tide+.33*grit;
            float wrack=(1.-smoothstep(.1,.45,abs(washed-1.8)))*smoothstep(.36,.62,crowns);
            beach+=.09*grit+.075*(crowns-.5);
            beach=mix(beach,float3(.35,.284,.143),wrack*.64*detail);
            // Broken, weathered stone. Continuous noise contours look
            // like elevation lines across the whole beach from the air.
            float2 grainAxis=turn(p.xz,.66)*float2(.12,.39);
            float fleck=noise2(grainAxis+1.35*grit)-.5;
            ledge*=1.+detail*(.185*grit+.24*fleck+.09*(crowns-.5));
            c=mix(c,beach,shore*v.local.x);
            c=mix(c,ledge*(1.-.35*wet),shore*v.local.y);
        }
        c*=1.+.21*coarse+.12*grain;
        float grass=0.;
        if(cam.turfBounds.x>0.) {
            float2 q=float2(v.local.z,v.size.z);
            float2 beyond=max(abs(q-cam.turfFrame.xy)-cam.turfBounds.xy,0.);
            // Round the corners and vary the falloff with the local soil.
            // Multiplicative variation keeps the entire airfield at full strength.
            float margin=length(beyond)*(1.+.35*coarse+.13*grain);
            float amount=1.-smoothstep(cam.turfBounds.z,cam.turfBounds.w,margin);
            if(amount>0.) {
                float mowing=1.-smoothstep(0.,105.,margin);
                float3 distant=float3(.366,.447,.212)+.084*coarse+.053*grain;
                c=mix(c,turfColor(q,airportTile,dist,mowing,100.,distant),amount);
                // Preserve mapped streets and roofs beyond the fence.
                grass=1.-smoothstep(0.,55.,margin);
            }
        } else {
            grass=smoothstep(.06,.94,v.size.z+.15*coarse);
            float cut=.019*cos(dot(p.xz,float2(.078,.198)));
            c=mix(c,float3(.327,.417,.212)+.096*coarse+.095*grain+cut,grass);
        }
        if(cam.forward.w>0. && grass<1. && p.y>0.) {
            float proxy=proxyMix(rel,cam);
            if(proxy>0.) {
                float2 coverage;
                float4 city=citySample(v.p.xz,cam,coverageMap,coverage);
                float lamps=coverage.x*cam.lighting.emit.y*(.17+.23*grain);
                float blocks=coverage.y*(.063*cam.lighting.emit.x+.022*cam.lighting.accent.x);
                emission+=(lamps*float3(1.,.724,.393)+blocks*float3(1.,.828,.614))
                          *proxy*(1.-grass)*(.96+.72*coarse);
                // Ground below the airport, water and unoccupied blocks
                // stays visible through the zero-coverage parts of the map.
                c+=(city.rgb-c*city.a)*proxy*(1.-grass);
            }
        }
    } else if(k==78) {
        // Mulch with a broken fringe of low groundcover. Fade the fine
        // bark texture before its individual chips become subpixel.
        float radius=min(.54,.34*min(v.size.x,v.size.z));
        float2 run=v.size.xz*.5-radius;
        float2 d=abs(v.local.xz)-run;
        float inside=radius-length(max(d,0.))-min(max(d.x,d.y),0.);
        float px=max(.006,length(fwidth(v.local.xz)));
        if(inside<0.) discard_fragment();
        float detail=1.-smoothstep(.06,.29,px);
        float bark=(noise2(p.xz*13.)-.5)*(1.-smoothstep(.025,.105,px));
        float moss=(noise2(p.xz*3.2)-.5)*detail;
        float fringe=1.-smoothstep(.16,.49,inside);
        float cover=smoothstep(.09,.34,moss+.14*bark+.15*grain+.15*fringe);
        c*=.96+.21*moss+.18*grain+.39*bark;
        c=mix(c,float3(.301,.388,.169)+.15*bark+.12*moss,.79*cover*detail);
        // Lay a whole number of setts per quarter. Measuring the arc as
        // well as the straight runs keeps the joints radial at the corners.
        float border=(1.-smoothstep(.105-px*.5,.105+px*.5,inside))*detail;
        if(border>0.) {
            float quarter=run.x+run.y+1.5707963*radius;
            float along=d.x<=0. ? abs(v.local.x) : d.y<=0. ? quarter-abs(v.local.z) :
                        run.x+radius*atan2(d.x,d.y);
            float pitch=quarter/max(1.,round(quarter/.29));
            float cell=along/pitch;
            float joint=(.5-abs(fract(cell)-.5))*pitch;
            float gap=1.-smoothstep(.009-px*.5,.009+px*.5,joint);
            float shade=random2(float2(floor(cell),dot(sign(v.local.xz),float2(1.,2.))));
            float stone=(.107*(shade-.5)-.21*gap)*(1.-smoothstep(.042,.147,px));
            c=mix(c,float3(.59,.546,.45)+.12*grain+stone,border);
        }
    } else if(k==6 && (v.source.w==-4. || v.source.w==-5.)) {
        // Give driveways wide slab joints and weathered tyre tracks.
        // Smaller walks vary between brick, flagstone and cast concrete.
        float2 q=v.local.xz+v.size.xz*.5;
        float2 px=fwidth(q);
        float footprint=length(px);
        float key=v.local.y;
        if(v.source.w==-5.) {
            float tracks=(1.-smoothstep(.13,.30,abs(abs(v.local.x)-.86)))*(1.-smoothstep(.12,.7,px.x));
            float line=abs(fract(q.y/3.2+.5)-.5)*3.2;
            c*=.76+.20*key-.075*tracks-.18*(1.-smoothstep(.014,.024+px.y,line))*(1.-smoothstep(.04,.25,px.y));
        } else if(key<.52) {
            c=courtStone(q,key<.18?float3(.65,.47,.375):float3(.686,.651,.578),px,footprint);
        } else {
            float line=abs(fract(q.y/1.4+.5)-.5)*1.4;
            c*=.69+key*.28-.18*(1.-smoothstep(.009,.017+px.y,line))*(1.-smoothstep(.04,.25,px.y));
        }
        c+=.071*grain+.045*coarse;
    } else if(k==52 || k==53) {
        float2 q=v.local.xz;
        float2 pixel=fwidth(q);
        float footprint=length(pixel);
        if(k==52 && v.source.w==-3.) {
            // A four-centimetre grass joint between full-width slabs.
            // Integrate its coverage across the pixel, then fade to the
            // mean grass fraction at the limit of resolvable detail.
            float course=q.y/.66;
            float edge=(.5-abs(fract(course)-.5))*.66;
            float px=max(.002,pixel.y);
            float grass=saturate(.5+(.02-edge)/px)-saturate(.5-(.02+edge)/px);
            float shade=random2(float2(floor(course),4.))-.5;
            float fine=1.-smoothstep(.13,.46,px);
            float3 slab=float3(.66,.62,.54)+.087*shade*fine;
            c=mix(slab,c,mix(.04/.66,grass,fine));
        } else if(k==52 && v.source.w==-2.) {
            c=courtStone(q,c,pixel,footprint);
        } else if(k==52) {
            float band=abs(fract((q.x+.5*v.size.x)/5.)-.5);
            c=hardscape(q,c,footprint)*(.87+.13*smoothstep(.012,.049,band));
        } else {
            float bay=abs(fract((q.x+.5*v.size.x)/2.7)-.5);
            float stripe=smoothstep(.472,.492,bay)*step(abs(q.y+v.size.z*.5-2.5),2.35);
            c=mix(c,float3(.86,.836,.691),stripe*(1.-smoothstep(.16,1.3,footprint)));
        }
        c+=grain*.11+.05*coarse;
    } else if(k==51) {
        float x=abs(v.local.x);
        float walk=1.-smoothstep(1.31,1.50,abs(x-4.47));
        float3 stone=hardscape(p.xz,float3(.706,.68,.603),length(fwidth(p.xz)));
        c=mix(c+.094*grain,stone,walk);
    } else if(k==62) {
        float2 q=v.local.xz;
        float ripple=noise2(q*1.8+cam.eye.w*.31)+noise2(q.yx*.9-cam.eye.w*.24);
        c+=float3(.064,.092,.105)*(ripple-.83)+.015*cos(5.*q.x+3.*q.y);
    } else if((k>=44 && k<=50) || k==61) {
        if(n.y>.7) c=publicGround(k,c,v.local.xz,v.size.xz,grain,coarse);
        else c=float3(.43,.423,.366)+.13*grain;
    } else if(k==36) {
        float wave=noise2(p.xz*float2(.25,.78)+cam.eye.w*.2);
        float3 creek=mix(float3(.048,.161,.16),float3(.241,.428,.437),.44+.38*wave+.18*grain);
        c=creek+float3(.25,.21,.18)*pow(wave,7.);
    } else if(k==37) {
        c*=.96+.3*grain+.21*coarse+.13*noise2(p.xz/2.);
    } else if(k==66) {
        // Filter individual module frames away before they can shimmer.
        float2 q=(v.local.xz/v.size.xz+.5)*max(float2(1.),round(v.size.xz/float2(1.1,1.9)));
        float2 edge=abs(fract(q)-.5);
        float aa=max(fwidth(q.x),fwidth(q.y));
        float grid=smoothstep(.47-min(.2,aa),.51,max(edge.x,edge.y));
        c+=.35*grid*(1.-smoothstep(.08,.45,aa))+.06*saturate(reflect(ray,n).y);
    } else if(k==3 && n.y>.15) {
        // Tile courses on clay, raised seams on standing-seam metal.
        bool clay=c.r>c.g+.13;
        float q=clay ? v.local.z*2.7:v.local.x*1.32;
        float a=fwidth(q);
        float joint=smoothstep(.41,.5,abs(fract(q)-.5));
        c*=1.+.07*grain+(clay ? -.13:.15)*joint*(1.-smoothstep(.08,.54,a));
    } else if((v.facade&0x80000000u)!=0u) {
        // The roof and its shoulders use the same covering. Only exposed
        // ledges and terrace floors are paved. Services sit on the crown.
        uint code=v.facade, surface=code&3u;
        float3 finish=float3((code>>16)&255u,(code>>8)&255u,code&252u)/255.;
        float2 q=v.local.xz, edge=.5*v.size.xz-abs(q);
        float px=length(fwidth(q));
        float rim=1.-smoothstep(.13,.36+px,min(edge.x,edge.y));
        if(surface==0u) {
            float join=abs(fract((q.x+.5*v.size.x)/1.4)-.5);
            float seam=(1.-smoothstep(.012,.024+px,join))*(1.-smoothstep(.04,.43,px));
            c=finish*(1.-.064*seam)+.063*grain;
        } else {
            c=hardscape(q,finish,px)+.052*grain;
        }
        c+=rim*(surface==1u ? .062:.10);
    } else if(v.facade!=0u) {
        bool front=!side && ((v.local.z>0.)==((v.facade&(1u<<13))!=0));
        float2 span=float2(side ? v.size.z:v.size.x,v.size.y);
        c=buildingWall(v.facade,c,wall,span,front,saturate(reflect(ray,n).y*.85+.36),
                       v.source.w,cam.lighting,emission);
        ao=.71+.29*smoothstep(0.,6.,v.local.y);
    } else if(k==1||k==2||k==12||k==14||k==19||k==40||k==41) {
        if(n.y>.35 && k==41) {
            float2 q=v.local.xz/v.size.xz;
            float seam=abs(q.y)-max(0.,abs(q.x)-.26);
            c*=mix(.63,.96,smoothstep(-.03,.03,seam))+.094*grain;
        } else if(n.y>.85 && (k==2||k==40||k==19)) {
            float2 edge=.5*v.size.xz-abs(v.local.xz);
            float rim=1.-smoothstep(.15,.8,min(edge.x,edge.y));
            float2 box=abs(v.local.xz+.13*v.size.xz)-.16*v.size.xz;
            float plant=1.-smoothstep(-.15,.27,max(box.x,box.y));
            float2 uv=v.local.xz/v.size.xz;
            float vents=step(abs(uv.y-.29),.055)*step(abs(uv.x),.34)*step(.56,fract(uv.x*8.));
            // Flat roofs keep their services. Repeated bays share a
            // finish based on facade and dimensions, stable across tiles.
            float weather=random2(floor(v.size.xz*3.)+floor(v.color.xy*13.));
            float3 roof=weather<.15 ? float3(.36,.485,.435):
                        weather<.31 ? float3(.305,.38,.46):
                        weather<.49 ? float3(.66,.55,.42):
                        mix(float3(.41,.395,.375),float3(.785,.769,.698),(weather-.49)*1.96);
            c=mix(c,roof,.84)+.125*rim-.12*plant+.085*grain+.14*vents;
        } else if(abs(n.y)<.3) {
            if(k==41)c=mix(c,float3(.79,.758,.68),.69);
            float2 span=float2(side?v.size.z:v.size.x,v.size.y);
            float2 pitch=k==2?float2(1.77,3.5):k==40?float2(2.6,3.5):k==12?float2(3.42,3.05):float2(2.91,3.32);
            float2 q=(wall/span+float2(.5,0))*max(float2(1),round(span/pitch));
            float2 frame=(k==2?float2(.468,.412):k==40?float2(.472,.291):float2(.259,.3))-abs(fract(q)-.5);
            float footprint=max(fwidth(q.x),fwidth(q.y));
            float aa=clamp(.52*footprint,.009,.48);
            float mask=smoothstep(-aa,aa,min(frame.x,frame.y));
            float3 glass=mix(float3(.085,.142,.19),float3(.38,.526,.615),random2(floor(q))*.48+max(.0,-ray.y)*.42);
            float coverage=k==2?.771:k==40?.549:.311;
            mask=mix(mask,coverage,smoothstep(.44,1.25,footprint));
            if(k==2||k==40) {
                float sky=saturate(reflect(ray,n).y*.85+.36);
                glass=mix(glass,v.color*float3(.78,.9,1.04),.36+.47*sky);
                if(k==40) c=mix(c,float3(.84,.821,.744),.69);
            }
            c=mix(c,glass,mask);
            if(cam.lighting.emit.x>0.) {
                float3 glow=roomLight(floor(q),v.source.w,k==2||k==40);
                emission+=mask*cam.lighting.emit.x*mix(glow,float3(.285,.218,.165),smoothstep(.32,.96,footprint));
            }
            ao=.71+.29*smoothstep(0.,6.,v.local.y);
        }
    } else if(k>=23 && k<=25) {
        c=mix(c,float3(.9,.89,.84),smoothstep(.4,.485,abs(fract(wall.x/2.34)-.5)));
    } else if(k==9) {
        ao=.63+.61*saturate(v.local.y/v.size.y);
        c*=1.+.36*grain;
    } else if(k==4 && (v.source.w==-7. || v.source.w==-8.)) {
        // Boards span the walk. Filter narrow joints and wider replacement
        // panels separately so distant promenades keep a calm silhouette.
        float2 q=v.local.xz+v.size.xz*.5;
        float2 px=fwidth(q);
        if(n.y>.8 && v.source.w==-7.) {
            float board=floor(q.x/.22);
            float2 uv=float2(q.x/.22,q.y/3.54+.33*floor(board/3.));
            float seam=abs(fract(uv.x+.5)-.5)*.22;
            float shade=random2(floor(uv))-.5;
            float edge=1.-smoothstep(.002,.01+px.x*.35,seam);
            c*=.972+(.153*shade-.25*edge)*(1.-smoothstep(.025,.164,px.x));
            c+=.067*coarse+.088*grain;
        } else if(n.y>.8) {
            float joint=abs(fract(q.x/3.5+.5)-.5)*3.5;
            float border=.5*v.size.z-abs(v.local.z);
            float margin=1.-smoothstep(.06,.1+px.y,border);
            c=mix(c,float3(.87,.784,.634),margin*(1.-smoothstep(.08,.45,px.y)));
            c*=1.-.18*(1.-smoothstep(.009,.031+px.x,joint))*(1.-smoothstep(.05,.38,px.x));
            c+=.048*grain;
        } else {
            float damp=1.-smoothstep(1.66,2.62,v.local.y+.13*grain+.22*coarse);
            c=mix(float3(.507,.458,.404),float3(.207,.24,.178),damp)+.085*grain;
        }
    } else if(k==4||k==20||k==39) {
        c*=1.+.24*coarse+.18*grain;
        if(k!=20 && n.y>.8 && c.g>c.r+.035 && cam.right.w>.5) {
            // A single turf texture crosses the survey cuts. Fine grass
            // fades first to keep the verge stable from a moving window.
            float detail=1.-smoothstep(.18,1.05,length(fwidth(p.xz)));
            float sward=noise2(p.xz*.51)-.5;
            float blade=noise2(p.xz*3.4)-.5;
            c*=float3(.955,.93,.976)+.088*sward+.11*detail*blade;
            if(k==4 && v.source.w==-1.) {
                // The same patches carry across neighbouring lots. Weather
                // the sidewalk edge, leaving the shared sides unmarked.
                float patches=noise2(p.xz*.24)-.5;
                float2 margins=v.size.z*.5+float2(v.local.z,-v.local.z);
                float fine=1.-smoothstep(.04,.25,length(fwidth(p.xz)));
                float wear=1.-smoothstep(.03,.52,margins.x+.43*sward+.17*fine*blade);
                float shade=1.-smoothstep(.05,1.34,margins.y+.48*patches);
                float3 tint=patches*float3(.144,.073,-.046);
                tint+=wear*(.74+.48*sward)*float3(.29,.045,-.12);
                tint-=shade*float3(.20,.09,.07);
                c*=1.+detail*tint;
            }
        }
    } else if(k==8) {
        float edge=min(v.size.x*.5-abs(v.local.x),v.size.z*.5-abs(v.local.z));
        float furrows=.079*sin(v.local.x*1.72)*(1.-smoothstep(420.,1730.,dist));
        c*=(1.+.2*coarse+.14*grain+furrows)*mix(.67,1.,smoothstep(3.,8.,edge));
    } else if(k==34) {
        float furrow=sin(v.local.x*2.12);
        float edge=min(v.size.x*.5-abs(v.local.x),v.size.z*.5-abs(v.local.z));
        c*=(1.+.16*coarse+.09*grain+.083*furrow*(1.-smoothstep(420.,1780.,dist)))*mix(.72,1.,smoothstep(.5,3.,edge));
    } else if(k==35) {
        if(abs(fract(v.local.x/3.1)-.5)<.018 && abs(v.local.z)>1.)c=float3(.87);
    } else if(k==64) {
        // Ten-metre circulating carriageway. Break the guide stripe at
        // regular angular intervals, keeping an unbroken inner edge line.
        float2 xy=v.local.xz;
        float radius=length(xy), inward=v.size.x*.5-radius;
        if(inward<0.) discard_fragment();
        float angle=atan2(xy.y,xy.x);
        float stripe=fract(angle*(v.size.x>40. ? 3.81972:3.18310));
        float fade=1.-smoothstep(510.,1400.,dist);
        float paint=abs(inward-9.35)<.17 || (abs(inward-5.)<.17 && stripe<.49) ? 1.:0.;
        float wear=smoothstep(.48,.64,noise2(p.xz/18.));
        c=mix(float3(.31,.33,.34)+.042*grain-.043*wear,float3(.94,.93,.87),paint*fade);
    } else if(k==59 || k==60) {
        // The approach runs in from -Z. Open just its throat in the
        // continuous outer curb. Freight yards get a wider turning T.
        float2 xy=v.local.xz;
        float edge=v.size.x*.5-length(xy);
        if(k==60) {
            float2 q=abs(xy)-.5*v.size.xz+4.;
            edge=4.-(length(max(q,0.))+min(max(q.x,q.y),0.));
        }
        if(edge<0.) discard_fragment();
        float mouth=xy.y<0. ? smoothstep(v.size.y-.3,v.size.y+.45,abs(xy.x)) : 1.;
        float curb=mouth*(1.-smoothstep(1.5,1.8,edge));
        float seams=k==59 ? atan2(xy.y,xy.x)*13. : (xy.x+xy.y)*.4;
        // Carry the lane resurfacing through the overlap at the mouth.
        if(k==59) c=float3(.31,.33,.34)-.043*smoothstep(.48,.64,noise2(p.xz/18.));
        c=mix(c,float3(.62,.59,.54)-.055*smoothstep(.91,.99,fract(seams)),curb)+.042*grain;
        if(k==60 && edge>2.) {
            float2 slab=abs(fract(xy/5.)-.5);
            c+=.035-.046*smoothstep(.46,.5,max(slab.x,slab.y));
        }
    } else if(k==58) {
        float r=length(v.local.xz);
        if(r>v.size.x*.5 || v.local.z<r*v.size.y-.12) discard_fragment();
        float curb=1.-smoothstep(1.67,1.94,v.size.x*.5-r);
        // Continue the same world-space resurfacing across the outer arc.
        float repairs=smoothstep(.48,.64,noise2(p.xz/18.));
        c=mix(float3(.31,.33,.34),float3(.61,.588,.54),curb)+.042*grain-.043*repairs;
        if(curb>.5)c=hardscape(v.local.xz,c,length(fwidth(v.local.xz)));
    } else if(k==42 || k==43) {
        // StreetMouths packs one pair of side-specific setbacks per end.
        // Ignore the 65 cm overlap used to seal successive terrain samples.
        uint2 flags=uint2(uint(v.source.w)&255u,uint(v.source.w)>>8u);
        uint2 code=uint2(round(float2(v.local.y,v.size.y)))|(flags<<16u);
        float2 along=v.size.z*.5-.65+float2(v.local.z,-v.local.z);
        float edge=v.size.x*.5-abs(v.local.x);
        float curb=1.-smoothstep(1.67,1.94,edge);
        float2 neg=float2(code&255u)*.125, pos=float2((code>>8u)&255u)*.125;
        float2 cut=v.local.x>0. ? pos:neg;
        float2 endGap=select(float2(100.),along-cut,cut>0.);
        // Round off the return where the two walks meet.
        float gap=min(endGap.x,endGap.y);
        float radius=1.9;
        float2 q=max(float2(0.),float2(radius-gap,radius-(1.8-edge)));
        curb*=1.-smoothstep(radius-.14,radius+.14,length(q));
        // Taper bits alone are not a new street mouth. Terrain strip
        // boundaries inside a narrowing should carry uninterrupted paint.
        float2 stop=select(float2(100.),along-max(pos,neg),max(pos,neg)>0.);
        float through=smoothstep(.5,3.4,min(stop.x,stop.y));
        bool2 walk=(flags&64u)!=0u;
        // Match TrafficApproach.zebraInset without moving the curb returns.
        stop-=select(float2(0.),float2(2.75),walk);
        float2 median=select(stop,float2(100.),(flags&96u)==32u);
        // End the centre line and lane dashes together at the stop bar.
        // A zebra always interrupts a through stripe, including on tees.
        float2 zebraEnd=select(float2(100.),stop,walk);
        float paintClear=smoothstep(5.35,5.87,min(zebraEnd.x,zebraEnd.y));
        // Where two junction mouths leave less than a car length and
        // two paint fades, treat the gap as part of the junction. Test
        // both ends so ordinary terrain subdivisions keep their stripes.
        float2 inset=max(pos,neg);
        bool crowded=all(inset>0.) && v.size.z-1.3-inset.x-inset.y<10.;
        float stripe=crowded ? 0.:paintClear*smoothstep(.5,3.4,min(median.x,median.y));
        // Let the asphalt tone and paint follow the interpolated width.
        // Local lanes have no stripe. The centre line survives a two-lane
        // bridge approach, while lane dividers end before the merge.
        float marked=k==43 ? smoothstep(10.8,13.2,v.size.x):0.;
        c=mix(float3(.31,.33,.34),mix(float3(.325,.341,.345),c,marked),through);
        float joint=smoothstep(.93,.995,fract(v.local.z/3.12));
        float center=abs(v.local.x)<.155 ? marked:0.;
        float paintFade=through*paintClear*(1.-smoothstep(650.,1640.,dist));
        c=mix(c,float3(.61,.588,.54)-.054*joint,curb);
        float repairs=smoothstep(.48,.64,noise2(p.xz/18.));
        float worn=cos(v.local.x*2.15)*(1.-curb)*paintFade;
        c=mix(c,float3(.90,.795,.44),center*stripe*(1.-smoothstep(650.,1640.,dist)))+.042*grain+.025*worn-.043*repairs;
        // Four-lane streets carry the bridge lane pattern inland.
        if(!crowded && k==43 && abs(abs(v.local.x)-3.5)<.11 && fract(v.local.z/10.)<.39) {
            float2 taper=float2((code>>17u)&15u)*.25;
            float fullWidth=v.size.x+2.*mix(taper.x,taper.y,v.local.z/v.size.z+.5);
            if(fullWidth>=17.1)
                c=mix(c,float3(.94),paintFade*smoothstep(16.1,17.2,v.size.x));
        }
        if(curb>.5) c=hardscape(v.local.xz,c,length(fwidth(v.local.xz)));
        // Stop traffic on its own half of the road, 1.65 m short of the
        // zebra. The signal and vehicle planner share these same setbacks.
        float2 line=select(float2(2.3),float2(5.4),walk);
        float2 aa=clamp(.5*fwidth(v.local.xz),.012,.23);
        float2 bar=select(float2(100.),abs(stop-line),(flags&1u)!=0u);
        float stopGap=v.local.x<0. ? bar.x:bar.y;
        float marking=(1.-smoothstep(.24-aa.y,.24+aa.y,stopGap))*step(.18,abs(v.local.x));
        float2 crossing=select(float2(100.),abs(stop-2.5),walk);
        float z=min(crossing.x,crossing.y);
        float band=1.-smoothstep(1.25-aa.y,1.25+aa.y,z);
        if(!crowded && edge>2.1) {
            // Centre and lane stripes end at the transverse markings.
            float stripe=abs(fract(v.local.x+.5)-.5);
            float zebra=1.-smoothstep(.255-aa.x,.255+aa.x,stripe);
            float fade=1.-smoothstep(185.,430.,dist);
            c=mix(c,float3(.335,.347,.351)+.04*grain,band*fade);
            c=mix(c,float3(.89,.88,.81)+.06*grain,
                  max(marking*(1.-smoothstep(430.,980.,dist)),zebra*band*fade));
        } else if(!crowded && edge>.92 && edge<1.62 && z<1.2) {
            // Flush tactile panels on both curb returns.
            float2 studs=fract(v.local.xz*12.)-.5;
            float raised=(1.-smoothstep(.18,.31,length(studs)))*(1.-smoothstep(12.,36.,dist));
            c=mix(c,float3(.83,.614,.24)+.13*raised,1.-smoothstep(68.,166.,dist));
        }
        if(any((flags&96u)==96u)) {
            // Local -X is the incoming left curb at the start of a road
            // and +X at its far end. The asymmetric optic throws light
            // across the entire walk and onto the far tactile landing.
            float2 axial=select(float2(100.),stop-2.98,(flags&96u)==96u);
            float signX=abs(axial.x)<abs(axial.y) ? -1.:1.;
            float centerX=signX*max(0.,v.size.x*.5-5.55);
            float2 beam=float2((v.local.x-centerX)/v.size.x,min(abs(axial.x),abs(axial.y))/8.2);
            float pool=saturate(1.-dot(beam,beam));
            emission+=c*float3(.84,.706,.51)*(pool*pool)*cam.lighting.emit.y;
        }
        if(any((flags&128u)!=0u)) {
            // The fixture sits 1.06 m inside the outer edge and overhangs
            // 1.8 m. End the soft pool before the next graded road piece.
            float signX=(flags.y&128u)!=0u ? 1.:-1.;
            float2 delta=float2(v.local.x-signX*(v.size.x*.5-2.86),v.local.z);
            delta/=float2(k==43 ? 11.:8.,min(16.,v.size.z*.5-.65));
            float pool=saturate(1.-dot(delta,delta));
            emission+=c*float3(.99,.81,.55)*(pool*pool)*cam.lighting.emit.y;
        }
    } else if(k>=28 && k<=33) {
        float x=abs(v.local.x),edge=v.size.x*.5;
        float wear=fract(v.local.z/10.);
        float fade=1.-smoothstep(360.,1050.,dist);
        c*=1.+.07*grain;
        if(k==30 || k==31) {
            float2 ends=float2(v.local.y,v.size.y);
            float2 gap=v.size.z*.5+float2(v.local.z,-v.local.z)-ends;
            gap=select(float2(100.),gap,ends>0.);
            float blend=smoothstep(-.4,1.,min(gap.x,gap.y));
            fade*=blend;
            c=mix(float3(.31,.33,.34)+.042*grain-.043*smoothstep(.48,.64,noise2(p.xz/18.)),c,blend);
        }
        if(k==28) c*=1.+.24*grain-.15*smoothstep(.5,.9,x)*(1.-smoothstep(1.,1.6,x));
        if(k>=30 && cam.lighting.emit.y>0.) {
            // Perimeter spill on collector roads outside the metro survey.
            float lamp=cos((v.local.z+v.size.z*.5-16.)*.169816);
            float along=mix(.34+.32*lamp,.34,smoothstep(5.,23.,fwidth(v.local.z)));
            emission+=cam.lighting.emit.y*c*float3(.91,.664,.385)*along*smoothstep(0.,edge,x+1.);
        }
        if(k>=30 && abs(x-edge+.46)<.105)c=mix(c,float3(.91,.9,.84),fade);
        if((k==30||k==31) && x<.13)c=mix(c,float3(.95,.77,.35),fade);
        if(k>30 && abs(x-(k==31?3.5:k==32?5.2:6.3))<.115 && wear<.39)c=mix(c,float3(.94),fade);
        if(k>=32 && abs(x-(k==32?1.48:2.38))<.1)c=mix(c,float3(.92,.77,.35),fade);
    // The legacy county lane has a 6 m carriageway plus two 2.4 m
    // shoulders. These concrete strips sit 0.127 m above the port datum.
    } else if(k==6 && v.size.x>10.7 && v.size.x<10.9 && abs(p.y-.127)<.002) {
        c=mix(c,float3(.49,.50,.34)+.12*coarse,smoothstep(1440.,2240.,length(p.xz)));
    } else if(k==5) {
        float x=abs(v.local.x);
        if(v.size.x<6.1) {
            float lane=smoothstep(1410.,2240.,length(p.xz));
            c=mix(c,float3(.54,.486,.373)+.11*grain+.09*coarse,lane);
        }
        if(x<.105 && v.size.x>7.)c=float3(.96,.78,.43);
        if(v.size.x>6.1 && abs(x-v.size.x*.44)<.113)c=float3(.91,.903,.84);
    } else if(k==7) {
        float aa=length(fwidth(v.local.xz));
        float2 q=abs(v.local.xz);
        float sleeper=step(fract(v.local.z*1.53),.39)*(1.-smoothstep(1.32,1.39,q.x));
        c*=1.-.44*sleeper*(1.-smoothstep(.17,.88,aa));
        float rail=1.-smoothstep(.06,.10+.4*min(aa,1.),abs(q.x-.72));
        c=mix(c,float3(.84,.82,.735),rail*min(1.,.32/max(.002,aa)))+.1*grain;
    }
    // Project a pair of dipped beams onto the local road surface only.
    // Reject decks at other heights even when their map positions overlap.
    if((k==42 || k==43 || k==58) && dist<215. && cam.lighting.direct.w>0.) {
        float pool=0.;
        for(uint i=0;i<uint(cam.lighting.direct.w);i++) {
            float3 q=rel-beams[i].origin.xyz, axis=beams[i].axis.xyz;
            float z=dot(q.xz,axis.xz);
            if(z<0. || z>24.) continue;
            float x=abs(dot(q.xz,float2(axis.z,-axis.x)));
            float side=(x-.67)/(1.1+z*.21);
            float falloff=1.-smoothstep(6.,24.,z);
            float grade=1.-smoothstep(.22,1.15,abs(q.y-axis.y*z));
            float reach=1.-smoothstep(16000.,36100.,beams[i].origin.w);
            pool+=falloff*grade*reach*saturate(1.-side*side)*smoothstep(0.,2.4,z);
        }
        emission+=c*float3(.96,.89,.72)*cam.lighting.emit.z*saturate(pool);
    }
    float3 indirect=cam.lighting.ambient.rgb*(.85+.15*n.y);
    float3 direct=cam.lighting.direct.rgb*lit*max(0.,dot(n,sun));
    c*=ao*(indirect+direct);
    if(k==10||k==54) {
        float2 q=p.xz/float2(6.,1.61)+cam.eye.w*float2(.27,-.62);
        float f=noise2(q)-.5,b=noise2(q*.49+4.3)-.5;
        float ripples=1.-smoothstep(.09,.55,length(fwidth(p.xz)));
        float2 wind=turn(p.xz,.78)*float2(.59,2.21)+cam.eye.w*float2(-.18,.43);
        float capillary=(noise2(wind)-.5)*ripples;
        float3 r=reflect(ray,normalize(float3(.145*f+.062*capillary,1,.172*b-.034*capillary)));
        float3 water=k==54 ? float3(.109,.331,.314) : float3(.106,.315,.375);
        float3 fill=cam.lighting.ambient.rgb/float3(.465,.535,.649);
        c=mix((water+.06*f+.03*b+.048*capillary)*fill,skyColor(r,cam.lighting),.076+.56*pow(1.-saturate(-ray.y),3.));
        c=(c+cam.lighting.direct.rgb*float3(1.16,1.04,.784)*pow(max(0.,dot(r,sun)),270.))*(.58+.42*lit);
        if(k==54) {
            // At the coarse terrain spacing a spring may cover a whole
            // triangle in centimetres of water. Expose its grassy bed
            // through the shallows, following interpolated water depth.
            float reed=noise2(p.xz/13.)-.5;
            float edge=.035*grain+.075*reed+.085*coarse;
            float3 bank=mix(float3(.26,.34,.151),float3(.124,.282,.191),
                            saturate(.5+coarse+reed*.4));
            // At an estuary the local stage can stand above the ocean.
            // Continue the actual beach or rock shelf through the shallows.
            // Inland channels retain their own reed and freshwater colours.
            float marine=saturate(v.local.y+v.local.z);
            float detail=1.-smoothstep(.16,1.15,length(fwidth(p.xz)));
            float fine=(noise2(p.xz*.83)-.5)*detail;
            float3 sand=float3(.59,.514,.359)+.096*reed;
            float3 shelf=float3(.336,.324,.292)+.148*reed+.126*fine;
            bank=mix(bank,sand,v.local.y)+v.local.z*(shelf-bank);
            bank=(bank+.074*grain+.042*reed)*fill*(.59+.41*lit);
            float bedDepth=v.local.x+edge+marine*(.055*fine+.058*reed);
            float depth=smoothstep(.018,.62+.45*marine,bedDepth);
            float3 surf=float3(.74,.796,.702)*fill*(.59+.41*lit);
            float foam=(1.-smoothstep(.012,.078,abs(bedDepth-.135)))
                        *smoothstep(.02,.31,reed+.44*fine+.24*b);
            c=mix(mix(bank,c,depth),surf,.48*marine*foam*detail);
        }
    }
    if(k==76 || k==75) c+=v.color*float3(.155,.123,.089)*cam.lighting.emit.y;
    c+=emission;
    if(cam.lighting.accent.z==0.) return float4(c,1);
    float haze=max(smoothstep(9400.,13800.,mix(dist,length(rel.xz),streaming)),1.-exp(-dist*mix(.000119,.000049,smoothstep(650.,2100.,cam.eye.y))));
    return float4(mix(c,skyColor(ray,cam.lighting),haze),1);
}
