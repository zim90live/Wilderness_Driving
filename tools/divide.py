"""Author the non-drivable skyline as a metric height field and slope data.
The central 640 metres belong to the physical valley. Two metres of overlap
hide the skirts. No photograph or external elevation model is used.
"""
from pathlib import Path
import numpy as np
ROOT = Path(__file__).resolve().parent
N = 1441
PITCH = 3600. / (N - 1)
rng = np.random.default_rng(625199)
def smooth(a, b, t):
    t = np.clip((t-a)/(b-a), 0, 1)
    return t*t*(3.-2.*t)
def field(x, z, m, std=1.):
    table = rng.standard_normal((256, 256), dtype='f') * std
    x = x/m
    z = z/m
    i = np.floor(x).astype(np.int32)
    j = np.floor(z).astype(np.int32)
    a = smooth(0, 1, x-i)
    b = smooth(0, 1, z-j)
    f = table[j % 256, i % 256]
    g = table[j % 256, (i+1) % 256]
    h = table[(j+1) % 256, i % 256]
    l = table[(j+1) % 256, (i+1) % 256]
    return ((f+(g-f)*a)*(1.-b)+(h+(l-h)*a)*b).astype('f')
def divide():
    a = np.linspace(-1800.,1800.,N,dtype='f')
    x,z = np.meshgrid(a,a)
    radius = np.hypot(x,z)
    edge = np.maximum(abs(x),abs(z))
    # The rounded floor and abrupt headwall of a bowl are one profile.
    # Equidistant basin edges form arêtes and their intersections are horns.
    def warp():
        return sum(field(x,z,m,w) for m,w in [(330,52),(137,16),(52,6),(20,2.4),(8,1.2)])
    u = x + warp()
    v = z + warp()
    f1,f2 = [np.full_like(x,1.e9) for _ in range(2)]
    for i in range(-4,5):
        for j in range(-4,5):
            cx = (i+.42*(j%2))*550 + rng.uniform(-125,125)
            cz = j*528 + rng.uniform(-118,118)
            if np.hypot(cx,cz)>2520.: continue
            angle = rng.uniform(-.33,.33) + np.arctan2(cz,cx)
            dx = u-cx
            dz = v-cz
            e = np.cos(angle)
            l = np.sin(angle)
            d = ((dx*e+dz*l)*.74)**2 + ((dz*e-dx*l)*1.04)**2
            f2 = np.minimum(f2,np.maximum(d,f1))
            f1 = np.minimum(f1,d)
    gap = np.sqrt(f2)-np.sqrt(f1)
    ridge = np.exp(-gap/144.)
    bowls = smooth(12,340,np.sqrt(f1))
    # A second set of inclined scarps carries smaller channels downslope.
    small = np.clip(1.-abs(field(u+.27*v,v,86))*.88,0.,1.)
    strata = np.clip(1.-abs(field(v,u*.69,41))*.82,0.,1.)
    channels = (small-.63)*20. + (strata-.53)*12.
    for m,weight in [(26.,7.8),(13.,4.4),(6.,2.1),(3.,.78)]:
        r = field(u+.26*v,v,m)
        channels += weight*(.5-abs(r)) * (.69+small*.57)
    massif = (field(x,z,365)*39.+field(u,v,144)*14.)
    relief = (bowls*106.+ridge*121.+channels+massif)*(.36+.65*smooth(381,1150,radius))
    h = 34. + 270.*smooth(335,1530,radius)+np.maximum(-31.,relief)
    # Leave a low outlet on the west where the water leaves the basin.
    h *= 1.-.61*np.exp(-((v-107.)/253.)**2)*smooth(350,685,-x)
    # Read the same authoritative half-metre samples as the driving mesh.
    real = np.fromfile(ROOT/'heights.bin','<f4').reshape(1281,1281)
    index = np.clip((a*2.+640.).astype(np.int32),0,1280)
    seam = real[index[:,None],index[None,:]]
    arrival = smooth(320.,482.,edge)
    h = h*arrival + (seam-1.92)*(1.-arrival) - np.clip(320.-edge,0,22)*2.
    h = h.astype('f')
    # Slope in metres per metre, curvature and broad valley occlusion.
    hz,hx = np.gradient(h,PITCH)
    length = np.sqrt(1.+hx*hx+hz*hz)
    sky = np.zeros_like(h)
    pocket = np.zeros_like(h)
    for i in (2,7,18,44):
        mean = sum(np.roll(h,d,axis=k) for k in (0,1) for d in (-i,i))*.25
        sky += np.maximum(0.,mean-h)/(i*PITCH)
        if i<=7:pocket += np.clip((mean-h)/(i*PITCH),-.52,.52)
    slope = np.stack((.5-.5*hx/length,.5-.5*hz/length,.5+.43*pocket,np.exp(-sky*.49)),axis=2)
    h.astype('<f2').tofile(ROOT/'divide-elevation.bin')
    (np.clip(slope*255.+.5,0,255).astype('uint8')).tofile(ROOT/'divide-slope.bin')
    for r in range(400,1801,200):
        w = h[abs(radius-r)<90]
        print('radius',r,'height',np.round(np.percentile(w,[0,25,50,80,100])))
if __name__=='__main__': divide()
