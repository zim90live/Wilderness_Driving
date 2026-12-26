"""Offline synthesis of the Sable engine and contact excitation tables.
Periodic deterministic buffers for the RPM/force mixer; no recorded samples.
"""
from pathlib import Path
import numpy as np
import wave
OUT=Path(__file__).resolve().parents[1]/'assets'/'mechanical'
R=32000
rng=np.random.default_rng(761)
def buf(name,x):
    x-=np.mean(x)
    x=np.tanh(x/np.std(x)*.327)
    with wave.open(str(OUT/(name+'.wav')),'wb') as f:
        f.setnchannels(1);f.setsampwidth(2);f.setframerate(R)
        f.writeframes(np.int16(np.clip(x,-1,1)*31999).tobytes())
def filt(x,peaks,low,high,base=.05):
    f=np.fft.rfftfreq(len(x),1/R)
    h=base
    for c,w,v in peaks:
        h=h+v/(1+1j*(f-c)/w)
    h=h/(1+(f/high)**4)/(1+(low/(f+.1))**4)
    y=np.fft.irfft(np.fft.rfft(x)*h,n=len(x))
    return y/(np.std(y)+1e-9)
def hiss(n,peaks,low=80,high=8800):return filt(rng.normal(size=n),peaks,low,high)
def motor(rpm):
    # 720 degree cycle. Cylinders 1/3/4/2 have unequal header lengths.
    cycles=round(2.08*rpm/120)
    n=round(cycles*120*R/rpm)
    rate=rpm/6300
    t=np.arange(n)/R
    falling=np.zeros(n);metal=np.zeros(n)
    for i in range(cycles*4):
        j=i%4
        firing=i*n/(cycles*4)
        phase=int((firing+R*[.00029,.00014,.00045,.0001][j]+rng.normal()*R*.00019*(1.12-rate*.7))%n)
        blowdown=[1,.88,.97,.91][j]*rng.uniform(.83,1.13)
        falling[phase]+=blowdown
        falling[(phase+int(R*(.00131+.0002*j)))%n]-=blowdown*.49
        # Valve train clatter and piston slap leading the exhaust event.
        metal[(phase-int(R*.00113))%n]+=rng.uniform(.35,1.)
        metal[(phase+int(R*.00247))%n]+=rng.uniform(.15,.41)
    exhaust=filt(falling,[(76,32,.93),(138,51,1.21),(251,43,.54),(465,83,.45),(617,64,.16),(944,101,.19),(1450,310,.14)],36,1860+rate*1250)
    crank=filt(metal,[(218,93,.25),(399,74,.53),(745,148,.71),(1108,120,.4),(1930,316,.26),(3466,421,.13)],118,5840)
    turbulence=hiss(n,[(136,92,.58),(381,171,.44),(970,285,.18)],75,2410+rate*2810)
    phase=2*np.pi*(cycles*4/n)*np.arange(n)
    pulsation=.58+.46*np.cos(phase-1.56)+.17*np.sin(phase*2.0)
    fan=hiss(n,[(755,437,.8),(2904,675,.35)],153,5520)
    motor=exhaust*.71+crank*(.145+.07*rate)+(.14+.17*rate)*turbulence*(.56+pulsation)+fan*.066
    induction=filt(falling,[(119,53,.64),(334,76,1.19),(533,97,.87),(892,139,.61),(1516,114,.36)],66,2550)
    buf('motor_'+str(rpm),motor)
    buf('inlet_'+str(rpm),induction*.79+turbulence*(.31+.32*pulsation)+fan*.19)
for speed in (810,1530,2400,3540,4800,6180):motor(speed)
n=R*3
raw=rng.normal(size=n)
rolling=hiss(n,[(69,30,.93),(156,46,.53),(403,88,.17)],33,1800)
buf('rolling',rolling*(1+.25*hiss(n,[],1,9)))
# Gravel impacts, tread whine, air passing the vehicle, shallow water and scrub.
clicks=np.zeros(n)
for p in rng.integers(0,n,1043):
    length=int(rng.uniform(28,605))
    clicks[(p+np.arange(length))%n]+=rng.normal(size=length)*np.exp(-np.arange(length)*4./length)*rng.uniform(.03,1.33)**2
