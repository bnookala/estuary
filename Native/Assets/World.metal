#include <metal_stdlib>
using namespace metal;
struct Camera { float4 eye, right, up, forward, shadow, pattern; };
struct Instance { float4 origin, size, tint, skew; };
struct Vertex { packed_float3 point, normal; float slot; };
struct Varying {
    float4 clip [[position]];
    float3 p, n, local, size, color;
    uint kind [[flat]];
};
constant float3 sun = float3(.5683,.6820,-.4603);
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
float3 place(float3 p,Instance obj) {
    if(obj.size.w==39.) {
        // Local corners are A = origin, B = size.xz, C = skew.yz, D = skew.xw.
        float2 top=obj.size.xz*(p.x+.5);
        float2 bottom=mix(obj.skew.xw,obj.skew.yz,p.x+.5);
        float2 pt=mix(top,bottom,p.z+.5);
        return obj.origin.xyz+float3(pt.x,0.,pt.y);
    }
    float3 v=p*obj.size.xyz;
    v.x+=mix(obj.skew.x,obj.skew.y,p.x+.5)*(p.z+.5);
    // The old port kit supplied a full rectangular floodplain, material
    // 20. Keep its surveyed river edge and a short apron to cover the cut
    // in the 48 m terrain mesh. Both the sun and colour passes use this.
    if(obj.size.w==20.) {
        float bank=sign(obj.origin.x);
        float shift=bank>0. ? obj.skew.x : obj.skew.y;
        v.x=-bank*obj.size.x*.5+shift*(p.z+.5)+bank*164.*(.5+p.x*bank);
    }
    v.y+=obj.skew.z*(p.z+.5)+obj.skew.w*p.x;
    v.xz=turn(v.xz,obj.origin.w);
    return v+obj.origin.xyz;
}
float3 lightSpace(float3 p,constant Camera& cam) {
    float3 r=normalize(cross(float3(0,1,0),sun)),u=cross(sun,r);
    float3 q=(p-cam.shadow.xyz)/cam.shadow.w;
    return float3(dot(q,r),dot(q,u),.5-.125*dot(q,sun));
}
vertex float4 sunVS(uint id [[vertex_id]],uint inst [[instance_id]],device const Vertex* verts [[buffer(0)]],
                    device const Instance* items [[buffer(1)]],constant Camera& cam [[buffer(2)]]) {
    return float4(lightSpace(place(verts[id].point,items[inst]),cam),1);
}
vertex Varying worldVS(uint id [[vertex_id]],uint inst [[instance_id]],device const Vertex* verts [[buffer(0)]],
                       device const Instance* items [[buffer(1)]],constant Camera& cam [[buffer(2)]]) {
    Instance obj=items[inst];
    Vertex v=verts[id];
    Varying o;
    o.size=obj.size.xyz;
    o.local=float3(v.point)*o.size;
    o.p=place(v.point,obj);
    float3 n=float3(v.normal)/max(o.size,float3(.0001));
    n.x-=n.y*obj.skew.w/max(.001,o.size.x);
    n.z-=n.y*obj.skew.z/max(.001,o.size.z);
    n.xz=turn(n.xz,obj.origin.w);
    o.n=obj.size.w==39. ? float3(0,1,0):normalize(n);
    uint slot=uint(v.slot),kind=uint(obj.size.w);
    if(kind==27) {
        o.color=float3((slot>>16)&255,(slot>>8)&255,slot&255)/255.;
        o.kind=27;
    } else {
        o.color=slot==0?obj.tint.xyz:paint[min(19u,slot)];
        o.kind=slot==0?kind:(slot>=16 && slot<=18?slot+7:0);
    }
    float3 rel=o.p-cam.eye.xyz;
    float z=dot(cam.forward.xyz,rel),nearPlane=clamp(cam.eye.y*.016,.55,5.);
    o.clip=float4(dot(cam.right.xyz,rel),dot(cam.up.xyz,rel),(z-nearPlane)*26000./(26000.-nearPlane),z);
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
float3 skyColor(float3 ray) {
    float h=max(0.,ray.y);
    float3 sky=mix(float3(.853,.902,.956),float3(.224,.478,.721),1.-exp(-3.8*h));
    float v=max(0.,dot(ray,sun));
    return sky+float3(1.,.826,.532)*(.21*pow(v,9.)+.35*pow(v,121.)+pow(v,1800.));
}
struct Screen { float4 p [[position]]; float2 uv; };
vertex Screen skyVS(uint i [[vertex_id]]) {
    float2 v=float2((i<<1)&2,i&2)*2.-1.;
    return {float4(v,1,1),v};
}
fragment float4 skyFS(Screen in [[stage_in]],constant Camera& cam [[buffer(2)]]) {
    float3 r=cam.right.xyz,u=cam.up.xyz;
    float3 ray=normalize(cam.forward.xyz+in.uv.x*r/dot(r,r)+in.uv.y*u/dot(u,u));
    float2 q=ray.xz*2./max(.04,ray.y);
    float cloud=smoothstep(.56,.81,noise2(q)*.64+noise2(q*3.)*.25+noise2(q*9.)*.11);
    return float4(mix(skyColor(ray),float3(.99,.965,.92),cloud*.76*smoothstep(.04,.22,ray.y)),1.);
}
fragment float4 worldFS(Varying v [[stage_in]],constant Camera& cam [[buffer(2)]],
                        depth2d<float> shadow [[texture(0)]]) {
    float3 p=v.p,n=normalize(v.n),c=v.color,rel=p-cam.eye.xyz;
    float dist=length(rel);
    float3 ray=rel/dist;
    float3 st=lightSpace(p+n*cam.shadow.w*.00043+sun*cam.shadow.w*.00057,cam);
    constexpr sampler ss(filter::linear,compare_func::less_equal,address::clamp_to_edge);
    float lit=shadow.sample_compare(ss,st.xy*float2(.5,-.5)+.5,st.z);
    lit=mix(lit,1.,smoothstep(.86,1.,max(abs(st.x),abs(st.y))));
    p.x=p.x*cam.pattern.x+cam.pattern.y;
    float coarse=noise2(p.xz/113.)-.5,grain=noise2(p.xz/9.)-.5;
    uint k=v.kind;
    bool side=abs(v.local.x)*v.size.z>abs(v.local.z)*v.size.x;
    float2 wall=float2(side?v.local.z:v.local.x,v.local.y);
    float ao=1.;
    if(k==27) {
        float lush=c.r+coarse*.21+.18*(noise2(p.xz/442.)-.5);
        float2 farm=turn(p.xz,.188)/float2(288,181);
        float2 border=abs(fract(farm)-.5);
        float strip=smoothstep(.475,.499,max(border.x,border.y));
        float3 crop=mix(float3(.36,.45,.234),float3(.79,.683,.392),random2(floor(farm)))*(1.-.24*strip);
        float field=(1.-smoothstep(.006,.051,1.-n.y))*(1.-smoothstep(.49,.59,lush));
        // The cultivated floodplain straddles sea level. Mix the same
        // parcels into its meadows, independent of the port asset bounds.
        float reach=length(p.xz*float2(1.,1.1));
        float valley=(1.-cam.pattern.z)*(1.-smoothstep(4370.,6030.,reach))*smoothstep(420.,1060.,abs(p.x));
        float tilled=smoothstep(8.,27.,p.y)*(1.-smoothstep(350.,580.,p.y));
        field*=max(tilled,valley);
        float group=noise2(p.xz/528.)+.24*coarse;
        field=max(field,valley*(1.-smoothstep(.29,.71,group))*.88*(1.-smoothstep(.009,.059,1.-n.y)));
        float furrows=.038*sin(p.x*1.7+p.z*.32)*(1.-smoothstep(410.,1210.,dist));
        crop*=1.+furrows;
        float3 meadow=mix(float3(.595,.597,.34),float3(.16,.32,.175),smoothstep(.28,.62,lush));
        float rock=smoothstep(.045,.34,1.-n.y+.139*coarse);
        c=mix(mix(meadow,crop,field),float3(.48,.447,.399)+.21*coarse+.10*grain,rock);
        c=mix(c,mix(float3(.876,.73,.49),float3(.68,.349,.19),rock+.13*sin(p.y*.27)),smoothstep(.12,.81,v.color.g));
        c=mix(c,float3(.84,.907,.962)*(1.-.16*strip*field),smoothstep(.18,.74,v.color.b+.25*coarse-.46*rock));
        // An unbroken canopy survives the transition to individual trees.
        float stands=noise2(p.xz/405.)*.55+noise2(p.xz/113.)*.29+noise2(p.xz/42.)*.16;
        float canopy=smoothstep(.39,.62,stands+.22*(lush-.42))*smoothstep(180.,425.,p.y);
        canopy*=(1.-smoothstep(1090.,1680.,p.y+110.*coarse))*(1.-rock*.54)*(1.-smoothstep(.1,.6,v.color.g));
        float3 woodland=mix(float3(.113,.226,.142),float3(.254,.372,.179),stands);
        woodland+=v.color.b*float3(.22,.22,.31);
        float crowns=noise2(p.xz/16.)*.6+noise2(p.xz/7.)*.4;
        c=mix(c,woodland*(.7+.55*crowns),canopy);
        c*=1.+.21*coarse+.12*grain;
    } else if(k==36) {
        float wave=noise2(p.xz*float2(.25,.78)+cam.eye.w*.2);
        float3 creek=mix(float3(.048,.161,.16),float3(.241,.428,.437),.44+.38*wave+.18*grain);
        c=creek+float3(.25,.21,.18)*pow(wave,7.);
    } else if(k==37) {
        c*=.96+.3*grain+.21*coarse+.13*noise2(p.xz/2.);
    } else if(k==1||k==2||k==12||k==14||k==19) {
        if(abs(n.y)<.3) {
            float2 span=float2(side?v.size.z:v.size.x,v.size.y);
            float2 pitch=k==2?float2(1.77,3.72):k==12?float2(3.42,3.05):float2(2.91,3.32);
            float2 q=(wall/span+float2(.5,0))*max(float2(1),round(span/pitch));
            float2 frame=(k==2?float2(.468,.412):float2(.259,.3))-abs(fract(q)-.5);
            float aa=clamp(dist*.000176,.009,.48);
            float mask=smoothstep(-aa,aa,min(frame.x,frame.y));
            float3 glass=mix(float3(.085,.142,.19),float3(.38,.526,.615),random2(floor(q))*.48+max(.0,-ray.y)*.42);
            c=mix(c,glass,mask);
            ao=.71+.29*smoothstep(0.,6.,v.local.y);
        }
    } else if(k>=23 && k<=25) {
        c=mix(c,float3(.9,.89,.84),smoothstep(.4,.485,abs(fract(wall.x/2.34)-.5)));
    } else if(k==9) {
        ao=.63+.61*saturate(v.local.y/v.size.y);
        c*=1.+.36*grain;
    } else if(k==4||k==20||k==39) {
        c*=1.+.24*coarse+.18*grain;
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
    } else if(k>=28 && k<=33) {
        float x=abs(v.local.x),edge=v.size.x*.5;
        float wear=fract(v.local.z/10.);
        float fade=1.-smoothstep(360.,1050.,dist);
        c*=1.+.07*grain;
        if(k==28) c*=1.+.24*grain-.15*smoothstep(.5,.9,x)*(1.-smoothstep(1.,1.6,x));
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
        if(fract(v.local.z*1.26)<.39)c*=.54;
        if(abs(abs(v.local.x)-.82)<.109)c=float3(.85,.82,.74);
    }
    float3 indirect=float3(.465,.535,.649)*(.85+.15*n.y);
    float3 direct=float3(.86,.801,.689)*lit*max(0.,dot(n,sun));
    c*=ao*(indirect+direct);
    if(k==10) {
        float2 q=p.xz/float2(6.,1.61)+cam.eye.w*float2(.27,-.62);
        float f=noise2(q)-.5,b=noise2(q*.49+4.3)-.5;
        float3 r=reflect(ray,normalize(float3(.145*f,1,.172*b)));
        c=mix(float3(.106,.315,.375)+.06*f+.03*b,skyColor(r),.076+.56*pow(1.-saturate(-ray.y),3.));
        c=(c+float3(1,.83,.54)*pow(max(0.,dot(r,sun)),270.))*(.58+.42*lit);
    }
    float haze=max(smoothstep(9400.,13800.,dist),1.-exp(-dist*mix(.000119,.000049,smoothstep(650.,2100.,cam.eye.y))));
    return float4(mix(c,skyColor(ray),haze),1);
}
