"""Author the heightfield, stage centreline, soil maps and tileable surface data.
Only numpy, Pillow and the standard library. All units in metres.
"""
import math, sys
import numpy as np
from pathlib import Path
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets'/'valley'
OUT.mkdir(parents=True,exist_ok=True)
rng=np.random.default_rng(6408)
def sat(f):return np.clip(f,0,1)
def smooth(a,b,f):
    f=sat((f-a)/(b-a));return f*f*(3-2*f)
def mix(a,b,t):return a+(b-a)*t
def noise(x,z,scale,n=256):
    field=rng.normal(size=(n,n)).astype('f')
    u=x/scale;v=z/scale
    i=np.floor(u).astype('i');j=np.floor(v).astype('i')
    a=smooth(0,1,u-i);b=smooth(0,1,v-j)
    return mix(mix(field[j%n,i%n],field[j%n,(i+1)%n],a),mix(field[(j+1)%n,i%n],field[(j+1)%n,(i+1)%n],a),b).astype('f')
def save(name,*channels):
    pixels=(sat(np.stack(channels,axis=-1))*255+.5).astype('uint8')
    Image.fromarray(pixels).save(OUT/(name+'.png'))
def spline(ps,ds=1.5):
    # Hermite tangents weighted by segment length, keeping switchbacks smooth.
    results=[]
    for i,p in enumerate(ps):
        a,b,c,d=[ps[j%len(ps)] for j in range(i-1,i+3)]
        length=lambda v:np.linalg.norm(v[:2])
        m=(c-a)*length(c-b)/(length(c-b)+length(b-a))
        n=(d-b)*length(c-b)/(length(d-c)+length(c-b))
        for u in np.arange(max(2,round(length(c-b)/ds)))/max(2,round(length(c-b)/ds)):
            results.append(b+(m+((c-b)*3-2*m-n+((b-c)*2+m+n)*u)*u)*u)
    return np.array(results,dtype='f')