buf('gravel',filt(clicks,[(530,235,.42),(1387,435,.68),(3677,714,.44)],230,6700)+rolling*.34)
buf('rush',hiss(n,[(237,115,.75),(710,351,.55),(1799,620,.25)],68,5450))
buf('ford',hiss(n,[(356,178,.46),(991,503,.75),(2883,1136,.82)],120,8830)*(1+.49*hiss(n,[],2,34))+clicks*.36)
buf('scrub',hiss(n,[(591,35,.54),(877,48,.68),(1591,101,.4)],307,3911)*(.84+.31*hiss(n,[],1,29)))
for name,centers,dur in [('bump',[(75,39,1.32),(167,61,.54),(615,208,.35)],.37),('lever',[(343,71,.62),(899,193,.41),(1129,334,.25)],.21)]:
    t=np.arange(int(R*dur))/R
    env=lambda t:np.where(t<0,0.,np.exp(-t*24)*(1-np.exp(-t*781)))
    buf(name,hiss(len(t),centers,56,3154)*(env(t)+.55*env(t-.074)))

# Recovery winch. Periodic commutator excitation, reduction gear chatter
# and filtered brush noise. The game follows the simulated drum speed.
n=R*2
tt=np.arange(n)/R
shaft=np.zeros(n)
for i in range(144):
    j=round(i*n/144)
    shaft[j]=.78+.22*np.cos(i*.77)
    shaft[(j+27)%n]=-.62
teeth=filt(shaft,[(372,90,.41),(874,135,.24),(1300,224,.12)],100,2100)
brush=hiss(n,[(515,138,.64),(1002,401,.42),(2403,415,.36)],158,4790)
slip=hiss(n,[(4,2,.45)],1,10)
rotor=.19*np.sin(2*np.pi*287.5*tt+np.sin(2*np.pi*33*tt)*.39)
buf('reel',teeth*.25+brush*(.17+.04*slip)+rotor)

# Separate solenoid, ring gear, brushes and compression. The flywheel in
# the physics model crosses 282 rpm after about three compression strokes.
t=np.arange(round(.394*R))/R
def knock(x,frequency,decay):
    return np.sin(2*np.pi*frequency*x)*np.exp(-np.maximum(x,0)*decay)*(x>0)
coil=hiss(len(t),[(517,143,.5),(1460,195,.38),(3207,451,.42)],200,4600)
contacts=(1.06*env(t)+.56*env(t-.318))*coil+knock(t,131,41)
u=(t-.017).clip(0)
rev=(1-np.exp(-u*37))*(5.12+.62*np.sin(2*np.pi*(10.1*u+.28)))
angle=np.cumsum(rev)*2*np.pi/R
gear=.22*np.sin(angle*112)+.12*np.sin(angle*224+.56)+.12*np.sin(angle*23)
brush=hiss(len(t),[(271,106,.52),(497,207,.36),(1147,311,.45)],92,3550)
engage=np.minimum(1.,u*76)*np.clip((.353-t)*21,0,1)
buf('starter',contacts+engage*(gear+brush*.39)*(.92+.31*np.cos(2*angle)))
t=np.arange(round(.35*R))/R
mount=hiss(len(t),[(64,18,.87),(158,41,.52),(483,135,.32)],31,1350)
release=hiss(len(t),[(433,109,.24),(850,157,.38),(1205,305,.28)],212,2800)
buf('shutdown',(.77*mount+.27*release)*(env(t)+.85*env(t-.065)+.51*env(t-.156))+
    .47*knock(t,59,20)-.43*knock(t-.056,56,18)+.33*knock(t-.153,54,21))

