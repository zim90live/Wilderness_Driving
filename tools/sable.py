"""Build the original Sable 4x4 in Blender. No downloaded parts or textures.
Run Blender --background --factory-startup --python tools/sable.py
Design coordinates: +x to driver's right, y up from road, +z towards tail.
"""
import bpy, bmesh, os, math, random
from math import pi, cos, sin, sqrt, radians
from mathutils import Vector as V, Matrix as M
from pathlib import Path
from collections import defaultdict
base=Path(__file__).resolve().parents[1]
assets=base/'assets'/'sable'
assets.mkdir(exist_ok=True,parents=True)
random.seed(482)
bpy.ops.wm.read_factory_settings(use_empty=True)
mats={}
def material(name, rgb, rough=.4, metal=0., alpha=1., emit=0):
    m=bpy.data.materials.new(name)
    rgb=[((int(rgb[i:i+2],16)/255+0.055)/1.055)**2.4 for i in (0,2,4)]
    m.diffuse_color=(*rgb,alpha);m.metallic=metal;m.roughness=rough;m.use_nodes=True
    n=m.node_tree.nodes.get('Principled BSDF')
    for k,v in [('Base Color',(*rgb,1)),('Metallic',metal),('Roughness',rough),('Alpha',alpha),
                ('Emission Color',(*rgb,1)),('Emission Strength',emit)]: n.inputs[k].default_value=v
    if alpha<1:m.surface_render_method='DITHERED'
    mats[name]=m
    return name
paint=material('Saffron','DF7726',.29,.32)
ochre=material('Canyon','AA491B',.35,.24)
roof=material('Linen','E2DCC5',.37,.2)
rubber=material('AllTerrain','252528',.81)
blk=material('EPDM','101114',.66)
trim=material('Composite','292B2D',.57)
steel=material('Graphite','34383B',.38,.63)
rim=material('Forged','777466',.29,.8)
chrome=material('Brushed','B6BAB5',.28,.82)
silver=material('Reflector','CCD3CD',.155,.69)
red=material('Recovery','C3311A',.28,.19)
tail=material('Tail','B20D0A',.26,.22,emit=.36)
brake=material('Stop','FF230A',.22,.14,emit=.65)
amber=material('Indicator','FF9723',.26,.2,emit=.37)
lamp=material('Lamp','FFF0D1',.22,.32,emit=.5)
reverse_lens=material('ReverseLens','D3DEE0',.21,.17,emit=.1)
long_beam=material('ForwardBar','E5F2FC',.28,.32,emit=.1)
glass=material('Tint','375767',.19,.22,.34)
seat=material('Cordura','544C42',.83)
web=material('Webbing','AE9772',.75)
bag=material('Canvas','50533E',.87)
redline=material('RevLimit','F53C24',.46,0,emit=.58)
index_tape=material('TopMark','DD8125',.72,0,emit=.08)
gauge_face=material('DialFace','10161B',.54,.13)
matting=material('Matting','121619',.88)
grip=material('Grab','303236',.46,.2)
dial=material('Gauges','F8E8C6',.41,0,emit=.45)
mud=material('Dust','756051',.94)
powdercoat=material('Spring','EAA74E',.31,.32)
casting=material('CastIron','393837',.47,.49)
caliper=material('Caliper','AF4E22',.33,.48)
groups=defaultdict(list)
part='Chassis'
origin=V((0,.746,0))
X,Y,Z=(V((1,0,0)),V((0,1,0)),V((0,0,1)))
I=M.Identity(3)
def R(axis,a):return M.Rotation(a,3,axis)
def cv(v):
    x,y,z=V(v)-origin
    return (x,-z,y)
def solid(mat,vs,fs,bevel=0,sm=False,seg=2):
    groups[part].append((mat,[cv(v) for v in vs],fs,bevel,sm,seg))
def link(n,start=0):
    return [(i,(i+1)%n,n+(i+1)%n,i+n) for i in range(n)]
def loft(mat,sections,b=0,sm=False,caps=True,seg=2):
    n=len(sections[0]);vs=sum(sections,[])
    fs=[tuple(i+j*n for i in f) for j in range(len(sections)-1) for f in link(n)]
    if caps:fs += [tuple(range(n-1,-1,-1)),tuple(range(len(vs)-n,len(vs)))]
    solid(mat,vs,fs,b,sm,seg)
def box(mat,c,d,b=0,r=I,seg=2):
    a,e,h=[v/2 for v in d]
    loft(mat,[[V(c)+r@V((x,y,z)) for x,y in [(-a,-e),(a,-e),(a,e),(-a,e)]] for z in [-h,h]],b,seg=seg)
def section(mat,axis,u,v,points,b=0,seg=2):
    def xyz(a,x,y):
        return ((a,x,y),(x,a,y),(x,y,a))[axis]
    loft(mat,[[xyz(a,x,y) for x,y in points] for a in (u,v)],b,seg=seg)
def axes(axis):
    axis=V(axis).normalized()
    x=axis.cross(Y if abs(axis.y)<.95 else Z).normalized()
    return x,axis.cross(x),axis
def cyl(mat,c,r,h,axis=Y,n=20,b=0):
    x,y,z=axes(axis)
    loft(mat,[[V(c)+z*d+r*(cos(i*2*pi/n)*x+sin(i*2*pi/n)*y) for i in range(n)] for d in (-h/2,h/2)],b,True)
def rod(mat,a,b,r=.012,n=10):
    a=V(a);b=V(b)
    cyl(mat,(a+b)*.5,r,(b-a).length,b-a,n)
def line(mat,ps,r=.005,n=8):
    for a,b in zip(ps,ps[1:]):rod(mat,a,b,r,n)
def lathe(mat,c,axis,profile,n=48):
    x,y,z=axes(axis)
    rings=[[V(c)+z*u+r*(cos(i*2*pi/n)*x+sin(i*2*pi/n)*y) for i in range(n)] for u,r in profile]
    vs=sum(rings,[])
    fs=[tuple((i+j*n)%len(vs) for i in f) for j in range(len(rings)) for f in link(n)]
    solid(mat,vs,fs,0,True)
def ring(mat,c,axis,rad,thick,n=36,k=6):
    lathe(mat,c,axis,[(thick*cos(i*2*pi/k),rad+thick*sin(i*2*pi/k)) for i in range(k)],n)
