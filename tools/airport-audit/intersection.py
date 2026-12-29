"""Direct triangle test for the flagged Midfield simultaneous pair, using a vertical slice.
Run with python3 intersection.py /path/to/window-seat output-folder.
No animation or bend added to neutral models. Both assigned equal ground height.
"""
import json, math, struct, sys
from pathlib import Path

models = Path(sys.argv[1])/'models'
out = Path(sys.argv[2])
fleet = json.loads((out/'fleet.json').read_text())
field = next(f for f in json.loads((out/'sites.json').read_text())
             if f['sample'] and f['family']=='midfieldCore' and f['seed']==1848)
pair = [field['turns'][i] for i in (4,3)]

def pose(f,t):
    n = 2*t-f['start']
    a,b=f['frames'][int(n):int(n)+2]
    x,z,yaw,y=[q+(p-q)*(n-int(n)) for q,p in zip(a,b)]
    assert 0 < y < 1 and abs(a[2]-b[2]) < math.pi
    return dict(x=x,z=z,yaw=yaw)

def section(path,ref,poses):
    raw = path.read_bytes()
    size, = struct.unpack_from('<I',raw,12)
    d = json.loads(raw[20:20+size])
    binary = memoryview(raw)[28+size:]
    lines = [[],[]]
    def read(i):
        a = d['accessors'][i]
        v = d['bufferViews'][a['bufferView']]
        e = struct.Struct('<'+{'SCALAR':'1','VEC3':'3'}[a['type']]+{5121:'B',5123:'H',5125:'I',5126:'f'}[a['componentType']])
        assert v.get('byteStride',e.size)==e.size and 'sparse' not in a
        off = v.get('byteOffset',0)+a.get('byteOffset',0)
        return list(e.iter_unpack(binary[off:off+a['count']*e.size]))
    def visit(i,xyz):
        n=d['nodes'][i]
        assert not {'matrix','scale','rotation','skin'} & set(n)
        ox,oy,oz=xyz=tuple(a+b for a,b in zip(xyz,n.get('translation',[0]*3)))
        if 'mesh' in n:
            for prim in d['meshes'][n['mesh']]['primitives']:
                assert prim.get('mode',4)==4
                pos=prim['attributes']['POSITION']
                a=d['accessors'][pos]
                if max(abs(oz+a[k][2]) for k in ('min','max'))<30:continue
                indices=[j for j, in read(prim['indices'])]
                points=read(pos)
                for k,p in enumerate(poses):
                    c,s=math.cos(p['yaw']),math.sin(p['yaw'])
                    coords=[(p['x']+(ref-ox-x)*c+(oz+z)*s,oy+y,p['z']+619.5+(ref-ox-x)*s-(oz+z)*c) for x,y,z in points]
                    for q in range(0,len(indices),3):
                        a,b,h=[coords[j] for j in indices[q:q+3]]
                        if min(a[2],b[2],h[2])>=0 or max(a[2],b[2],h[2])<=0:continue
                        cut=[]
                        for u,v in ((a,b),(b,h),(h,a)):
                            if u[2]*v[2]<0:
                                cut.append(tuple(u[m]+(v[m]-u[m])*u[2]/(u[2]-v[2]) for m in (0,1)))
                        if len(cut)==2:lines[k].append((n.get('name',''),i,q//3,*cut))
        for c in n.get('children',[]):visit(c,xyz)
    for i in d['scenes'][d['scene']]['nodes']:visit(i,(0,0,0))
    return lines
def crossing(lines):
    for a,i,q,(x,y),(x2,y2) in lines[0]:
        dx,dy=x2-x,y2-y
        for b,j,w,(u,v),(u2,v2) in lines[1]:
            du,dv=u2-u,v2-v
            det=du*dy-dv*dx
            if abs(det)<1e-8:continue
            t,s=(du*(v-y)-dv*(u-x))/det,(dx*(v-y)-dy*(u-x))/det
            if 1e-5<min(t,s) and max(t,s)<.99999:
                yield dict(nodes=[a,b],nodeIDs=[i,j],triangles=[q,w],interiorParameters=[t,s],point=[x+t*dx,y+t*dy,-619.5])
cases=[]
for sub in ('traffic','aircraft'):
    for m in fleet:
        if m['full']['span'] < 61:continue
        path=models/sub/(m['id']+'.glb')
        assert path.exists()
        for t in (1558.5,1558.7):
            poses=[pose(f,t) for f in pair]
            lines=section(path,m['reference'],poses)
            hits=list(crossing(lines))
            cases.append(dict(file=str(path.relative_to(models)),reference=m['reference'],seconds=t,poses=poses,lines=list(map(len,lines)),hits=len(hits),example=hits[:1]))
            if hits:break
print(json.dumps(cases,indent=2))
