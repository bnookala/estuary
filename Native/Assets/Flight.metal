#include <metal_stdlib>
using namespace metal;

// The unrolled projection is the same as World.metal. The output depth is
// reverse infinite Z, valid ground has depth 5 / forwardMetres, sky clears to 0.
// Matches EstuaryLighting.Uniforms. Emission channels are windows, street
// lamps, vehicle lights, signals, then architectural and airfield fixtures.
struct Lighting { float4 direction, direct, ambient, horizon, zenith, emit, accent; };
struct Airfield { float4 x, z, axisX, axisZ, halfLength, halfWidth, turfFrame, turfBounds; };
struct Camera {
    float4 right, up, forward;
    float4 tile;        // tile centre relative to eye, stored pitch, vertex pitch / fragment lot flag
    float4 lod;         // transition ends, focal length in pixels, survey coverage
    float4 pattern;     // same folded world coordinates as the close-up pass
    float4 fade;        // horizontal fade start, city arrival weight, quadrant offset
    float4 cityAxis;    // street axes of the local metropolis
    float2 cityLOD;     // slant range in metres, zero end = automatic, negative = full
    float4 island;      // reclaimed airport centre and vector to the mainland
    float4 shore;       // first distance sample, inverse pitch and number of bridge spans
    float4 deckBounds;  // bridge rectangle in airport space
    Lighting lighting;
    Airfield airfield;
};
struct Node { float height; uchar4 land, city; };
struct Fields { float h; float4 land, city; };
struct Terrain {
    float4 clip [[position]];
    float3 rel;
    float2 point, gradient;
    float4 land, city;
    float coast;
};
Fields readNode(device const Node* data,int2 p,constant Camera& cam,int spacing=0) {
    int pitch=spacing==0 ? int(cam.tile.z):spacing;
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
vertex Terrain flightVertex(uint id [[vertex_id]],device const Node* data [[buffer(0)]],
                             device const Node* parent [[buffer(2)]],constant Camera& cam [[buffer(1)]]) {
    int step=int(cam.tile.w), side=16384/step+1;
    int2 p=int2(id%side,id/side)*step+int2(cam.fade.zw);
    // A collinear T junction still leaves pinholes after raster rounding.
    // Agree on one edge pitch per 512 m segment, then collapse any excess
    // boundary vertices. Adjacent squares share all surviving endpoints.
    if ((p.x&16383)==0 || (p.y&16383)==0) {
        float2 start=cam.tile.xy+float2(p & ~511)-16384.;
        float range=length(float3(start,cam.right.w));
        int edge=range>=cam.lod.y ? 512 : range>=cam.lod.x ? 256 : 128;
        p=(p/edge)*edge;
    }
    float2 local=float2(p)-16384., xz=cam.tile.xy+local;
    Fields f=readNode(data,p,cam);
    float d=length(float3(xz,cam.right.w));
    if (step==128) f=morph(f,data,p,128,smoothstep(.65,1.,d/max(1.,cam.lod.x)),cam);
    // When a 128 m tile spans BOTH transitions, project its odd vertices
    // directly onto the 512 m parent plane in the outer transition.
    float t=smoothstep(.65,1.,d/max(1.,cam.lod.y));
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
    // A shared coverage radius rolls outward as the flood surveys arrive.
    // At its boundary both meshes already follow the 512 m lattice.
    float hydro=1.-smoothstep(.66,1.,length(xz)/max(1.,cam.lod.w));
    float coast=0.;
    if (hydro<1.) {
        int2 q=min(p/512,int2(63))*512;
        float2 u=float2(p-q)/512.;
        int sign=1;
        if(u.x+u.y>1.) { q+=512; u=1.-u; sign=-1; }
        Fields a=readNode(parent,q,cam,512),b=readNode(parent,q+int2(512*sign,0),cam,512);
        Fields c=readNode(parent,q+int2(0,512*sign),cam,512);
        float w=1.-u.x-u.y;
        float4 base=a.land*w+b.land*u.x+c.land*u.y;
        coast=base.w;
        f.h=mix(a.h*w+b.h*u.x+c.h*u.y,f.h,hydro);
        f.land=mix(base,f.land,hydro);
        f.city=mix(a.city*w+b.city*u.x+c.city*u.y,f.city,hydro);
    }
    float3 rel=float3(xz.x,f.h-cam.right.w,xz.y);
    float4 clip=float4(dot(cam.right.xyz,rel),dot(cam.up.xyz,rel),5.,dot(cam.forward.xyz,rel));
    // Shading uses the surveyed slope rather than the triangle normal.
    int stride=int(cam.tile.z), width=32768/stride+1;
    int at=(p.y/stride)*width+p.x/stride;
    int span=max(stride,256);
    int left=min(p.x,span)/stride,right=min(32768-p.x,span)/stride;
    int top=min(p.y,span)/stride,bottom=min(32768-p.y,span)/stride;
    float dx=(data[at-left].height-data[at+right].height)/float((left+right)*stride);
    float dz=(data[at-top*width].height-data[at+bottom*width].height)/float((top+bottom)*stride);
    return {clip,rel,local*cam.pattern.zw+cam.pattern.xy,float2(dx,dz),f.land,f.city,coast};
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

float sampleMask(device const uchar* bits,int index) {
    return float((bits[index>>3]>>(index&7))&1);
}
float wetness(device const uchar* bits,float2 uv,int side,int stride) {
    uv=clamp(uv,0.,float((side-1)/stride));
    int2 a=min(int2(uv),int2((side-1)/stride-1));
    float2 f=uv-float2(a);
    int i=(a.x+side*a.y)*stride, j=i+side*stride;
    return mix(mix(sampleMask(bits,i),sampleMask(bits,i+stride),f.x),
               mix(sampleMask(bits,j),sampleMask(bits,j+stride),f.x),f.y);
}
float4 atmosphere(float3 color,float lights,float3 emission,float3 rel,constant Camera& cam) {
    // Hosts compositing the legacy surface apply the mask themselves.
    // Keep it independent of gains, even for a fully illuminated frame.
    if(cam.forward.w==0.) return float4(color,lights);
    color+=emission;
    if(cam.forward.w==2.) return float4(color,lights);
    float a=exp(-.000012*length(rel))*(1.-smoothstep(cam.fade.x,cam.up.w,length(rel.xz)));
    return float4(mix(cam.lighting.horizon.rgb,color,a),1.);
}

// Explicit near ranges guarantee the finest available representation
// regardless of zoom. Automatic keeps the projected-size filters.
float cityDetail(float slant,constant Camera& cam) {
    if(cam.cityLOD.y<0.) return 1.;
    if(cam.cityLOD.y==0.) return 0.;
    return 1.-smoothstep(cam.cityLOD.x,cam.cityLOD.y,slant);
}

// FlightLots stores sixteen two-bit codes per word in 1 km pages.
// Decode first so bilinear filtering can blend across pages and materials.
constant float3 lotCover[4] = {{0,0,0},{1,0,0},{0,1,0},{0,0,1}};
float3 lotSample(device const uint* lots,uint2 p) {
    uint base=lots[(p.y>>7)*32+(p.x>>7)];
    if (!base) return 0.;
    uint word=lots[base+(p.y&127)*8+((p.x&127)>>4)];
    return lotCover[(word>>((p.x&15)*2))&3];
}
float3 filteredLots(device const uint* lots,float2 local) {
    float2 uv=clamp((local+16384.)/8.-.5,0.,4095.);
    uint2 a=uint2(uv), b=min(a+1,4095u);
    float2 f=fract(uv);
    return mix(mix(lotSample(lots,a),lotSample(lots,uint2(b.x,a.y)),f.x),
               mix(lotSample(lots,uint2(a.x,b.y)),lotSample(lots,b),f.x),f.y);
}

// Analytic rows on the same axes and spacings as AirportPlan, without
// uploading the hundreds of individual lamps of the close-up model.
float rowLight(float along,float spacing,float footprint) {
    float d=abs(fract(along/spacing+.5)-.5)*spacing;
    float bulb=1.-smoothstep(0.,max(3.,footprint),d);
    return mix(bulb,.32,smoothstep(.25,.68,footprint/spacing));
}
float3 runwayLights(float2 q,float halfLength,float halfWidth,float2 pixel) {
    float end=halfLength-abs(q.x);
    if(end< -65. || abs(q.y)>255.) return 0.;
    float along=q.x+halfLength;
    float spread=clamp(pixel.y,4.,65.);
    float axis=1.-smoothstep(0.,spread,abs(q.y));
    float edge=1.-smoothstep(0.,spread,abs(abs(q.y)-halfWidth-1.8));
    // AirportLights fits whole centre and edge intervals to each strip.
    float len=2.*halfLength;
    float center=rowLight(along,len/round(len/15.24),pixel.x)*axis*smoothstep(0.,14.,end);
    float side=rowLight(along,len/ceil(len/60.),pixel.x)*edge*smoothstep(0.,55.,end);
    float3 glow=float3(1.,.965,.85)*(side+.65*center);
    float taxi=abs(q.y-173.);
    float blue=rowLight(along-80.,45.,pixel.x)*(1.-smoothstep(0.,spread,abs(taxi-14.5)));
    float green=rowLight(along-80.,15.,pixel.x)*(1.-smoothstep(0.,spread,taxi));
    glow+=(float3(.18,.42,.96)*blue+float3(.16,.76,.45)*green)*smoothstep(60.,80.,end);
    float threshold=1.-smoothstep(0.,clamp(pixel.x,4.,55.),abs(end));
    glow+=mix(float3(.16,.92,.44),float3(1.,.16,.07),step(halfWidth,abs(q.y)))*threshold*
          (1.-smoothstep(halfWidth,halfWidth*1.4,abs(q.y)));
    return glow*min(1.,11./spread);
}

fragment float4 flightSurface(Terrain v [[stage_in]],constant Camera& cam [[buffer(1)]],
                              device const uchar* mask [[buffer(0)]],
                              device const uint* lots [[buffer(2)]],
                              device const float4* decks [[buffer(3)]],
                              texture2d<float> atlas [[texture(0)]],
                              texture2d<float> seaWall [[texture(1)]]) {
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

    // Regional coverage remains under the compact survey while it streams.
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
    float4 city=0.;
    float3 lotsInView=0.;
    float weight=cam.fade.y*(1.-smoothstep(10400.,15400.,r));
    float2 local=v.rel.xz-cam.tile.xy;
    // Projected ground area catches grazing angles as well as resolution,
    // height and zoom. Take derivatives outside the non-uniform branch.
    float2 dx=dfdx(local), dy=dfdy(local);
    float footprint=sqrt(abs(dx.x*dy.y-dx.y*dy.x));
    if (!is_null_texture(atlas) && weight>0.) {
        constexpr sampler area(filter::linear,mip_filter::linear,address::clamp_to_edge);
        // Preserve subpixel coverage across mip levels. Keep the procedural
        // base in vacant areas and feather the very edge of each survey.
        float edge=16384.-max(abs(local.x),abs(local.y));
        weight*=smoothstep(0.,90.,edge);
        // Keep mainland grass below the survey. Its alpha would otherwise
        // count as developed land and generate rows of roofs and lights.
        float4 bounds=cam.airfield.turfBounds;
        if (bounds.x>0.) {
            float4 frame=cam.airfield.turfFrame;
            float2 grid=float2(dot(local,frame.zw),dot(local,float2(-frame.w,frame.z)));
            float2 beyond=max(abs(grid-frame.xy)-bounds.xy,0.);
            float margin=length(beyond)*(1.+.35*coarse+.13*grain);
            float turf=(1.-smoothstep(bounds.z,bounds.w,margin))*weight;
            // Match World.metal's distant turf. Coarse variation follows
            // the survey below, so only add the finer grain here.
            c=mix(c,float3(.366,.447,.212)+.053*grain,turf);
            density*=1.-turf;
        }
        city=atlas.sample(area,local/32768.+.5)*weight;
        c=c*(1.-city.a)+city.rgb;
        // The 32 m survey stores average cover. Break up long rows only
        // where the lens can resolve individual lots. Anchor the pattern
        // to the district, averaging it away before it starts to shimmer.
        float resolve=city.a*density*(1.-smoothstep(6.,19.,px));
        float automatic=(1.-smoothstep(6000.,12000.,r))*(1.-smoothstep(9.,18.,max(px,footprint)));
        float nearLots=cam.tile.w*(cam.cityLOD.y==0. ? automatic : cityDetail(slant,cam));
        if (nearLots>0.) {
            float3 cover=filteredLots(lots,local);
            lotsInView=cover*(weight*nearLots);
            // Preserve the district's tint as lots merge into the 32 m survey.
            float3 tint=city.rgb/max(city.a,.01);
            float variation=hash(floor(local/28.));
            tint=mix(tint,float3(dot(tint,float3(.30,.59,.11))),.22);
            float3 roofs=saturate(tint*(1.04+.54*variation)+.043);
            float3 shade=float3(.125,.18,.118)+.10*grain;
            float3 roads=float3(.247,.261,.27);
            float coverage=dot(cover,float3(1.));
            float3 ink=shade*cover.x+roofs*cover.y+roads*cover.z;
            c+=(ink-c*coverage)*(weight*nearLots);
            resolve*=1.-nearLots*coverage;
        }
        if (resolve>0.) {
            float2 parcel=float2(dot(local,cam.cityAxis.xy),dot(local,cam.cityAxis.zw));
            parcel/=float2(27.,33.);
            parcel.x+=hash(float2(7.,floor(parcel.y)));
            float2 id=floor(parcel), at=fract(parcel)-.5;
            float variation=hash(id), style=hash(id+117.);
            float2 footprint=float2(.32,.33)+float2(style-.5,variation-.5)*.23;
            float2 inset=(footprint-abs(at))*float2(27.,33.);
            float roof=saturate(.5+min(inset.x,inset.y)/max(px,1.));
            float3 clay=mix(c,float3(.63,.27,.16),.35);
            float3 paint=style>.85 ? clay : style<.14 ? float3(.26,.46,.55) : c;
            paint*=.78+.64*variation+.32*step(0.,at.x);
            float3 yard=mix(c*.76,float3(.13,.29,.115),.5+.36*grain);
            c=mix(c,mix(yard,paint,roof),resolve);
        }
    }
    c*=1.+.21*coarse;
    constant Lighting& light=cam.lighting;
    float3 sun=light.direction.xyz;
    float2 bearing=sun.xz/max(.001,length(sun.xz));
    float raking=saturate(1.25*light.direct.g);
    c*=1.+raking*clamp(dot(n.xz,bearing)*2.9,-.26,.21)*smoothstep(.008,.055,slope);
    c*=light.ambient.rgb*(.85+.15*n.y)+light.direct.rgb*max(0.,dot(n,sun));
    float hydro=1.-smoothstep(.66,1.,r/max(1.,cam.lod.w));
    float wet=v.coast;
    if (cam.tile.z<512. && hydro>0.) {
        float2 uv=(local+16384.)/128.;
        float w;
        if(cam.tile.z==128.) {
            float t=smoothstep(.75,1.,r/max(1.,cam.lod.x));
            w=wetness(mask,2.*uv,513,1);
            if(t>0.) w=mix(w,wetness(mask,uv,513,2),t);
        } else w=wetness(mask,uv,257,1);
        wet=mix(wet,w,hydro);
    }
    float water=mix(smoothstep(.19,.69,wet+.11*coarse),wet,smoothstep(32.,152.,px));
    float3 waterLight=light.ambient.rgb+light.direct.rgb*max(0.,sun.y);
    float3 sky=mix(light.horizon.rgb,light.zenith.rgb,.30);
    float3 sea=mix(float3(.101,.292,.335)*waterLight,sky,.076+.48*pow(1.-saturate(-ray.y),3.));
    sea+=light.direct.rgb*.21*pow(saturate(dot(reflect(ray,float3(0,1,0)),sun)),180.);
    if (!is_null_texture(seaWall)) {
        // All terrain pitches use the parent's distance field. Address it
        // in airport coordinates, independently of the city atlas fade.
        float2 shore=normalize(cam.island.zw), across=float2(shore.y,-shore.x);
        float2 d=local-cam.island.xy;
        float2 q=float2(dot(d,across),dot(d,shore));
        float2 texel=(q-cam.shore.xy)*cam.shore.z+.5;
        float aa=clamp(.5*max(length(dx),length(dy)),.8,110.);
        if (all(texel>=0.) && all(texel<float2(seaWall.get_width(),seaWall.get_height()))) {
            constexpr sampler wall(coord::pixel,filter::linear,address::clamp_to_edge);
            float edge=seaWall.sample(wall,texel,level(0.)).r*256.;
            water=mix(smoothstep(-aa,aa,edge),water,smoothstep(160.,250.,edge));
            float rim=1.-smoothstep(4.,9.+aa,abs(edge));
            c=mix(c,float3(.54,.56,.51)*waterLight,rim*min(1.,10./aa));
        }
        c=mix(c,sea,water);
        // A road deck plus, on detached strips, the few taxiway and
        // service spans. Resolve narrow paving before it reaches one pixel.
        if (all(q>=cam.deckBounds.xy-aa) && all(q<=cam.deckBounds.zw+aa)) {
            float ax=clamp(.5*(abs(dot(dx,across))+abs(dot(dy,across))),.8,110.);
            for (int i=0;i<int(cam.shore.w);++i) {
                float4 span=decks[i];
                float end=max(span.z-q.y,q.y-span.w);
                float offset=abs(q.x-span.x);
                if (end>=aa || offset>=span.y+ax) continue;
                float cross=saturate(min(span.y/ax,.5+(span.y-offset)/(2.*ax)));
                float cover=cross*saturate(.5-end/(2.*aa));
                float3 paving=float3(.29,.31,.32);
                if (span.y>22.) {
                    float strip=saturate(.5+(15.5-offset)/(2.*ax));
                    paving=mix(float3(.61,.63,.60),float3(.38,.40,.39),strip);
                }
                c=mix(c,paving*waterLight,cover);
                water*=1.-cover;
            }
        }
    } else {
        c=mix(c,sea,water);
    }
    float scatter=noise(p/34.);
    float bulbs=smoothstep(.55,.92,scatter+.15*coarse);
    float bulbsAvg=mix(bulbs,.19,smoothstep(16.,70.,px));
    float line=street+.59*avenue;
    float lights=density*density*(1.-water)*(.013+.032*v.city.z+.068*v.city.y+
        .04*line+.19*bulbsAvg*(.25+.75*block)+.48*line*bulbsAvg);
    lights+=city.a*(.028+.21*bulbsAvg)*(1.-water);
    if(cam.forward.w==0. || (light.emit.x+light.emit.y+light.accent.x+light.accent.y)==0.)
        return atmosphere(c,lights,0.,v.rel,cam);
    // At altitude lights are integrated over the pixel footprint. Resolve
    // the surveyed 8 m lots into their own channels as they become available.
    // Elsewhere the corridor and employment fields control the balance.
    float urban=density*density;
    float streetGlow=urban*(.032*v.city.z+line*(.04+.48*bulbsAvg));
    float windows=urban*.19*bulbsAvg*(.25+.75*mix(block,.5,1.-detail));
    float buildings=urban*(.013+.068*v.city.y);
    float survey=city.a*(.028+.21*bulbsAvg);
    float uncovered=1.-saturate(dot(lotsInView,float3(1.)));
    streetGlow=(streetGlow+survey*.40)*uncovered+lotsInView.z*(.073+.38*bulbsAvg);
    windows=(windows+survey*.46)*uncovered+lotsInView.y*(.037+.23*bulbsAvg);
    buildings=(buildings+survey*.14)*uncovered+lotsInView.y*(.021+.055*v.city.y);
    float3 emission=float3(1.,.681,.344)*streetGlow*light.emit.y+
                    float3(1.,.842,.594)*windows*light.emit.x+
                    float3(.76,.842,1.)*buildings*light.accent.x;
    if(cam.airfield.halfWidth.x>0. && weight>0.) {
        // Apply the reserve in each strip's own frame. Crosswind lamps
        // cannot erase another runway's lights at a shared intersection.
        float reserve=0.;
        float3 lamps=0.;
        for(int i=0;i<4;++i) {
            if(cam.airfield.halfWidth[i]<=0.) break;
            float2 delta=local-float2(cam.airfield.x[i],cam.airfield.z[i]);
            float2 u=float2(cam.airfield.axisX[i],cam.airfield.axisZ[i]);
            float2 across=float2(-u.y,u.x);
            float2 strip=float2(dot(delta,u),dot(delta,across));
            float halfLength=cam.airfield.halfLength[i];
            float2 edge=abs(strip-float2(0.,85.))-float2(halfLength+95.,175.);
            float gap=max(edge.x,edge.y);
            if(gap>=84.) continue;
            reserve=max(reserve,1.-smoothstep(0.,84.,gap));
            if(light.accent.y>0.) {
                float2 pixel=abs(float2(dot(dx,u),dot(dx,across)))+abs(float2(dot(dy,u),dot(dy,across)));
                lamps=max(lamps,runwayLights(strip,halfLength,cam.airfield.halfWidth[i],pixel));
            }
        }
        emission=emission*(1.-weight*reserve)+lamps*light.accent.y*weight;
    }
    return atmosphere(c,lights,emission*(1.-water),v.rel,cam);
}

struct Tower { float4 origin,size,color; };
struct TowerOut { float4 clip [[position]]; float3 rel; float4 color; float3 wall; };
// Only the roof and four sides of each skyline volume. No façade geometry.
vertex TowerOut towerVertex(uint id [[vertex_id]],uint inst [[instance_id]],
                            device const Tower* towers [[buffer(0)]],constant Camera& cam [[buffer(1)]]) {
    constexpr ushort corners[]={0,1,2,2,1,3};
    constexpr float2 ring[]={float2(-.5,-.5),float2(.5,-.5),float2(.5,.5),float2(-.5,.5)};
    Tower tower=towers[inst];
    float2 center=cam.tile.xy+tower.origin.xz;
    float slant=length(float3(center,cam.right.w-tower.origin.y));
    float pixels=tower.size.y*cam.lod.z/slant;
    float keep=cam.fade.y*max(smoothstep(.7,1.5,pixels),cityDetail(slant,cam))
        *(1.-smoothstep(12200.,15400.,length(center)));
    if(keep<=0.) return {float4(0,0,2,1),float3(0),float4(0),float3(0)};
    int face=id/6, i=corners[id%6];
    float2 q=face==4 ? float2(i&1,i>>1)-.5:ring[(face+(i&1))&3];
    float2 xz=center+turn(q*tower.size.xz,tower.origin.w);
    float h=tower.origin.y+(face==4||i>=2 ? tower.size.y*keep:-8.);
    float3 rel=float3(xz.x,h-cam.right.w-dot(xz,xz)/12742000.,xz.y);
    float4 clip=float4(dot(cam.right.xyz,rel),dot(cam.up.xyz,rel),5.,dot(cam.forward.xyz,rel));
    constant Lighting& light=cam.lighting;
    float3 sun=light.direction.xyz;
    float3 shade=light.ambient.rgb+light.direct.rgb*max(0.,sun.y);
    float3 wall=0.;
    if(face!=4) {
        float2 normal=turn(ring[face]+ring[(face+1)&3],tower.origin.w);
        shade=.9*light.ambient.rgb+light.direct.rgb*(.17*max(0.,sun.y)+.65*max(0.,dot(normal,sun.xz)));
        float span=(face&1) ? tower.size.z:tower.size.x;
        // A stable offset decorrelates occupancy across towers and faces.
        float seed=floor(tower.color.a*317.)+float(face)*79.;
        wall=float3(float(i&1)*span+2.6*seed,h-tower.origin.y,1.);
    }
    return {clip,rel,float4(tower.color.rgb*shade,tower.color.a*keep*.34),wall};
}
fragment float4 towerSurface(TowerOut v [[stage_in]],constant Camera& cam [[buffer(1)]]) {
    if(cam.forward.w==0. || (cam.lighting.emit.x+cam.lighting.accent.x)==0.)
        return atmosphere(v.color.rgb,v.color.a,0.,v.rel,cam);
    // The same seeded office windows reduce to a coverage value once
    // glazing and spandrels fall below pixel size. Keep the roof separate.
    float2 q=v.wall.xy/float2(2.6,3.55);
    float2 size=fwidth(q);
    float2 frame=float2(.35,.33)-abs(fract(q)-.5);
    float2 opening=smoothstep(-.5*size-.001,.5*size+.001,frame);
    float occupied=step(.42,hash(floor(q)));
    float glazed=mix(opening.x*opening.y*occupied,.27,smoothstep(.28,.91,max(size.x,size.y)));
    float3 windows=float3(1.,.838,.567)*glazed*v.wall.z*3.1*cam.lighting.emit.x;
    float3 facade=float3(.72,.837,1.)*mix(.44,.085,v.wall.z)*cam.lighting.accent.x;
    return atmosphere(v.color.rgb,v.color.a,(windows+facade)*v.color.a,v.rel,cam);
}