def text(mat,word,c,height,r=I,depth=.0009):
    font=bpy.data.curves.new('text',type='FONT')
    font.body=word;font.align_x='CENTER';font.align_y='CENTER';font.size=height
    font.extrude=depth;font.resolution_u=4;font.space_character=1.14
    obj=bpy.data.objects.new('text',font);bpy.context.collection.objects.link(obj)
    mesh=obj.to_mesh()
    solid(mat,[V(c)+r@v.co for v in mesh.vertices],[tuple(f.vertices) for f in mesh.polygons])
    obj.to_mesh_clear();bpy.data.objects.remove(obj,do_unlink=True)
def emblem(c,scale,rot=I,mat=roof):
    for x,y,u,v in [(-1,-.3,-.3,.42),(-.3,.42,.4,-.3),(.04,.06,.41,.42),(.41,.42,1,-.3)]:
        a=V(c)+rot@V((x,y,0))*scale
        b=V(c)+rot@V((u,v,0))*scale
        box(mat,(a+b)/2,((a-b).length+scale*.1,.17*scale,.045*scale),.001,rot@R(Z,math.atan2(v-y,u-x)))
def build(group):
    bm=bmesh.new(); slots=[]
    # Batch by bevel width. Per-block islands intentionally retain hard seams.
    batches=defaultdict(list)
    for m,vs,fs,b,sm,seg in groups[group]:
        if m not in slots:slots.append(m)
        batches[(b,seg,sm)].append((slots.index(m),vs,fs))
    for (b,seg,sm),items in batches.items():
        edges=[];faces=[]
        for m,vs,fs in items:
            verts=[bm.verts.new(v) for v in vs]
            for f in fs:
                face=bm.faces.new([verts[i] for i in f]);face.material_index=m;faces.append(face)
            if b:edges.extend(set(e for v in verts for e in v.link_edges))
        bmesh.ops.recalc_face_normals(bm,faces=faces)
        if b:
            out=bmesh.ops.bevel(bm,geom=edges,offset=b,segments=seg,profile=.55,affect='EDGES',clamp_overlap=True)
            for f in out['faces']: f.smooth=True
        if sm:
            for f in faces:
                if f.is_valid and len(f.verts)<=4:f.smooth=True
    bm.normal_update()
    mesh=bpy.data.meshes.new(group);bm.to_mesh(mesh);bm.free()
    for m in slots:mesh.materials.append(mats[m])
    mesh.update()
    obj=bpy.data.objects.new(group,mesh);bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active=obj
    obj.select_set(True)
    mod=obj.modifiers.new('Panel normals','WEIGHTED_NORMAL')
    mod.weight=80;mod.keep_sharp=True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)
    print(group,len(mesh.vertices),'vertices',len(mesh.polygons),'polygons',flush=True)
    return obj

# Axle datums from physics/truck.gd.
zf=-1.3113;zr=1.5087
# Narrow section around the steering sweep, flared behind the front tyres.
# Full-lock travel is checked against the export in tests/well.gd.
def frame_part(mat,y,h,stations,bevel):
    loft(mat,[[(cx+w*s,y+h*k*.5,z) for s,k in [(-1,-1),(1,-1),(1,1),(-1,1)]]
              for z,cx,w in stations],bevel)
frame_part(blk,.56,.39,[(-1.885,0,.426),(-.865,0,.426),(-.695,0,.63),(1.133,0,.63)],.039)
# Swept axle tunnel above the rear differential. The frame kicks up on
# both sides and the fuel tank occupies the protected space behind it.
section(steel,0,-.579,.579,[(.365,1.078),(.365,1.147),(.743,1.305),
    (.743,1.725),(.379,1.896),(.379,2.058),(.426,2.095),(.779,2.095),(.779,1.078)],.012)
for zz in [1.904,2.057]:
    box(trim,(0,.376,zz),(1.04,.014,.045),.004)
frame_part(steel,.364,.078,[(-1.815,0,.421),(-.84,0,.421),(-.707,0,.595),(.975,0,.595)],.025)
for s in (-1,1):
    stations=[(-2.103,.49,.449),(-1.95,.49,.449),(-1.81,.37,.449),(-.838,.37,.449),
              (-.674,.49,.449),(1.13,.49,.449),(1.345,.49,.75),(1.685,.49,.75),
              (1.902,.49,.449),(2.207,.49,.449)]
    loft(steel,[[(x*s+.0525*i,y+.09*j,z) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]]
              for z,x,y in stations],.014)
    box(trim,(s*.72,.623,.117),(.31,.275,1.60),.036)
    box(trim,(s*.749,.683,-1.947),(.365,.245,.303),.028)
    box(trim,(s*.749,.684,2.137),(.365,.255,.235),.025)
    # Rock sliders, perforated step and mud flaps
    box(steel,(s*.921,.475,.10),(.19,.064,1.60),.027)
    for i in range(11):box(blk,(s*.966,.508,-.508+i*.12),(.075,.004,.028),.001)
    for z in (zf,zr):
        box(blk,(s*.824,.474,z+.533),(.321,.335,.025),.009,R(X,.12))
        box(trim,(s*.827,.637,z+.548),(.305,.048,.029),.005)
    for z in [-.49,.62]:rod(steel,(s*.54,.42,z),(s*.94,.475,z),.036)
# Body tub with open arches and formed sill surfaces.
box(paint,(0,1.112,-1.522),(1.858,.175,1.180),.053,seg=4)
box(paint,(0,1.053,2.164),(1.858,.292,.278),.047,seg=3)
for s in [-1,1]:
    box(paint,(s*.872,1.111,.098),(.114,.178,4.286),.038,seg=3)
    box(paint,(s*.814,.799,.084),(.225,.543,1.691),.036,seg=3)
    box(trim,(s*.772,1.074,1.511),(.306,.105,1.063),.045)
    box(trim,(s*.87,1.184,.569),(.128,.038,2.98),.013)
