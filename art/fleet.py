"""Estuary boat workshop. Geometry authored in metres around a shared waterline.
The bow is local +Y. Every fitting is exported in the same coordinates as its hull.
"""
from math import cos, sin, pi

def vessels(face,loft,rect,box,tube,save):
    # Material slots shared with foundry.py. Slots 11-19 are maritime finishes.
    paint,dark,white,glass,sand,teak,red,lamp,alloy=0,1,2,3,4,5,8,9,10
    navy,orange,blue,sea,deck,windows,balcony,portholes,awning=range(11,20)
    def hull(beam,length,depth,free,m=paint,y=0,x=0,blunt=False):
        # Section stations from transom to stem, with a flared sheer and a boot stripe.
        outline=[(-.5,.66),(-.46,.9),(-.3,1),(.22,1),(.32,.94),(.403,.71),(.47,.33),(.5,.045)]
        if blunt: outline=[(-.5,.69),(-.44,.98),(-.3,1),(.3,1),(.44,.98),(.5,.69)]
        def ring(z,w,l,flare=0):
            return [(x+s*beam*.5*k*w,y+t*length*l,z+max(0,t-.27)**2*free*flare)
                    for s,stations in [(1,outline),(-1,outline[::-1])] for t,k in stations]
        keel,boot=ring(-depth,.64,.88),ring(free*.13,.9,.965)
        upper=ring(free,1,1,0 if blunt else 1.45)
        loft([keel,boot],red)
        loft([boot,ring(free*.84,.995,.997),upper],m,deck)
        loft([ring(free*.855,1.003,.999),ring(free*.915,1.003,.999)],white if m!=white else navy)
    def cabin(x,y,z,w,d,h,m=white,glassmat=glass):
        box(x,y,z,w,d,h*.45,m)
        loft([rect(x,y,z+h*.45,w*.985,d*.99),rect(x,y-.05*d,z+h*.92,w*.92,d*.88)],glassmat)
        box(x,y-.04*d,z+h*.92,w*1.06,d*.99,h*.08,white)
    def mast(x,y,z,h):
        tube(x,y,z,.015*h,h,alloy,7,.55)
        box(x,y,z+.6*h,h*.5,h*.022,h*.022,alloy)
        box(x,y,z+.85*h,h*.33,h*.05,h*.05,white)
        box(x,y,z+h,h*.047,h*.047,h*.045,lamp)
    def rail(x,y,z,d,h=1,posts=5):
        box(x,y,z+h,.065,d,.065,white)
        for i in range(posts+1):box(x,y+d*(i/posts-.5),z,.055,.065,h,alloy)
    def lifering(x,y,z,r):
        # Solid cylindrical fenders and rubber central patch.
        tube(x,y,z,r,r*1.05,dark,9)
    def crew(x,y,z,coat=orange):
        # Seated at local deck height z, looking toward the bow.
        for sign in [-1,1]:
            box(x+.104*sign,y+.14,z,.157,.45,.155,navy)
            box(x+.104*sign,y+.3,z-.26,.147,.14,.33,navy)
            box(x+.216*sign,y+.04,z+.205,.11,.175,.393,coat)
            box(x+.216*sign,y+.19,z+.19,.115,.31,.119,alloy)
        loft([rect(x,y,z+.027,.32,.226),rect(x,y,z+.53,.42,.27)],coat)
        box(x,y,z+.29,.4,.278,.064,white)
        tube(x,y,z+.519,.087,.128,teak,7)
        tube(x,y+.016,z+.61,.133,.215,sand,9)
        tube(x,y,z+.777,.149,.109,navy,9,.62)
        box(x,y+.128,z+.785,.231,.169,.025,navy)
    # A little harbour launch and a runabout have different silhouettes.
    hull(2.45,6.4,.55,.74,blunt=True)
    box(0,0,.71,1.56,4,.075,teak)
    for y in [-1.4,.35,1.65]:box(0,y,.77,1.91,.28,.18,sand)
    box(0,-3.25,.04,.47,.52,1.05,navy)
    for side in [-1,1]:box(side*1.08,0,.74,.067,4.24,.14,white)
    tube(0,1.24,.75,.21,.39,blue)
    crew(.28,-1.4,.95)
    save('skiff')
    hull(2.86,8.6,.58,.94)
    box(0,-.7,.93,2.12,4,.22,teak)
    loft([rect(0,.35,1.14,2.3,1.4),rect(0,-.05,1.83,2.12,.87)],glass)
    for s in [-1,1]:
        box(s*.58,-1,1.11,.69,.59,.54,white)
        box(s*.46,-4.32,.03,.49,.57,1.03,navy)
    crew(-.58,-1,1.43)
    crew(.58,-1,1.43,blue)
    save('runabout')
    for rig in [False,True]:
        hull(3.98,13.5,1.83,1.18,white)
        cabin(0,.12,1.18,2.7,5.6,.92,teak)
        box(0,-4,1.17,2.46,2.92,.13,teak)
        tube(0,.38,1.75,.108,14.28,alloy,7,.45)
        box(0,-2.44,2.92,.145,5.8,.176,navy)
        for s in [-1,1]: rail(s*1.87,-.48,1.15,7.42,.56)
        if rig:
            crew(-.92,-3.76,1.55,red)
            box(-.92,-3.76,1.26,.48,1.39,.29,white)
            # Curved, double-sided mainsail and jib. Keep sail edges tied to the mast.
            for j,(end,height) in enumerate([(-5.2,15.89),(5.69,13.24)]):
                def cloth(u,v):
                    x=(1-v)*(sin(pi*u)*.64+u*(1.74 if j==0 else -.28))
                    y=.38+(1-v)*u*end
                    z=height*v+(1-v)*(3.15 if j==0 else 1.66+.92*(1-u))
                    return (x,y,z)
                for u in range(6):
                    for v in range(5):
                        corners=[cloth(u/6,v/5),cloth((u+1)/6,v/5),cloth((u+1)/6,(v+1)/5)]
                        if v<4: corners.append(cloth(u/6,(v+1)/5))
                        m=paint if j==0 and v==3 else white
                        face(corners,m);face(corners[::-1],m)
        save('sloop' if rig else 'yawl')
    hull(5.7,21,1.71,2.12,white)
    box(0,-1.6,2.1,5.16,15.8,.44,teak)
    cabin(0,-.65,2.53,4.86,12,2.51)
    cabin(0,.35,5.02,3.78,6.99,1.99)
    tube(0,-1,7,.49,.74,white,12,.62)
    mast(0,-2,7,2.93)
    for s in [-1,1]:
        rail(s*2.59,-.42,2.35,12,.74)
        box(s*2.86,0,1.17,.09,9.7,.34,navy)
    save('yacht')
    hull(8.65,23.8,3.35,2.66,blunt=True)
    box(0,-5,2.66,6.9,9.13,.29,teak)
    cabin(0,2.6,2.66,6.28,8.61,3.41,paint,windows)
    cabin(0,2.3,6.05,6.44,5.12,2.62,white,glass)
    for s in [-1,1]:
        tube(s*2.31,-2.53,2.66,.83,5.16,orange)
        tube(s*2.31,-2.53,7.82,.86,.91,dark)
        for i in range(5):lifering(s*4.11,i*4-8,1.47,.74)
        rail(s*3.62,1.6,2.71,10.8,.83)
    tube(0,-6,2.8,1.34,1.27,alloy,10)
    mast(0,1.2,8.67,4.9)
    save('tug')
    # Twin-hull commuter ferry, with double-ended control stations.
    for s in [-1,1]: hull(3.06,37,1.59,2.25,navy,x=s*4.03,blunt=True)
    box(0,0,1.76,11.6,35.44,.74,paint)
    box(0,0,2.5,10.74,29.1,3.13,white)
    box(0,0,3.25,10.96,29.3,1.85,windows)
    box(0,0,5.62,11.78,33.7,.32,paint)
    for s in [-1,1]:
        cabin(0,s*11.31,5.94,8.09,5.63,2.79,white,glass)
        rail(s*5.67,0,5.94,31.9,.98,10)
        for y in [-7,-3,1,5]:box(s*2.03,y,5.96,3.6,1.08,.77,sand)
        box(s*3.14,0,6.71,.156,16.6,.14,alloy)
        for y in [-7,0,7]:box(s*3.14,y,5.93,.085,.09,2.15,alloy)
    box(0,0,8.02,7.47,16.61,.24,paint)
    mast(0,0,8.27,3.12)
    for i in [-1,1]:
        for j in [-6,0,6]:box(i*5.52,j,2.51,.15,1.11,2.99,white)
        for j in range(-12,13,2):box(i*5.49,j,3.2,.1,.12,1.94,alloy)
        for j in [-14,14]:
            tube(i*4.96,j,5.93,.27,.93,orange)
            box(i*5.3,j,6.97,.26,1.46,.16,orange)
        for j in [-7,-3,1,5]:
            if i==-1 and j==1:continue
            crew(i*2.43,j,6.73,[blue,red,teak,sand,sea][(j*i)%5])
            if j!=5:crew(i*1.63,j,6.73,white if j>0 else navy)
    save('ferry')
    # Coaster with a flared bow, aft bridge, exhaust stack and cargo holds.
    hull(22,129,6.74,7.25,navy)
    for s in [-1,1]:
        rail(s*10.68,0,7.27,66,1,14)
        box(s*8.03,-41.2,7.26,1.25,13.7,9.6,white)
        tube(s*7.52,-41.1,17.3,.27,4.82,alloy)
    for i in range(4):
        box(0,-43,7.25+3.09*i,15.11,14.04,3.08,white)
        box(0,-43,9.15+3.09*i,15.4,14.22,.76,windows)
    cabin(0,-40.6,19.6,20.74,8,3.78,white,windows)
    box(0,-52.8,7.3,5.85,5.87,13.45,paint)
    box(0,-52.8,20.75,5.92,5.91,2.14,dark)
    mast(0,-41,23.37,9.65)
    mast(0,54,7.55,8.21)
    for i in range(6):
        box(0,-27+i*12.78,7.23,18.68,12.3,.75,alloy)
    save('coaster')
    # Coastal passenger liner. Long continuous balcony ribbons get individual
    # stateroom bays in the fragment shader. The upper terraces step back.
    hull(32.8,238,8.8,11.9,navy)
    for s in [-1,1]:
        for h in [6.8,9.15]:box(s*16.35,-9,h,.29,116,.77,portholes)
        rail(s*14.57,0,12.16,132,1,26)
    for i in range(9):
        y=-9.46+max(0,i-3)*2.06
        w=30.05-i*.24
        length=192-i*3.13
        z=11.89+i*3.21
        loft([rect(0,y,z,w,length),rect(0,y-.47,z+3.19,w,length-1.49)],white)
        box(0,y,z+1.27,w+.14,length-.77,1.45,balcony if i>=2 else windows)
        box(0,y,z+2.94,w+.54,length,.27,white)
    cabin(0,68.6,40.74,33.9,11.45,4.14,white,glass)
    for s in [-1,1]:
        for i in range(9):
            x=s*15.83
            y=-68+14.79*i
            box(x,y,18.42,3.61,12.3,.54,white)
            loft([rect(x,y,15.44,2.44,10.55),rect(x,y,16.9,3.43,11.74),rect(x,y,17.86,2.81,11.36)],orange,white)
            box(x,y,17.16,3.38,9.85,.36,glass)
            for q in [-1,1]:box(s*16.17,y+q*5.9,17.7,.19,.2,1.92,alloy)
        rail(s*13.62,1,40.8,141,1.24,32)
        for j in range(9):box(s*8.66,j*5-8,40.94,3.4,2.6,.59,sand)
    box(0,1,40.73,26.9,133,.26,deck)
    box(0,13,41,10.84,27,.35,white)
    box(0,13,41.36,9.74,25.74,.21,sea)
    for y in [-47,-30]:
        loft([rect(0,y,40.95,11.8,12),rect(0,y-2.3,52.3,10,9.5)],paint)
        box(0,y-2.4,52.3,10.16,9.7,2.5,navy)
        for x in [-2.1,2.1]:tube(x,y-2.6,54.8,1.33,1.93,dark)
    for x in [-6,6]:
        tube(x,45,41,1.15,3.61,alloy)
        loft([[(x+cos(a)*r,45+sin(a)*r,h) for a in [2*pi*j/12 for j in range(12)]]
              for r,h in [(1.14,44.5),(2.8,46.5),(2.73,48.65),(1.56,50.29),(.61,50.6)]],white)
    mast(0,59,41,15.42)
    for sign in [-1,1]:
        for y in [-105,-101,-97]:
            box(sign*7,y,11.91,1.85,2.44,1.21,white)
        for y in [92,99]:
            tube(sign*4.3,y,12,1.16,1.86,alloy)
        for j in range(4):
            box(sign*13.84,-10,41+j*.13,.44,59,.12,white)
    save('liner')
