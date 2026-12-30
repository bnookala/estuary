#include <metal_stdlib>
using namespace metal;

// The unrolled projection is the same as World.metal. The output depth is
// reverse infinite Z, valid ground has depth 5 / forwardMetres, sky clears to 0.
struct Camera {
    float4 right, up, forward;
    float4 tile;        // tile centre relative to eye, stored pitch, drawn pitch
    float4 lod;         // transition ends, focal length in pixels, far-only
    float4 pattern;     // same folded world coordinates as the close-up pass
};
struct Node { float height; uchar4 land, city; };
struct Fields { float h; float4 land, city; };
struct Terrain {
    float4 clip [[position]];
    float3 rel;
    float2 point, gradient;
    float4 land, city;
};
Fields readNode(device const Node* data,int2 p,constant Camera& cam) {
    int pitch=int(cam.tile.z);
    Node s=data[p.y/pitch*(32768/pitch+1)+p.x/pitch];
    float2 xz=cam.tile.xy+(float2(p)-16384.);
    return {s.height-dot(xz,xz)/12742000.,float4(s.land)/255.,float4(s.city)/255.};
}
// Collapse odd samples onto the same diagonal used by the parent. Include
// curvature before interpolation so a finer neighbour has the same edge.
Fields morph(Fields a,device const Node* data,int2 p,int step,float t,constant Camera& cam) {
    int2 odd=p & step;
    if (t<=0. || !any(odd!=0)) return a;
    int2 d=odd*int2(1,-1);
    Fields b=readNode(data,p-d,cam), c=readNode(data,p+d,cam);
    return {mix(a.h,(b.h+c.h)*.5,t),mix(a.land,(b.land+c.land)*.5,t),mix(a.city,(b.city+c.city)*.5,t)};
}
vertex Terrain horizonVertex(uint id [[vertex_id]],device const Node* data [[buffer(0)]],
                             constant Camera& cam [[buffer(1)]]) {
    int step=int(cam.tile.w), side=32768/step+1;
    int2 p=int2(id%side,id/side)*step;
    // A collinear T junction still leaves pinholes after raster rounding.
    // Agree on one edge pitch per 512 m segment, then collapse any excess
    // boundary vertices. Adjacent squares share all surviving endpoints.
    if (p.x==0 || p.x==32768 || p.y==0 || p.y==32768) {
        float2 start=cam.tile.xy+float2(p & ~511)-16384.;
        float range=length(float3(start,cam.right.w));
        int edge=range>=cam.lod.y ? 512 : range>=cam.lod.x ? 256 : 128;
        p=(p/edge)*edge;
    }
    float2 local=float2(p)-16384., xz=cam.tile.xy+local;
    Fields f=readNode(data,p,cam);
    float d=length(float3(xz,cam.right.w));
    if (step==128) f=morph(f,data,p,128,smoothstep(.65,1.,d/cam.lod.x),cam);
    // When a 128 m tile spans BOTH transitions, project its odd vertices
    // directly onto the 512 m parent plane in the outer transition.
    float t=smoothstep(.65,1.,d/cam.lod.y);
    if (step<512 && t>0.) {
        int2 q=min(p/512,int2(63))*512;
        float2 u=float2(p-q)/512.;
        int sign=1;
        if(u.x+u.y>1.) { q+=512; u=1.-u; sign=-1; }
        Fields a=readNode(data,q,cam),b=readNode(data,q+int2(512*sign,0),cam),c=readNode(data,q+int2(0,512*sign),cam);
        float w=1.-u.x-u.y;
        f.h=mix(f.h,a.h*w+b.h*u.x+c.h*u.y,t);
        f.land=mix(f.land,a.land*w+b.land*u.x+c.land*u.y,t);
        f.city=mix(f.city,a.city*w+b.city*u.x+c.city*u.y,t);
    }
    float3 rel=float3(xz.x,f.h-cam.right.w,xz.y);
    float4 clip=float4(dot(cam.right.xyz,rel),dot(cam.up.xyz,rel),5.,dot(cam.forward.xyz,rel));
    // Shading uses the surveyed slope rather than the triangle normal.
    int stride=int(cam.tile.z), width=32768/stride+1;
    int at=(p.y/stride)*width+p.x/stride;
    int left=min(p.x,256)/stride,right=min(32768-p.x,256)/stride;
    int top=min(p.y,256)/stride,bottom=min(32768-p.y,256)/stride;
    float dx=(data[at-left].height-data[at+right].height)/float((left+right)*stride);
    float dz=(data[at-top*width].height-data[at+bottom*width].height)/float((top+bottom)*stride);
    return {clip,rel,local*cam.pattern.zw+cam.pattern.xy,float2(dx,dz),f.land,f.city};
}

