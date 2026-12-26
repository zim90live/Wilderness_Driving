"""Original rolling chassis, stationary cross-members and a separate
differential casting. Executed inside sable.py. +Y up from the road.
The inspection frame excludes the belly guards and interior panels.
"""
def rotating_housing():
    global part,origin
    part="Backcase"
    origin=V((0,0,0))
    cyl(casting,(0,0,0),.061,1.43,X,24,.005)
    # Axle tubes with stepped forged ends and U-bolted spring mounts.
    for side in (-1,1):
        for x,r,w,mat in [( .167,.084,.092,casting),(.225,.072,.021,steel),(.612,.074,.045,steel),(.684,.079,.083,casting),(.709,.093,.024,steel)]:
            cyl(mat,(x*side,0,0),r,w,X,24,.004)
        for z in (-.071,.071):
            box(casting,(side*.513,.028,z),(.136,.047,.033),.004)
        for x in (.466,.562):
            pts=[(side*x,-.073*sin(pi*j/12),.073*cos(pi*j/12)) for j in range(13)]
            line(steel,pts,.007,8)
            for s in [-1,1]:
                cyl(steel,(side*x,.036,.073*s),.007,.098,Y,12)
                cyl(rim,(side*x,.061,.073*s),.012,.016,Y,6,.001)
        for j in range(6):
            angle=(j+.5)*pi/3.
            cyl(steel,(.722*side,.074*cos(angle),.074*sin(angle)),.009,.016,X,6,.001)
    # Cold-forged rear differential. Pinion faces the transfer case.
    lathe(casting,(0,0,0),Z,[(-.255,.047),(-.218,.069),(-.192,.073),(-.126,.089),(-.074,.121),(-.014,.145),(.033,.148),(.041,.15),(.052,.15),(.052,.044),(-.255,.025)],32)
    cyl(steel,(0,0,-.247),.072,.021,Z,24,.002)
    cyl(blk,(0,0,.055),.145,.011,Z,32,.002)
    lathe(steel,(0,0,0),Z,[(.058,.148),(.072,.15),(.077,.128),(.101,.119),(.143,.084),(.151,.073),(.151,0),(.058,0)],16)
    cyl(rim,(.014,.013,.154),.018,.011,Z,6,.002)
    for j in range(12):
        a=(j+.5)*pi/6
        cyl(rim,(.138*cos(a),.138*sin(a),.078),.009,.013,Z,6,.001)
    for k in [-1.,1.]:
        for x in [-.044,.044]:
            rod(casting,(x,.093*k,-.086),(x,.053*k,-.202),.013)
    line(blk,[(.688,.051,.04),(.608,.059,.055),(.228,.059,.055),(.188,.087,.061),(.13,.107,.063)],.007,8)

