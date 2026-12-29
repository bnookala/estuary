#!/usr/bin/env python3
"""Extract directly from the Window Seat workspace using only Python 3.9+.

Run python3 -B extract.py /path/to/window-seat OUTPUT_DIRECTORY.
Use a trusted checkout. This runs tools/fleet.py and parses the local GLBs.
All distances are metres. Hull points are (aft of nose, port of centreline).
Door sill estimates refer to painted livery door outlines on the neutral
full GLB. No actual bridge connector or tow socket is implied.
"""
from pathlib import Path
import ast
import base64
import copy
import zlib
import json
import math
import re
import runpy
import struct
import sys

root = Path(sys.argv[1]).resolve()
out = Path(sys.argv[2]).resolve()
out.mkdir(parents=True, exist_ok=True)
fleet = runpy.run_path(str(root/'tools/fleet.py'))['fleet']
catalog = json.loads((root/'models/catalog.json').read_text())['aircraft']
native = {p['id']: p for p in json.loads((root/'Apple/Native/World/Catalogue.json').read_text())['fleet']}
assert set(fleet) == set(catalog) == set(native)

def save(name, payload):
    temp = out/(name+'.tmp')
    temp.write_text(json.dumps(payload, indent=2, allow_nan=False)+'\n')
    temp.replace(out/name)

def rounded(p):
    return [round(v, 5) for v in p]

def convex(points):
    # Two-dimensional monotone chain. Include actual lights and winglets.
    points = sorted(set(points))
    def edge(seq):
        stack = []
        for p in seq:
            while len(stack)>1:
                (a,b), (x,y) = stack[-2:]
                if (x-a)*(p[1]-b) - (y-b)*(p[0]-a)>0:
                    break
                stack.pop()
            stack.append(p)
        return stack[:-1]
    return [rounded(p) for p in edge(points)+edge(reversed(points))]

def components(pts):
    xmin,ymin,zmin = [min(p[i] for p in pts) for i in range(3)]
    xmax,ymax,zmax = [max(p[i] for p in pts) for i in range(3)]
    return dict(min=rounded([xmin,ymin,zmin]),max=rounded([xmax,ymax,zmax]),
                span=round(zmax-zmin,5),length=round(xmax-xmin,5),height=round(ymax-ymin,5))

class Silhouette:
    """Plan projection of indexed triangles, separate from all collision tests."""
    def __init__(self, ppm=9, side=80):
        self.factor = ppm
        self.size = side*ppm
        self.rows = [bytearray(self.size) for _ in range(self.size)]

    def draw(self, vertices, indices):
        xy = [(x*self.factor,z*self.factor+self.size/2) for x,_,z in vertices]
        n = self.size
        for i in range(0,len(indices),3):
            a,b,c = [xy[j] for j in indices[i:i+3]]
            for y in range(max(0,math.ceil(min(a[1],b[1],c[1])-.5)), min(n,math.ceil(max(a[1],b[1],c[1])-.5))):
                cut = [u+(r-u)*(y+.5-v)/(s-v) for (u,v),(r,s) in ((a,b),(b,c),(c,a)) if (v<=y+.5)!=(s<=y+.5)]
                if len(cut) == 2:
                    l,h = max(0,round(min(cut))),min(n,round(max(cut)))
                    if l<h: self.rows[y][l:h] = b'\xff'*(h-l)

    def png(self):
        def chunk(key,data):
            return struct.pack('>I',len(data))+key+data+struct.pack('>I',zlib.crc32(key+data))
        header = struct.pack('>IIBBBBB',self.size,self.size,8,0,0,0,0)
        raw = b''.join(b'\0'+row for row in self.rows)
        image = b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',header)+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')
        return 'data:image/png;base64,'+base64.b64encode(image).decode()