box(paint,(0,.823,-1.97),(1.851,.36,.298),.041)
box(paint,(0,.81,2.14),(1.852,.35,.307),.045)
for s in [-1,1]:
    for z in [zf,zr]:
        arch=[(-.53,.50),(-.508,.718),(-.423,.894),(-.249,1.041),(.243,1.041),(.423,.894),(.51,.713),(.54,.50)]
        # Connect successive sections in (z, height); wide chamfered overfender.
        profiles=[]
        for j,(zz,yy) in enumerate(arch):
            d=V((zz,(yy-.49)*1.18)).normalized()
            profiles.append([(s*x,yy+w*d.y,z+zz+w*d.x) for x,w in [(.892,-.025),(1.00,-.025),(1.024,0),(1.017,.042),(.986,.078),(.915,.083),(.89,.052)]])
        loft(trim,profiles,.006,seg=2)
        loft(blk,[[(s*x,yy+off,z+zz) for x,off in [(.445 if z==zf else .557,0),(.991,0),(.99,.023),(.445 if z==zf else .557,.023)]] for zz,yy in arch])
        # Formed, ribbed splash shield closes the opening behind the strut.
        # Leave the lower part open for the moving half-shaft and arms.
        liner=.414 if z==zf else .553
        section(blk,0,s*(liner-.028),s*liner,[(.505,z-.498),(.885,z-.498),(1.052,z-.279),
            (1.052,z+.277),(.885,z+.496),(.51,z+.496),(.516,z+.182),
            (.665,z+.158),(.67,z-.167),(.515,z-.183)],.006)
        for zz in [-.389,-.308,.318,.392]:
            box(trim,(s*(liner+.008),.718,z+zz),(.033,.337,.024),.009)
        for offset in [-.016,.016]:
            line(blk,[(s*.943,yy-.019,z+zz+offset) for zz,yy in arch[1:-1]],.012)
        perch=s*(.478 if z==zf else .492)
        cyl(steel,(perch,.941,z),.082,.053,Y,16,.006)
        cyl(blk,(perch,.905,z),.078,.033,Y,16,.005)
        box(steel,(perch,.977,z),(.108,.133,.095),.012)
        for zz,yy in arch[1:-1]:
            d=V((zz,yy-.49)).normalized()
            cyl(steel,(s*1.019,yy+.034*d.y,z+zz+.034*d.x),.009,.006,X,8)
        for sign in [-1,1]:
            section(paint,0,s*.688,s*.926,[(.675,z+sign*.515),(.89,z+sign*.407),(1.034,z+sign*.222),(1.091,z+sign*.226),(1.091,z+sign*.562),(.675,z+sign*.562)],.009)
    # Sill protection and painted coach lines.
    box(trim,(s*.92,.578,.11),(.064,.108,1.654),.012)
    box(ochre,(s*.93,1.12,.102),(.007,.064,4.25),.002)
    box(roof,(s*.934,1.145,.102),(.004,.011,4.25),.001)
    box(blk,(s*.928,1.187,.66),(.025,.037,3.05),.007)
    for z,end in [(-.816,-.68),(.203,.203),(1.205,1.13)]:
        line(blk,[(s*.932,1.19,z),(s*.932,.969,z),(s*.932,.881,end)],.0035)
        if z<1:line(blk,[(s*.932,.883,end),(s*.932,.625,end),(s*.925,.59,end+.04)],.0035)
    for z in [.036,1.052]:
        box(ochre,(s*.935,1.06,z),(.014,.071,.20),.007)
        box(trim,(s*.959,1.066,z),(.052,.036,.166),.014)
        for zz in [z-.064,z+.064]:box(blk,(s*.943,1.062,zz),(.046,.043,.029),.006)
        cyl(chrome,(s*.964,1.06,z+.106),.012,.009,X,12)
    for z in [-.736,.232]:
        for y in [.72,1.02]:
            box(ochre,(s*.935,y,z),(.021,.048,.055),.005)
            cyl(paint,(s*.945,y,z),.012,.052,Y,10)
    box(trim,(s*.939,1.067,-.968),(.02,.055,.244),.006)
    text(roof,'4 x 4',(s*.951,1.068,-.968),.045,R(Y,s*pi/2))
    box(amber,(s*.93,1.017,-1.945),(.024,.052,.114),.01)
    if s>0:
        box(trim,(s*.935,1.069,1.92),(.018,.152,.18),.008)
        box(paint,(s*.944,1.069,1.92),(.018,.14,.166),.008)
# Upper cabin and glazing
box(trim,(0,1.798,.84),(1.692,.067,2.79),.053,seg=3)
box(roof,(0,1.844,.833),(1.807,.128,2.90),.05,seg=4)
box(blk,(0,1.794,.834),(1.834,.025,2.923),.011)
for i in range(-3,4):box(roof,(i*.185,1.903,.889),(.086,.021,2.435),.009)
for s in [-1,1]:
    rod(paint,(s*.86,1.201,-.868),(s*.806,1.777,-.49),.067,12)
    rod(blk,(s*.807,1.193,-.853),(s*.752,1.765,-.483),.027)
    box(paint,(s*.825,1.479,2.151),(.143,.611,.23),.055,R(Z,s*.115))
    for z,w in [(.20,.125),(1.196,.098)]:
        box(trim,(s*.862,1.487,z),(.095,.613,w),.024,R(Z,s*.109))
    for z1,z2,lean in [(-.80,.15,.35),(.25,1.152,0),(1.232,2.102,0)]:
        pts=[(s*.90,1.203,z1),(s*.841,1.768,z1+lean),(s*.841,1.768,z2),(s*.9,1.203,z2)]
        line(blk,pts+[pts[0]],.029)
        solid(glass,pts,[(0,1,2,3)])
    # External mirror mouldings
    rod(steel,(s*.889,1.256,-.64),(s*1.061,1.323,-.624),.034)
    box(trim,(s*1.092,1.386,-.663),(.211,.161,.122),.049,R(Y,-s*.17),seg=3)
    box(silver,(s*1.084,1.391,-.605),(.186,.131,.014),.006,R(Y,-s*.17))
    box(amber,(s*1.158,1.363,-.718),(.063,.022,.014),.004)
    # Running channels
    line(steel,[(s*.922,1.191,-.85),(s*.857,1.777,-.49),(s*.857,1.777,2.157)],.012)
solid(glass,[(-.849,1.175,-.884),(.849,1.175,-.884),(.79,1.783,-.51),(-.79,1.783,-.51)],[(0,1,2,3)])
box(blk,(0,1.193,-.877),(1.752,.058,.054),.019)
box(blk,(0,1.763,-.528),(1.603,.056,.049),.02)
for x in (-.074,.646):
    cyl(blk,(x,1.223,-.872),.022,.041,Z,16,.003)
