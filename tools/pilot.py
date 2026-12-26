"""Original Sable driver. Executed by sable.py with the shared mesh builder.
The Blender master is posed at 9 and 3. The exported assemblies retain their
individual joint origins for the in-game two-link arm solver.
"""
def make_pilot():
    global part,origin
    # Canvas jacket, graphite trousers, leather gloves, satin helmet.
    navy=material('CanvasNavy','234047',.87)
    yoke=material('CanvasYoke','426068',.81)
    shade=material('CanvasShadow','152D34',.86)
    khaki=material('FieldCloth','615949',.88)
    tan=material('OiledLeather','825033',.72)
    sand=material('Suede','986239',.85)
    edge=material('Piping','D9AA78',.75)
    palm=material('GripLeather','332E29',.73)
    grain=material('GripPanel','544436',.68)
    frost=material('Shell','DADACE',.27,.18)
    lens=material('FaceShield','142730',.14,.69)
    liner=material('Gaiter','202528',.93)
    strap=material('Harness','29292A',.78)
    safety=material('CopperBand','DE7432',.54)
    threads=material('Thread','C7B592',.82)
    D=-.443

    def oval(mat,c,s,r=I,n=14,k=10):
        rx,ry,rz=s
        rings=[]
        for j in range(k+1):
            p=pi*((j+.045)/(k+.09)-.5)
            rings.append([V(c)+r@V((rx*cos(p)*cos(a*2*pi/n),ry*sin(p),rz*cos(p)*sin(a*2*pi/n))) for a in range(n)])
        loft(mat,rings,sm=True)

    def fabric(mat,rows,n=20,folds=0.):
        rings=[]
        for x,y,z,a,b in rows:
            row=[]
            for j in range(n):
                t=2*pi*j/n
                size=1.+folds*(.54*cos(t*7-y*15)+.36*sin(t*5+y*13))
                row.append(V((x+a*cos(t)*size,y,z+b*sin(t)*size)))
            rings.append(row)
        loft(mat,rings,sm=True)

    def welt(mat,path,r=.001,sides=6):
        line(mat,path,r,sides)
        for p in path[1:-1]:oval(mat,p,(r,r,r),n=sides,k=4)

    def ribbon(mat,path,w,th=.004):
        rows=[]
        for j,c in enumerate(path):
            tangent=(V(path[min(j+1,len(path)-1)])-V(path[max(0,j-1)])).normalized()
            side=tangent.cross(Z).normalized()
            normal=side.cross(tangent)
            rows.append([V(c)+side*x+normal*y for x,y in [(-w/2,-th/2),(w/2,-th/2),(w/2,th/2),(-w/2,th/2)]])
        loft(mat,rows,min(.0006,th*.18),True)

    part='Trousers'
    origin=V((0,.746,0))
    # Trousers, shoes and low dashboard footwell.
    oval(khaki,(D,1.003,.293),(.192,.093,.161))
    for s in (-1,1):
        x=D+s*.149
        # Knees fan to either side of the lower rim and sit above the footwell.
        oval(khaki,(D+s*.123,.962,.052),(.084,.076,.269),R(Y,-s*.123)@R(X,-.194))
        oval(khaki,(x,.909,-.177),(.076,.073,.084))
        rod(khaki,(x,.903,-.177),(x,.782,-.401),.061,14)
        oval(grain,(x,.79,-.454),(.062,.059,.125),R(X,.247))
        box(blk,(x,.755,-.45),(.114,.027,.244),.012,R(X,.19))
        for j in range(4):
            box(strap,(x,.85-j*.004,-.503+j*.018),(.077,.006,.009),.002)
    part='Pilot'
    fabric(navy,[(D,1.019,.316,.172,.111),(D,1.046,.302,.18,.123),
                 (D,1.069,.304,.166,.123),(D,1.093,.303,.18,.126),
                 (D,1.127,.314,.164,.122),(D,1.228,.313,.172,.126),
                 (D,1.305,.316,.196,.126),(D,1.337,.326,.195,.116),
                 (D,1.367,.344,.154,.093),(D,1.396,.335,.081,.072)],28,.054)
    fabric(yoke,[(D,1.303,.316,.198,.128),(D,1.336,.325,.199,.12),
                 (D,1.365,.34,.164,.102),(D,1.398,.332,.079,.078)],24,.034)
    cyl(liner,(D,1.399,.307),.077,.147,Y,20)
    fabric(shade,[(D,1.343,.309,.108,.101),(D,1.369,.307,.105,.098),
                  (D,1.423,.309,.095,.086)],22,.04)
    welt(blk,[(D,1.047,.176),(D,1.097,.165),(D,1.176,.179),(D,1.30,.181),(D,1.37,.193)],.004)
    box(rim,(D,1.334,.184),(.011,.026,.004),.0015)
    for h in [1.22,1.229]:box(yoke,(D+.092,h,.201),(.108,.004,.011),.001,R(Y,-.37))
    emblem((D+.092,1.277,.19),.038,R(Y,-.37),threads)
    ribbon(strap,[(D-.245,1.43,.443),(D-.183,1.408,.304),(D-.14,1.374,.233),
                  (D-.084,1.293,.176),(D,1.193,.171),(D+.136,1.065,.185),(D+.205,.987,.256)],.048)
    ribbon(strap,[(D-.20,1.03,.249),(D-.136,1.04,.199),(D,1.046,.158),
                  (D+.144,1.047,.201),(D+.205,.987,.243)],.049)
    box(trim,(D+.207,1.014,.235),(.042,.059,.039),.011,R(Z,-.55))
    box(red,(D+.218,1.03,.227),(.023,.019,.029),.004,R(Z,-.55))
    # Helmet referenced to the centre of the head. Closed visor and ear cups.
    part='Helmet'
    origin=V((0,0,0))
    fabric(frost,[(0,-.102,.029,.103,.105),(0,-.064,.015,.123,.122),
                  (0,.011,.006,.132,.138),(0,.056,.01,.125,.134),
                  (0,.091,.01,.112,.126),(0,.118,.014,.086,.105),
                  (0,.138,.018,.052,.068),(0,.146,.015,.018,.027)],32)
    fabric(blk,[(0,-.12,.01,.103,.11),(0,-.098,.011,.119,.123),
                (0,-.084,.013,.122,.116)],26)
    for s in [-1,1]:
        cyl(blk,(.117*s,-.033,.003),.069,.027,X,24,.005)
        cyl(frost,(.133*s,-.033,.003),.064,.014,X,24,.004)
        cyl(trim,(.141*s,-.002,-.028),.026,.006,X,24,.002)
        cyl(rim,(.145*s,-.002,-.028),.013,.006,X,12,.001)
        box(blk,(.149*s,-.003,-.028),(.003,.003,.017),.001)
        for j in range(3):
            box(shade,(.14*s,-.048-.011*j,.008),(.005,.006,.039),.0018,R(X,-.11))
        welt(safety,[(s*.077,.094,-.084),(s*.071,.125,-.03),
             (s*.068,.126,.032),(s*.066,.104,.095),
             (s*.068,.061,.126),(s*.072,.014,.123),(s*.08,-.04,.115)],.008)
        box(blk,(.041*s,.095,-.101),(.029,.014,.013),.004,R(X,.38))
    def shield(mat,rows,angle):
        band=[]
        for y,w,depth,curve in rows:
            band.append([V((w*sin(t*angle/12),y+curve*cos(t*angle/12),-depth*cos(t*angle/12)-.011)) for t in range(-12,13)])
        loft(mat,band,sm=True,caps=False)
    shield(blk,[(-.071,.138,.151,.014),(.002,.142,.162,.003),(.044,.14,.146,.016)],1.47)
    shield(lens,[(-.064,.141,.152,.016),(-.028,.145,.163,.004),
                 (.012,.146,.165,.005),(.042,.145,.15,.012)],1.385)
    # Brow lip and chin guard wrap around, leaving the sides tapered.
    shield(frost,[(-.117,.109,.152,-.011),(-.104,.117,.168,-.006),
                  (-.069,.127,.174,.0),(-.055,.128,.16,.004)],1.313)
    shield(blk,[(-.119,.111,.154,-.012),(-.109,.115,.163,-.006)],1.33)
    shield(frost,[(.051,.141,.151,.006),(.061,.138,.134,.01)],1.364)
    shield(safety,[(.063,.126,.128,.004),(.075,.124,.122,.007)],1.33)
    for j in range(6):
        x=(j-2.5)*.011
        box(blk,(x,-.084,-.185+x*x*4),(.006,.022,.005),.0015,R(Y,-x*8))
    emblem((0,.081,-.132),.017,R(X,.58),blk)
    for s in [-1,1]:
        box(trim,(s*.058,.031,.137),(.038,.022,.008),.004,R(Y,.47*s))
        for j in range(3):box(blk,(s*.058,.023+j*.008,.142),(.034,.004,.004),.001,R(Y,.47*s))

    # Arms point along local +Y. Positive local Z faces the top of a forearm
    # reaching toward the wheel. Avoid scaling after assembly so cuffs stay round.
    part='Sleeve'
    fabric(navy,[(0,-.061,0,.018,.018),(0,-.044,0,.051,.054),
                  (0,-.022,0,.070,.068),(0,.034,0,.076,.074),
                  (0,.081,0,.073,.069),(0,.108,0,.070,.066),
                  (0,.131,0,.075,.073),(0,.15,0,.071,.065),
                  (0,.18,0,.074,.061),(0,.237,0,.056,.055),
                  (0,.251,0,.064,.061),(0,.271,0,.059,.056),
                  (0,.294,0,.058,.055),(0,.32,0,.048,.045),
                  (0,.341,0,.031,.032),(0,.348,0,.018,.016)],18,.06)
    fabric(yoke,[(0,-.024,0,.071,.069),(0,.039,0,.077,.075),
                 (0,.073,0,.075,.071),(0,.09,0,.075,.071)],18,.049)
    fabric(safety,[(0,.087,0,.078,.074),(0,.093,0,.077,.072)],20,.043)
    oval(shade,(0,.282,-.033),(.054,.076,.034))
    part='Forearm'
    fabric(navy,[(0,-.051,0,.022,.029),(0,-.039,0,.042,.047),
                 (0,-.012,.004,.056,.058),(0,.013,0,.062,.055),
                 (0,.026,0,.058,.051),(0,.035,.006,.061,.057),
                 (0,.055,.005,.057,.056),(0,.104,.003,.056,.053),
                 (0,.162,0,.05,.046),(0,.173,0,.052,.049),
                 (0,.184,0,.047,.043),(0,.203,0,.053,.046),
                 (0,.217,0,.045,.041),(0,.227,0,.047,.041),
                 (0,.253,0,.039,.04),(0,.269,0,.035,.034)],20,.071)
    for side in [-1.,1.]:
        welt(yoke,[(side*.041,.056,.043),(side*.039,.103,.042),(side*.032,.164,.036),
                   (side*.036,.172,.036),(side*.029,.184,.034),(side*.034,.202,.035)],.0018)
    fabric(shade,[(0,.207,0,.051,.047),(0,.21,0,.053,.048),(0,.25,0,.045,.044),
                  (0,.259,0,.044,.043)],20,.034)
    fabric(safety,[(0,.233,0,.049,.046),(0,.24,0,.048,.045)],20,.035)
    box(liner,(0,.224,.046),(.062,.028,.009),.004)
    box(safety,(0,.224,.051),(.043,.002,.0015),.0004)
    for s in [-1,1]:
        part='LeftGrip' if s<0 else 'RightGrip'
        def hand(x,y,z):return V((x*s,y,z))

        def palm_rows(mat,rows):
            result=[]
            for x,y,z,a,b in rows:
                band=[]
                for i in range(20):
                    t=pi*i*.1
                    # Rounded-square cross-section blends palm into the cuff.
                    u=math.copysign(abs(cos(t))**.84,cos(t))
                    v=math.copysign(abs(sin(t))**.84,sin(t))
                    band.append(hand(x+a*u,y+b*v,z))
                result.append(band)
            loft(mat,result,sm=True)

        palm_rows(palm,[(.036,.002,-.01,.009,.033),(.037,0,.001,.016,.043),
                        (.031,-.002,.017,.018,.049),(.024,-.004,.031,.024,.052),
                        (.022,-.006,.051,.026,.049),(.023,-.014,.073,.024,.044),
                        (.026,-.025,.091,.023,.036),(.026,-.026,.113,.025,.035)])
        # Leather back and reinforced padding across the metacarpals.
        palm_rows(tan,[(.04,.0,-.009,.01,.038),(.042,-.001,.004,.015,.045),
                       (.037,-.002,.021,.018,.051),(.027,-.006,.049,.026,.049),
                       (.025,-.013,.064,.027,.046),(.026,-.021,.084,.022,.04)])
        def finger(mat,path,n=12):
            rows=[]
            for i,(point,thick,wide) in enumerate(path):
                span=path[min(i+1,len(path)-1)][0]-path[max(0,i-1)][0]
                side=span.normalized().cross(Y).normalized()
                rows.append([point+side*thick*cos(j*2*pi/n)+Y*wide*sin(j*2*pi/n) for j in range(n)])
            loft(mat,rows,sm=True)

        # Four individual bent fingers. The palm faces the rim, with the
        # first knuckles outside the hoop and the fingertips behind it.
        for j in range(4):
            y=.034-j*.0227
            k=[1.04,1.06,1.,.86][j]
            depth=-.006*j if j<2 else (-.003 if j==2 else .002)
            offset=depth*.44
            finger(palm,[(hand(.03,y,.038+depth),.012,.011*k),
                         (hand(.039,y,.013+offset),.015,.0113*k),
                         (hand(.036,y,-.006+offset),.016,.011*k),
                         (hand(.029,y,-.021),.013,.0114*k),
                         (hand(.015,y,-.031),.011,.011*k),
                         (hand(-.002,y,-.033),.0114,.0108*k),
                         (hand(-.015,y,-.029),.011,.01*k),
                         (hand(-.021,y,-.023),.008,.009*k),
                         (hand(-.023,y,-.02),.005,.005*k)])
            finger(tan,[(hand(.038,y,.009),.014,.0117*k),
                        (hand(.038,y,-.004+offset),.016,.0116*k),
                        (hand(.030,y,-.021),.014,.0113*k),
                        (hand(.024,y,-.026),.013,.0109*k)])
            oval(sand,hand(.049,y-.003,.013+depth),(.008,.0109*k,.019),R(X,.05),12,7)
            oval(grain,hand(.046,y,-.012),(.007,.0098*k,.009),R(Y,-s*.38),10,6)
            welt(edge,[hand(.051,y-.006,.007),hand(.052,y-.007,.02),hand(.048,y-.008,.036)],.00067,5)
        # Thumb laid against the inner shoulder on the driver's side.
        finger(tan,[(hand(.026,.004,.066),.018,.023),
                    (hand(.016,.017,.055),.02,.024),
                    (hand(-.002,.027,.046),.019,.021),
                    (hand(-.014,.04,.033),.016,.017),
                    (hand(-.022,.053,.022),.014,.014),
                    (hand(-.024,.062,.013),.012,.011),
                    (hand(-.023,.066,.011),.008,.008)])
        oval(sand,hand(-.019,.055,.029),(.013,.017,.009),R(X,-.61),12,7)
        welt(edge,[hand(.01,.035,.066),hand(-.008,.045,.054),hand(-.02,.052,.04),hand(-.026,.064,.026)],.00084,5)
        welt(grain,[hand(.002,-.008,.057),hand(.006,.002,.043),hand(-.01,.014,.032),hand(-.023,.032,.017)],.002)
        # Wrist closure, piping, and an embroidered mountain mark.
        palm_rows(grain,[(.023,-.014,.061,.027,.046),(.026,-.016,.068,.029,.046),
                         (.026,-.025,.092,.028,.04),(.026,-.027,.112,.032,.041)])
        palm_rows(palm,[(.026,-.017,.069,.03,.046),(.026,-.022,.086,.031,.044)])
        palm_rows(edge,[(.026,-.021,.084,.032,.045),(.026,-.022,.086,.032,.045)])
        box(palm,hand(.030,.021,.077),(.04,.009,.023),.003,R(X,.27))
        emblem(hand(.030,.026,.077),.014,R(X,-1.31),edge)
        for j in range(6):
            a=pi*(j+.5)/6.
            rod(threads,hand(.027+.025*cos(a),-.015+.047*sin(a),.065),
                hand(.027+.025*cos(a+.25),-.015+.047*sin(a+.25),.065),.00052,5)

    origin=V((0,0,0))

