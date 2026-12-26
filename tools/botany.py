"""Procedural alpha and colour masks for the valley's conifers and grasses.
Channels are data, not baked lighting: branch density, wood, leaf tips, coverage.
"""
from PIL import Image,ImageDraw
from math import sin,cos,pi
from random import Random
from pathlib import Path
out=Path(__file__).resolve().parents[1]/'assets'/'valley'
r=Random(149)
u=r.uniform

def start(width,height):
    global sheet,pen
    sheet=Image.new('RGBA',(width,height),(122,0,50,0))
    pen=ImageDraw.Draw(sheet)

def twig(start,a,length,brightness,needles=True):
    x,y=start
    end=(x+sin(a)*length,y-cos(a)*length)
    pen.line([start,end],(int(99*brightness),164,24,255),max(1,int(length*.048)))
    count=int(length*1.8)
    for j in range(count):
        t=j/count
        xx=x+(end[0]-x)*t
        yy=y+(end[1]-y)*t
        d=a+u(.29,1.38)*(-1 if j%2 else 1)
        h=u(4,14)*(.75+.35*t)*min(1.,length*.12)*(1-t**7)
        c=int(min(253,u(89,190)*brightness*(1+.23*t)))
        pen.line([(xx,yy),(xx+h*sin(d),yy-h*cos(d))],(c,0,int(t*t*205),255),r.choice([1,2,2,3]))

def bough(x,y,a,length,power):
    prev=(x,y)
    count=int(length*.091)
    bend=u(-.18,.18)
    for j in range(count):
        t=(j+1)/count
        d=a+t*bend
        xx=x+sin(d)*t*length
        yy=y-cos(d)*t*length
        pen.line([prev,(xx,yy)],(105,245,0,255),max(1,int(10*(1-t))))
        prev=(xx,yy)
        for side in [-1,1]:
            s=d+side*u(.51,1.2)
            h=u(.42,1.04)*length*.317*(1-t)**.62
            if u(0,1)<.11:continue
            pen.line([(xx,yy),(xx+sin(s)*h,yy-cos(s)*h)],(113,210,0,255),max(1,int(4*(1-t))))
            for k in range(6):
                v=k/6
                v0=s+(-1 if k%2 else 1)*u(.26,.92)
                twig((xx+sin(s)*h*v,yy-cos(s)*h*v),v0,u(10,46)*(1-t*.6)*(.81+v*.27),power*u(.62,1.28))
            twig((xx+sin(s)*h*.87,yy-cos(s)*h*.87),s,u(19,44),power*1.11)
    twig(prev,a,29,1.2)
start(512,512)
for a in [-.52,.54,-.25,.23,0]:
    bough(256,508,a,(463-abs(a)*292),u(.81,1.13))
sheet.save(out/'frond.png')
start(512,1024)
pen.polygon([(244,1023),(257,34),(268,1023)],(93,255,1,255))
for i in range(152):
    t=i/152
    x=256+7*sin(t*7.8)
    y=845-t*808
    sign=1 if i%2 else -1
    length=(.69+.31*sin(2.6*t+1))*u(88,224)*(1-t)**.68
    tilt=u(-.84,.36)+t*.78
    c=u(.52,1.21)
    old=(x,y)
    for j in range(13):
        v=(j+1)/13
        xx=x+length*sign*v*cos(tilt)
        yy=y-length*v*(sin(tilt)+.27*v)
        pen.line([old,(xx,yy)],(80,222,0,255),max(1,int(4*(1-v))))
        old=(xx,yy)
        for k in [-1,1]:
            a=pi*.5*sign-k*u(.49,1.4)+tilt
            h=(6+length*.22)*u(.45,.95)*(1-.37*v)
            twig((xx,yy),a,h,c*(.71+.45*v))
    twig(old,sign*.83,19,c)
twig((256,60),0,42,1.1)
sheet.save(out/'fir.png')
start(512,256)
for _ in range(263):
    x=u(32,480);y=u(235,269)
    length=u(39,176)*(.59+.44*sin(x*pi/512))
    lean=u(-.64,.64)+.14
    h=u(1.3,3.6)
    c=u(91,201)
    for j in range(5):
        t=j/5
        a=x+lean*length*(t**1.61)
        b=y-length*t
        d=x+lean*length*((t+.2)**1.61)
        e=y-length*(t+.2)
        pen.polygon([(a-h*(1-t),b),(a+h*(1-t),b),(d+h*(.8-t),e),(d-h*(.8-t),e)],(int(c*(.47+.63*t)),0,int(121*t),255))
for i in range(43):
    x=u(12,496);y=u(18,152)
    a=u(-.54,.54)
    pen.line([(x,y),(x-154*a,257)],(122,0,56,255),2)
    for j in range(8):
        k=j%2*2-1
        c=int(u(132,219))
        pen.line([(x+a*j*4,y-j*4),(x+a*j*4+k*3,y-j*4-7)],(c,0,224,255),2)
sheet.save(out/'tuft.png')
start(512,512)
for i in range(50):
    x=256+u(-71,71);y=u(439,526)
    a=u(-1.02,1.02)
    length=u(176,454)
    for j in range(16):
        t=j/16
        xx=x+length*t*sin(a)
        yy=y-length*t*cos(a)
        pen.line([(xx,yy),(xx+length*sin(a)/16,yy-length*cos(a)/16)],(90,254,15,255),3)
        if j<3:continue
        for side in [-1,1]:
            angle=a+side*u(.56,1.49)
            l=u(11,43)*(1.34-t*.6)
            w=l*u(.23,.47)
            leaf=[]
            for v in range(10):
                th=pi*.2*v
                leaf.append((xx+sin(angle)*l*(1+cos(th))*.5+w*sin(th)*cos(angle),yy-cos(angle)*l*(1+cos(th))*.5+w*sin(th)*sin(angle)))
            c=int(u(79,196)*(.77+.48*t))
            pen.polygon(leaf,(c,9,int(t*185),255))
            pen.line([(xx,yy),(xx+sin(angle)*l*.87,yy-cos(angle)*l*.87)],(min(255,int(c*1.22)),13,156,255),1)
sheet.save(out/'brush.png')