# Hood, stampings, latches and intake vent
box(blk,(0,1.185,-1.499),(1.747,.037,1.189),.017)
box(paint,(0,1.213,-1.493),(1.738,.071,1.197),.034,seg=3)
box(paint,(0,1.248,-1.523),(1.196,.044,.878),.021,seg=3)
for s in (-1,1):
    box(trim,(s*.81,1.179,-1.948),(.038,.109,.052),.012)
    box(steel,(s*.81,1.236,-1.948),(.039,.015,.054),.006)
    for i in range(11):
        box(trim,(s*(.28+i*.046),1.25,-1.002),(.021,.012,.105),.004)
# Front mask
box(trim,(0,.906,-2.108),(1.814,.444,.115),.055,seg=3)
box(blk,(0,.917,-2.162),(1.076,.343,.046),.02)
for i in range(7):
    box(steel,(0,.766+i*.05,-2.19),(1.085,.019,.044),.006)
for j in range(12):
    box(trim,((j-5.5)*.085,.921,-2.182),(.014,.317,.012),.003)
box(blk,(0,.924,-2.211),(.792,.132,.02),.009)
text(roof,'S A B L E',(0,.926,-2.226),.121,R(Y,pi))
for s in [-1,1]:
    x=s*.712
    for m,r,z in [(blk,.179,-2.156),(chrome,.155,-2.174),(steel,.147,-2.182),(lamp,.129,-2.189)]:
        cyl(m,(x,.925,z),r,.026,Z,40,.003)
    ring(lamp,(x,.925,-2.206),Z,.137,.006)
    for i in range(-4,5):
        h=sqrt(.125**2-(.026*i)**2)
        box(silver,(x+i*.026,.925,-2.204),(.003,h*2,.004))
    box(amber,(s*.716,.726,-2.164),(.246,.041,.028),.009)
box(trim,(0,.599,-2.158),(1.973,.222,.231),.067,seg=3)
box(steel,(0,.551,-2.221),(1.220,.238,.202),.048)
box(blk,(0,.574,-2.321),(.515,.106,.018),.008)
box(chrome,(0,.555,-2.338),(.285,.077,.047),.022)
box(blk,(0,.556,-2.36),(.231,.033,.008),.003)
box(rim,(0,.415,-2.058),(.821,.061,.487),.026,R(X,.29))
for i in range(-2,3):box(blk,(i*.144,.397,-2.099),(.051,.022,.201),.009,R(X,.29))
for s in (-1,1):
    box(steel,(s*.414,.535,-2.348),(.06,.118,.127),.016)
    ring(red,(s*.414,.48,-2.414),X,.059,.016,24)
    cyl(blk,(s*.77,.605,-2.272),.077,.02,Z,24)
    cyl(lamp,(s*.77,.605,-2.283),.057,.024,Z,24)
# Tailgate: recessed glass, asymmetrical carrier, functional lamp materials
box(paint,(0,1.006,2.261),(1.467,.372,.117),.042)
box(glass,(0,1.497,2.267),(1.505,.496,.022),.01)
for s in [-1,1]:
    box(trim,(s*.753,1.5,2.231),(.072,.584,.078),.023)
    box(blk,(0,1.494+s*.266,2.234),(1.57,.066,.084),.022)
    box(steel,(s*.491,1.742,2.264),(.135,.052,.06),.013)
box(blk,(0,1.713,2.277),(.519,.069,.045),.019)
box(brake,(0,1.715,2.302),(.485,.041,.012),.005)
line(blk,[(.566,1.241,2.30),(.297,1.332,2.312)],.013)
rod(trim,(.085,1.317,2.311),(.632,1.345,2.311),.013)
for s in [-1,1]:
    x=.813*s
    box(blk,(x,.937,2.282),(.19,.495,.119),.038,seg=3)
    box(tail,(x,.939,2.338),(.156,.452,.051),.023,seg=3)
    for y,h,m in [(1.100,.086,amber),(.989,.114,brake),(.886,.044,reverse_lens),(.792,.089,tail)]:
        box(m,(x,y,2.368),(.134,h,.023),.009)
        for j in range(1,5):
            box(m if m!=brake else tail,(x,y-h*.5+j*h/5,2.38),(.118,.003,.005))
    for y in [.729,1.15]:
        for i in [-1,1]:cyl(chrome,(x+i*.058,y,2.371),.004,.006,Z,8)
    box(trim,(s*.718,.966,2.317),(.012,.521,.014),.004)
    box(steel,(s*.655,1.105,2.328),(.077,.091,.025),.007)
    cyl(trim,(s*.655,1.102,2.35),.018,.098,Y,12)
box(blk,(.451,1.132,2.323),(.229,.052,.041),.016)
box(trim,(.469,1.134,2.349),(.178,.02,.034),.008)
box(blk,(.473,.963,2.325),(.424,.16,.024),.009)
box(roof,(.473,.963,2.34),(.401,.134,.013),.005)
text(blk,'WD  048',(.473,.961,2.354),.084)
for i in [-1,1]:cyl(steel,(.473+i*.18,.965,2.352),.006,.007,Z,8)
text(roof,'S A B L E',(.478,.793,2.326),.061)
box(trim,(0,.604,2.304),(1.959,.205,.224),.054,seg=3)
box(steel,(0,.55,2.361),(1.16,.117,.184),.029)
box(blk,(0,.473,2.386),(.208,.105,.208),.022)
box(rim,(0,.465,2.488),(.091,.085,.018),.006)
box(blk,(0,.465,2.501),(.058,.056,.012),.004)
for s in [-1,1]:
    box(blk,(s*.743,.615,2.414),(.261,.072,.018),.008)
    box(tail,(s*.743,.615,2.424),(.214,.046,.014),.005)
    for i in range(4):box(trim,(s*(.585+i*.065),.707,2.313),(.034,.007,.141))
    box(steel,(s*.458,.506,2.452),(.037,.083,.089),.013)
    ring(red,(s*.458,.454,2.488),X,.044,.012,18)
cyl(rim,(.656,.419,2.213),.052,.415,Z)
cyl(blk,(.656,.419,2.424),.044,.007,Z)
for x in [-.384,.02]:
    rod(steel,(x,.614,2.402),(-.19,1.07,2.433),.042)