def seat_pilot(built):
    change=R(X,pi/2)
    def attach(obj,point,rotation=I):
        obj.location=change@V(point)
        obj.rotation_euler=(change@rotation@change.transposed()).to_euler()
    def place_arm(obj,start,end):
        y=(end-start).normalized()
        z=X.cross(y).normalized()
        rot=M((y.cross(z),y,z)).transposed()
        attach(obj,start,rot)
    attach(built['Helmet'],(-.443,1.548-.746,.292))
    for i,s in enumerate([-1.,1.]):
        rim=V((-.442,1.15-.746,-.213))+R(X,-.36)@V((.181*s,0,0))
        attach(built[['LeftGrip','RightGrip'][i]],rim,R(X,-.36))
        wrist=rim+R(X,-.36)@V((s*.026,-.028,.085))
        start=V((-.443+.188*s,1.354-.746,.302))
        reach=(wrist-start).length
        axis=(wrist-start).normalized()
        pole=V((s*.39,-1.,.34))
        pole=(pole-axis*pole.dot(axis)).normalized()
        along=(.303**2-.263**2+reach**2)/(2*reach)
        elbow=start+axis*along+pole*sqrt(max(0.,.303**2-along**2))
        sleeve=built['Sleeve']
        forearm=built['Forearm']
        if i:
            sleeve=sleeve.copy()
            forearm=forearm.copy()
            bpy.context.collection.objects.link(sleeve)
            bpy.context.collection.objects.link(forearm)
        place_arm(sleeve,start,elbow)
        place_arm(forearm,elbow,wrist)