# x, z, elevation, half width. Travel north first, then east over the divide.
knots=np.array([
 (-154,228,9,4.1),(-154,195,9,3.4),(-149,163,8.4,3),(-153,137,6,2.9),
 (-177,113,3.8,2.7),(-183,89,1.9,2.7),(-182,73,0.38,3.2),(-181,65,-.27,3.5),(-181,59,-.31,3.7),
 (-183,51,.28,3.3),(-197,31,2.3,2.85),(-231,8,5.4,2.7),(-244,-22,7.7,2.65),
 (-230,-50,10.5,2.6),(-201,-50,13.2,2.4),(-178,-33,15.2,2.45),(-156,-37,17.9,2.6),(-149,-62,20,2.38),
 (-166,-93,22,2.35),(-200,-122,27,2.37),(-208,-148,29,2.4),(-185,-169,35,2.4),
 (-145,-170,40,2.45),(-121,-149,46,2.65),(-92,-141,51,2.6),(-73,-163,55,2.7),
 (-93,-198,60,2.8),(-76,-229,64,2.5),(-38,-240,66,2.55),(4,-232,67,2.65),
 (27,-207,67,2.7),(13,-188,65,2.55),(-16,-173,59.5,2.4),(-22,-146,53,2.6),
 (1,-126,49,2.65),(34,-128,46,2.47),(67,-161,44.7,2.5),(100,-181,41,2.45),
 (128,-176,38,2.48),(140,-143,36,2.5),(126,-100,31,2.5),(131,-71,27,2.5),
 (157,-63,24,2.5),(192,-90,21,2.8),(214,-89,20,2.8),(240,-53,18,3),
 (238,-14,16,3.3),(217,18,16,3),(186,24,14.5,2.7),(145,15,11.2,2.7),
 (128,36,7,2.5),(145,72,4.3,2.5),(180,89,3.6,2.8),(221,97,5,3),
 (244,128,6,3.1),(246,181,8.5,3.4),(232,231,10,3.35),(199,255,9,3.3),
 (134,266,9,3.25),(67,263,9,3.5),(-22,251,9,3.25),(-115,257,9,3.3),(-145,251,9,3.8)
],dtype='f')
pts=spline(knots)
D=np.linalg.norm(np.roll(pts,-1,axis=0)[:,:2]-pts[:,:2],axis=1)
station=np.cumsum(D)-D
print('Length',D.sum(),'m, peak grade',max(abs(np.roll(pts[:,2],-1)-pts[:,2])/D))
nodes=[int(np.argmin(np.linalg.norm(pts[:,:2]-p[:2],axis=1))) for p in knots]
print('stations',[(i,round(float(station[j]))) for i,j in enumerate(nodes)])
def landscape():
    n=1281
    q=np.linspace(-320,320,n,dtype='f')
    x,z=np.meshgrid(q,q)
    coarse=x[::16,::16];cz=z[::16,::16]
    acc=np.zeros_like(coarse);wt=acc.copy()
    for px,pz,y,width in pts[::4]:
        w=1/(((coarse-px)**2+(cz-pz)**2+540)/1500)**2.4
        acc+=w*y;wt+=w
    base=np.array(Image.fromarray(acc/wt).resize((n,n),Image.Resampling.BICUBIC))
    dist=np.full_like(x,1e5);s=np.zeros_like(x);track=s.copy();width=s.copy();lr=s.copy()
    for i,(a,b) in enumerate(zip(pts,np.roll(pts,-1,axis=0))):
        j,k=round((a[0]+320)*2),round((a[1]+320)*2)
        sel=np.s_[max(0,k-86):k+87,max(0,j-86):j+87]
        dx=x[sel]-a[0];dz=z[sel]-a[1]
        ux,uz,uy,uw=b-a
        t=sat((dx*ux+dz*uz)/(D[i]**2))
        d=np.hypot(dx-t*ux,dz-t*uz)
        near=d<dist[sel]
        dist[sel][near]=d[near]
        s[sel][near]=station[i]+t[near]*D[i]
        track[sel][near]=a[2]+uy*t[near]
        width[sel][near]=a[3]+uw*t[near]
        lr[sel][near]=np.sign((ux*dz-uz*dx)[near])*d[near]
    macro=noise(x,z,49);patch=noise(x,z,15);n5=noise(x,z,4.3);n1=noise(x,z,1.08);micro=noise(x,z,.56)
    h=base+6*macro+2.25*patch+n5*.52+n1*.07+micro*.026
    edge=np.maximum(abs(x),abs(z))
    h+=smooth(243,332,edge)*(20+16*abs(macro)+6*patch)
    # Lake and a ford across its narrow feeder channel.
    shore=np.hypot((x+65)*.81,z-65)+n5*.68+patch*2.8
    channel=abs(z-62-8*np.sin((x+181)*.032))
    waterdist=np.minimum(shore-57,channel-5.3+np.maximum(0,x+108))
    h=mix(h,-1.9+np.minimum(2.8,np.maximum(0,waterdist+6)*.256)+.13*n5,smooth(19,-4,waterdist))
    h=np.maximum(h,.52)+np.minimum(0,h-.52)*smooth(8,0,waterdist)
    # Weathering, raised shoulder, tyre ruts, corrugations and rock garden.
    dry=smooth(1.4,3.5,track)
    def band(i,j,fade=8):
        return smooth(station[nodes[i]]-fade,station[nodes[i]],s)*smooth(station[nodes[j]]+fade,station[nodes[j]],s)
    bog=sat(band(10,12)+band(47,49)+band(51,52))
    scree=sat(band(18,23)+band(30,34))
    sand=band(52,55)
    twist=band(22,23)
    ruts=smooth(.41,.09,abs(dist-.86+n5*.045))
    off=smooth(0,1,dist/np.maximum(width,.1))
    road=track-.065*off+smooth(1.75,3.5,dist)*(.047*n5+.039*n1)
    road+=.019*n5+.011*n1+.006*micro + scree*(.06*n1+.026*micro+.032*n5)
    road-=ruts*(.024+.089*bog+.036*sand)
    road+=bog*(.037*n1+.01*micro-.026)+.038*np.sin(s*2.1)*band(15,16)
    road+=twist*.143*np.sin(s*1.46)*np.tanh(lr*1.65)
    # Smooth cut and fill with a low shoulder nearest the track.
    blend=smooth(width+1,width+22+np.clip(n5,-1,1),dist)
    h=mix(road,h,blend)
    drive=smooth(width+.82,width-.38,dist+n1*.13+n5*.15)
    # Lowland testing area. 310 m straight, apron, articulated logs, ramps.
    dx=np.maximum(abs(x-16)-144,0)
    apron=np.hypot(dx,np.maximum(abs(z-207)-7,0))
    camp=np.hypot(np.maximum(abs(x+145)-18,0),np.maximum(abs(z-222)-16,0))
    lab=np.hypot(np.maximum(abs(x+60)-72,0),np.maximum(abs(z-171)-24,0))
    lab=np.minimum(lab,np.hypot(np.maximum(abs(x-76)-73,0),np.maximum(abs(z-171)-24,0)))
    flat=np.minimum(np.minimum(camp,apron),lab)
    pave=smooth(1.5,.8,apron)
    flatten=smooth(13,1,flat)
    h=mix(h,9+(.014*n1+.011*n5+.004*micro)*(1-pave),flatten)
    drive=np.maximum(drive,smooth(3,1,flat))
    # Axle twist lane, washboard and 24 degree climbing ramp, heading east.
    progress=smooth(-115,-102,x)*smooth(-26,-37,x)
    h+=progress*.174*np.sin((x+103)*1.15)*np.tanh((z-189)*2.4)*smooth(2.7,1.25,abs(z-189))
    h+=progress*.053*np.sin(x*3.7)*smooth(2.55,1.48,abs(z-179))
    h+=np.clip(np.minimum((x+102)*.445,(-23-x)*.28),0,9)*smooth(14,3,abs(z-159))
    # Second half of the proving ground. A split-surface climb, a level
    # preparation slab for staggered concrete ledges, and two bogs.
    split=smooth(8.8,2.85,abs(z-172))
    h+=np.clip(np.minimum((x-33)*.384,(112-x)*.212),0,8.3)*split
    mix_grip=smooth(4,2.85,abs(z-172))*smooth(15,25,x)*smooth(89,73,x)
    pave=np.maximum(pave,mix_grip*smooth(172.23,171.77,z))
    slab=smooth(3.8,2.75,abs(z-189))*smooth(10,16,x)*smooth(115,100,x)
    h=mix(h,9.,slab)
    trench=smooth(3.75,2.23,abs(z-155))
    def sector(left,right,fade):
        return smooth(left-fade,left,x)*smooth(right+fade,right,x)
    pit=trench*(sector(35,54,4)+sector(81,105,6))
    h+=trench*np.clip(np.minimum((x-74)*.141,(139-x)*.245),0,4.)
    h+=pit*(-.17+.037*n1+.012*micro+.037*n5-.082*smooth(.6,.12,abs(abs(z-155)-.87)))
    # Shallow training causeway. The crest is underwater, with open lake
    # beyond its shoulders. Course depth varies independently of rut depth.
    deck=sector(-133,-4,9)*smooth(8.5,2.65,abs(z-99))
    bed=1.12-1.455*sector(-105,-27,17)-.215*sector(-75,-53,14)+.013*n1
    h=mix(h,bed,deck)
    drive=np.maximum(drive,deck)
    # The narrow island between the tyre rigs and brake strip supports
    # the steel skid course. Grade its sub-base and both run-offs before
    # baking the road masks. Keep the main asphalt lane unchanged.
    pad=sector(-124,11,3)*smooth(3.35,1.5,abs(z-197))
    h=mix(h,9.,pad)
    drive=np.maximum(drive,pad)
    # Maintain level road at the ramp apron.
    h=mix(h,9,pave*smooth(198,201,z))
    mud=sat(bog*drive+smooth(1.18,.32,h)+pit+mix_grip*smooth(171.77,172.23,z))
    rock=np.maximum(scree*drive,slab)
    grass=sat(.59+macro*.10+patch*.139+n5*.093+n1*.034)
    grass*=smooth(.1,1.49,h)*(1-.64*smooth(44,67,h))
    grass*=1-.82*smooth(.45,1.13,np.hypot(*np.gradient(h,.5)))
    grass*=1-smooth(1.65,0,waterdist)*.68
    rough=1-smooth(0,6,dist)*.16
    tyre=ruts*drive*(1-flatten)
    save('surface',drive,mud,grass)
    save('detail',tyre,rock,np.maximum(sand*drive,pave*.0))
    save('wear',pave,sat(.52+n5*.09+n1*.04+patch*.06),sat((dist-width+4)/16)*(1-flatten))
    # Persistent height resource is packed by tools/pack.gd.
    h.astype('<f4').tofile(ROOT/'tools'/'heights.bin')
    with (ROOT/'world'/'route.gd').open('w') as f:
        f.write('# Generated by tools/valley.py. The last segment closes to point 0.\nextends RefCounted\n')
        f.write('const LENGTH := %.3f\n'%D.sum())
        f.write('const KNOTS := '+str(nodes)+'\n')
        f.write('static var POINTS := PackedVector2Array([\n')
        for i,(px,pz,y,w) in enumerate(pts):
            f.write('Vector2(%.3f,%.3f), '%(px,pz))
            if i%6==5:f.write('\n')
        f.write('])\n')
        f.write('static var DISTANCES := PackedFloat32Array([\n')
        for i,d in enumerate(station):
            f.write('%.3f, '%d)
            if i%10==9:f.write('\n')
        f.write('])\n')
    print('terrain',h.min(),h.max(),'track width',width.max(),flush=True)