cyl(steel,(-.19,1.07,2.394),.118,.177,Z)
# Steel safari rack, moulded hard case and a canvas roll
for s in (-1,1):
    for i in range(4):
        z=-.309+i*.757
        rod(trim,(s*.873,1.806,z),(s*.737,1.974,z),.024)
        box(steel,(0,1.954,z),(1.574,.031,.055),.008)
    for y in [1.977,2.069]:
        rod(steel,(s*.775,y,-.424),(s*.775,y,2.079),.018)
        rod(steel,(-.779,y,.828+s*1.253),(.779,y,.828+s*1.253),.018)
    for j in range(8):
        rod(steel,(s*.775,1.97,-.414+j*.355),(s*.775,2.076,-.414+j*.355),.012)
for j in range(-4,5):box(steel,(j*.166,1.972,.816),(.048,.027,2.487),.008)
box(trim,(0,1.997,-.444),(1.506,.128,.051),.013,R(X,.32))
for x in [-.51,-.17,.17,.51]:
    box(blk,(x,2.041,-.481),(.277,.109,.106),.023)
    for i in range(-2,3):box(long_beam,(x+i*.048,2.045,-.536),(.038,.063,.019),.007)
box(bag,(-.332,2.117,1.042),(.681,.256,1.433),.06,seg=3)
box(trim,(-.332,2.183,1.042),(.696,.026,1.441),.012)
for i in range(5):
    box(bag,(-.558+i*.113,2.242,1.042),(.065,.026,1.212),.012)
for z in [.59,1.47]:
    box(web,(-.332,2.256,z),(.647,.011,.052),.005)
    for x in [-.667,.003]:box(web,(x,2.122,z),(.019,.265,.052),.009)
for z in [1.768,.315]:
    box(steel,(-.332,2.118,z),(.232,.063,.045),.013)
    for i in [-1,1]:box(trim,(-.332+i*.235,2.182,z),(.075,.101,.041),.009)
box(seat,(.373,2.102,.979),(.515,.226,1.259),.105,seg=5)
for z in [.531,1.382]:
    box(blk,(.373,2.107,z),(.519,.243,.04),.019)
    box(rim,(.631,2.104,z),(.017,.073,.059),.005)
# Snorkel
line(trim,[(.912,1.12,-1.235),(1.002,1.184,-1.112),(1.009,1.267,-.872),(.918,1.815,-.484),(.91,1.936,-.476)],.058,16)
box(trim,(.91,1.947,-.495),(.153,.109,.177),.038,R(X,-.23))
for j in range(4):box(blk,(.91,1.893+.021*j,-.579+.004*j),(.121,.009,.011),.003)
# Interior
part='Cabin'
box(blk,(0,.692,.094),(1.766,.072,1.686),.025)
box(blk,(0,.782,1.521),(1.146,.057,1.182),.019)
box(blk,(0,.737,.94),(1.276,.119,.047),.012)
# Rubber floor, heel pads and pedal brackets.
box(matting,(0,.91,-.655),(1.674,.385,.064),.03)
for s in [-1,1]:
    x=s*.443
    box(matting,(x,.734,-.312),(.622,.012,.641),.005)
    for j in range(17):
        box(blk,(x+(j-8)*.032,.742,-.319),(.007,.005,.55),.002)
for x,w in [(-.294,.069),(-.478,.123)]:
    rod(steel,(x,.98,-.556),(x,.805,-.582),.012)
    box(steel,(x,.81,-.582),(w,.123,.025),.007,R(X,.27))
    for j in range(5):
        box(matting,(x,.773+j*.019,-.575+j*.005),(w-.012,.012,.009),.002,R(X,.27))
box(blk,(-.61,.796,-.588),(.117,.151,.033),.008,R(X,.4))
box(blk,(0,.964,-.442),(1.684,.142,.123),.034)
for s in [-1,1]:
    # Door inserts, window controls and handle.
    for base_z in [-.199,.934]:
        box(grip,(s*.809,1.057,base_z),(.037,.218,.748),.016)
        box(blk,(s*.797,1.116,base_z-.146),(.042,.072,.242),.013)
        rod(rim,(s*.774,1.115,base_z-.234),(s*.766,1.13,base_z-.072),.011)
        box(trim,(s*.752,1.042,base_z-.10),(.043,.025,.175),.006)
        for j in range(2):
            box(blk,(s*.751,1.057,base_z-.151+j*.062),(.037,.018,.048),.006,R(X,.15))
    # Roof lining with folded visors and an A-pillar assist handle.
    box(trim,(.461*s,1.728,-.316),(.523,.048,.229),.018)
    box(steel,(.461*s,1.701,-.316),(.276,.013,.157),.006)
    rod(blk,(s*.804,1.303,-.738),(s*.737,1.339,-.678),.02)
    rod(blk,(s*.768,1.566,-.576),(s*.718,1.573,-.502),.02)
    rod(grip,(s*.737,1.339,-.678),(s*.718,1.573,-.502),.016)
    for j in range(4):
        cyl(steel,(s*(.736-.005*j),1.36+j*.054,-.662+j*.041),.017,.01,V((-.019*s,.234,.176)),12)
box(trim,(0,1.113,-.671),(1.722,.19,.474),.066,seg=3)
box(blk,(0,1.195,-.676),(1.708,.076,.451),.035)
box(ochre,(0,1.109,-.432),(1.663,.087,.055),.023)
box(trim,(-.442,1.19,-.495),(.517,.203,.259),.064,seg=3)
box(blk,(-.442,1.188,-.366),(.468,.165,.014),.006)
for i in range(2):
    x=-.532+i*.18
    cyl(chrome,(x,1.18,-.354),.077,.009,Z,36)
    cyl(gauge_face,(x,1.18,-.347),.071,.009,Z,36)
    ring(trim,(x,1.18,-.345),Z,.0745,.003,52,6)
    ring(steel,(x,1.18,-.341),Z,.0658,.001,52,5)
    for j in range(21):
        a=-2.18+j*.218
        m=redline if i==1 and j>=16 else dial
        if (i==0 and j%4==0) or (i==1 and j%5==0):
            text(m,str(j*10 if i==0 else int(j*.4)),(x+.043*sin(a),1.18+.043*cos(a),-.34),.0135)
        major=j%(5 if i else 4)==0
        box(m,(x+.059*sin(a),1.18+.059*cos(a),-.341),
            (.0029 if major else .0016,.012 if major else .006,.002),.0004,R(Z,-a))
        if i and j>=16:
            box(redline,(x+.066*sin(a),1.18+.066*cos(a),-.341),(.013,.003,.001),.0002,R(Z,-a))
    text(dial,'km/h' if i==0 else 'x1000',(x,1.16,-.339),.011)
    cyl(trim,(x,1.18,-.334),.009,.01,Z,12)
