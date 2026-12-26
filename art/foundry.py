"""Parametric Blender workshop. Local +Y is north, +Z is up.
Keep each asset separate, with its pivot at pavement or mounting height.
Export the actual triangulation and surface groups of the editable objects.
"""
from pathlib import Path
import bpy, json, math, random
import numpy as np
from math import sin, cos, tau
root = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.image_settings.file_format='PNG'
scene.unit_settings.system='METRIC'
scene.render.film_transparent=True
scene.render.engine='BLENDER_EEVEE'
rng = random.Random(3317)
colors = ['#c69156','#323c43','#eee8d9','#5a6c74','#c1b7a4','#5e503b','#719147','#34492e','#c24f2d','#ffe4a1','#90938c']
colors.extend(['#182d40','#f47230','#4175a2','#40bbae','#af8e67','#2d495d','#4f7584','#202c3a','#d6ccb7'])
mats=[]
for i,c in enumerate(colors):
    mat=bpy.data.materials.new(['Tint','Rubber','Ivory','Glazing','Stone','Oak','Canopy','Evergreen','Signal','Lamp','Alloy','Navy','Orange','Ocean','Lagoon','Teak','Cabin glass','Balcony','Portholes','Canvas'][i])
    mat.diffuse_color=tuple((int(c[j:j+2],16)/255)**2.2 for j in [1,3,5])+(1,)
    mats.append(mat)
# Four octaves of tileable value noise. Separate coarse, grain and fine channels.
sz=512
def octave(n):
    grid=np.random.default_rng(342+n).random((n,n))
    a=np.arange(sz)*n/sz
    i=a.astype(int)
    f=a-i
    f=f*f*(3-2*f)
    def interp(t):
        return (1-f)*t[:,i]+f*t[:,(i+1)%n]
    return interp(interp(grid).T).T
atlas=bpy.data.images.new('Aggregate • repeat',width=sz,height=sz,alpha=True)
atlas.colorspace_settings.name='Non-Color'
atlas.pixels.foreach_set(np.stack([.59*octave(6)+.27*octave(15)+.14*octave(32),
                                  .55*octave(48)+.3*octave(96)+.15*octave(192),
                                  octave(sz),np.ones((sz,sz))],axis=2).astype('f').ravel())
atlas.filepath_raw=str(root/'aggregate.png')
atlas.file_format='PNG'
atlas.save()
atlas.pack()
mats[0].use_nodes=True
nodes=mats[0].node_tree.nodes
tex=nodes.new('ShaderNodeTexImage')
tex.image=atlas
tex.location=(-570,-100)
objlist=[]
def start():
    global vs,fs,slots
    vs,fs,slots=[],[],[]
def face(coords,m=0):
    fs.append(list(range(len(vs),len(vs)+len(coords))))
    vs.extend(coords)
    slots.append(m)
def loft(rings,m=0,cap=None):
    face(rings[0][::-1],m)
    for lower,upper in zip(rings,rings[1:]):
        for i in range(len(lower)):
            face([lower[i-1],lower[i],upper[i],upper[i-1]],m)
    face(rings[-1],m if cap is None else cap)
def rect(x,y,z,w,d):
    return [(x-w/2,y-d/2,z),(x+w/2,y-d/2,z),(x+w/2,y+d/2,z),(x-w/2,y+d/2,z)]
def box(x,y,z,w,d,h,m=0,top=None):
    loft([rect(x,y,z,w,d),rect(x,y,z+h,w,d)],m,top)
def tube(x,y,z,r,h,m=0,n=8,taper=1):
    loft([[(x+u*r*cos(tau*i/n),y+u*r*sin(tau*i/n),alt) for i in range(n)] for u,alt in [(1,z),(taper,z+h)]],m)