class Glb:
    def __init__(self, file):
        raw = file.read_bytes()
        magic,version,size,n,tag = struct.unpack_from('<4sIII4s',raw)
        assert magic == b'glTF' and version == 2 and size == len(raw) and tag == b'JSON'
        self.d = json.loads(raw[20:20+n])
        size,tag = struct.unpack_from('<I4s',raw,20+n)
        assert tag == b'BIN\0'
        self.bin = memoryview(raw)[28+n:28+n+size]
        self.mask = Silhouette() if file.parent.name=='aircraft' else None
        self.points = []
        self.wheels = []
        self.controls = set()
        self.steer = []
        self.main = []
        self.skin = []
        self.folded = []
        self.tips = []
        def visit(i,xyz,fold=None):
            node = self.d['nodes'][i]
            # Window Seat neutral hierarchies only use translations.
            assert not {'matrix','scale','rotation','skin'} & set(node)
            xyz = tuple(x+y for x,y in zip(xyz,node.get('translation',[0]*3)))
            d = node.get('extras',{})
            control = d.get('control')
            if control: self.controls.add(control)
            if control == 'wheels':
                self.wheels.append(dict(name=node['name'],center=rounded(xyz),radius=d['wheelRadius']))
            if control == 'steer':
                self.steer.append(d['degrees'])
            if control == 'mainSteer' and 'steerThreshold' in d:
                self.main.append(dict(name=node['name'],limit=d['degrees'],threshold=d['steerThreshold']))
            if control == 'fold':
                assert d['axisGLTF'] == [1,0,0] and abs(d['degrees']) == 90
                fold = (xyz,d['degrees']/90)
            if 'mesh' in node:
                for p in self.d['meshes'][node['mesh']]['primitives']:
                    local = self.access(p['attributes']['POSITION'])
                    indices = [v[0] for v in self.access(p['indices'])]
                    x,y,z = xyz
                    positions = [(x+dx,y+dy,z+dz) for dx,dy,dz in local]
                    points = [positions[j] for j in set(indices)]
                    self.points.extend(points)
                    if self.mask:
                        if fold: self.tips.append((positions,indices,fold))
                        else: self.mask.draw(positions,indices)
                    if fold:
                        (_,y0,z0),sign = fold
                        self.folded.extend((a,y0-sign*(c-z0),z0+sign*(b-y0)) for a,b,c in points)
                    else:
                        self.folded.extend(points)
                    if node.get('name')=='Fuselage' and self.d['materials'][p['material']]['name']=='Livery':
                        uv = self.access(p['attributes']['TEXCOORD_0'])
                        self.skin.append((positions,indices,uv))
            for k in node.get('children',[]): visit(k,xyz,fold)
        for k in self.d['scenes'][self.d['scene']]['nodes']: visit(k,(0,0,0))
        self.bounds = components(self.points)
        self.hull = convex((x,z) for x,_,z in self.points)

    def silhouettes(self):
        # Only projection masks vary. Separation tests retain the full hull.
        if not self.tips: return dict(mask=self.mask.png())
        masks = []
        for degrees in range(0,91,5):
            layer = copy.deepcopy(self.mask)
            for vertices,indices,((_,y,z),sign) in self.tips:
                angle = math.radians(degrees*sign)
                c,s = math.cos(angle),math.sin(angle)
                rotated = [(u,v,z+c*(w-z)+s*(v-y)) for u,v,w in vertices] if degrees else vertices
                layer.draw(rotated,indices)
            masks.append(layer.png())
        return dict(mask=masks[0],foldMasks=masks[1:])

    def access(self,i):
        a = self.d['accessors'][i]
        view = self.d['bufferViews'][a['bufferView']]
        assert view['buffer']==0 and 'sparse' not in a
        entry = struct.Struct('<'+{'SCALAR':'1','VEC2':'2','VEC3':'3'}[a['type']]+
                              {5121:'B',5123:'H',5125:'I',5126:'f'}[a['componentType']])
        assert view.get('byteStride',entry.size) == entry.size
        off = view.get('byteOffset',0)+a.get('byteOffset',0)
        return list(entry.iter_unpack(self.bin[off:off+a['count']*entry.size]))

    def port(self,u,v):
        for positions,indices,uv in self.skin:
            for i in range(0,len(indices),3):
                a,b,c = indices[i:i+3]
                x,y = uv[a]
                dx,dy = uv[b][0]-x,uv[b][1]-y
                ex,ey = uv[c][0]-x,uv[c][1]-y
                det = dx*ey-ex*dy
                if abs(det)<1e-15: continue
                r = ((u-x)*ey-(v-y)*ex)/det
                t = ((v-y)*dx-(u-x)*dy)/det
                if min(r,t,1-r-t)<-1e-6: continue
                p = [(1-r-t)*q+r*s+t*h for q,s,h in zip(positions[a],positions[b],positions[c])]
                if p[2]>0: return rounded(p)
        raise ValueError(f'Could not find painted door at UV {u,v}')

cabins = next(ast.literal_eval(a.value) for a in ast.parse((root/'tools/paint.py').read_text()).body
              if isinstance(a,ast.Assign) and getattr(a.targets[0],'id',None)=='cabins')