# The pan flexes in broad, damped bending modes. The cast housing transmits
# a much shorter higher-frequency impulse to the rear suspension links.
# Drive both with irregular bursts to avoid a pitched, bell-like decay.
for tag,scale,loss,strike in [('skid_hit',1.,1.,.052),('case_hit',1.83,1.49,.030)]:
    t=np.arange(round(R*.347))/R
    rasp=hiss(len(t),[(348,143,.64),(1927,526,.44),(3103,754,.36)],98,6320)
    body=hiss(len(t),[(109,41,.71),(201,59,.33),(589,214,.25)],66,1811)
    out=np.zeros_like(t)
    for delay,power in [(0.,1.),(.0087,.39),(strike,.33),(strike+.016,.175)]:
        u=t-delay
        modes=knock(u,97*scale,29*loss)+.65*knock(u,273*scale,41*loss)
        modes+=.39*knock(u,673*scale,46*loss)+.16*knock(u,1067*scale,51*loss)
        out+=power*(modes*.65+body*env(u*loss)+rasp*env(u*3.1)*.86)
    buf(tag,out*np.minimum(1.,(t[-1]-t)*50))

# A fixed metal section traversing rough mineral aggregate. Independent
# grains excite the steel plate. All convolution and grains wrap periodically.
n=round(R*3.796)
g=np.zeros(n)
for start in rng.integers(0,n,3190):
    size=int(rng.uniform(.00047,.011)*R)
    local=np.arange(size)/R
    burst=rng.normal(size=size)*np.exp(-local*5*R/size)*rng.uniform(.2,1.3)**2
    g[(start+np.arange(size))%n]+=burst
grain=filt(g,[(671,165,.57),(1113,245,.39),(2523,310,.46),(4484,879,.38)],261,7940)
flex=filt(g,[(143,19,.78),(257,25,.58),(397,37,.72),(733,43,.43)],76,1680)
burnish=hiss(n,[(961,14,.25),(2089,18,.39),(3240,61,.19)],320,4910)
grain_env=np.maximum(.12,1.+.41*hiss(n,[],3,38))
buf('steel_scrape',(.58*flex+.54*grain)*grain_env+.188*burnish*(1.+hiss(n,[],3,9)))

# A drive/coast tooth strike first reaches the casing and then the mounts.
# Keep these resonances shorter and duller than the external rock impacts.
t=np.arange(round(R*.179))/R
ring=hiss(len(t),[(364,76,.48),(824,77,.38),(1364,162,.24),(2871,204,.16)],159,4260)
case=hiss(len(t),[(102,48,.87),(219,65,.3),(530,191,.1)],56,1900)
strike=ring*(env(t*3.7)+.34*env((t-.013)*3.4))
strike+=case*.65*(env(t*1.74)+.28*env((t-.025)*2.8))
strike+=.62*knock(t-.005,162,53)+.28*knock(t-.007,369,68)
buf('lash',strike*np.minimum(1.,(t[-1]-t)*85.))
# Angular tables for a cut-gear mesh. Every revolution has the same
# transmission error, while individual tooth impacts vary in strength.
for mesh in [96,192,384,768,1536]:
    turns=round(mesh*2.2/21)
    n=round(21*turns*R/mesh)
    a=2*np.pi*turns*np.arange(n)/n
    angle=a*21+.21*np.sin(a+.5)+.094*np.sin(a*2-.29)
    voice=np.sin(angle)+.28*np.sin(2*angle+.5)+.116*np.sin(3*angle+.3)
    rattle=hiss(n,[(mesh,mesh*.068,.62),(mesh*2,mesh*.091,.27),(mesh*3,mesh*.33,.12)],74,3900)
    rasp=hiss(n,[(250,114,.67),(820,231,.59),(1573,310,.29)],125,3750)
    buf('teeth_'+str(mesh),voice*(.28+.065*np.sin(a)+.046*np.sin(3*a))+.4*rattle+.17*rasp)
