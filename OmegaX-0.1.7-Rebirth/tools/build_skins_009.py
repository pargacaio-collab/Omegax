"""Original Project X character models, authored from the supplied turnarounds.

Rebuild: blender -b --threads 4 --python tools/build_skins_009.py
The editable .blend files are kept under .gdignore. The game loads exported GLBs.
Coordinates in this authoring script are Godot coordinates, in meters: X right,
Y up, -Z forward. Export converts to glTF Y-up. Animation pivots match Omega X.
"""
from pathlib import Path
import math
import random
import sys
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "art" / "models"
SOURCES = OUT / "sources"
OUT.mkdir(parents=True, exist_ok=True)
SOURCES.mkdir(exist_ok=True)
(SOURCES / ".gdignore").touch()
bpy.context.preferences.filepaths.save_version = 0


def xyz(p):
    return (p[0], -p[2], p[1])


def material(name, color, rough=.84, metal=0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    bs = m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value = (*color, 1)
    bs.inputs["Roughness"].default_value = rough
    bs.inputs["Metallic"].default_value = metal
    return m


def pivot(name, parent, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    o.parent = parent
    o.location = xyz(at)
    return o


def mesh(name, parent, verts, faces, mat, smooth=True):
    data = bpy.data.meshes.new(name + "Geometry")
    data.from_pydata([xyz(v) for v in verts], [], faces)
    data.materials.append(mat)
    data.update()
    o = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(o)
    o.parent = parent
    for poly in data.polygons:
        poly.use_smooth = smooth
    return o


def loft(name, parent, rings, mat, segments=16, smooth=True, folds=0, open_front=False):
    """Rings: (y, half-width, half-depth, center-z[, center-x])."""
    verts = []
    count = segments + 1 if open_front else segments
    for j, ring in enumerate(rings):
        h, rx, rz, cz = ring[:4]
        cx = ring[4] if len(ring) > 4 else 0
        for i in range(count):
            a = (-math.pi + .37) + (math.tau - .74) * i / segments if open_front else i * math.tau / segments
            crease = 1 + folds * math.sin(a * 5 + j * 1.7) * math.sin(j * 2.1)
            verts.append((cx + math.sin(a) * rx * crease, h,
                          math.cos(a) * rz * crease + cz))
    faces = []
    for r in range(len(rings) - 1):
        for i in range(segments if open_front else count):
            k = i + 1 if open_front else (i + 1) % count
            faces.append((r*count+i, r*count+k, (r+1)*count+k, (r+1)*count+i))
    if not open_front:
        faces.extend([tuple(range(count-1,-1,-1)), tuple((len(rings)-1)*count+i for i in range(count))])
    o = mesh(name, parent, verts, faces, mat, smooth)
    if open_front:
        mod = o.modifiers.new("ClothThickness", "SOLIDIFY")
        mod.thickness = .003
    return o


def oval(name, parent, center, scale, mat, seg=16, rings=8):
    profiles = []
    for r in range(rings + 1):
        a = math.pi * r / rings
        profiles.append((center[1] + math.cos(a)*scale[1],
                         max(.0001,math.sin(a)*scale[0]),
                         max(.0001,math.sin(a)*scale[2]),center[2],center[0]))
    return loft(name,parent,profiles,mat,seg)


def box(name, parent, center, dimensions, mat, bevel=.003):
    bpy.ops.mesh.primitive_cube_add(size=1)
    o=bpy.context.object
    o.name=name
    o.parent=parent
    o.location=xyz(center)
    o.scale=(dimensions[0], dimensions[2], dimensions[1])
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.data.materials.append(mat)
    if bevel:
        m=o.modifiers.new("SoftClothEdges","BEVEL");m.width=bevel;m.segments=2
        o.modifiers.new("WeightedNormals","WEIGHTED_NORMAL")
    return o


def panel(name,parent,points,mat,thickness=0):
    o=mesh(name,parent,points,[tuple(range(len(points)))],mat,False)
    if thickness:
        m=o.modifiers.new("PanelThickness","SOLIDIFY");m.thickness=thickness
    return o


def tube(name,parent,points,radii,mat,sides=7,flatten=1):
    """A genuine curved tapered mesh; used for seams, hair locks and hood rolls."""
    pts=[Vector(p) for p in points]
    verts=[]
    for i,p in enumerate(pts):
        tangent=(pts[min(i+1,len(pts)-1)]-pts[max(0,i-1)]).normalized()
        reference=Vector((0,0,1)) if abs(tangent.z)<.9 else Vector((0,1,0))
        normal=tangent.cross(reference).normalized()
        binormal=tangent.cross(normal).normalized()
        radius=radii[i] if isinstance(radii,(tuple,list)) else radii
        for side in range(sides):
            a=math.tau*side/sides
            verts.append(p+normal*math.cos(a)*radius+binormal*math.sin(a)*radius*flatten)
    faces=[]
    for i in range(len(pts)-1):
        for side in range(sides):
            nxt=(side+1)%sides
            faces.append((i*sides+side,i*sides+nxt,(i+1)*sides+nxt,(i+1)*sides+side))
    faces.extend([tuple(range(sides-1,-1,-1)),tuple((len(pts)-1)*sides+i for i in range(sides))])
    return mesh(name,parent,verts,faces,mat)


def ribbon(name,parent,points,widths,mat):
    verts=[]
    for i,p in enumerate(points):
        before=points[max(0,i-1)];after=points[min(len(points)-1,i+1)]
        delta=Vector((after[0]-before[0],after[1]-before[1]))
        delta.normalize()
        width=widths[i] if isinstance(widths,(list,tuple)) else widths
        offset=Vector((-delta.y,delta.x))*width*.5
        verts.extend([(p[0]+offset.x,p[1]+offset.y,p[2]),(p[0]-offset.x,p[1]-offset.y,p[2])])
    faces=[(i*2,i*2+1,i*2+3,i*2+2) for i in range(len(points)-1)]
    return mesh(name,parent,verts,faces,mat,False)


def x_emblem(name,parent,center,size,mat,back=False):
    x,y,z=center
    # An original four-point compass mark, with a negative diamond in its center.
    for side in [-1,1]:
        ribbon(name,parent,[(x-side*size*.46,y-size*.55,z),(x+side*size*.46,y+size*.55,z)],size*.16,mat)
    points=[(x,y+size*.32,z),(x+size*.22,y,z),(x,y-size*.32,z),(x-size*.22,y,z)]
    for i in range(4):
        tube(name+"Diamond",parent,[points[i],points[(i+1)%4]],size*.035,mat,4)


def curve_lock(name,parent,points,widths,mat,sides=6):
    # Lens-shaped cross sections produce layered anime clumps, rather than cones.
    return tube(name,parent,points,widths,mat,sides,.36)


HUMAN_FACE_RINGS = [(-.140,.019,.030,-.006),(-.123,.043,.047,-.005),(-.093,.063,.059,-.004),
                    (-.049,.080,.071,0),(.010,.088,.078,.004),(.060,.084,.075,.009),
                    (.101,.064,.059,.012),(.121,.026,.030,.014)]


def face_surface(x, y, rings=HUMAN_FACE_RINGS):
    """Front surface of the exact head loft, in meters; decals follow the skin."""
    lo, hi = rings[0], rings[-1]
    for a,b in zip(rings,rings[1:]):
        if a[0] <= y <= b[0]: lo,hi=a,b;break
    weight=max(0,min(1,(y-lo[0])/max(hi[0]-lo[0],.0001)))
    rx=lo[1]+(hi[1]-lo[1])*weight
    rz=lo[2]+(hi[2]-lo[2])*weight
    cz=lo[3]+(hi[3]-lo[3])*weight
    return cz-rz*math.sqrt(max(.001,1-(x/rx)**2))


def face_patch(name,parent,points,mat,offset=.0013,rings=HUMAN_FACE_RINGS):
    # A sheet on the face, not a separate eye sphere or a flat floating sticker.
    verts=[(x,y,face_surface(x,y,rings)-offset) for x,y in points]
    cx=sum(x for x,y in points)/len(points);cy=sum(y for x,y in points)/len(points)
    verts.insert(0,(cx,cy,face_surface(cx,cy,rings)-offset))
    return mesh(name,parent,verts,[(0,i+1,(i+1)%len(points)+1) for i in range(len(points))],mat)


def eye_disk(name,parent,cx,cy,rx,ry,mat,offset,segments=16,rings=HUMAN_FACE_RINGS):
    return face_patch(name,parent,[(cx+math.cos(i*math.tau/segments)*rx,cy+math.sin(i*math.tau/segments)*ry)
                      for i in range(segments)],mat,offset,rings)


def face_details(head,palette,kind):
    d=pivot("FaceDetails",head)
    skin,shadow,white,black=palette['skin'],palette['skin_shadow'],palette['white'],palette['ink']
    for side in [-1,1]:
        oval("Ear",head,(side*.087,-.015,.010),(.012,.027,.014),skin,12,7)
        oval("InnerEar",d,(side*.096,-.015,.001),(.003,.017,.003),shadow,8,5)
        cx=side*.041
        eye=[(cx-side*.028,.006),(cx-side*.017,.016),(cx+side*.010,.019),
             (cx+side*.027,.011),(cx+side*.015,-.003),(cx-side*.010,-.004)]
        face_patch("EyeWhite",d,eye,white,.0012)
        eye_disk("Iris",d,cx,.008,.0090,.0117,palette['iris'],.0018,16)
        eye_disk("Pupil",d,cx,.008,.0041,.0084,black,.0022,12)
        eye_disk("EyeGlint",d,cx-.0028,.012,.0025,.0034,white,.0026,8)
        lash=[(x,y,face_surface(x,y)-.0020) for x,y in eye[:4]]
        tube("UpperLash",d,lash,[.0007,.0011,.0013,.0002],black,4)
        lower=[(x,y,face_surface(x,y)-.0013) for x,y in [eye[3],eye[4],eye[5],eye[0]]]
        tube("LowerLid",d,lower,[.0003,.0006,.0006,.0002],shadow,4)
        brow=[(cx-side*.023,.039),(cx-side*.008,.045),(cx+side*.011,.046),(cx+side*.027,.039)]
        ribbon("Eyebrow",d,[(x,y,face_surface(x,y)-.0016) for x,y in brow],[.002,.004,.003,.0005],palette['hair_dark'])
    # Integrated bridge: base intersects the head and the tip projects only14mm.
    def nose_at(x,y,offset=0):return (x,y,face_surface(x,y)-offset)
    verts=[nose_at(-.009,.008,-.001),nose_at(.009,.008,-.001),nose_at(-.009,-.030,.001),nose_at(.009,-.030,.001),
           nose_at(-.011,-.044,.0035),nose_at(.011,-.044,.0035),nose_at(0,-.037,.014),nose_at(0,-.051,.001)]
    mesh("Nose",head,verts,[(0,1,6),(0,6,2),(1,3,6),(2,6,4),(3,5,6),(4,6,7),(6,5,7)],skin)
    for side in [-1,1]:
        x,y=side*.0075,-.044
        eye_disk("Nostril",d,x,y,.0021,.0011,shadow,.0040,8)
    upper=[(-.021,-.077),(-.008,-.075),(0,-.076),(.009,-.075),(.021,-.077)]
    ribbon("UpperLip",d,[(x,y,face_surface(x,y)-.0012) for x,y in upper],[.0004,.0015,.0015,.0015,.0004],palette['lip'])
    lower=[(-.011,-.080),(0,-.082),(.011,-.080)]
    ribbon("LowerLip",d,[(x,y,face_surface(x,y)-.0010) for x,y in lower],[.0002,.0012,.0002],palette['skin_light'])
    if kind=='tuneco':
        points=[(-.072,-.027),(-.065,-.024),(-.059,-.030),(-.054,-.025),(-.048,-.031),(-.058,-.049)]
        face_patch("CheekHeart",d,points,palette['red'],.0015)
        pts=[(-.097+math.sin(i*math.tau/14)*.0045,-.040+math.cos(i*math.tau/14)*.008,.001) for i in range(15)]
        tube("SilverEarring",head,pts,.0015,palette['metal'],5)


def human_hair(head,palette,kind):
    root=pivot("HairSpring",head)
    detail=pivot("HairDetail",root)
    hair=palette['hair'];shade=palette['hair_dark'];light=palette['hair_light']
    foundation=loft("HairFoundation",root,[(.024,.083,.074,.011),(.070,.096,.085,.010),(.109,.083,.074,.013),(.137,.038,.041,.012),(.145,.005,.007,.010)],hair,20)
    # The front hem leaves the eyebrows free; the back follows the occiput down
    # to the nape, so the turnaround does not expose a bald lower skull.
    for i in range(20):
        foundation.data.vertices[i].co.z=.020-.080*max(0,math.cos(i*math.tau/20))
    foundation.data.update()
    if kind=='martin':
        # Broad layers arc over the skull, then finish in fine, swept tips.
        for i in range(12):
            a=i*math.tau/12
            dx,dz=math.sin(a),math.cos(a)
            points=[(dx*.011,.139,.012+dz*.014),(dx*.056,.148,.013+dz*.049),
                    (dx*.093,.118,.017+dz*.084),(dx*.109,.069,.020+dz*.098),
                    (dx*.116,(-.060+.012*math.sin(i)) if dz>.2 else (.027 if dz>-.1 else .059),.023+dz*.105)]
            curve_lock("CrownLayer",detail,points,[.008,.026,.030,.021,.0008],light if i%4==1 else hair)
        for i,(x,tipx,tipy) in enumerate([(-.079,-.085,-.023),(-.053,-.058,.015),(-.027,-.020,-.019),(.004,.008,.036),(.031,.042,.006),(.059,.069,.015),(.079,.092,-.024)]):
            points=[(x*.67,.143,-.027),(x,.119,-.064),(x+.008,.083,-.087),
                    ((x+tipx)*.5,.043,-.101),(tipx,tipy,-.097)]
            curve_lock("SilverFringe",detail,points,[.010,.024,.025,.016,.0006],light if i in [1,4] else hair)
        for s in [-1,1]:
            for i in range(3):
                curve_lock("TempleLayer",detail,[(s*.080,.078,.008+i*.024),(s*.104,.040,.002+i*.027),
                           (s*.104,-.006,.010+i*.026),(s*.093,-.054,.014+i*.025)], [.016,.025,.018,.0007],shade if i==2 else hair)
    else:
        # Short fade at the temples and curved, interleaved curls across the crown.
        for s in [-1,1]:
            loft("TempleFade",root,[(.015,.007,.027,.010,s*.083),(.046,.011,.034,.010,s*.086),(.078,.008,.025,.010,s*.087)],shade,10)
        rng=random.Random(9209)
        for row in range(3):
            count=[9,7,5][row]
            for i in range(count):
                a=i*math.tau/count+row*.27
                radius=[.074,.050,.018][row]
                cx,cz=math.sin(a)*radius,math.cos(a)*radius+.009
                cy=[.083,.116,.133][row]+rng.uniform(-.003,.006)
                points=[]
                for k in range(7):
                    b=(k/6)*math.pi*1.30
                    points.append((cx+math.cos(b)*.014,cy+math.sin(b)*.014,cz+(k/6-.5)*.018))
                curve_lock("TousledCurl",detail,points,[.007,.015,.018,.017,.013,.008,.001],light if (i+row)%5==0 else hair,5)
        for i in range(6):
            x=(i-2.5)*.029
            curve_lock("CurlFringe",detail,[(x*.8,.105,-.045),(x+.007,.091,-.073),(x-.005,.072,-.085),
                      (x+.008,.052,-.091),(x,.027+.009*math.sin(i*2),-.087)], [.008,.021,.019,.014,.001],hair)


RABBIT_MASK_RINGS = [(-.151,.025,.039,-.010),(-.125,.043,.057,-.009),(-.080,.069,.072,-.004),
                     (-.025,.087,.079,.004),(.045,.090,.077,.009),(.105,.065,.058,.014),(.137,.026,.031,.016)]


def rabbit_head(head,p):
    ivory=p['white'];ink=p['ink'];red=p['eye_red']
    loft("RabbitMask",head,RABBIT_MASK_RINGS,ivory,28)
    d=pivot("FaceDetails",head)
    for s in [-1,1]:
        # Recessed, swept eye sockets and inset ruby lenses.
        socket=[(s*.016,.010,-.087),(s*.079,.051,-.068),(s*.070,.006,-.083),(s*.032,-.015,-.089)]
        face_patch("EyeSocket",d,[(x,y) for x,y,z in socket],ink,.0015,RABBIT_MASK_RINGS)
        lens=[(s*.026,.012,-.091),(s*.068,.038,-.079),(s*.058,.004,-.090),(s*.036,-.005,-.093)]
        face_patch("RubyLens",d,[(x,y) for x,y,z in lens],red,.0023,RABBIT_MASK_RINGS)
        eye_disk("LensLight",d,s*.044,.014,.0032,.005,p['eye_glow'],.0028,8,RABBIT_MASK_RINGS)
        # Cheeks blend into a narrow muzzle, rather than floating white spheres.
        oval("MuzzleCheek",head,(s*.024,-.090,-.068),(.029,.024,.047),ivory,14,7)
        ear=pivot("EarLeft" if s<0 else "EarRight",head,(s*.056,.115,.013))
        ear.rotation_euler.y=s*.13
        rings=[(0,.034,.019,0,0),(.060,.039,.019,.002,s*.006),(.16,.031,.016,.005,s*.018),
               (.255,.018,.010,.010,s*.031),(.326,.006,.004,.014,s*.040),(.345,.0007,.001,.016,s*.042)]
        loft("OuterEar",ear,rings,ivory,14)
        inner=[(.033,.013,.002,-.018,s*.004),(.092,.019,.003,-.018,s*.010),(.18,.015,.003,-.012,s*.021),
               (.258,.007,.002,-.003,s*.032),(.302,.0006,.001,.007,s*.037)]
        loft("InnerEar",ear,inner,p['ear_inner'],12)
    panel("Nose",d,[(-.014,-.080,-.120),(.014,-.080,-.120),(0,-.092,-.123)],ink,.001)
    tube("NoseBridge",d,[(0,-.091,-.120),(0,-.106,-.114)],.0016,ink,5)
    tube("Mouth",d,[(-.021,-.115,-.102),(-.008,-.110,-.111),(0,-.107,-.114),(.009,-.111,-.110),(.021,-.115,-.102)], [.0006,.0012,.0014,.0012,.0006],ink,5)


def hood(torso,p,kind):
    outer=p['black'] if kind=='martin' else p['red']
    points=[];inner=[]
    for i in range(23):
        a=-2.30+4.60*i/22
        x=math.sin(a)*.138;z=math.cos(a)*.103+.013
        y=.210+max(0,math.cos(a))*.094
        points.append((x,y,z));inner.append((x*.90,y+.007,(z-.013)*.90+.013))
    tube("RaisedHoodShell",torso,points,[.024+.009*math.sin(i*math.pi/22) for i in range(23)],outer,10,.88)
    tube("HoodBlackLining",torso,inner,.017,p['ink'],8)
    oval("HoodBackFold",torso,(0,.183,.105),(.119,.089,.056),outer,18,9)
    for s in [-1,1]:
        tube("HoodDrawstring",torso,[(s*.072,.195,-.090),(s*.060,.117,-.118),(s*.058,.068,-.120)],.0030,p['lace'],5)
        box("DrawstringTip",torso,(s*.058,.057,-.120),(.007,.019,.006),p['metal'],.001)
    if kind=='martin':
        tube("HoodBlueBinding",torso,[(x*.99,y+.011,z+.001) for x,y,z in points],.004,p['blue'],5)


def human_outfit(torso,p,kind):
    black,ink=p['black'],p['ink']
    jacket=black if kind=='martin' else p['red']
    accent=p['blue'] if kind=='martin' else p['red_light']
    loft("BlackHoodie",torso,[(-.28,.150,.091,.001),(-.19,.166,.098,0),(-.02,.178,.101,0),(.12,.190,.098,0),
         (.21,.185,.073,0),(.249,.108,.059,.002),(.275,.055,.047,.003)],ink,20,folds=.015)
    rings=[(-.275,.164,.105,.004),(-.22,.175,.111,.003),(-.09,.178,.112,.004),(.04,.187,.110,.004),
           (.13,.197,.100,.002),(.195,.203,.083,.002),(.235,.169,.067,.006)]
    loft("OpenZipJacket",torso,rings,jacket,24,folds=.018,open_front=True)
    for s in [-1,1]:
        piping=[(s*.060,-.258,-.101),(s*.065,-.14,-.109),(s*.068,.013,-.110),(s*.072,.133,-.094),(s*.084,.211,-.061)]
        tube("JacketPiping",torso,piping,.0042,accent,6)
        tube("MetalZipper",torso,[(x+s*.006,y,z-.002) for x,y,z in piping],.0017,p['metal'],5)
        box("ZipperSlider",torso,(s*.072,-.010,-.118),(.008,.019,.008),p['metal'],.0015)
        if kind=='martin':
            panel("IvoryJacketPanel",torso,[(s*.081,-.242,-.104),(s*.160,-.223,-.077),(s*.181,.075,-.076),
                  (s*.161,.169,-.071),(s*.092,.142,-.100)],p['white'],.002)
            tube("BlueSideSeam",torso,[(s*.161,-.22,-.083),(s*.177,-.04,-.085),(s*.183,.10,-.076)],.005,p['blue'],5)
        # Pockets are slanted cloth welt openings, not boxes stuck to the chest.
        tube("PocketWelt",torso,[(s*.107,-.201,-.104),(s*.146,-.165,-.094)],.004,ink,5)
        tube("PocketStitch",torso,[(s*.112,-.207,-.104),(s*.150,-.171,-.094)],.001,p['seam'],4)
    loft("RibbedHem",torso,[(-.279,.166,.105,.003),(-.257,.172,.108,.003)],ink,24,open_front=True)
    x_emblem("ChestCompass",torso,(0,.041,-.104),.061,accent)
    x_emblem("BackCompass",torso,(0,-.005,.119),.145,p['blue'] if kind=='martin' else ink,True)
    if kind=='martin':
        def back_surface(x,y):
            low,high=rings[0],rings[-1]
            for a,b in zip(rings,rings[1:]):
                if a[0]<=y<=b[0]:low,high=a,b;break
            weight=(y-low[0])/max(high[0]-low[0],.001)
            rx=low[1]+(high[1]-low[1])*weight
            rz=low[2]+(high[2]-low[2])*weight
            cz=low[3]+(high[3]-low[3])*weight
            return (x,y,cz+rz*math.sqrt(max(.001,1-(x/rx)**2))+.003)
        for s in [-1,1]:
            panel("BackIvoryPanel",torso,[back_surface(x,y) for x,y in
                  [(s*.112,.16),(s*.174,.10),(s*.160,-.21),(s*.105,-.235),(s*.130,-.04)]],p['white'],.002)
            tube("BackChevron",torso,[(s*.152,.142,.079),(s*.090,.025,.110),(s*.052,-.19,.109)],.009,p['blue'],6)
    hood(torso,p,kind)


def suit(torso,p):
    black,ink,white=p['black'],p['ink'],p['white']
    loft("TailoredJacket",torso,[(-.29,.173,.101,.002),(-.22,.175,.105,.002),(-.11,.157,.098,.001),
          (.04,.178,.105,0),(.165,.199,.091,0),(.225,.174,.069,.004),(.245,.132,.057,.008)],black,24)
    panel("WhiteShirt",torso,[(-.061,.237,-.063),(.061,.237,-.063),(.053,.078,-.110),(.038,-.10,-.109),
         (0,-.163,-.109),(-.038,-.10,-.109),(-.053,.078,-.110)],white,.002)
    for s in [-1,1]:
        panel("NotchedLapel",torso,[(s*.063,.244,-.070),(s*.143,.184,-.094),(s*.117,.128,-.109),
              (s*.137,.112,-.111),(s*.027,-.120,-.118),(s*.023,.020,-.122)],p['lapel'],.003)
        panel("ShirtCollar",torso,[(s*.005,.254,-.067),(s*.055,.268,-.050),(s*.070,.190,-.100),(s*.021,.139,-.119)],white,.003)
        tube("LapelStitch",torso,[(s*.068,.227,-.077),(s*.126,.181,-.099),(s*.110,.130,-.112),(s*.030,-.10,-.122)],.0009,p['seam'],4)
        box("SuitPocket",torso,(s*.119,-.177,-.090),(.075,.009,.006),ink,.002)
        if s<0:
            box("BreastPocket",torso,(s*.118,.044,-.104),(.048,.007,.006),ink,.001)
    panel("Tie",torso,[(-.011,.207,-.102),(.011,.207,-.102),(.021,-.066,-.120),(0,-.109,-.120),(-.021,-.066,-.120)],ink,.003)
    panel("TieKnot",torso,[(-.015,.213,-.104),(.015,.213,-.104),(.010,.180,-.115),(-.010,.180,-.115)],ink,.003)
    oval("SuitButton",torso,(.026,-.127,-.110),(.006,.006,.003),p['metal'],10,5)
    oval("SuitButton",torso,(.024,-.204,-.105),(.006,.006,.003),p['metal'],10,5)
    # Center back vent and a curved lower hem provide a recognisable coat silhouette.
    tube("CoatBackSeam",torso,[(0,.16,.096),(0,-.08,.106),(0,-.27,.104)],.001,p['seam'],4)


def glove(elbow,p,kind):
    previous=set(bpy.context.scene.objects)
    white=p['white'];skin=white if kind=='mr_shadow' else p['skin']
    oval("Palm",elbow,(0,-.303,-.003),(.035,.047,.026),skin,14,8)
    if kind!='mr_shadow':
        loft("FingerlessGlove",elbow,[(-.265,.032,.029,0),(-.280,.037,.031,-.004),(-.319,.034,.029,-.004),(-.329,.029,.024,-.004)],p['ink'],14)
        panel("GloveStitch",elbow,[(-.025,-.282,-.031),(.025,-.282,-.031),(.022,-.306,-.034),(-.022,-.306,-.034)],p['black'])
        for s in [-1,1]:
            tube("GloveSeam",elbow,[(s*.023,-.274,-.025),(s*.027,-.312,-.027)],.001,p['seam'],4)
    details=pivot("FingerDetails",elbow)
    for i in range(4):
        x=(i-1.5)*.015
        length=[.024,.032,.030,.022][i]
        tube("Finger",details,[(x,-.325,-.010),(x,-.343,-.013),(x,-.336-length,-.009)], [.0079,.0076,.0055],skin,8)
    tube("Thumb",details,[(-.029,-.290,.001),(-.040,-.307,-.008),(-.040,-.325,-.012)], [.011,.010,.006],skin,8)
    if kind=='mr_shadow':
        for i in [-1,0,1]:
            tube("GlovePleat",elbow,[(i*.011,-.282,-.025),(i*.011,-.307,-.029)],.0007,p['seam'],4)

    # Articulated wrist shares the existing gameplay Hand socket. Keep geometry
    # in exactly the same rest position while allowing a natural greeting wave.
    hand=pivot("Hand",elbow,(0,-.305,-.004))
    for item in list(bpy.context.scene.objects):
        if item not in previous and item!=hand and item.parent==elbow:
            item.parent=hand
            item.location-=hand.location


def arm(shoulder,elbow,p,kind,s):
    cloth=p['black'] if kind in ['martin','mr_shadow'] else p['red']
    accent=p['blue'] if kind=='martin' else p['red_light']
    loft("ShapedShoulderSleeve",shoulder,[(.037,.018,.028,.003,-s*.031),(.024,.041,.047,.002,-s*.025),
         (-.004,.062,.064,0,-s*.016),(-.052,.071,.067,0,-s*.007),(-.125,.066,.063,.001,0),
         (-.205,.059,.058,.003,0),(-.265,.054,.052,.005,0),(-.307,.051,.049,.005,0)],cloth,18,folds=.035 if kind!='mr_shadow' else .007)
    end=-.235 if kind=='mr_shadow' else -.209
    loft("GatheredSleeve",elbow,[(.010,.053,.051,.005),(-.035,.059,.055,.003),(-.080,.063,.057,.002),
          (-.105,.057,.051,0),(-.133,.059,.053,0),(-.161,.053,.048,0),(end,.043,.042,-.001)],cloth,18,folds=.055 if kind!='mr_shadow' else .01)
    loft("RibbedCuff",elbow,[(end+.008,.046,.043,-.001),(end-.024,.040,.039,-.001)],p['ink'],16)
    if kind!='mr_shadow':
        loft("VisibleWrist",elbow,[(end-.018,.036,.035,0),(-.277,.032,.032,0)],p['skin'],14)
        loft("WristStrap",elbow,[(-.257,.036,.034,0),(-.273,.035,.033,0)],p['ink'],14)
        if kind=='martin':
            panel("ShoulderIvory",shoulder,[(-.049,-.012,-.044),(.047,-.012,-.044),(.059,-.092,-.057),(.051,-.145,-.056),(-.050,-.145,-.056),(-.057,-.082,-.057)],p['white'],.0015)
            tube("BlueSleevePiping",shoulder,[(s*.043,-.040,-.055),(s*.050,-.12,-.057),(s*.041,-.24,-.044)],.004,p['blue'],5)
            tube("ForearmBluePiping",elbow,[(s*.034,-.040,-.046),(s*.038,-.115,-.044),(s*.029,-.18,-.037)],.004,p['blue'],5)
        loft("UtilityArmBand",shoulder,[(-.135,.069,.066,.001),(-.166,.067,.064,.002)],p['ink'],18)
        box("ArmBandBuckle",shoulder,(s*.036,-.149,-.059),(.023,.030,.009),p['metal'],.002)
        box("ArmBandInset",shoulder,(s*.036,-.149,-.065),(.011,.019,.002),p['ink'],.001)
        tube("ElbowFold",elbow,[(-.040,-.102,-.039),(-.008,-.113,-.052),(.036,-.104,-.040)],.0019,p['seam'],5)
    else:
        # Small white shirt cuff and dark buttons avoid cylindrical bare ends.
        loft("WhiteCuff",elbow,[(-.253,.038,.036,0),(-.269,.037,.035,0)],p['white'],16)
        for y in [-.186,-.211,-.230]:
            oval("SleeveButton",elbow,(s*.035,y,-.024),(.004,.004,.002),p['metal'],8,4)
    glove(elbow,p,kind)


def trouser(hip,knee,p,kind,s):
    black,ink=p['black'],p['ink']
    suit_pants=kind=='mr_shadow'
    thigh=[(.040,.073,.079,0),(-.015,.083,.089,0),(-.100,.091,.095,.003),(-.19,.087,.092,.004),
           (-.27,.079,.081,.004),(-.330,.071,.071,.001),(-.390,.067,.064,0),(-.430,.061,.059,0)]
    shin=[(.009,.063,.060,0),(-.052,.067,.064,.002),(-.13,.065,.061,.003),(-.205,.061,.056,.001),
          (-.268,.058,.052,0),(-.304,.052,.048,0),(-.345,.051,.046,0),(-.377,.044,.043,0),(-.418,.042,.041,0)]
    if suit_pants:
        thigh=[(a,b*.94,c*.93,d) for a,b,c,d in thigh]
        shin=[(a,b*.88,c*.90,d) for a,b,c,d in shin]
    loft("TailoredTrouser" if suit_pants else "CargoThigh",hip,thigh,black,20,folds=.012 if suit_pants else .055)
    loft("LowerTrouser",knee,shin,black,18,folds=.014 if suit_pants else .07)
    if suit_pants:
        tube("PressedCrease",hip,[(0,-.05,-.089),(0,-.22,-.086),(0,-.39,-.061)],.0009,p['seam'],4)
        tube("PressedCrease",knee,[(0,-.025,-.059),(0,-.21,-.052),(0,-.39,-.040)],.0009,p['seam'],4)
    else:
        accent=p['blue'] if kind=='martin' else p['red']
        # Bellows-style cargo pocket follows the outer thigh, with a folded flap.
        box("CargoBellows",hip,(s*.080,-.190,-.010),(.037,.131,.103),ink,.008)
        panel("CargoFlap",hip,[(s*.065,-.120,-.069),(s*.108,-.125,-.065),(s*.108,-.157,-.068),
             (s*.075,-.163,-.075),(s*.063,-.149,-.071)],black,.003)
        box("PocketSnap",hip,(s*.083,-.148,-.076),(.014,.015,.004),p['metal'],.001)
        loft("ThighHarness",hip,[(-.290,.081,.082,.003),(-.315,.077,.077,.002)],ink,20)
        box("HarnessBuckle",hip,(s*.053,-.303,-.064),(.025,.026,.008),p['metal'],.002)
        tube("CargoAccent",hip,[(s*.067,-.042,-.063),(s*.066,-.17,-.072),(s*.050,-.279,-.068)],.005,accent,5)
        tube("ShinAccent",knee,[(s*.043,-.067,-.046),(s*.040,-.177,-.044),(s*.031,-.286,-.039)],.004,accent,5)
        # Diagonal gathers suggest fabric, rather than rigid rounded cylinders.
        for at,width in [(-.105,.043),(-.202,.040),(-.289,.035)]:
            tube("ShinClothFold",knee,[(-width,at+.009,-.030),(0,at-.007,-.060 if at>-.2 else -.052),
                 (width*.8,at-.019,-.032)],.0018,p['seam'],4)


def shoe(knee,p,kind):
    accent=p['blue'] if kind=='martin' else p['red']
    outline=[(-.043,.065),(.043,.065),(.059,.025),(.061,-.075),(.052,-.158),
             (.030,-.181),(-.030,-.181),(-.052,-.158),(-.061,-.075),(-.059,.025)]
    def foot_loft(name,rings,mat):
        verts=[]
        for y,sx,sz,cz in rings:
            verts.extend([(x*sx,y,z*sz+cz) for x,z in outline])
        n=len(outline);faces=[]
        for i in range(len(rings)-1):
            faces.extend([(i*n+k,i*n+(k+1)%n,(i+1)*n+(k+1)%n,(i+1)*n+k) for k in range(n)])
        faces.extend([tuple(range(n-1,-1,-1)),tuple((len(rings)-1)*n+k for k in range(n))])
        return mesh(name,knee,verts,faces,mat)
    foot_loft("Outsole",[(-.506,.92,.98,0),(-.494,1.03,1.01,0),(-.480,1.02,1,0)],p['rubber'])
    foot_loft("Midsole",[(-.481,1.02,1,0),(-.463,1,1,0)],p['black'] if kind=='mr_shadow' else p['white'])
    upper=foot_loft("BootUpper",[(-.463,.98,.98,0),(-.434,.99,.92,.006),(-.410,.89,.82,.013),(-.383,.74,.48,.022),(-.351,.70,.39,.024)],p['ink'])
    if kind!='mr_shadow':
        # Wrap the existing toe polygons in white, with colored heel quarters.
        # This improves the reference colors without adding any triangles.
        upper.data.materials.append(p['white']);upper.data.materials.append(accent)
        for index,poly in enumerate(upper.data.polygons):
            ring,index_on_foot=divmod(index,len(outline))
            if ring<=1 and 3<=index_on_foot<=7:poly.material_index=1
            elif ring<=3 and index_on_foot in [0,1,8,9]:poly.material_index=2
    loft("BootAnkle",knee,[(-.394,.047,.043,.005),(-.331,.045,.040,.009)],p['black'] if kind=='mr_shadow' else accent,16)
    if kind!='mr_shadow':
        loft("AnkleBinding",knee,[(-.329,.046,.041,.009),(-.350,.049,.043,.007)],accent,16)
        panel("ToeCap",knee,[(-.043,-.431,-.126),(-.031,-.425,-.161),(.031,-.425,-.161),(.043,-.431,-.126)],p['white'],.002)
        for s in [-1,1]:
            panel("ShoeSidePanel",knee,[(s*.057,-.442,-.099),(s*.052,-.410,-.056),(s*.043,-.383,.008),
                  (s*.050,-.445,.032)],accent,.002)
            tube("ShoeSideStitch",knee,[(s*.059,-.447,-.109),(s*.056,-.414,-.057),(s*.046,-.384,.004)],.001,p['white'],4)
        for i in range(4):
            z=-.055-i*.022;y=-.384-i*.011
            tube("CrossLace",knee,[(-.022,y-.004,z),(.022,y+.004,z-.012)],.0017,p['white'],5)
            tube("CrossLace",knee,[(.022,y-.004,z),(-.022,y+.004,z-.012)],.0017,p['white'],5)
        panel("Tongue",knee,[(-.025,-.381,-.049),(.025,-.381,-.049),(.022,-.356,-.030),(-.022,-.356,-.030)],accent,.002)
    else:
        tube("DressShoeSeam",knee,[(-.040,-.432,-.126),(0,-.420,-.139),(.040,-.432,-.126)],.001,p['seam'],4)


def join_by_pivot():
    """One surface per pivot, preserving albedo/roughness/metallic in attributes."""
    shared=material("ProjectX_VertexSurface",(1,1,1),.84,0)
    shared.use_nodes=True
    nodes=shared.node_tree.nodes;bs=nodes.get('Principled BSDF')
    colors=nodes.new('ShaderNodeVertexColor');colors.layer_name='SkinColor'
    shared.node_tree.links.new(colors.outputs['Color'],bs.inputs['Base Color'])
    # Blender's portrait and editable source use the same vertex data as Godot.
    uv=nodes.new('ShaderNodeTexCoord');split=nodes.new('ShaderNodeSeparateXYZ')
    shared.node_tree.links.new(uv.outputs['UV'],split.inputs[0])
    shared.node_tree.links.new(split.outputs['X'],bs.inputs['Roughness'])
    shared.node_tree.links.new(split.outputs['Y'],bs.inputs['Metallic'])
    parents={o.parent for o in bpy.context.scene.objects if o.type=='MESH'}
    for parent in parents:
        children=[o for o in bpy.context.scene.objects if o.type=='MESH' and o.parent==parent]
        if not children:continue
        bpy.ops.object.select_all(action='DESELECT')
        for o in children:
            o.select_set(True);bpy.context.view_layer.objects.active=o
            for modifier in list(o.modifiers):bpy.ops.object.modifier_apply(modifier=modifier.name)
            data=o.data
            for layer in list(data.uv_layers):data.uv_layers.remove(layer)
            if data.color_attributes.get('SkinColor'):data.color_attributes.remove(data.color_attributes['SkinColor'])
            attribute=data.color_attributes.new(name='SkinColor',type='FLOAT_COLOR',domain='CORNER')
            parameters=data.uv_layers.new(name='SurfaceParams')
            # Adding a UV layer can reallocate Blender's attribute collection.
            attribute=data.color_attributes['SkinColor']
            for poly in data.polygons:
                source=data.materials[poly.material_index]
                source_bs=source.node_tree.nodes.get('Principled BSDF') if source.use_nodes else None
                tint=source_bs.inputs['Base Color'].default_value if source_bs else source.diffuse_color
                roughness=source_bs.inputs['Roughness'].default_value if source_bs else source.roughness
                metallic=source_bs.inputs['Metallic'].default_value if source_bs else source.metallic
                for loop in poly.loop_indices:
                    attribute.data[loop].color=(*tint[:3],1)
                    parameters.data[loop].uv=(roughness,metallic)
                poly.material_index=0
            data.materials.clear();data.materials.append(shared)
            data.color_attributes.active_color=attribute
            data.color_attributes.render_color_index=data.color_attributes.find('SkinColor')
            data.uv_layers.active=parameters
        bpy.context.view_layer.objects.active=children[0]
        if len(children)>1:bpy.ops.object.join()
        bpy.context.view_layer.objects.active.name=(parent.name if parent else 'Root')+'Geometry'
        bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.update()


def build(kind):
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
    for m in list(bpy.data.materials):
        if m.users==0:bpy.data.materials.remove(m)
    p={
        'black':material('CharcoalFabric',(.020,.024,.033)),
        'ink':material('BlackCloth',(.006,.009,.015)),
        'lapel':material('SuitLapel',(.038,.045,.060)),
        'seam':material('ClothFoldHighlight',(.050,.061,.080)),
        'white':material('WarmIvory',(.86,.89,.95)),
        'skin':material('WarmSkin',(.70,.43,.29)),
        'skin_shadow':material('SkinShadow',(.30,.15,.11)),
        'skin_light':material('SkinLight',(.79,.49,.37)),
        'lip':material('SoftLip',(.26,.11,.10)),
        'red':material('CrimsonFabric',(.61,.006,.018)),
        'red_light':material('RedPiping',(.90,.018,.035)),
        'blue':material('ElectricBlue',(.012,.13,.83)),
        'metal':material('GunmetalBuckles',(.24,.29,.36),.42,.5),
        'rubber':material('RubberSole',(.020,.025,.034),.98),
        'lace':material('CottonLaces',(.62,.66,.74)),
        'iris':material('BlueIris' if kind=='martin' else 'AmberIris',(.012,.28,.69) if kind=='martin' else (.52,.28,.017)),
        'hair':material('SilverHair' if kind=='martin' else 'BlackHair',(.65,.70,.83) if kind=='martin' else (.009,.012,.019)),
        'hair_dark':material('HairUnderside',(.31,.36,.48) if kind=='martin' else (.003,.005,.009)),
        'hair_light':material('HairLight',(.85,.88,.96) if kind=='martin' else (.027,.034,.046)),
        'ear_inner':material('EarVelvet',(.29,.075,.12)),
        'eye_red':material('RubyLens',(.66,.003,.018),.32),
        'eye_glow':material('RubyGlint',(1,.13,.17),.3),
    }
    root=pivot('SkinRoot',None);body=pivot('Body',root)
    torso=pivot('Torso',body,(0,1.25,0));neck=pivot('Neck',body,(0,1.54,0));head=pivot('Head',body,(0,1.71,-.004))
    loft('Waist',body,[(.873,.139,.081,0),(.940,.155,.087,0),(.994,.153,.087,0)],p['black'],20)
    loft('Belt',body,[(.978,.158,.090,0),(1.005,.155,.088,0)],p['ink'],20)
    box('BeltBuckle',body,(0,.991,-.092),(.039,.027,.009),p['metal'],.002)
    box('BeltBuckleInset',body,(0,.991,-.098),(.024,.016,.002),p['ink'],.001)
    for s in [-1,1]:box('BeltLoop',body,(s*.080,.992,-.079),(.015,.040,.007),p['black'],.001)
    if kind=='mr_shadow':suit(torso,p)
    else:human_outfit(torso,p,kind)
    loft('NeckMesh',neck,[(-.064,.044,.041,.004),(-.020,.043,.041,.002),(.053,.041,.039,.003)],p['white'] if kind=='mr_shadow' else p['skin'],16)
    if kind=='mr_shadow':rabbit_head(head,p)
    else:
        loft('SculptedFace',head,HUMAN_FACE_RINGS,p['skin'],32)
        face_details(head,p,kind);human_hair(head,p,kind)
    for s in [-1,1]:
        prefix='Left' if s<0 else 'Right'
        shoulder=pivot(prefix+'Shoulder',body,(s*.242,1.45,0));elbow=pivot('Elbow',shoulder,(0,-.31,0))
        hip=pivot(prefix+'Hip',body,(s*.105,.94,0));knee=pivot('Knee',hip,(0,-.43,0))
        arm(shoulder,elbow,p,kind,s);trouser(hip,knee,p,kind,s);shoe(knee,p,kind)
    join_by_pivot()
    triangles=sum(len(p.vertices)-2 for o in bpy.context.scene.objects if o.type=='MESH' for p in o.data.polygons)
    print('MODEL_STATS',kind,'triangles',triangles,'mesh_nodes',sum(o.type=='MESH' for o in bpy.context.scene.objects))
    return root


def render_portrait(kind):
    scene=bpy.context.scene
    scene.render.engine='CYCLES';scene.cycles.samples=32;scene.cycles.use_denoising=False
    scene.render.resolution_x=512;scene.render.resolution_y=512;scene.render.resolution_percentage=100
    scene.render.film_transparent=True;scene.world.color=(.09,.09,.09)
    scene.view_settings.view_transform='Standard'
    scene.render.image_settings.file_format='PNG'
    data=bpy.data.cameras.new('PortraitCamera');camera=bpy.data.objects.new('PortraitCamera',data);bpy.context.collection.objects.link(camera)
    camera.location=(0,2.1,1.70);target=Vector((0,0,1.68 if kind=='mr_shadow' else 1.61))
    camera.rotation_euler=(target-camera.location).to_track_quat('-Z','Y').to_euler();data.type='ORTHO';data.ortho_scale=1.10 if kind=='mr_shadow' else .66
    scene.camera=camera
    for name,loc,energy,color,size in [('Key',(2,3,3),170,(.83,.90,1),3),('Fill',(-2,2,2),100,(1,.84,.75),2),('Rim',(0,-2,2.5),220,(.42,.52,1),2)]:
        data=bpy.data.lights.new(name,'AREA');data.energy=energy;data.color=color;data.shape='DISK';data.size=size
        light=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(light);light.location=loc
        light.rotation_euler=(Vector((0,0,1.5))-light.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath=str(OUT/(kind+'_portrait.png'));bpy.ops.render.render(write_still=True)


requested = next((arg.split('=',1)[1] for arg in sys.argv if arg.startswith('--model=')), '')
selected = [requested] if requested in ['mr_shadow','tuneco','martin'] else ['mr_shadow','tuneco','martin']
for skin_id in selected:
    build(skin_id)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCES/(skin_id+'.blend')))
    bpy.ops.export_scene.gltf(filepath=str(OUT/(skin_id+'.glb')),export_format='GLB',export_yup=True,export_cameras=False,export_lights=False,export_apply=True)
    if '--no-portraits' not in sys.argv:
        render_portrait(skin_id)
print('Project X refined skins exported:',OUT)