for x in [-.784,-.112,.112,.783]:
    cyl(blk,(x,1.113,-.401),.055,.029,Z,24)
    ring(rim,(x,1.113,-.387),Z,.052,.005)
    for i in range(-2,3):box(trim,(x,1.113+i*.015,-.384),(.081,.006,.009))
box(blk,(0,1.004,-.39),(.355,.129,.07),.02)
for i in range(-1,2):
    cyl(rim,(i*.092,1.007,-.351),.035,.031,Z,24)
    cyl(trim,(i*.092,1.007,-.334),.029,.006,Z,24)
text(roof,'S A B L E',(.455,1.113,-.399),.054)
box(blk,(0,.877,2.113),(1.539,.58,.088),.026)
box(trim,(0,.818,.228),(.295,.268,1.133),.068)
box(blk,(0,.954,-.119),(.19,.024,.21),.012)
rod(trim,(0,.945,-.102),(0,1.075,-.055),.021)
cyl(blk,(0,1.073,-.056),.043,.069,Y,22,.016)
rod(blk,(-.442,1.057,-.46),(-.442,1.15,-.213),.052)
# Instrument binnacle, needles in Godot. Separate column stalks with end caps.
for sign in (-1,1):
    line(trim,[(-.442,1.092,-.302),(-.442+.12*sign,1.116,-.296),(-.442+.182*sign,1.133,-.291)],.009,12)
    rod(blk,(-.442+.155*sign,1.125,-.292),(-.442+.216*sign,1.139,-.29),.016,16)
    for j in range(3):
        cyl(rim,(-.442+(.171+.008*j)*sign,1.133,-.291),.0163,.002,X,16)
panel=R(Y,-.22)@R(X,-.123)
base_pos=V((0,1.31,-.56))
box(blk,base_pos,(.322,.155,.067),.016,panel,3)
box(steel,base_pos+panel@V((0,0,.033)),(.299,.134,.014),.006,panel)
box(blk,base_pos+panel@V((0,0,.04)),(.289,.124,.006),.003,panel)
box(trim,base_pos+panel@V((0,.082,.017)),(.331,.014,.108),.005,panel)
for sign in (-1,1):
    cyl(rim,base_pos+panel@V((.153*sign,.002,.035)),.004,.006,panel@Z,10)
for s in [-1,1]:
    for z in [.275,1.20]:
        x=s*(.443 if z<1 else .285)
        half=.287 if z<1 else .271
        box(seat,(x,.857,z),(2*half,.196,.57),.07,seg=3)
        box(seat,(x,1.13,z+.255),(2*half-.003,.617,.165),.069,R(X,.14),seg=3)
        for h in [-1,1]:
            box(trim,(x+h*(half-.048),1.124,z+.206),(.109,.531,.201),.047,R(X,.14))
            rod(chrome,(x+h*.087,1.397,z+.273),(x+h*.087,1.55,z+.285),.013)
        box(seat,(x,1.504,z+.284),(.348,.206,.154),.056,seg=3)
    box(trim,(s*.85,1.017,.093),(.064,.364,1.737),.03)
    box(trim,(s*.85,1.127,1.501),(.064,.142,1.134),.02)
    for z in [-.186,.745]:
        box(blk,(s*.796,1.021,z),(.117,.068,.424),.027)
box(blk,(0,1.68,-.388),(.263,.081,.057),.022)
box(silver,(0,1.68,-.358),(.242,.062,.006),.002)
rod(trim,(0,1.706,-.391),(0,1.762,-.523),.012)
part='Steering'
origin=V((0,0,0))
ring(blk,(0,0,0),Z,.181,.019,64,14)
# Centre tape and two striped hand grips.
for a in (-.058,.058):
    ring(blk,R(Z,a)@V((0,.181,0)),R(Z,a)@X,.019,.001,16,5)
for j in range(-2,3):
    a=j*.021
    cyl(index_tape,R(Z,a)@V((0,.181,0)),.0196,.0044,R(Z,a)@X,16)
for s in [-1,1]:
    for j in range(-7,9):
        a=j*.052
        cyl(trim,R(Z,a)@V((s*.181,0,0)),.01955,.0102,R(Z,a)@Y,14)
    for a in [-.397,.454]:
        ring(blk,R(Z,a)@V((s*.181,0,0)),R(Z,a)@Y,.019,.0011,14,5)
    for a in [-.379,.436]:
        ring(web,R(Z,a)@V((s*.181,0,0)),R(Z,a)@Y,.019,.00055,14,5)
box(trim,(0,0,0),(.178,.098,.061),.027)
box(blk,(0,0,.023),(.136,.076,.021),.01,seg=4)
box(trim,(0,.001,.027),(.128,.069,.014),.006,seg=3)
emblem((0,.004,.036),.031)
text(rim,'S A B L E',(0,-.018,.035),.007)
for a in [pi*.54,-pi*.54,pi]:
    box(steel,(sin(a)*.116,cos(a)*.116,0),(.037,.126,.025),.011,R(Z,-a))
for s in (-1,1):
    for j in range(3):
        box(blk,(s*(.107+j*.016),-.013-j*.002,.015),(.013,.021,.008),.002)
        box(chrome,(s*(.107+j*.016),-.009-j*.002,.019),(.006,.001,.001),.0002)
for j in range(112):
    a=j*2*pi/112
    rod(web,(.166*cos(a),.166*sin(a),.011),(.166*cos(a+.028),.166*sin(a+.028),.011),.0008,5)
# Parked on the scuttle. The same local pivot and angle are animated in game.
part='Wiper'
cyl(blk,(0,0,0),.015,.024,Z,14,.002)
line(steel,[(0,0,0),(-.052,.012,-.011),(-.297,.017,-.018),(-.351,0,-.012)],.005,9)
box(blk,(-.352,0,-.006),(.577,.009,.011),.003)
box(trim,(-.349,0,-.012),(.436,.008,.008),.002)
box(blk,(-.351,0,-.013),(.059,.018,.019),.004)
for s in (-1,1):
    rod(steel,(-.351,0,-.021),(-.351+s*.194,0,-.012),.003)