def save(name):
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(vs,[],fs)
    mesh.update()
    for mat in mats: mesh.materials.append(mat)
    for poly,slot in zip(mesh.polygons,slots): poly.material_index=slot
    obj=bpy.data.objects.new(name,mesh)
    scene.collection.objects.link(obj)
    obj.location=(len(objlist)%6*1.8,-(len(objlist)//6)*1.8,0)
    objlist.append(obj)
    start()
start()
box(0,0,0,1,1,1)
save('block')
face(rect(0,0,0,1,1))
save('surface')
tube(0,0,0,.5,1,0,16)
save('drum')
tube(0,0,0,.5,1,0,10,.012)
save('spire')
for k in [1,.48,0]:
    a,b,c,d=rect(0,0,0,1,1)
    e,f=(-k/2,0,1),(k/2,0,1)
    face([a,b,f,e] if k else [a,b,e])
    face([b,c,f],4 if k==1 else 0)
    face([c,d,e,f] if k else [c,d,e])
    face([d,a,e],4 if k==1 else 0)
    face([d,c,b,a],1)
    save({1:'gable',.48:'hip',0:'pyramid'}[k])
for i in range(5):
    a,b,c,d=rect(0,-.4+i*.2,0,1,.2)
    e,f=(-.5,c[1],1),(.5,c[1],1)
    face([a,b,f,e])
    face([b,c,f],10)
    face([c,d,e,f],3)
    face([d,a,e],10)
save('sawtooth')
box(0,0,.08,1,1,.83,10)
for x in [-.24,.24]:
    tube(x,0,.91,.198,.076,1,12)
    tube(x,0,.985,.048,.015,4)
for j in range(5): box(0,-.501,.20+.12*j,.88,.01,.047,1)
save('chiller')
box(0,0,.86,1,1,.14,0)
box(0,0,.79,.98,.98,.07,2)
for x in [-.41,.41]:
    box(x,-.38,0,.052,.078,.83,2)
    box(x,-.38,0,.087,.115,.28,4)
box(0,0,0,1,1,.08,4)
save('porch')
loft([rect(0,0,.28,1,1),rect(0,.35,1,1,.3)])
box(0,-.47,0,1,.06,.28)
for j in range(5):box(-.45+.2*j,-.505,.04,.072,.012,.19,2)
save('awning')
box(0,0,0,1,1,1,1)
box(0,-.52,.07,.78,.08,.85,3)
for x in [-.36,0,.36]: box(x,-.57,.06,.029,.042,.89,10)
box(0,-.58,.78,.78,.044,.023,10)
save('lobby')
for x in [-.38,.38]:
    for y in [-.29,.29]: box(x,y,0,.065,.10,.49,1)
    box(x,.36,.35,.056,.11,.65,1)
for y in [-.32,0,.32]: box(0,y,.45,1,.27,.065,5)
for z in [.61,.84]: box(0,.39,z,1,.11,.16,5)
save('bench')
tube(0,0,0,.11,.09,1)
tube(0,0,.08,.059,.90,1,7,.62)
box(0,-.25,.966,.09,.58,.026,1)
box(0,-.59,.948,.18,.36,.049,1)
box(0,-.6,.94,.155,.30,.012,9)
save('lamp')
for typ in ['saloon','van','coach','railcar']:
    long=typ in ('coach','railcar')
    box(0,0,.13,.98,.985,.37,0)
    if not long:
        length=.62 if typ=='saloon' else .91
        loft([rect(0,.02,.50,.96,length),rect(0,.04,.92,.78,length-.18)],3)
        box(0,.04,.92,.79,length-.176,.07)
        for x in [-.44,.44]: box(x,.02,.5,.055,.031,.43)
        if typ=='van':box(0,.247,.45,.98,.46,.53)
    else:
        box(0,0,.5,.97,.98,.36,3)
        for n in range(11):
            box(0,-.465+n*.093,.46,1,.012,.43)
        box(0,0,.86,.99,.99,.09,2)
        for y in [-.3,.3]:box(0,y,.95,.64,.18,.05,10)
    for x in [-.44,.44]:
        for y in [-.33,.33]:box(x,y,0,.15,.13 if not long else .067,.32,1)
        box(x*.8,-.495,.29,.19,.021,.11,9)
        box(x*.8,.495,.29,.19,.021,.11,8)
    save(typ)
loft([[(-.4*s,.49*s,h),(-.49*s,-.18*s,h),(0,-.5*s,h),(.49*s,-.18*s,h),(.4*s,.49*s,h)] for s,h in [(.73,0),(1,.44)]],2,4)
box(0,.04,.44,.7,.53,.15)
box(0,.065,.59,.59,.41,.24,3)
box(0,.065,.83,.75,.5,.08,2)
tube(0,.17,.91,.018,.09,1)
save('launch')
# Trees have paired levels. Finer crowns keep the same trunk and centre.
def clump(x,y,z,r,h,n,m=0):
    rings=[]
    for ht,rad in [(-1,.16),(-.42,.93),(.34,1),(.93,.35)]:
        rings.append([(x+r*rad*cos(a)*rng.uniform(.78,1.11),y+r*rad*sin(a)*rng.uniform(.78,1.11),z+h*(ht+rng.uniform(-.11,.11))) for a in [tau*i/n for i in range(n)]])
    loft(rings,m)
for fine in [False,True]:
    tube(0,0,0,.038,.56,5,6,.55)
    if fine:
        for j in range(21):
            a=tau*j/21
            height=rng.uniform(.41,.86)
            reach=.39 if height<.69 else .273
            clump(reach*cos(a),reach*sin(a),height,.137,rng.uniform(.11,.193),5)
        clump(0,0,.718,.325,.30,8)
        for j in range(7):
            a=tau*j/7
            clump(.29*cos(a),.29*sin(a),rng.uniform(.47,.68),.22,rng.uniform(.19,.30),6)
    else: clump(0,0,.63,.49,.36,6)
    save('elm' if fine else 'crown')
    tube(0,0,0,.044,.76,5,6,.46)
    for j in range(6 if fine else 2):
        k=j/(5 if fine else 1)
        tube(0,0,.1+.49*k,.50-.25*k,.55-.135*k,0,11 if fine else 6,.025)
    save('fir' if fine else 'spruce')
# Standing seam warehouse bays, ribbed intermodal boxes and water towers.
box(0,0,0,.98,.97,.97)
for j in range(11): box(-.47+.094*j,0,0,.027,1,.99)
for y in [-.48,.48]:box(0,y,.94,1,.04,.06,10)
save('container')
for x in [-.25,.25]:
    for y in [-.25,.25]:box(x,y,0,.061,.061,.48,1)
tube(0,0,.42,.5,.47,5,14)
for z in [.45,.64,.85]:tube(0,0,z,.511,.018,1,14)
tube(0,0,.89,.52,.11,0,14,.02)
save('cistern')
# Foreground furniture and figures in local space. The runtime swings the
# lower limbs about the hips. Both legs share a continuous time sample.
box(0,0,.43,.68,.79,.36,0)
for s in [-1,1]:
    box(s*.405,0,.43,.164,.55,.317,0)
    box(s*.405,0,.375,.155,.48,.071,4)
    box(s*.192,0,.054,.29,.57,.41,1)
    box(s*.192,-.1,.003,.31,.75,.065,5)
tube(0,0,.78,.16,.064,4)
tube(0,-.007,.824,.247,.132,4,9)
tube(0,.015,.922,.258,.07,5,9,.70)
save('walker')
tube(0,0,0,.068,.09,1)
tube(0,0,.07,.017,.89,5)
tube(0,0,.28,.254,.035,5,14)
tube(0,0,.76,.5,.21,0,10,.056)
for x,y in [(0,.34),(0,-.34),(.34,0),(-.34,0)]:
    tube(x,y,0,.029,.16,1,5)
    box(x,y,.16,.141,.14,.03,5)
    box(x*1.17,y*1.17,.18,.12,.07,.14,5)
save('parasol')
box(0,0,0,1,1,.59,4)
box(0,0,.59,.92,.87,.37,0)
box(0,0,.96,.83,.74,.04,0)
save('planter')
box(0,0,0,1,.99,.83,5)
box(0,0,.83,1,1,.12,1)
box(0,0,.95,.7,.76,.05,10)
for i in range(6):box(-.41+i*.16,-.508,.12,.055,.06,.64,1)
save('bin')
# Rail gantry and paired contact wires are instanced on the viaduct.
for x in [-.46,.46]:
    box(x,0,0,.022,.22,1,10)
    box(x,0,0,.039,.42,.11,1)
box(0,0,.91,.96,.18,.042,10)
for x in [-.22,.22]:
    tube(x,0,.785,.015,.144,1,6)
    box(x,0,.764,.21,.055,.028,1)
save('gantry')

# Arcaded frontage, with real rounded openings below the masonry spandrels.
for i in range(5):
    x=-.48+i*.24
    box(x,0,0,.04,.68,.74)
    box(x,0,0,.053,.78,.112,4)
    box(x,0,.65,.059,.81,.072,4)
for i in range(4):
    x=-.36+i*.24
    for j in range(8):
        a=math.pi*j/8
        b=math.pi*(j+1)/8
        def arc(t):
            return (x+.11*cos(t),.7+.217*sin(t))
        x0,z0=arc(a)
        x1,z1=arc(b)
        face([(x1,-.35,z1),(x0,-.35,z0),(x0,-.35,.99),(x1,-.35,.99)])
        face([(x0,.35,z0),(x1,.35,z1),(x1,.35,.99),(x0,.35,.99)])
        face([(x0,-.35,z0),(x1,-.35,z1),(x1,.35,z1),(x0,.35,z0)],4)
box(0,0,.945,1,1,.055)
save('arcade')
# Narrow glazed bays above a projecting podium slab.
box(0,0,0,1,1,.1,2)
for i in range(7):box(i*.16-.48,0,.1,.012,.85,.84,10)
box(0,-.39,.14,1,.08,.43,3)
box(0,-.45,.57,1,.085,.052,2)
box(0,0,.94,1,1,.06,2)
save('balustrade')
# An arched train hall, oriented along local X.
for j in range(12):
    def span(t,x):
        return (x,.49*cos(t*math.pi/12),.28+.7*sin(t*math.pi/12))
    a,b,c,d=span(j,-.5),span(j,.5),span(j+1,.5),span(j+1,-.5)
    face([a,b,c,d],3 if 3<j<8 else 0)
    face([d,c,b,a],1)
    for x in [-.49,-.25,0,.25,.49]:
        X,Y,Z=span(j,x)
        X1,Y1,Z1=span(j+1,x)
        face([(X-.008,Y,Z+.02),(X+.008,Y,Z+.02),(X1+.008,Y1,Z1+.02),(X1-.008,Y1,Z1+.02)],2)
for x in [-.49,-.25,0,.25,.49]:
    for y in [-.47,.47]:box(x,y,0,.014,.027,.31,10)
save('trainhall')
# Fan palm and an angular field of reeds.
tube(0,0,0,.032,.83,5,7,.57)
for i in range(11):
    a=tau*i/11
    def frond(d,w,h):
        return (d*cos(a)-w*sin(a),d*sin(a)+w*cos(a),h)
    tip=frond(.47,0,.59+.25*(i%3)/3)
    A=frond(0,0,.78)
    B=frond(.239,-.071,.94-.05*(i%4))
    C=frond(.25,0,.997-.05*(i%4))
    D=frond(.239,.071,.94-.05*(i%4))
    for tri in [[A,B,C],[A,C,D],[B,tip,C],[C,tip,D]]:
        face(tri,0 if i%3 else 6)
        face(tri[::-1],7)
save('fanpalm')
for j in range(17):
    t=j*2.39996
    x,y=.39*cos(t)*j/17,.39*sin(t)*j/17
    v=[(x-.048,y,0),(x+.044,y,0),(x+.11*sin(t),y+.1*cos(t),.42+.58*(j%6)/5)]
    face(v,0);face(v[::-1],6)
save('reeds')
# An open terrace with solar collectors and concrete parapets.
box(0,0,0,1,1,.13,4)
for side in [-1,1]:
    box(.485*side,0,.12,.026,1,.7)
    box(0,.485*side,.12,1,.027,.7)
for j in [-.26,0,.26]:
    for i in [-.31,-.102,.106]:
        loft([rect(i,j,.15,.195,.164),rect(i,j+.021,.43,.195,.159)],10,11)
box(.332,.24,.13,.18,.24,.87,2)
save('roofplant')

# Vessel meshes retain metre coordinates in the data. Scale only their workshop display.
fleet_source=root/'fleet.py'
marine={}
exec(compile(fleet_source.read_text(),str(fleet_source),'exec'),marine)
first=len(objlist)
marine['vessels'](face,loft,rect,box,tube,save)
for asset in objlist[first:]:
    scale=1.46/max(asset.dimensions)
    asset.scale=(scale,)*3
    asset['units']='metres'
    asset['waterline']=0.0
# Serialize unit-space attributes. The viewer scales instances in metres.
def export(objects):
    data={}
    for ob in objects:
        m=ob.data
        m.calc_loop_triangles()
        pts=[]
        for t in m.loop_triangles:
            nx,ny,nz=t.normal
            for i in t.vertices:
                x,y,z=m.vertices[i].co
                pts.extend(round(q,5) for q in (x,z,-y,nx,nz,-ny,t.material_index))
        data[ob.name]=pts
    (root/'parts.json').write_text(json.dumps(data,separators=(',',':')))
export(objlist)
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            view=area.spaces.active
            view.shading.color_type='MATERIAL'
            view.region_3d.view_location=(4.5,-3.3,.4)
            view.region_3d.view_distance=15
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'Estuary.blend'),compress=True)
print(len(objlist),'parts exported')