def rolling_frame():
    global part,origin
    part="RollingFrame"
    origin=V((0,.746,0))
    alloy=material('GearAlloy','787973',.42,.53)
    enamel=material('Cobalt','294355',.38,.44)
    bronze=material('HeatTint','715749',.41,.62)
    cold=material('OilCap','A77D42',.39,.28)
    for s in (-1,1):
        # The longitudinal kick-up follows the shape of the axle tunnel.
        stations=[(-2.176,.35,.521),(-1.868,.34,.51),(-1.69,.246,.471),(-.935,.246,.471),
            (-.66,.49,.449),(1.13,.49,.449),(1.345,.49,.75),(1.685,.49,.75),
            (1.902,.49,.449),(2.207,.49,.449)]
        loft(steel,[[(x*s+.047*i,y+.077*j,z) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]] for z,x,y in stations],.01)
        for off in (-1,1):
            loft(trim,[[(x*s+.05*i,y+.076*off+.006*j,z) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]] for z,x,y in stations],.004)
        for z in [-.57,-.03,.51,.99,1.488,1.959]:
            y=.75 if z==1.488 else .449
            box(casting,(s*.49,y,z),(.118,.172,.091),.009)
            for x in [.452,.527]:
                for sign in [-1,1]:
                    cyl(rim,(s*x,y+.088,z+sign*.029),.009,.013,Y,6,.001)
        part="FrontCradle"
        # Four control-arm clevises with slots for the bushes.
        for y,x,gap in [(.311,.214,.215),(.572,.218,.204)]:
            for sign in [-1,1]:
                z=zf+gap*sign
                for t in [-1,1]:
                    box(casting,(x*s,(.475+y)*.5,z+t*.058),(.127,abs(.475-y)+.079,.013),.005)
                cyl(steel,(s*x,y,z),.019,.137,Z,14)
                for t in [-1,1]:cyl(rim,(x*s,y,z+t*.074),.022,.02,Z,6,.002)
        # Shock towers, spring platforms and strut bracing.
        for x,z in [(.478,zf),(.492,zr)]:
            part='FrontCradle' if z==zf else 'RearCradle'
            cyl(steel,(x*s,.94,z),.089,.057,Y,18,.006)
            cyl(blk,(x*s,.899,z),.083,.03,Y,18,.004)
            cyl(alloy,(x*s,.974,z),.054,.014,Y,16,.003)
            cyl(steel,(x*s,.984,z),.018,.018,Y,6,.001)
            for k in [-1.,1.]:
                a=(s*(.24 if z==zf else .49),.5 if z==zf else .72,z+.314*k)
                b=(s*x,.94,z+.059*k)
                rod(steel,a,b,.031,12)
                ring(steel,b,Y,.013,.006,10)
                cyl(rim,(x*s,.978,z+.07*k),.011,.015,Y,6)
        rod(steel,(.509*s,.659,zr-.136),(.49*s,.482,.994),.027,12)
        part="RollingFrame"
        for z in [-.54,.457,.90]:
            box(steel,(.59*s,.535,z),(.183,.048,.117),.01)
            cyl(blk,(.644*s,.579,z),.044,.053,Y,14,.005)
            cyl(rim,(.644*s,.612,z),.022,.027,Y,6,.003)
        # Brake pipe and fuel line, clipped along inboard rail.
        for dx in [0,.019]:
            path=[(s*(.431-dx),.493,.921),(s*(.431-dx),.486,.04),(s*(.431-dx),.472,-.613),(s*(.322-dx),.63,-.802)]
            line(bronze if dx else alloy,path,.006,9)
        for z in [-.34,.37,.79]:
            box(blk,(s*.426,.489,z),(.05,.018,.022),.004)
    # X braces and transmission support.
    for a,b in [((-.45,.473,.427),(.45,.473,1.033)),((.45,.473,.427),(-.45,.473,1.033))]:
        rod(steel,a,b,.032,12)
    for z,y,w in [(-2.103,.518,.76),(-.743,.456,.82),(-.042,.419,1.02),(1.125,.451,.90),(2.123,.463,1.)]:
        box(steel,(0,y,z),(w,.103,.085),.014)
    # Radiator, coolant reservoirs and engine on the front cross-member.
    box(blk,(0,.782,-1.928),(.774,.51,.09),.023)
    box(trim,(0,.782,-1.98),(.694,.409,.015),.005)
    for j in range(29):
        box(steel,(0,.596+.013*j,-1.991),(.695,.004,.008))
    for s in [-1.,1.]:
        box(alloy,(s*.369,.792,-1.928),(.049,.49,.091),.012)
        rod(steel,(.347*s,.98,-1.924),(.236*s,.52,-1.69),.018)
    part="FrontCradle"
    # Lower bridge, torsion sleeves, front differential and rack gaiters.
    box(steel,(0,.371,zf+.27),(.536,.101,.082),.013)
    box(steel,(0,.421,zf-.287),(.532,.097,.069),.013)
    cyl(steel,(0,.43,zf),.091,.374,X,16,.009)
    cyl(casting,(0,.428,zf),.118,.278,Z,16,.016)
    cyl(steel,(0,.428,zf-.125),.121,.031,Z,16,.004)
    cyl(casting,(0,.428,zf-.142),.085,.021,Z,16,.004)
    for j in range(10):
        a=pi*j/5.
        cyl(rim,(.101*cos(a),.428+.101*sin(a),zf-.143),.009,.012,Z,6,.001)
    cyl(alloy,(0,.519,zf+.172),.037,.773,X,16,.008)
    for s in [-1.,1.]:
        box(steel,(s*.201,.452,zf),(.067,.115,.603),.014)
        for z in [zf+.172,zf-.242]:
            box(casting,(s*.185,.488,z),(.058,.131,.088),.012)
            cyl(chrome,(s*.185,.551,z),.013,.028,Y,6,.002)
        for j in range(7):
            cyl(blk,(s*(.281+.018*j),.519,zf+.172),.045-.001*j,.013,X,14,.004)
    part="RearCradle"
    for s in [-1.,1.]:
        # Side rails include the trailing-arm pickup and two tower braces.
        box(steel,(s*.489,.452,.804),(.113,.135,.255),.009)
        rod(steel,(s*.489,.508,.813),(s*.489,.776,1.347),.054,12)
        rod(steel,(s*.489,.776,1.347),(s*.489,.776,1.815),.054,12)
        cyl(blk,(s*.51,.485,.733),.047,.121,X,16,.003)
        cyl(rim,(s*.51,.485,.733),.024,.143,X,8,.003)
    box(steel,(0,.519,.868),(.959,.075,.087),.014)
    part="RollingFrame"
    box(casting,(0,.654,-1.31),(.41,.364,.824),.055,seg=3)
    for s in [-1,1]:
        box(enamel,(s*.139,.868,-1.317),(.226,.199,.78),.036,R(Z,s*-.22),3)
        box(casting,(s*.155,.966,-1.317),(.233,.061,.798),.025,R(Z,s*-.22),3)
        for j in range(4):
            z=-1.602+.19*j
            cyl(rim,(s*.163,.996,z),.011,.024,Y,6,.002)
            line(bronze,[(s*.20,.755,z),(s*.281,.731,z),(s*.311,.647,z+.074),(s*.287,.58,z+.137)],.023,12)
        line(bronze,[(s*.285,.585,-1.447),(s*.285,.585,-.92),(s*.236,.478,-.624)],.037,14)
        line(blk,[(.06*s,1.023,-1.18),(.284*s,1.,-1.18),(.276*s,.91,-1.182)],.013,9)
    box(trim,(0,1.026,-1.339),(.235,.121,.645),.033,seg=3)
    for j in range(7):box(steel,(0,1.086,-1.402+.036*j),(.193,.009,.014),.003)
    box(caliper,(0,1.086,-1.519),(.191,.01,.086),.004)
    cyl(cold,(.179,1.004,-1.545),.035,.044,Y,14,.005)
    line(blk,[(0,1.062,-1.633),(.03,1.049,-1.71),(.287,.935,-1.762),(.315,.89,-1.928)],.038,14)
    # Gearbox case, cast strengthening fins, inspection seals, transfer.
    for z,w,r in [(-.808,.21,.194),(-.553,.337,.15),(-.313,.174,.143),(-.153,.171,.14)]:
        cyl(alloy,(0,.592,z),r,w,Z,16,.014)
        for v in [-1.,1.]:
            cyl(casting,(0,.592,z+w*.426*v),r+.009,.011,Z,16,.002)
        for j in range(9):
            a=(j+.5)*pi/9.
            rod(alloy,(r*cos(a),.592+r*sin(a),z-w*.4),(r*cos(a),.592+r*sin(a),z+w*.4),.009)
    box(casting,(0,.55,.076),(.352,.331,.287),.049,seg=4)
    for x in [-.127,-.075,-.021,.021,.075,.127]:
        box(steel,(x,.716,.076),(.018,.02,.176),.004)
    cyl(steel,(0,.515,.217),.084,.14,Z,14,.012)
    # Muffler shell, heat shields, fuel vessel, two over-centre bands.
    line(bronze,[(.236,.478,-.624),(.306,.446,-.285),(.306,.467,.992),(.262,.731,1.323),(.303,.757,1.725),(.262,.532,2.266)],.029,14)
    # The two branches meet behind the gearbox.
    line(bronze,[(-.236,.478,-.624),(-.168,.392,-.337),(.272,.392,-.186),(.306,.446,-.181)],.028,12)
    exit_axis=V((-.041,-.225,.541)).normalized()
    tip=V((.262,.532,2.266))
    cyl(chrome,tip+exit_axis*.014,.034,.078,exit_axis,16,.002)
    cyl(blk,tip+exit_axis*.053,.029,.005,exit_axis,16,.001)
    cyl(alloy,(.31,.469,.297),.089,.559,Z,20,.024)
    for z in [.066,.516]:
        cyl(casting,(.31,.469,z),.096,.034,Z,20,.003)
    box(steel,(-.147,.555,1.99),(.552,.245,.285),.048,seg=3)
    for x in [-.335,.035]:box(blk,(x,.559,1.99),(.046,.254,.289),.017)
    # Starter battery, studs and battery tie-down.
    box(trim,(-.489,.756,-.823),(.256,.183,.271),.014)
    box(blk,(-.489,.848,-.823),(.275,.029,.285),.008)
    box(casting,(-.489,.867,-.823),(.035,.012,.283),.003)
    for j in [-1,1]:
        cyl(red if j==1 else rim,(-.581,.878,-.825+.092*j),.023,.045,Y,13,.003)
    line(blk,[(-.582,.887,-.913),(-.624,.883,-.907),(-.641,.67,-.928),(-.322,.605,-.928)],.009)

rotating_housing()
rolling_frame()