def port_doors(f,g):
    # tools/paint.py livery(), window and door dimensions, UV mapping.
    family = {'a21n':'a20n','b779':'b77w','b789rr':'b789','b744pw':'b744','b744rr':'b744','b748':'b744'}.get(f.key,f.key)
    zz,_,_,_,dz,dw,dh = cabins[family]
    doors = []
    for i,x in enumerate(f.doors):
        small = f.key in ('a20n','b38m','a223') and i not in (0,len(f.doors)-1)
        w,h,y = (.685,1.21,zz-.09) if small else (dw,dh,dz)
        if f.key == 'b779' and i == 3: w,h = .86,1.83
        if f.key in ('b77w','b779') and i == 0: w,h,y = 1.33,2.28,.51
        def on_skin(d): return g.port(x/f.L,.25+d/(2*math.pi*f.R))
        doors.append(dict(smallExit=small,width=w,height=h,center=on_skin(y),sill=on_skin(y-h/2)))
    return doors

models = []
for id,c in catalog.items():
    f = fleet[id]
    n = native[id]
    nx,mx,track,axles = c['gear']
    assert list(f.gear)==c['gear'] and f.L==c['length'] and f.B==c['span']
    assert n['noseWheel']==nx and n['span']==f.B and abs(n['reference']-.46*f.L)<1e-5
    models.append(dict(id=id,name=f.name,engine=f.e.name,length=f.L,span=f.B,diameter=f.D,height=f.H,axis=f.Z,
                       noseGear=nx,mainGear=mx,halfTrack=track,axles=axles,wheelbase=round(mx-nx,5),
                       doors=f.doors,reference=round(n['reference'],5),nativeWheelbase=round(n['reference']-nx,5),
                       rotate=n['rotate'],approach=n['approach'],wheelRadius=n['wheelRadius']))
for m in models:
    id = m['id']
    g = Glb(root/f'models/aircraft/{id}.glb')
    t = Glb(root/f'models/traffic/{id}.glb')
    assert not t.controls and g.steer==[-42.0]
    m.update(**g.silhouettes(),hull=g.hull,full=g.bounds,traffic=t.bounds,trafficHull=t.hull,
             controls=sorted(g.controls),wheels=g.wheels,steerLimit=abs(g.steer[0]),mainSteer=g.main,
             portDoors=port_doors(fleet[id],g))
    if 'fold' in g.controls: m['folded']=components(g.folded)
    print(id,m['full'],m['portDoors'][0],flush=True)
save('fleet.json',models)
ground = []
for id,c in json.loads((root/'models/ground.json').read_text())['ground'].items():
    g = Glb(root/f'models/ground/{id}.glb')
    ground.append(dict(id=id,name=c['name'],bounds=g.bounds,hull=g.hull,wheels=g.wheels,controls=sorted(g.controls),
                       native=('models/ground/'+id+'.glb' in (root/'WindowSeatNative.xcodeproj/project.pbxproj').read_text())))
save('ground.json',ground)

# Compare the web simulation's docking targets against the GLBs.
# This is metadata in aircraft axes, not a run of the web bridge animation.
maps = root/'data/maps'
types = (maps/'types.js').read_text()
web = json.JSONDecoder().raw_decode((maps/'models.js').read_text().split('const MODELS = ')[1])[0]
sizes = {k:int(v) for k,v in re.findall(r'^  (\w+): \{.*?need: (\d+),',types,re.M)}
for alt,base in re.findall(r'FLY\.(\w+) = \{ \.\.\.FLY\.(\w+),',types):
    sizes[alt] = sizes[base]
terminal = (maps/'terminal.js').read_text()
def anchor(name):
    match = re.search(r'const '+name+r' = \{([^}]+)\}', terminal)
    return {k:float(v) for k,v in re.findall(r'(\w+):\s*([0-9.]+)',match.group(1))}
front,sill,port = map(anchor, ['frontDoor','doorSill','doorPort'])
assert set(web) == set(front) == set(sill) == set(port) == set(sizes) == set(native)
assert 'T.ref-frontDoor[T.key]' in terminal and 'doorSill[T.key]' in terminal and 'doorPort[T.key]' in terminal
assert 'ref = 0.46 * M.len' in types and 'tipX: ref - w.le1 - 2' in types
mapping = []
for m in models:
    k=m['id']
    d=web[k]
    assert [d['len'],d['axis'],2*d['R'],d['span']] == [m['length'],m['axis'],m['diameter'],m['span']]
    x,y,z=m['portDoors'][0]['sill']
    target=rounded([front[k],sill[k],port[k]])
    mapping.append(dict(id=k,need=sizes[k],unfoldedSemiSpan=round(m['full']['span']/2,6),
                        bridgeTarget=target,paintedL1Sill=[x,y,z],
                        bridgeTargetMinusSill=rounded([target[0]-x,target[1]-y,target[2]-z]),
                        arrivalMarshaller=[-11,0],arrivalWalkers=[[round(d['wing']['le1']+2,4),side*(d['span']/2+3)] for side in (1,-1)]))
save('web.json',mapping)