# All-terrain wheel. Bead, sidewall, staggered lug pattern, ventilated alloy rim.
part='Wheel'
profile=[(.111,.221),(.128,.23),(.14,.257),(.151,.298),(.152,.336),(.143,.37),(.122,.396),(.09,.405),(.036,.406)]
lathe(rubber,(0,0,0),X,profile+[(-x,y) for x,y in reversed(profile)],64)
for s in [-1,1]:
    ring(blk,(s*.149,0,0),X,.327,.005,56,5)
    ring(trim,(s*.144,0,0),X,.285,.004,56,5)
    for j in range(32):
        a=2*pi*j/32
        # Raised blocks, intentional alternating gap on the shoulders
        r=R(X,a)
        c=r@V((s*.104,.403,0))
        box(rubber,c,(.085,.035,.057 if j%2 else .05),.004,r@R(Z,-.153*s)@R(Y,s*.173),seg=1)
        box(rubber,r@V((s*.141,.369,0)),(.021,.053,.045),.003,r@R(Z,.32*s)@R(X,.14*s),seg=1)
        box(rubber,R(X,a+.064)@V((s*.033,.412,0)),(.07,.024,.05),.004,r@R(Y,-s*.36),seg=1)
lathe(steel,(0,0,0),X,[(-.12,.219),(-.119,.24),(-.103,.241),(-.1,.221),(.097,.221),(.115,.237),(.132,.236),(.132,.205),(.083,.195),(-.116,.197)],48)
ring(rim,(.13,0,0),X,.224,.006,48,6)
ring(blk,(.13,0,0),X,.209,.007,48,6)
cyl(steel,(.083,0,0),.084,.097,X,32,.008)
cyl(blk,(.132,0,0),.048,.026,X,24,.004)
cyl(rim,(.148,0,0),.036,.009,X,24)
emblem((.154,0,0),.028,R(Y,pi/2),blk)
for i in range(6):
    a=2*pi*i/6
    r=R(X,a)
    cyl(chrome,r@V((.138,.065,0)),.011,.022,X,6,.002)
    for s in [-1,1]:
        box(rim,r@V((.096,.14,s*.031)),(.051,.153,.035),.007,r@R(X,s*.237)@R(Z,-.108),seg=1)
    for j in range(4):cyl(chrome,R(X,a+pi*j/12)@V((.138,.215,0)),.0046,.006,X,6)
for a,word in [(0,'S A B L E'),(pi,'A L L   T E R R A I N')]:
    chars=word.replace(' ','')
    for i,ch in enumerate(chars):
        phi=a+(i-(len(chars)-1)/2)*(-.101)
        text(seat,ch,R(X,phi)@V((.152,.302,0)),.036,R(X,phi)@R(Y,pi/2))
# Separate vented rotor, bolted hat, 34 radial vanes. Each annulus is
# closed at its own inner and outer rim. The spare has no disc or upright.
part='Rotor'
track=material('BrakeTrack','87837A',.33,.82)
hat=material('RotorBell','423E3B',.47,.6)
for d in (-.026,-.004):
    lathe(track,(d,0,0),X,[(-.0044,.1707),(-.0034,.172),(.0034,.172),(.0044,.1707),
        (.0044,.107),(.0031,.105),(-.0031,.105),(-.0044,.107)],64)
for j in range(34):
    r=R(X,(j+.5)*2*pi/34)
    box(casting,r@V((-.015,.1378,0)),(.0134,.061,.0044),0,r)
lathe(hat,(0,0,0),X,[(-.015,.085),(-.011,.112),(-.009,.115),(-.002,.115),(.004,.098),(.043,.094),(.043,.042),(.027,.042),(.026,.079),(-.015,.081)],48)
for j in range(8):
    r=R(X,j*pi/4)
    cyl(steel,r@V((.009,.099,0)),.0055,.010,X,8)
# The brake caliper and upright steer and articulate but do not spin.
part='Upright'
cyl(casting,(-.121,0,0),.077,.142,X,20,.005)
for s in [-1,1]:
    rod(casting,(-.116,.035*s,0),(-.151,.127*s,0),.035,12)
    cyl(blk,(-.152,.126*s,0),.037,.043,Y,12,.006)
for s in [-1,1]:
    box(caliper,(-.015+s*.034,0,.144),(.028,.137,.056),.012)
    box(blk,(-.015+s*.0183,0,.142),(.0045,.111,.047),.002)
    for j in [-1.,1.]:
        cyl(steel,(-.015+s*.049,j*.051,.149),.007,.006,X,7)
box(caliper,(-.015,0,.174),(.091,.126,.022),.009)
for y in [-.039,.039]:
    cyl(casting,(.032,y,.148),.009,.009,X,7)
    cyl(steel,(.022,y,.144),.021,.008,X,12)
rod(casting,(-.086,.014,0),(-.053,.011,.147),.021,10)
# A forged lower A-arm and tubular upper control arm. Both models pivot
# around their own longitudinal inner pin and extend along local +X.
for low in (True,False):
    part='Lower' if low else 'Upper'
    reach,offset=(.493,.029) if low else (.474,.014)
    span=math.hypot(reach,offset)
    bush=.215 if low else .204
    bore=.046 if low else .034
    # Two legs leave room for the coilover through the upper fork.
    for s in [-1.,1.]:
        z=s*bush
        cyl(steel,(0,0,z),bore,.094,Z,18,.003)
        cyl(blk,(0,0,z),bore*.79,.111,Z,18,.003)
        cyl(rim,(0,0,z),.018,.128,Z,12,.001)
        for j in [-1.,1.]:
            cyl(chrome,(0,0,z+j*.066),.022,.011,Z,6,.002)
        if low:
            # Tapered pressings, bottom rib and cast ball joint.
            loft(casting,[[(x,yy*k,(q+zz*w)*s) for k,w in [(-1,-1),(1,-1),(1,1),(-1,1)]]
                for x,yy,q,zz in [(.00,.026,bush,.032),(.18,.032,.144,.045),(.32,.034,.082,.060),(.425,.027,.029,.037),(span,.021,0,.02)]],.006)
            rod(steel,(.023,-.025,z),(.421,-.025,s*.033),.009,10)
            rod(casting,(.017,.021,z),(.309,.028,s*.081),.011,10)
        else:
            b=(.245,.025,.178*s)
            c=(.343,.037,.137*s)
            line(steel,[(.0,.0,z),b,c,(span,0.,0.)],.022,14)
            for joint in [b,c]:cyl(casting,joint,.024,.052,X,16,.005)
    cyl(casting,(span,0,0),.044,.049,Y,20,.005)
    cyl(blk,(span,.025 if low else -.025,0),.038,.038,Y,16,.006)
    cyl(chrome,(span,-.029 if low else .029,0),.022,.014,Y,6,.002)
    if low:
        section(steel,1,-.025,.027,[(.182,-.142),(.182,.142),(.394,.060),(.44,0.),(.394,-.06)],.006)
        cyl(casting,(.29,.036,0.),.089,.032,Y,20,.004)
        cyl(blk,(.29,.065,0.),.060,.048,Y,20,.007)
        for s in [-1,1]:cyl(chrome,(.245,.055,.063*s),.009,.015,Y,6,.001)