float hash(float2 st) {
    float3 a=fract(st.xyx*float3(.1031,.11369,.13787));
    a+=dot(a,a.yzx+19.19);
    return fract((a.x+a.y)*a.z);
}
float noise(float2 p) {
    float2 v=floor(p),q=fract(p);
    q=q*q*(3.-2.*q);
    return mix(mix(hash(v),hash(v+float2(1,0)),q.x),mix(hash(v+float2(0,1)),hash(v+1.),q.x),q.y);
}
float2 turn(float2 p,float a) { return p*cos(a)+float2(-p.y,p.x)*sin(a); }
float lane(float2 q,float2 px) {
    float2 f=abs(fract(q+.5)-.5);
    float2 v=saturate((.036+.5*px-f)/max(.001,px))*min(1.,.072/max(.001,px));
    return mix(max(v.x,v.y),.14,smoothstep(.32,1.,max(px.x,px.y)));
}

struct Surface { float4 color [[color(0)]]; float depth [[depth(any)]]; };
fragment Surface horizonSurface(Terrain v [[stage_in]],constant Camera& cam [[buffer(1)]],
                                texture2d<float> close [[texture(0)]],depth2d<float> depth [[texture(1)]],
                                texture2d<float> mask [[texture(2)]]) {
    float2 p=v.point;
    float slant=length(v.rel), r=length(v.rel.xz);
    if (r>cam.up.w) discard_fragment();
    float eye=cam.right.w;
    float3 ray=v.rel/slant;
    float h=v.rel.y+eye+r*r/12742000.;
    float3 n=normalize(float3(v.gradient.x,1.,v.gradient.y));
    float slope=length(n.xz);
    float px=slant/cam.lod.z;
    float coarse=noise(p/113.)-.5;
    float stands=.55*noise(p/405.)+.29*(coarse+.5)+.16*noise(p/42.);
    float lush=v.land.x+.21*coarse+.18*(noise(p/442.)-.5);
    float3 meadow=mix(float3(.595,.597,.34),float3(.16,.32,.175),smoothstep(.28,.62,lush));
    float2 farm=turn(p,.188)/float2(288,181);
    farm+=float2(1.18,.93)*(float2(noise(p/1030.),noise(p.yx/743.))-.5);
    farm.x+=hash(float2(floor(farm.y),21.))*1.86+.08*sin(farm.y*1.15);
    float crop=mix(hash(floor(farm)),.5,smoothstep(48.,150.,px));
    float field=v.city.w*(1.-smoothstep(.04,.23,slope))*smoothstep(5.,23.,h);
    float3 c=mix(meadow,mix(float3(.36,.45,.234),float3(.79,.683,.392),crop),field);
    float grove=smoothstep(.45,.71,stands+.14*(lush-.5))*(1.-field);
    c=mix(c,mix(float3(.113,.226,.142),float3(.254,.372,.179),stands),grove);
    c=mix(c,float3(.48,.447,.399)+.21*coarse,smoothstep(.20,.66,slope));
    c=mix(c,float3(.84,.71,.46),smoothstep(.12,.81,v.land.y));
    float winter=v.land.z+.24*coarse+.18*(stands-.5)-.29*slope;
    c=mix(c,float3(.75,.831,.902)+.10*coarse,smoothstep(.17,.83,winter));

    // Block and corridor frequencies are visual proxies, never route data.
    float district=noise(p/523.)-.5;
    float density=smoothstep(.08,.85,v.city.x+.23*district+.12*coarse)*(1.-smoothstep(.09,.26,slope));
    float2 bend=float2(noise(p/2250.),noise(p.yx/1930.))-.5;
    float2 q=turn(p,.21)/float2(166,120)+1.1*bend;
    float2 width=fwidth(q);
    float street=lane(q,width);
    float avenue=lane(q*.22,width*.22);
    float block=hash(floor(q));
    float detail=1.-smoothstep(.28,1.1,max(width.x,width.y));
    float grain=(noise(p/25.)-.5)*(1.-smoothstep(12.,56.,px));
    float3 paving=mix(float3(.263,.328,.204),float3(.509,.484,.459),density);
    paving+=.25*grain+.15*detail*(block-.5)+.09*v.city.y;
    c=mix(c,mix(paving,float3(.335,.346,.35),street*.71+avenue*.23),density);
    c*=1.+.21*coarse;
    float3 sun=float3(.5683,.6820,-.4603);
    c*=1.+clamp(dot(n.xz,normalize(sun.xz))*2.9,-.26,.21)*smoothstep(.008,.055,slope);
    c*=float3(.465,.535,.649)*(.85+.15*n.y)+float3(.86,.801,.689)*max(0.,dot(n,sun));
    constexpr sampler linearMask(coord::pixel,filter::linear,address::clamp_to_edge);
    float2 uv=(v.rel.xz-cam.tile.xy+16384.)/128.;
    float wet;
    if(cam.tile.z==128.) {
        wet=mask.sample(linearMask,2.*uv+.5).r;
        if (r>27000.) {
            uint2 xy=min(uint2(uv),uint2(255))*2;
            float2 f=fract(min(uv,float2(255.99998)));
            float a=mix(mask.read(xy).r,mask.read(xy+uint2(2,0)).r,f.x);
            float b=mix(mask.read(xy+uint2(0,2)).r,mask.read(xy+2).r,f.x);
            wet=mix(wet,mix(a,b,f.y),smoothstep(27000.,36000.,r));
        }
    } else wet=mask.sample(linearMask,uv+.5).r;
    float water=mix(smoothstep(.19,.69,wet+.11*coarse),wet,smoothstep(32.,152.,px));
    float3 sea=mix(float3(.106,.315,.375),float3(.65,.78,.88),.076+.48*pow(1.-saturate(-ray.y),3.));
    c=mix(c,sea,water);
    float scatter=noise(p/34.);
    float bulbs=smoothstep(.55,.92,scatter+.15*coarse);
    float bulbsAvg=mix(bulbs,.19,smoothstep(16.,70.,px));
    float line=street+.59*avenue;
    float lights=density*density*(1.-water)*(.013+.032*v.city.z+.068*v.city.y+
        .04*line+.19*bulbsAvg*(.25+.75*block)+.48*line*bulbsAvg);
    float4 surface=float4(c,lights);
    float outZ=v.clip.z;

    // The current detailed renderer uses ordinary depth, clear=1. Only its
    // guaranteed disk participates, including global sea and inland water.
    if (cam.lod.w==0. && r<21000.) {
        uint2 at=uint2(v.clip.xy);
        float z=depth.read(at);
        if (z<1.) {
            float forward=130000./(26000.-z*25995.);
            float nearR=forward*length(ray.xz)/dot(ray,cam.forward.xyz);
            float weight=1.-smoothstep(9100.,13400.,nearR);
            // The original study gave the near surface zero emission.
            // The renderer now supplies opacity in its alpha channel.
            surface=mix(surface,float4(close.read(at).rgb,0.),weight);
            outZ=mix(outZ,5./forward,weight);
        }
    }
    if (cam.forward.w>0.) {
        float a=exp(-.000012*slant)*(1.-smoothstep(min(85000.,8.*eye),cam.up.w,r));
        surface=float4(mix(float3(.82,.88,.95),surface.rgb,a),1.);
    }
    return {surface,outZ};
}
