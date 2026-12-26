export const vertex=`
layout(location=0) in vec3 point;
layout(location=1) in vec4 face;
layout(location=2) in vec4 origin;
layout(location=3) in vec4 size;
layout(location=4) in vec4 pigment;
layout(location=5) in vec4 skew;
uniform mat4 view;
uniform float time;
out vec3 P,N,U,D,base;
flat out float variation;
flat out int kind;
const vec3 palette[20]=vec3[20](vec3(1),vec3(.18,.20,.22),vec3(.93,.91,.85),vec3(.23,.33,.38),
    vec3(.73,.685,.61),vec3(.34,.26,.18),vec3(.36,.47,.28),vec3(.18,.28,.21),
    vec3(.73,.24,.11),vec3(1.,.84,.56),vec3(.59,.61,.60),
    vec3(.088,.168,.25),vec3(.978,.402,.116),vec3(.25,.46,.64),vec3(.18,.74,.78),
    vec3(.69,.58,.433),vec3(.156,.29,.362),vec3(.224,.371,.432),vec3(.106,.174,.234),vec3(.826,.793,.689));
void main(){
  mat2 turn=mat2(cos(origin.w),sin(origin.w),-sin(origin.w),cos(origin.w));
  D=size.xyz;
  U=point*D;
  if(size.w==21.){
    float stepPhase=time*6.48+pigment.w*39.;
    U.z+=sign(point.x)*max(.0,.435-point.y)*.63*sin(stepPhase);
    U.y+=.045*abs(cos(stepPhase));
  }
  P=U;
  P.x+=mix(skew.x,skew.y,point.x+.5)*(point.z+.5);
  P.y+=skew.z*(point.z+.5);
  P.xz=turn*P.xz;
  P+=origin.xyz;
  vec3 normal=face.xyz/D;
  normal.z-=normal.y*skew.z/D.z;
  normal.xz=turn*normal.xz;
  N=normalize(normal);
  // Use the local normal before rotation to keep window pitch on all hulls.
  if(face.w>=16.&&face.w<=18.)D.x=abs(face.x)>.58?1.:0.;
  variation=pigment.w;
  int idx=int(face.w+.1);
  if(size.w==27.){
    base=vec3(float((idx>>16)&255),float((idx>>8)&255),float(idx&255))/255.;
    kind=27;
    gl_Position=view*vec4(P,1.);
    return;
  }
  base=idx==0?pigment.rgb:palette[idx];
  kind=idx==9?11:idx>=16&&idx<=18?idx+7:idx==0?int(size.w+.1):0;
  gl_Position=view*vec4(P,1.);
}`
export const skyVertex=`
out vec2 uv;
void main(){
 uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2)*2.-1.;
 gl_Position=vec4(uv,.9999999,1.);
}`
const atmosphere=`
uniform vec3 eye,sun;
uniform float day,amber,time;
uniform sampler2D grain;
vec3 skyColor(vec3 ray) {
  float h=clamp(ray.y,0.,1.);
  float v=max(0.,dot(ray,sun));
  vec3 horizon=mix(vec3(.154,.203,.301),mix(vec3(.855,.902,.96),vec3(1.,.779,.54),amber),day);
  vec3 zenith=mix(vec3(.026,.057,.115),mix(vec3(.24,.49,.73),vec3(.29,.418,.60),amber),day);
  vec3 air=mix(horizon,zenith,1.-exp(-h*3.7));
  return air+day*vec3(1.,.815,.52)*(.15*pow(v,9.)+.26*pow(v,110.)+1.2*pow(v,3000.));
}
`
export const skyFragment=atmosphere+`
in vec2 uv;
uniform vec3 forward,right,up;
out vec4 color;
void main(){
  vec3 ray=normalize(forward+uv.x*right+uv.y*up);
  vec3 c=skyColor(ray);
  vec2 st=ray.xz/(.03+max(.001,ray.y))*.036;
  float f=texture(grain,st).r*.65+texture(grain,st*2.5).g*.23+texture(grain,st*4.).g*.12;
  c=mix(c,vec3(1.,.967,.908),smoothstep(.51,.76,f)*.72*smoothstep(0.,.17,ray.y)*day);
  color=vec4(c,1.);
}`
export const fragment=atmosphere+`
in vec3 P,N,U,D,base;
flat in float variation;
flat in int kind;
uniform mat4 shadowVP,localVP;
uniform highp sampler2DShadow shadeMap,localMap;
uniform sampler2D reflection;
uniform vec2 screen;
uniform int mirrored,hasLocal;
out vec4 color;
float hash(vec2 p){
  vec3 v=fract(p.xyx*vec3(.1031,.11369,.13787));
  v+=dot(v,v.yzx+19.19);
  return fract((v.x+v.y)*v.z);
}
float shade(highp sampler2DShadow tex,vec3 p,float scale){
  vec2 d=vec2(scale,scale*.42);
  return .25*(texture(tex,p+vec3(d,0))+texture(tex,p-vec3(d,0))
             +texture(tex,p+vec3(-d.y,d.x,0))+texture(tex,p+vec3(d.y,-d.x,0)));
}
float shadow(vec3 n){
  vec3 st=(shadowVP*vec4(P+n*.48+sun*.41,1.)).xyz*.5+.5;
  vec3 nearST=(localVP*vec4(P+n*.122+sun*.105,1.)).xyz*.5+.5;
  float blend=hasLocal==1?1.-smoothstep(.44,.495,max(abs(nearST.x-.5),abs(nearST.y-.5))):0.;
  float lit=1.;
  if(blend<1.&&all(lessThan(abs(st.xy-.5),vec2(.5))))lit=shade(shadeMap,st,.52/4096.);
  if(blend>0.)lit=mix(lit,shade(localMap,nearST,.68/2048.),blend);
  return lit;
}
float band(float edge,float x,float aa){return 1.-smoothstep(edge-aa,edge+aa,abs(x));}
void main(){
  if(mirrored==1&&P.y< -3.1)discard;
  vec3 n=normalize(N),ray=P-eye;
  float range=length(ray);
  ray/=max(.01,range);
  vec3 c=base,emission=vec3(0),spec=vec3(0);
  float ao=1., faceSun=dot(n,sun);
  bool lateral=abs(U.x)/max(D.x,.01)>abs(U.z)/max(D.z,.01);
  float u=lateral?U.z:U.x,span=lateral?D.z:D.x;
  vec2 wall=vec2(u,U.y);
  vec2 surface=abs(n.y)>.6?P.xz:vec2(u,P.y);
  float aa=max(.012,range*.00042);
  vec3 flecks=texture(grain,surface/19.).rgb-.5;
  float coarse=texture(grain,P.xz/245.).r-.5;
  float micro=dot(flecks,vec3(.065,.125,.145));
  float lit=day>.03?shadow(n):0.;
  if(kind==26){
    float t=U.z/D.z+.5, side=abs(U.x)/D.x;
    float f=texture(grain,vec2(U.x,U.z-time*2.1)*.115).g;
    float ridge=abs(side-(.103+.34*t+.016*sin(t*29.-time*3.1)));
    float bow=exp(-43.*ridge);
    float prop=exp(-14.*side)*(1.-t);
    float opacity=(bow+prop)*(.2+f)*variation*(1.-t)*smoothstep(0.,.065,t);
    color=vec4(mix(vec3(.21,.32,.43),vec3(.898,.982,.99),day),opacity);
    return;
  }
  if(kind>=23&&kind<=25){
    float cell=abs(fract((D.x>.5?U.z:U.x)/(kind==24?2.61:1.62))-.5);
    float trim=smoothstep(.39,.48,cell);
    float seed=hash(floor(vec2(U.z+U.x,U.y)/vec2(2.61,3.21)));
    c=mix(base+seed*.064,vec3(.87,.89,.86),trim);
    if(kind==24)c+=.102*step(.89,fract(U.y*1.2));
    if(seed>.42)emission=vec3(1.,.81,.54)*(.63+seed*.26)*(1.-trim)*(1.-day);
  }
  if(kind==10){
    vec2 uv=gl_FragCoord.xy/screen;
    vec3 a=texture(grain,P.xz/vec2(92.,33.)+time*vec2(.002,-.003)).rgb-.5;
    vec3 b=texture(grain,P.zx/vec2(180.,235.)+time*vec2(.001,.0006)).rgb-.5;
    vec2 ripple=a.rg*.54+b.gr*.46;
    vec3 refl=texture(reflection,clamp(uv+ripple*vec2(.008,.032),vec2(.001),vec2(.999))).rgb;
    float f=pow(1.-clamp(-ray.y,0.,1.),3.);
    vec3 river=mix(vec3(.018,.074,.117),vec3(.156,.343,.379),day)*(.69+.31*lit);
    c=mix(river,refl,.22+.63*f)+day*(a.g*.051+b.g*.048+coarse*.069);
    vec3 normal=normalize(vec3(ripple.x*.28,1.,ripple.y*.38));
    c+=pow(max(dot(reflect(ray,normal),sun),0.),235.)*vec3(1.,.82,.55)*day;
    color=vec4(mix(c,skyColor(ray),max(smoothstep(9650.,13800.,length(P.xz-eye.xz)),1.-exp(-range*.000079))),1.);return;
  }
  if(kind==1||kind==2||kind==12||kind==14||kind==19) {
    if(abs(n.y)<.3){
      bool glass=kind==2, shop=kind==14, house=kind==12;
      vec2 pitch=vec2(glass?1.77:shop?2.48:house?3.42:2.93,glass?3.72:house?3.05:3.32);
      vec2 repeats=max(vec2(1.),floor(vec2(span,D.y)/pitch+.5));
      vec2 grid=(wall+vec2(span*.5,0.))*repeats/vec2(span,D.y);
      vec2 q=abs(fract(grid)-.5);
      vec2 frame=glass?vec2(.472,.409):shop?vec2(.41,.361):vec2(.245,.289);
      vec2 f=frame-q;
      float mask=min(f.x,f.y);
      float seed=hash(floor(grid)+variation*372.);
      float pane=smoothstep(-aa*.26,aa*.26,mask);
      float fine=1.-smoothstep(650.,2400.,range);
      if(kind==1){
        vec2 brick=wall/vec2(.48,.224);
        brick.x+=.5*mod(floor(brick.y),2.);
        c*=.91+.16*hash(floor(brick));
        c+=.092*(1.-smoothstep(.0,.054,min(fract(brick.x),fract(brick.y))))*(1.-smoothstep(22.,90.,range));
      }
      if(house)c*=1.-.14*step(.87,fract(U.y*5.))*(1.-smoothstep(48.,190.,range));
      if(!glass&&!shop)c=mix(c,vec3(.86,.833,.75),fine*.78*band(.024,mask,.01));
      vec3 ref=reflect(ray,n);
      vec3 paneColor=mix(vec3(.121,.164,.19),skyColor(ref)*.85,smoothstep(-.36,.48,ref.y+.15));
      paneColor*=.58+.32*seed+.13*hash(vec2(variation,floor(grid.y)));
      if(glass){
        paneColor=mix(paneColor,c,.37);
        c=mix(c,vec3(.22,.28,.32),.55);
        if(q.y>.454)c=base*.81;
        spec=vec3(.9,.86,.73)*pow(max(dot(ref,sun),0.),62.)*.6*day*lit;
      }else {
        paneColor*=.82;
        paneColor+=.17*step(.74,seed)*step(.45,fract(grid.y));
        paneColor+=.25*fine*max(band(.014,q.x,.009),band(.014,q.y,.009));
      }
      if(seed>(shop?.21:glass?.57:.61))emission=vec3(1.,.634+.244*seed,.313+.35*seed)*(.39+.64*seed)*pane*pow(1.-day,1.85);
      if(glass){
        float shine=clamp(U.y/D.y,0.,1.)*.21+.14;
        paneColor+=shine*vec3(.68,.814,.907);
        if(variation>.66&&fract(grid.x*.25)<.037)c=vec3(.79,.76,.69);
      }
      c=mix(c,paneColor,pane);
      c=mix(mix(base,paneColor,glass?.76:.31),c,fine);
      ao*=.7+.3*smoothstep(0.,min(D.y*.55,16.),U.y);
      if(!glass)c*=1.-.19*band(.023,fract(grid.y+.02)-.05,.02)*fine;
    }
  }else if(kind==22){
    vec2 dial=wall-vec2(0.,D.y*.5);
    float r=length(dial);
    c=vec3(.17,.20,.22);
    if(r<3.2){
      c=vec3(.94,.87,.68);
      if(r>2.55&&cos(12.*atan(dial.x,dial.y))>.92)c=vec3(.21);
      if((abs(dial.x)<.16&&dial.y>0.&&dial.y<2.47)||(abs(dial.y+dial.x*.53)<.13&&dial.x>0.&&dial.x<1.73))c=vec3(.13);
      emission=c*(1.-day);
    }
  }else if(kind==3){
    c*=1.+micro+(.08*fract(U.y*5.)-.05)*(1.-smoothstep(50.,240.,range));
  }else if(kind==4||kind==8||kind==20){
    vec3 g=texture(grain,P.xz/96.).rgb-.5;
    c*=1.+coarse*.35+dot(g,vec3(.149,.20,.35))+micro*1.32;
    if(kind==8){
      c*=1.+.066*sin((variation>.5?P.x:P.z)*2.36);
      c*=.91+.09*step(.28,fract(P.x*.026));
    }
    if(kind==20){
      float ridge=smoothstep(10.,520.,P.y);
      float grove=texture(grain,P.xz/1590.).r+coarse*.24;
      vec2 crop=floor((P.xz+vec2(.19,-.12)*P.zx)/vec2(265.,171.));
      vec3 meadow=mix(vec3(.41,.48,.243),vec3(.72,.632,.368),hash(crop));
      c=mix(c,meadow*(1.+micro*.88+g.g*.17),smoothstep(.46,.51,grove));
      vec3 woods=mix(vec3(.191,.274,.161),vec3(.157,.235,.203),ridge);
      c=mix(c,woods*(.94+coarse*.35+g.g*.57+micro),max(ridge,smoothstep(.49,.626,1.-grove)));
      c=mix(c,vec3(.48,.46,.41),smoothstep(.05,.47,1.-n.y));
    }
  }else if(kind==27){
    // Three continuous vertex fields encode moisture, aridity and snow.
    float moisture=base.r, dry=base.g, snow=base.b;
    vec2 t=P.xz;
    vec3 timber=texture(grain,t/663.).rgb-.5;
    float lush=moisture+timber.r*.19+coarse*.15;
    vec2 grid=mat2(.983,.184,-.184,.983)*t;
    grid+=14.*texture(grain,t/2700.).rg;
    vec2 farm=grid/vec2(288.,181.);
    float key=hash(floor(farm));
    vec2 border=abs(fract(farm)-.5);
    float strip=smoothstep(.477,.496,max(border.x,border.y));
    vec3 crops=mix(vec3(.356,.457,.216),vec3(.83,.71,.416),key);
    crops*=1.-.28*strip+.069*sin(grid.x*.76+key)*clamp(1.-range/3200.,0.,1.);
    float field=(1.-smoothstep(.006,.051,1.-n.y))*(1.-smoothstep(.49,.591,lush));
    field*=smoothstep(8.,27.,P.y)*(1.-smoothstep(350.,580.,P.y));
    vec3 meadow=mix(vec3(.57,.588,.314),vec3(.21,.34,.165),smoothstep(.22,.64,lush));
    c=mix(meadow,crops,field);
    c=mix(c,vec3(.143,.257,.194),smoothstep(.514,.62,lush+timber.g*.06));
    if(P.y<12.)c=mix(c,vec3(.475,.537,.248),smoothstep(.55,.73,moisture));
    float rock=smoothstep(.047,.34,1.-n.y+coarse*.165);
    vec3 stone=mix(vec3(.384,.364,.332),vec3(.64,.619,.569),timber.r+.48);
    c=mix(c,stone,rock);
    vec3 dune=mix(vec3(.885,.762,.522),vec3(.69,.365,.206),rock+.13*sin(P.y*.27));
    c=mix(c,dune,smoothstep(.12,.81,dry));
    if(P.y<2.)c=mix(c,vec3(.83,.745,.552),smoothstep(.11,.54,dry)*(1.-rock));
    float frost=smoothstep(.18,.74,snow+coarse*.25+.15*timber.r-.46*rock);
    c=mix(c,vec3(.85,.909,.971)*(1.-.18*strip*field),frost);
    c*=1.+dot(timber,vec3(.21,.18,.27))+.22*coarse+micro*1.75;
  }else if(kind==5){
    c*=.94+micro*.83+.1*coarse;
    float side=abs(U.x),along=U.z+D.z*.5;
    float s=1.-smoothstep(195.,730.,range);
    float wear=fract(side/3.65);
    c*=.94+.12*smoothstep(.06,.23,abs(wear-.5));
    float width=min(aa,.09);
    if(abs(U.z)<D.z*.5-6.8){
      float yellow=band(.073,side-.135,width);
      float line=band(.081,side-D.x*.5+.42,width);
      if(D.x>10.)line+=band(.084,side-3.63,width)*step(.59,fract(along/7.));
      c=mix(c,vec3(.88,.709,.34),s*yellow);
      c=mix(c,vec3(.864,.854,.81),s*line);
    }
    float bulb=abs(fract((along-17.)/38.+.5)-.5)*38.;
    float cone=length(vec2(bulb,side-D.x*.43));
    emission=vec3(1.,.595,.239)*pow(1.-day,1.7)*(.36*exp(-cone*.15)+.84*exp(-cone*.67)+.044);
    if(D.x<7.)emission*=.25;
  }else if(kind==6||kind==17){
    c*=1.+micro*.74+coarse*.122;
    vec2 joints=abs(fract(surface/3.2)-.5);
    c*=1.-.13*band(.006,min(joints.x,joints.y),.003)*(1.-smoothstep(25.,120.,range));
    if(kind==17){
      if(D.z>D.x){
        if(abs(U.x)>4.4)c+=.41*band(.024,fract(U.z/3.)-.5,.012);
      }else if(abs(U.z)<3.7)c+=.36*band(.024,fract(U.x/3.)-.5,.01);
    }
  }else if(kind==7){
    c*=1.+micro*2.;
    if(fract(U.z*1.26)<.39)c*=.54;
    if(abs(abs(U.x)-.82)<.109)c=vec3(.85,.82,.74);
  }else if(kind==9){
    ao*=.47+.56*clamp(U.y/D.y,0.,1.);
    float leaves=texture(grain,surface/6.).g-.5;
    c*=1.+micro*2.9+coarse*.24+leaves*.66;
    faceSun=faceSun*.67+.33;
  }else if(kind==11)emission=c*(1.-day)*1.7;
  else if(kind==13)c*=.91+.13*step(.45,fract(u*2.));
  else if(kind==15){if(fract(U.x*1.23)<.46)discard;}
  else if(kind==18){
    vec2 t=abs(U.xz);
    if(abs(t.x-11.89)<.095||abs(t.y-5.49)<.095 ||(abs(t.y-4.12)<.084&&t.x<11.89)||(t.y<4.12&&abs(t.x-6.4)<.08)||(t.y<.07&&t.x<6.4))c=vec3(.91);
  }
  c*=1.+micro*.44;
  vec3 warm=mix(vec3(1.,.932,.806),vec3(1.27,.755,.37),amber);
  vec3 ambient=mix(vec3(.144,.209,.315),vec3(.474,.546,.649),day)*(.84+.16*n.y);
  vec3 direct=day*warm*lit*max(0.,faceSun)*.864;
  c=c*(ambient+direct)*ao+emission+spec;
  float haze=1.-exp(-max(range-80.,0.)*mix(.000143,.000043,smoothstep(1100.,5200.,eye.y)));
  haze+=.135*smoothstep(2350.,5250.,range)*(1.-smoothstep(700.,3200.,eye.y));
  haze=max(haze,smoothstep(9650.,13800.,length(P.xz-eye.xz)));
  vec3 air=skyColor(ray);
  color=vec4(mix(c,air,clamp(haze,0.,1.)),1.);
}`