# CV shaft, tripods, moulded gaiters and boot clips. Unit span on +X.
part='Driveshaft'
cyl(steel,(.5,0.,0.),.022,.985,X,14,.003)
for s in [-1,1]:
    end=.5+s*.421
    cyl(casting,(end,0,0),.057,.149,X,20,.004)
    for j in range(6):
        xx=end-s*(.075+.029*j)
        lathe(blk,(xx,0.,0.),X,[(-.018,.034),(-.009,.055-.002*j),(.004,.056-.002*j),(.018,.034),(.018,.021),(-.018,.021)],16)
    for j in [.061,.25]:
        cyl(chrome,(end-s*j,0.,0.),.048 if j<.1 else .036,.011,X,16,.001)
# Unit-length coil. The renderer rescales its axis between the actual seats.
part='Coil'
rings=[]
for j in range(177):
    u=j/176
    a=u*16*pi
    # Closed end turns have a shorter pitch.
    k=.5-.5*cos(pi*u)
    h=(u*.64+k*.36)-.5
    center=V((.071*cos(a),h,.071*sin(a)))
    radial=V((cos(a),0,sin(a)))
    rings.append([center+.009*radial*cos(b*pi/4)+.019*Y*sin(b*pi/4) for b in range(8)])
loft(powdercoat,rings,sm=True)
for y in [-.49,.49]:
    cyl(casting,(0,y,0),.086,.045,Y,20,.005)
    ring(blk,(0,y*.93,0),Y,.071,.009,20)
gear_source=base/'tools'/'running_gear.py'
exec(compile(gear_source.read_text(encoding='utf8'),str(gear_source),'exec'))
# The driver is built with the same coordinate conversion and mesh primitives.
pilot_source=base/'tools'/'pilot.py'
exec(compile(pilot_source.read_text(encoding='utf8'),str(pilot_source),'exec'))
make_pilot()
shade_source=base/'tools'/'shade.py'
exec(compile(shade_source.read_text(encoding='utf8'),str(shade_source),'exec'))
# Export one mesh per movable assembly and retain an assembled editable master.
built={}
for part in groups:
    obj=build(part);built[part]=obj
    occlude(obj,base)
    obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(assets/(part.lower()+'.glb')),export_format='GLB',use_selection=True,export_yup=True,export_materials='EXPORT',export_vertex_color='ACTIVE',export_animations=False,export_cameras=False,export_lights=False)
    obj.select_set(False)
wheel=built['Wheel']
rotor=built['Rotor']
upright=built['Upright']
coil=built['Coil']
for idx,(x,y,z,a) in enumerate([(.84,.401,zf,0),(-.84,.401,zf,pi),(.84,.404,zr,0),(-.84,.404,zr,pi),(-.19,1.07,2.493,-pi/2)]):
    obj=wheel.copy() if idx else wheel
    if idx:bpy.context.collection.objects.link(obj)
    obj.location=(x,-z,y-.746);obj.rotation_euler.z=a
    if idx<4:
        disc=rotor.copy() if idx else rotor
        if idx:bpy.context.collection.objects.link(disc)
        disc.location=obj.location;disc.rotation_euler.z=a
        if idx>=2:disc.scale=(1,.914,.914)
        knuckle=upright.copy() if idx else upright
        spring=coil.copy() if idx else coil
        if idx:
            bpy.context.collection.objects.link(knuckle);bpy.context.collection.objects.link(spring)
        knuckle.location=obj.location;knuckle.rotation_euler.y=-a
        if idx>=2:knuckle.scale=(1,.914,.914)
        p=V((math.copysign(.502 if idx<2 else .512,x),-z,y-.746+.035))
        q=V((math.copysign(.478 if idx<2 else .492,x),-z,.147))
        spring.location=(p+q)*.5
        spring.rotation_euler=(q-p).to_track_quat('Z','Y').to_euler()
        spring.scale.z=(q-p).length
steer=built['Steering'];steer.location=(-.442,.213,1.15-.746);steer.rotation_euler.x=-.36
# Keep the editable arms and CV shafts in road position as well.
for name,location,h,z,offset,reach in [
        ('Lower',.214,.401-.119+.029,zf,-.029,.493),
        ('Upper',.218,.401+.157+.014,zf,-.014,.474),
        ('Driveshaft',.123,.433,zf,-.032,.561)]:
    for j,s in enumerate([1,-1]):
        obj=built[name] if j==0 else built[name].copy()
        if j:bpy.context.collection.objects.link(obj)
        obj.location=(s*location,-z,h-.746)
        obj.rotation_mode='QUATERNION'
        obj.rotation_quaternion=(R(Z,0 if s>0 else pi)@R(Y,-math.atan2(offset,reach))).to_quaternion()
        if name=='Driveshaft':obj.scale.x=math.hypot(offset,reach)
built['Backcase'].location=(0,-zr,.404-.746)
for part in ('RollingFrame','FrontCradle','RearCradle'):
    built[part].hide_set(True)
    built[part].hide_render=True
seat_pilot(built)
for idx,x in enumerate([-.074,.646]):
    obj=built['Wiper'] if not idx else built['Wiper'].copy()
    if idx:bpy.context.collection.objects.link(obj)
    obj.location=(x,.865,1.223-.746)
    obj.rotation_euler=(R(X,.5515)@R(Y,.070)).to_euler()
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(base/'tools'/'Sable.blend'))