if __name__=='__main__' and 'textures' not in sys.argv:landscape()

def textures():
    global rng
    rng=np.random.default_rng(816)
    n=1024
    x,z=np.meshgrid(np.arange(n,dtype='f'),np.arange(n,dtype='f'))
    g=np.zeros_like(x);m=g.copy()
    # Periodic height and mineral fields, a 3.4 metre patch with fractured stones.
    for k in [4,8,16,32,64,128,256,512,1024]:
        f=noise(x,z,n/k,k)
        g+=f*(32/k)**.44
        m+=f*.031
    def slopes(height):
        d=lambda a:np.roll(height,-1,axis=a)-np.roll(height,1,axis=a)
        return .5+d(1)*.5,.5+d(0)*.5
    save('earth',m+.51,*slopes(g*.26))
    gravel=g*.18
    fill=np.zeros_like(x)
    for count,lo,hi in [(10500,1.1,3.9),(1890,3,8),(215,6,14),(46,11,22)]:
        for _ in range(count):
            a,b=rng.integers(0,n,2)
            r=rng.uniform(lo,hi)
            alpha=rng.random()*math.pi
            dx,dz=np.meshgrid(np.arange(-math.ceil(r*1.4),math.ceil(r*1.4)+1),np.arange(-math.ceil(r*1.4),math.ceil(r*1.4)+1))
            idx=((dz+b)%n,(dx+a)%n)
            u=dx*math.cos(alpha)+dz*math.sin(alpha)
            v=-dx*math.sin(alpha)+dz*math.cos(alpha)
            p=rng.uniform(1.3,3.8)
            shape=1-((abs(u)/r)**p+(abs(v)/(r*rng.uniform(.42,1)))**p)**(1/p)
            shape+=g[idx]*.047
            new=sat(shape*1.6)**.72
            gravel[idx]+=new*(.6+r*rng.uniform(.12,.34))
            fill[idx]=mix(fill[idx],rng.uniform(-.16,.37),sat(shape*4))-.105*np.exp(-80*(shape+.023)**2)
    save('grit',.49+m+fill,*slopes(gravel*.59))
    # Continuous cloud field, sampled in direction space by the sky shader.
    cloud=np.zeros_like(x);cloud2=cloud.copy()
    for k in [4,8,16,32,64,128,256,512]:
        cloud+=noise(x,z,n/k,k)*(4/k)**.72
        cloud2+=noise(x,z,n/k,k)*(4/k)**.54
    save('weather',.5+cloud*.159,.5+cloud2*.14,.5+m)
if __name__=='__main__' and 'heights' not in sys.argv:textures()
