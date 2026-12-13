"""Omega X 0.1.5: authored five-skin rebuild, stable normalized 011 rig.
blender -b --threads 2 --python tools/build_skins_015.py [-- --model=kuro]
Coordinates in helpers: game X right, Y up, -Z front, metres.
"""
from pathlib import Path
import math, random, sys, json, bpy
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1]
base=ROOT/'tools/build_skins_011.py'
exec(compile(base.read_text().split('requested=next(')[0],str(base),'exec'),globals())
BASE_PALETTE=palette
BASE_LEGS=legs
BASE_HAND=hand
BASE_CONSOLIDATE=consolidate
BASE_WEIGHT=weight_values
sys.path.insert(0,str(ROOT/'tools'))
from fix_shoulder_weights_015 import anchored as anchor_shoulder_weights
OUT=ROOT/'art/models';SOURCES=OUT/'sources'
PREVIEW=ROOT/'docs/previas/modelos-015';PREVIEW.mkdir(parents=True,exist_ok=True)

def linear(hex):
 rgb=[int(hex[i:i+2],16)/255 for i in (0,2,4)]
 return tuple(v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in rgb)

def palette(kind):
 p=BASE_PALETTE(kind)
 def col(key,name,c,rough=.84,metal=0):p[key]=material(name,linear(c),rough,metal)
 col('skin','Complexion_'+kind,'DDB9AB' if kind=='tuneco' else ('E3C9C2' if kind in ['kuro','maino'] else 'E7C5B6'))
 col('skin_shadow','WarmFaceShade','B78D86');col('skin_light','SkinLight','F0D9D0');col('lip','NaturalMouth','886163')
 col('black','BlackFabric','101010' if kind=='kuro' else '171B23');col('ink','DeepBlack','07080B')
 col('white','IvoryCloth','E7ECF5');col('seam','FoldTone','353C4B')
 if kind=='kuro':
  col('hair','KuroPurple7135B5','7135B5');col('hair_dark','KuroRoot','45216E');col('hair_light','KuroRidge','8D58CC')
 elif kind=='martin':
  col('hair','MartinSilverWhite','DBE1F4');col('hair_dark','MartinSilverShade','8692B1');col('hair_light','MartinSilverRidge','F6F6FF')
 else:
  col('hair','InkBlackHair','12131C');col('hair_dark','BlackHairRoots','080A10');col('hair_light','BlackHairRidge','282E40')
 col('red','TunecoRed','BA1029');col('red_light','ScarletBinding','ED2240');col('blue','MartinCobalt','1754E8')
 col('belt','MainoBrownLeather','4B3027',.78);col('pants','KuroGrayWhite','B7BCC6');col('pants_light','KuroClothRidge','D6D9DF')
 col('iris','Iris_'+kind,'248BF0' if kind=='martin' else ('BD8B27' if kind=='tuneco' else '77758E'))
 col('ear_inner','MaskInnerEar','7C657B');col('eye_red','MaskRuby','D90625');col('eye_glow','MaskRubyGlint','FF5472')
 col('cigarette','CigarettePaper','E8E0D7');col('filter','CigaretteFilter','A47B54');col('ember','CigaretteEmber','A72A19')
 return p

# Rounded clumps sample a Catmull-Rom centreline; smooth lens sections retain
# crisp anime silhouettes without the old rectangular cropped crown.
def hair_lock(name,parent,points,widths,mat,sides=7,steps=3):
 pts=[Vector(p) for p in points];sample=[];radii=[]
 for i in range(len(pts)-1):
  a=pts[max(0,i-1)];b=pts[i];c=pts[i+1];d=pts[min(len(pts)-1,i+2)]
  for k in range(steps):
   t=k/steps
   sample.append(.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t))
   radii.append(widths[i]+(widths[i+1]-widths[i])*smooth(t))
 sample.append(pts[-1]);radii.append(widths[-1])
 return tube(name,parent,sample,radii,mat,sides,.44)

FACE_BY_KIND={
 'tuneco':[(-.142,.024,.028,-.002),(-.126,.044,.043,-.001),(-.101,.064,.056,0),(-.073,.080,.065,.002),(-.040,.088,.071,.004),(-.005,.092,.077,.006),(.027,.092,.079,.009),(.067,.088,.078,.012),(.106,.068,.063,.014),(.133,.030,.031,.014),(.140,.002,.003,.014)],
 'martin':[(-.140,.020,.026,0),(-.122,.040,.041,0),(-.095,.062,.054,.001),(-.064,.079,.067,.003),(-.030,.086,.074,.005),(.009,.089,.078,.007),(.048,.088,.078,.010),(.095,.072,.064,.012),(.131,.034,.032,.013),(.140,.002,.003,.012)],
 'kuro':[(-.144,.018,.025,0),(-.127,.034,.038,0),(-.100,.054,.051,.001),(-.066,.070,.063,.002),(-.027,.081,.072,.004),(.011,.085,.076,.006),(.057,.083,.077,.009),(.106,.066,.061,.012),(.138,.029,.030,.013),(.145,.002,.003,.012)],
 'maino':[(-.143,.019,.026,0),(-.125,.036,.040,0),(-.097,.057,.052,.001),(-.062,.073,.065,.002),(-.026,.082,.074,.004),(.012,.086,.077,.006),(.056,.084,.077,.009),(.104,.065,.061,.011),(.136,.028,.030,.012),(.143,.002,.003,.012)]}

def human_face(head,p,kind):
 rings=FACE_BY_KIND[kind];loft('SculptedAnimeHead',head,rings,p['skin'],48)
 details=pivot('FaceDetails',head);sleepy=kind in ['kuro','maino']
 def surf(x,y,offset=.001):return(x,y,face_surface(x,y,rings)-offset)
 for s in [-1,1]:
  oval('EarHelix',head,(s*.085,-.017,.006),(.011,.024,.012),p['skin'],16,9)
  oval('EarConcha',details,(s*.093,-.016,-.001),(.003,.014,.004),p['skin_shadow'],12,7)
  cx=s*(.038 if sleepy else .040);top=.009 if sleepy else .019;bottom=-.004 if sleepy else -.012
  shape=[(cx-s*.026,.004),(cx-s*.014,top),(cx+s*.010,top+.001),(cx+s*.026,.006),(cx+s*.014,bottom),(cx-s*.012,bottom-.001)]
  face_patch('ActualSclera',details,shape,p['white'],.0016,rings)
  eye_disk('Iris',details,cx,.001,.0094,.0063 if sleepy else .014,p['iris'],.0021,20,rings)
  eye_disk('Pupil',details,cx,.001,.0043,.0059 if sleepy else .011,p['ink'],.0025,16,rings)
  eye_disk('EyeCatchlight',details,cx-.003,.004,.0019,.0019,p['white'],.0030,10,rings)
  tube('SculptedUpperLid',details,[surf(x,y,.0026) for x,y in shape[:4]],[.00045,.0017 if sleepy else .0012,.0019,.0005],p['hair_dark'],6)
  tube('LowerLidRim',details,[surf(x,y,.0020) for x,y in [shape[3],shape[4],shape[5],shape[0]]],[.00025,.0007,.00065,.0002],p['skin_shadow'],5)
  brow=[(cx-s*.025,.032),(cx-s*.008,.037),(cx+s*.011,.036),(cx+s*.026,.030)]
  ribbon('Eyebrow',details,[surf(x,y,.0018) for x,y in brow],[.001,.0038 if kind=='tuneco' else .0029,.0026,.0004],p['hair_dark'])
  if sleepy:
   tube('TiredLidCrease',details,[surf(cx-s*.019,.020,.0011),surf(cx,.023,.0012),surf(cx+s*.018,.021,.0011)],[.0002,.00055,.0002],p['skin_shadow'],4)
 # Quad nasal bridge: each edge meets the real cheek surface, with a rounded
 # ridge and alar wings. Small warm nostril contours replace a dark triangle.
 verts=[];rows=[(.022,.005,0),(.005,.006,.0015),(-.014,.008,.004),(-.030,.010,.0085),(-.039,.012,.009),(-.047,.010,.0025),(-.052,.006,0)]
 for y,w,depth in rows:
  for q in [-1,-.5,0,.5,1]:verts.append(surf(q*w,y,.0003+depth*(1-q*q)))
 faces=[(r*5+i,r*5+i+1,(r+1)*5+i+1,(r+1)*5+i) for r in range(len(rows)-1) for i in range(4)]
 mesh('SculptedNasalBridge',head,verts,faces,p['skin'])
 for s in [-1,1]:tube('NostrilContour',details,[surf(s*.005,-.043,.003),surf(s*.009,-.044,.002)],[.0005,.00015],p['skin_shadow'],4)
 mouth_y=-.079 if sleepy else -.081
 tube('MouthLine',details,[surf(-.014,mouth_y+.001,.0014),surf(0,mouth_y,.0017),surf(.014,mouth_y+.001,.0014)],[.0002,.0009,.0002],p['lip'],5)
 tube('LowerLip',details,[surf(-.006,mouth_y-.005,.0011),surf(0,mouth_y-.006,.0015),surf(.006,mouth_y-.005,.0011)],[.0002,.0006,.0002],p['skin_light'],4)
 if kind=='tuneco':
  face_patch('TunecoRedHeart',details,[(-.074,-.027),(-.067,-.023),(-.061,-.029),(-.055,-.024),(-.048,-.029),(-.060,-.049)],p['red'],.002,rings)
  tube('SilverEarring',head,[(-.096+math.sin(i*math.tau/16)*.004,-.039+math.cos(i*math.tau/16)*.007,.002) for i in range(17)],.0014,p['metal'],6)
 if kind=='maino':
  # The original cigarette is held at the mouth corner; it follows Head.
  tube('OriginalCigaretteFilter',details,[surf(-.008,-.081,.002),(-.019,-.086,-.104)],.0033,p['filter'],9)
  tube('OriginalCigarettePaper',details,[(-.019,-.086,-.104),(-.049,-.095,-.130)],.0032,p['cigarette'],9)
  tube('OriginalCigaretteEmber',details,[(-.049,-.095,-.130),(-.051,-.0955,-.132)],.003,p['ember'],9)

def new_hair(head,p,kind):
 root=pivot('HairSpring',head);rng=random.Random(15001+KINDS.index(kind))
 # Closed rounded scalp shell, with low back hem and open eye region.
 seg=36;verts=[];profiles=[(0,.089,.079),(.045,.101,.090),(.096,.094,.087),(.143,.064,.064),(.165,.026,.029),(.170,.001,.002)]
 for ring,(y,rx,rz) in enumerate(profiles):
  for i in range(seg):
   a=i*math.tau/seg;front=max(0,-math.cos(a));back=max(0,math.cos(a))
   hem=.022+.065*front-(.118 if kind=='maino' else .185 if kind=='kuro' else .090)*back
   yy=hem if ring==0 else y
   verts.append((math.sin(a)*rx,yy,.012+math.cos(a)*rz))
 faces=[(r*seg+i,r*seg+(i+1)%seg,(r+1)*seg+(i+1)%seg,(r+1)*seg+i) for r in range(len(profiles)-1) for i in range(seg)]
 faces.append(tuple((len(profiles)-1)*seg+i for i in range(seg)))
 mesh('HairRoundedCap',root,verts,faces,p['hair_dark'] if kind=='tuneco' else p['hair'])
 if kind=='tuneco':
  for layer,count in [(0,13),(1,10),(2,7)]:
   for i in range(count):
    a=i*math.tau/count+layer*.39;dx,dz=math.sin(a),math.cos(a);radius=[.068,.046,.015][layer]
    h=[.090,.133,.157][layer];sw=rng.uniform(-.025,.025)
    pts=[(dx*radius*.68,h-.016,.012+dz*radius*.68),(dx*radius,h+.008,.014+dz*radius),(dx*(radius+.020)+sw,h+.028,.014+dz*(radius+.020)),(dx*(radius+.043)+sw,h+.018+rng.uniform(-.009,.013),.014+dz*(radius+.041))]
    hair_lock('TunecoSpikyClump',root,pts,[.012,.024,.020,.0006],p['hair_light'] if (i+layer)%7==0 else p['hair'],7,3)
  for i,x in enumerate([-.079,-.054,-.028,.001,.031,.059,.081]):
   hair_lock('TunecoFringe',root,[(x*.64,.128,-.040),(x*.90,.101,-.079),(x,.063,-.095),(x+.008,.032+(i%3)*.006,-.090)],[.011,.025,.020,.0005],p['hair'],7,3)
 elif kind=='martin':
  for layer,count in [(0,15),(1,10)]:
   for i in range(count):
    a=i*math.tau/count+layer*.24;dx,dz=math.sin(a),math.cos(a)
    tipy=(-.075 if dz>.15 else .040)+rng.uniform(-.018,.016)
    pts=[(dx*.014,.162,.012+dz*.014),(dx*.067,.155,.013+dz*.059),(dx*.105,.105,.015+dz*.093),(dx*.126,.053,.020+dz*.112),(dx*.134,tipy,.023+dz*.118)]
    hair_lock('MartinSilverLayer',root,pts,[.008,.026,.029,.021,.0005],p['hair_light'] if i%5==1 else p['hair'],7,3)
  for i,(x,tipy) in enumerate([(-.086,-.025),(-.061,.009),(-.036,.027),(-.011,.043),(.017,.012),(.045,.022),(.071,-.010),(.091,-.039)]):
   hair_lock('MartinSilverFringe',root,[(x*.55,.157,-.028),(x*.80,.124,-.075),(x,.078,-.103),(x*1.05,tipy,-.102)],[.010,.027,.024,.0005],p['hair_light'] if i in [1,5] else p['hair'],7,3)
  hair_lock('MartinCrownSweep',root,[(.005,.151,.015),(-.004,.184,.019),(-.041,.186,.021),(-.063,.175,.022)],[.012,.015,.010,.0004],p['hair'],7,3)
 else:
  for layer,count in [(0,16),(1,11)]:
   for i in range(count):
    a=i*math.tau/count+layer*.26;dx,dz=math.sin(a),math.cos(a)
    if kind=='kuro':tipy=(-.235 if dz>.05 else .036 if dz<-.45 else -.170)+rng.uniform(-.028,.025)
    else:tipy=(-.127 if dz>.05 else .036 if dz<-.45 else -.095)+rng.uniform(-.015,.016)
    tipx=dx*(.129 if kind=='kuro' else .108)+rng.uniform(-.012,.012)
    pts=[(dx*.018,.162,.012+dz*.017),(dx*.069,.150,.013+dz*.060),(dx*.105,.092,.016+dz*.093),(dx*(.134 if kind=='kuro' else .113),-.014,.024+dz*(.112 if kind=='kuro' else .098)),(tipx,tipy,.028+dz*(.120 if kind=='kuro' else .095))]
    if dz<-.35:pts[-2]=(pts[-2][0],.075,pts[-2][2]);pts[-1]=(pts[-1][0],max(.038,pts[-1][1]),pts[-1][2])
    if layer==1:pts[-1]=(pts[-1][0]*1.12,max(tipy+.065,.015) if dz<-.35 else tipy+.048,pts[-1][2]*1.04)
    hair_lock('KuroShoulderLayer' if kind=='kuro' else 'MainoSoftBob',root,pts,[.009,.027,.032,.025,.0005],p['hair_light'] if i%7==2 and layer==1 else (p['hair_dark'] if i%8==0 else p['hair']),7,3)
  for i,(x,tipy) in enumerate([(-.082,.018),(-.059,.031),(-.035,.038),(-.008,.028),(.018,.041),(.044,.032),(.069,.023),(.086,.009)]):
   hair_lock('KuroFringe' if kind=='kuro' else 'MainoFringe',root,[(x*.52,.163,-.027),(x*.83,.124,-.074),(x,.079,-.104),(x*1.03,tipy,-.105)],[.009,.025,.022,.0005],p['hair_light'] if kind=='kuro' and i==2 else p['hair'],7,3)
  if kind=='kuro':
   for s in [-1,1]:hair_lock('KuroFlyaway',root,[(s*.052,.147,.040),(s*.102,.163,.061),(s*.156,.129,.072),(s*.171,.095,.073)],[.010,.018,.012,.0005],p['hair'],7,3)
   hair_lock('KuroAhoge',root,[(.003,.158,.020),(-.004,.200,.021),(.024,.213,.025),(.054,.199,.024)],[.008,.012,.009,.0005],p['hair'],7,3)
  else:
   for s in [-1,1]:
    group=pivot('PonyLeft' if s<0 else 'PonyRight',root,(s*.094,-.081,.036))
    oval('LowPonyTie',group,(0,0,0),(.014,.011,.014),p['ink'],12,7)
    for j in range(5):
     hair_lock('LowSidePigtail',group,[(0,0,(j-2)*.004),(s*.017,-.040,.005+(j-2)*.008),(s*(.043+j*.004),-.100,.014+(j-2)*.009),(s*(.052+j*.004),-.155-(j%2)*.010,.025+(j-2)*.010)],[.008,.018,.014,.0005],p['hair_light'] if j==1 else p['hair'],7,3)

def hand(elbow,p,kind,side):
 BASE_HAND(elbow,p,kind,side)
 # Wrist/glove material details that catch close menu lighting.
 if kind=='martin':
  h=[o for o in elbow.children if o.name.startswith('Hand')][-1]
  panel('MartinGloveTechPlate',h,[(-.022,.017,-.024),(.022,.017,-.024),(.019,-.014,-.026),(-.019,-.014,-.026)],p['blue'],.0015)

def arm_model(shoulder,elbow,p,kind,side):
 slender=kind in ['maino','kuro'];skin=p['white'] if kind=='mr_shadow' else p['skin']
 r=.86 if slender else .94 if kind=='martin' else 1.0
 rings=[(.034,.003,.006,.004,-side*.060),(.013,.029*r,.032*r,.003,-side*.031),(-.020,.044*r,.042*r,.002,-side*.011),(-.060,.049*r,.045*r,.001,0),(-.14,.046*r,.042*r,.001,0),(-.24,.037*r,.036*r,0,0),(-.29,.033*r,.034*r,0,0),(-.33,.035*r,.034*r,.001,0),(-.40,.037*r,.032*r,.002,0),(-.49,.030*r,.027*r,.001,0),(-.57,.024*r,.023*r,-.002,0),(-.609,.025*r,.023*r,-.003,0)]
 loft('ContinuousArmSkin',shoulder,rings,skin,24)
 if kind in ['mr_shadow','tuneco','martin']:
  cloth=p['red'] if kind=='tuneco' else p['black'];end=-.550 if kind=='mr_shadow' else -.515
  sleeve=[(.040,.005,.009,.003,-side*.061),(.018,.036,.039,.003,-side*.031),(-.014,.054,.052,.002,-side*.011),(-.042,.060,.057,.001,-side*.004),(-.09,.065,.059,.001,0),(-.18,.059,.055,.002,0),(-.265,.051,.050,.003,0),(-.308,.050,.049,.004,0),(-.35,.058,.050,.004,0),(-.395,.054,.048,.002,0),(-.44,.057,.048,.001,0),(end+.026,.043,.039,-.001,0),(end,.038,.036,-.001,0)]
  if kind=='mr_shadow':sleeve=[(y,rx*.90,rz*.92,z,x) for y,rx,rz,z,x in sleeve]
  loft('ContinuousTailoredSleeve' if kind=='mr_shadow' else 'ContinuousGatheredJacketSleeve',shoulder,sleeve,cloth,24,folds=.009 if kind=='mr_shadow' else .035)
  loft('RibbedWristCuff',shoulder,[(end+.006,.040,.038,-.001),(end-.020,.034,.032,-.001)],p['white'] if kind=='mr_shadow' else p['ink'],20)
  if kind!='mr_shadow':
   accent=p['blue'] if kind=='martin' else p['red_light']
   for y,w,z in [(-.11,.052,-.035),(-.245,.042,-.037),(-.37,.042,-.035),(-.455,.040,-.032)]:
    tube('SleeveGatherSeam',shoulder,[(-w,y+.008,z),(0,y-.010,z-.020),(w*.85,y-.020,z+.004)],[.0005,.0012,.0003],p['seam'] if kind=='martin' else p['red_light'],5)
   loft('ArmUtilityStrap',shoulder,[(-.15,.062,.060,.002),(-.177,.060,.058,.002)],p['ink'],20)
   box('StrapBuckle',shoulder,(side*.039,-.165,-.056),(.019,.021,.007),p['metal'],.002)
   if kind=='martin':
    panel('MartinIvoryShoulder',shoulder,[(-.046,.010,-.041),(.037,.006,-.044),(.053,-.100,-.049),(-.049,-.10,-.049)],p['white'],.0015)
    tube('MartinUpperTechBinding',shoulder,[(side*.046,-.038,-.047),(side*.050,-.13,-.049),(side*.039,-.24,-.043)],.0038,p['blue'],6)
    tube('MartinForearmLightning',shoulder,[(side*.034,-.335,-.046),(-side*.016,-.378,-.051),(side*.027,-.414,-.047),(side*.031,-.493,-.035)],.0035,p['blue'],6)
   else:
    tube('TunecoSleeveBlackSeam',shoulder,[(side*.042,-.04,-.049),(side*.050,-.125,-.048),(side*.037,-.25,-.041)],.003,p['ink'],5)
 elif kind=='kuro':
  loft('OversizedTeeSleeve',shoulder,[(.041,.005,.010,.003,-side*.060),(.019,.039,.041,.002,-side*.030),(-.015,.059,.053,.001,-side*.010),(-.055,.069,.059,0,0),(-.13,.075,.061,-.001,0),(-.213,.074,.059,-.001,0)],p['black'],26,folds=.024)
  loft('TeeStitchedCuff',shoulder,[(-.204,.075,.060,-.001),(-.220,.074,.059,-.001)],p['ink'],24)
  if side<0:
   loft('WhiteArmBand',shoulder,[(-.235,.042,.041,0),(-.277,.038,.039,0)],p['white'],22)
   box('ArmBandKnot',shoulder,(-.040,-.255,-.005),(.018,.019,.021),p['white'],.004)
   panel('ArmBandTailA',shoulder,[(-.048,-.253,-.007),(-.087,-.238,-.009),(-.075,-.280,-.009)],p['white'],.002)
   panel('ArmBandTailB',shoulder,[(-.048,-.262,-.009),(-.077,-.309,-.009),(-.046,-.291,-.010)],p['white'],.002)
 hand(elbow,p,kind,side)

# Refine retained outfit construction with shaped curved panels and identity.
ORIGINAL_OUTFIT=ns['human_outfit'];ORIGINAL_SUIT=ns['suit'];ORIGINAL_RABBIT=ns['rabbit_head']
def human_outfit(torso,p,kind):
 ORIGINAL_OUTFIT(torso,p,kind)
 # Curved panel surfaces follow the jacket, avoiding broad flat white plates.
 for obj in list(torso.children):
  if obj.type=='MESH' and ('IvoryJacketPanel' in obj.name or 'BackIvoryPanel' in obj.name):
   # subdivide geometric panel twice so articulation and curved shading are clean.
   sub=obj.modifiers.new('PanelCurvature','SUBSURF');sub.subdivision_type='SIMPLE';sub.levels=2
  if obj.type=='MESH' and 'OpenZipJacket' in obj.name:
   for v in obj.data.vertices:
    # narrow lower waist, round shoulder line rather than rectangular torso.
    if v.co.z>.12:v.co.z-=max(0,abs(v.co.x)-.12)*.14
 if kind=='martin':
  for s in [-1,1]:
   box('MartinTechChestTab',torso,(s*.112,.140,-.094),(.020,.043,.009),p['ink'],.003)
   tube('MartinChestSignal',torso,[(s*.111,.150,-.101),(s*.111,.129,-.101)],.0025,p['blue'],5)
 else:
  for s in [-1,1]:
   tube('TunecoHoodieFold',torso,[(s*.080,-.195,-.085),(s*.048,-.213,-.102),(s*.015,-.207,-.102)],[.0002,.0015,.0003],p['seam'],5)
ns['human_outfit']=human_outfit

def suit(torso,p):
 ORIGINAL_SUIT(torso,p)
 for obj in torso.children:
  if obj.type=='MESH' and obj.name.startswith('WhiteShirt'):
   for v in obj.data.vertices:
    if v.co.z<-.02:v.co.y-=.025
 for s in [-1,1]:
  tube('TailoredWaistDart',torso,[(s*.147,.069,-.076),(s*.123,-.057,-.094),(s*.136,-.170,-.078)],[.0002,.0006,.0002],p['seam'],4)
  tube('CoatHemContour',torso,[(s*.015,-.289,.104),(s*.100,-.281,.085),(s*.164,-.272,.035)],[.0003,.0009,.0003],p['lapel'],5)
ns['suit']=suit

def rabbit_head(head,p):
 ORIGINAL_RABBIT(head,p)
 # Sculpt mask cheek/brow planes into one shell; preserve tall hollow ears.
 for obj in list(head.children):
  if obj.name.startswith('RabbitMask'):
   pass
  if obj.name.startswith('MuzzleCheek'):
   # original muzzle spheres extended 47 mm; shallow blended mask cheek planes.
   for v in obj.data.vertices:v.co.y=(v.co.y-.068)*.68+.068
ns['rabbit_head']=rabbit_head

def legs(hip,knee,p,kind,side):
 if kind=='kuro':
  loft('VoluminousGrayWhiteTrouser',hip,[(.07,.095,.103,.004,0),(-.02,.124,.126,.005,side*.007),(-.13,.140,.137,.009,side*.009),(-.25,.144,.133,.013,side*.010),(-.36,.134,.125,.008,side*.010),(-.44,.125,.117,.006,side*.010),(-.52,.134,.126,.013,side*.011),(-.61,.130,.117,.011,side*.010),(-.71,.115,.107,.006,side*.009),(-.79,.102,.093,.003,side*.008),(-.858,.070,.068,.001,side*.004),(-.884,.060,.059,0,0)],p['pants'],28,folds=.065)
  for y,w,z in [(-.21,.117,-.080),(-.39,.108,-.080),(-.56,.111,-.077),(-.73,.094,-.066),(-.82,.073,-.046)]:
   tube('SoftTrouserFold',hip,[(-w*.75,y+.013,z),(0,y-.016,z-.041),(w*.8,y-.027,z+.005)],[.0002,.0013,.0003],p['pants_light'],5)
  loft('GatheredAnkleHem',hip,[(-.858,.071,.068,.001),(-.882,.060,.059,0)],p['pants_light'],24,folds=.030)
  ns['shoe'](knee,p,'mr_shadow')
 elif kind=='maino':
  BASE_LEGS(hip,knee,p,kind,side)
  for obj in hip.children:
   if obj.type=='MESH' and obj.name.startswith('ContinuousLegSkin'):
    for v in obj.data.vertices:v.co.x*=.86;v.co.y*=.88
   if obj.type=='MESH' and obj.name.startswith('RippedShorts'):
    for v in obj.data.vertices:
     v.co.x*=1.06
     if v.co.z<-.15:v.co.z-=.025
 else:
  BASE_LEGS(hip,knee,p,kind,side)
  if kind=='tuneco':
   for obj in hip.children:
    if obj.type=='MESH' and obj.name.startswith('ContinuousCargoTrouser'):
     for v in obj.data.vertices:
      if -.75<v.co.z<-.08:v.co.x*=1.12;v.co.y*=1.06
  if kind=='martin':
   panel('MartinShinIvoryChevron',hip,[(-.039,-.660,-.044),(.045,-.717,-.037),(.036,-.765,-.034),(-.045,-.709,-.043)],p['white'],.0015)
 if kind in ['maino','kuro']:
  for obj in knee.children:
   if obj.type=='MESH' and any(t in obj.name for t in ['Outsole','Midsole','BootUpper','BootAnkle']):
    for v in obj.data.vertices:v.co.x*=1.06


def build_geometry(kind):
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.materials):
  if not m.users:bpy.data.materials.remove(m)
 p=palette(kind);root=pivot('SkinRoot',None);body=pivot('Body',root)
 torso=pivot('Torso',body,(0,1.25,0));neck=pivot('Neck',body,(0,1.54,0));head=pivot('Head',body,HEAD)
 loft('Pelvis',body,[(.873,.129,.079,0),(.94,.145,.087,0),(1.02,.142,.087,0)],p['pants'] if kind=='kuro' else p['ink'],24)
 if kind in ['mr_shadow','martin','tuneco']:
  suit(torso,p) if kind=='mr_shadow' else human_outfit(torso,p,kind)
 elif kind=='kuro':
  loft('OversizedBlackTee',torso,[(-.331,.169,.110,.005),(-.28,.182,.114,.003),(-.15,.179,.111,.002),(-.025,.180,.107,.001),(.080,.191,.099,.002),(.154,.194,.081,.003),(.211,.156,.058,.004),(.248,.057,.044,.005)],p['black'],32,folds=.026)
  loft('TeeCollar',torso,[(.235,.059,.046,.005),(.253,.055,.043,.005)],p['ink'],28)
  loft('TeeHem',torso,[(-.334,.171,.111,.005),(-.317,.175,.113,.004)],p['ink'],28)
 else:
  loft('AnatomicalTorso',torso,[(-.308,.119,.071,.004),(-.248,.116,.071,.003),(-.165,.124,.076,.002),(-.075,.137,.083,.001),(.020,.153,.089,.001),(.102,.172,.087,.002),(.160,.190,.073,.004),(.200,.176,.058,.005),(.237,.072,.043,.005)],p['skin'],36)
  for s in [-1,1]:oval('DeltoidBridge',torso,(s*.201,.176,.002),(.065,.066,.047),p['skin'],24,14)
  # Subtle collarbones and midline follow the surface, avoiding spherical abs.
  for s in [-1,1]:
   tube('Collarbone',torso,[(s*.041,.160,-.061),(s*.091,.144,-.073),(s*.144,.147,-.065)],[.0003,.0009,.0002],p['skin_shadow'],5)
  eye_disk('Navel',torso,0,-.218,.0021,.0034,p['skin_shadow'],.0012,12,[(-.3,.119,.071,.004),(-.2,.121,.073,.002)])
 if kind!='kuro':
  loft('BrownLeatherBelt' if kind=='maino' else 'Belt',body,[(.982,.148,.090,0),(1.010,.142,.088,0)],p['belt'] if kind=='maino' else p['ink'],28)
  box('BeltBuckle',body,(0,.996,-.094),(.031,.023,.006),p['metal'],.002)
  if kind=='maino':
   for s in [-1,1]:box('BeltLoop',body,(s*.092,.992,-.071),(.012,.040,.010),p['ink'],.001)
 # Shorter tapered neck is buried into the head/jacket to remove mannequin tubes.
 loft('NeckSkin',neck,[(-.076,.043,.041,.004),(-.030,.039,.039,.003),(.047,.035,.035,.003),(.062,.040,.038,.003)],p['skin'] if kind!='mr_shadow' else p['white'],24)
 if kind=='mr_shadow':rabbit_head(head,p)
 else:human_face(head,p,kind);new_hair(head,p,kind)
 # A skinned cloth/anatomical gusset closes the rotating shoulder armhole.
 from close_shoulder_seams_015 import data as shoulder_seam_data
 seam_positions,_,_,_,seam_indices,_=shoulder_seam_data(kind)
 mesh('ShoulderSleeveGusset',body,seam_positions,[tuple(seam_indices[i:i+3]) for i in range(0,len(seam_indices),3)],p['skin'] if kind=='maino' else p['red'] if kind=='tuneco' else p['black'])
 for s in [-1,1]:
  prefix='Left' if s<0 else 'Right';sh=pivot(prefix+'Shoulder',body,(s*.242,1.45,0));el=pivot('Elbow',sh,(0,-.31,0));hp=pivot(prefix+'Hip',body,(s*.105,.94,0));kn=pivot('Knee',hp,(0,-.43,0))
  arm_model(sh,el,p,kind,s);legs(hp,kn,p,kind,s)
 bpy.context.view_layer.update()
 if kind=='maino':
  parts=[o for o in bpy.context.scene.objects if o.type=='MESH' and any(t in o.name for t in ['AnatomicalTorso','ContinuousArmSkin','DeltoidBridge'])]
  bpy.ops.object.select_all(action='DESELECT')
  for obj in parts:world=obj.matrix_world.copy();obj.parent=None;obj.matrix_world=world;obj.select_set(True)
  bpy.context.view_layer.objects.active=parts[0];bpy.ops.object.join();upper=bpy.context.object;upper.name='AnatomicalUpperBody'
  bpy.ops.object.transform_apply(location=True,rotation=True,scale=True);upper.data.remesh_voxel_size=.005
  bpy.ops.object.voxel_remesh();mod=upper.modifiers.new('SkinSurfaceRelax','SMOOTH');mod.factor=.55;mod.iterations=4;bpy.ops.object.modifier_apply(modifier=mod.name)
  triangles=sum(len(f.vertices)-2 for f in upper.data.polygons);dec=upper.modifiers.new('MobileAnatomy','DECIMATE');dec.ratio=min(1,6200/max(1,triangles));bpy.ops.object.modifier_apply(modifier=dec.name)
  for f in upper.data.polygons:f.use_smooth=True
 bpy.context.view_layer.update();return root

BASE_CATEGORY=skin_category
def skin_category(obj):
 if obj.name.startswith('ShoulderSleeveGusset'):return 'ShoulderGusset'
 if any(t in obj.name for t in ['OriginalCigarette','ActualSclera','Sculpted','Lid','Iris','Pupil','EyeCatchlight','Eyebrow','MouthLine','LowerLip','Nostril','EarHelix','EarConcha']):return 'Head'
 return BASE_CATEGORY(obj)

def weight_values(category,p):
 if category=='ShoulderGusset':
  side=-1 if p.x<0 else 1;origin=Vector((side*.175,1.445,-.002));axis=Vector((side*.067,-.075,0))
  t=max(0,min(1,(p-origin).dot(axis)/axis.length_squared()))
  return {'Spine':1-t,('Left' if side<0 else 'Right')+'UpperArm':t}
 if category.startswith('Hair'):
  # roots remain stable on skull; weighted tips respond to secondary springs.
  amount=.08+.92*smooth((1.84-p.y)/.20)
  return {'Head':1-amount,category:amount}
 return anchor_shoulder_weights(BASE_WEIGHT(category,p),p.x,p.y)

def consolidate(rig):
 # Each character is a single weighted surface without presentation props.
 return BASE_CONSOLIDATE(rig)


def scene_camera(name,location,target,scale):
 data=bpy.data.cameras.new(name);obj=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(obj);obj.location=location;obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler();data.type='ORTHO';data.ortho_scale=scale;bpy.context.scene.camera=obj;return obj

def render_views(kind,rig):
 scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=False;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
 scene.world.color=(.055,.062,.080);scene.view_settings.view_transform='Standard';scene.view_settings.look='Medium High Contrast';scene.view_settings.exposure=0;scene.view_settings.gamma=1
 for name,loc,energy,color,size in [('Key',(2,3,3.2),95,(.92,.95,1),3),('Fill',(-2,2,2),65,(1,.91,.86),2),('Rim',(0,-2,2.8),125,(.66,.73,1),2)]:
  d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.color=color;d.size=size;o=bpy.data.objects.new(name,d);bpy.context.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector((0,0,1.3))-o.location).to_track_quat('-Z','Y').to_euler()
 # Standalone portrait retained at existing path, plus full front/back and pose.
 scene.render.resolution_x=512;scene.render.resolution_y=512;scene_camera('PortraitCamera',(0,3.3,1.77),(0,0,1.70),.72 if kind!='mr_shadow' else 1.10)
 scene.render.filepath=str(OUT/(kind+'_portrait.png'));bpy.ops.render.render(write_still=True)
 scene.render.resolution_x=600;scene.render.resolution_y=1000
 for view,loc in [('front',(0,4.8,1.20)),('back',(0,-4.8,1.20))]:
  scene_camera(view+'Camera',loc,(0,0,1.02),2.32);scene.render.filepath=str(PREVIEW/(kind+'_'+view+'.png'));bpy.ops.render.render(write_still=True)
 # Rest-relative joint pose verifies elbows/knees and hair remain connected.
 poses={'LeftUpperArm':(.38,0,-.15),'LeftLowerArm':(.85,0,0),'RightUpperArm':(-.30,0,.15),'RightLowerArm':(.48,0,0),'LeftUpperLeg':(-.34,0,0),'LeftLowerLeg':(.65,0,0),'RightUpperLeg':(.20,0,0),'RightLowerLeg':(.20,0,0),'Head':(0,.10,-.05),'HairLeft':(.08,0,-.04),'HairRight':(-.06,0,.05)}
 for n,rot in poses.items():
  if n in rig.pose.bones:rig.pose.bones[n].rotation_mode='XYZ';rig.pose.bones[n].rotation_euler=rot
 bpy.context.view_layer.update();scene_camera('PoseCamera',(2.7,4.4,1.35),(0,0,1.02),2.32);scene.render.filepath=str(PREVIEW/(kind+'_pose.png'));bpy.ops.render.render(write_still=True)
 for b in rig.pose.bones:b.rotation_euler=(0,0,0)

requested=next((a.split('=',1)[1] for a in sys.argv if a.startswith('--model=')),'');selected=[requested] if requested in KINDS else KINDS
stats={}
for kind in selected:
 build_geometry(kind);rig=make_rig(kind);stats[kind]=consolidate(rig)
 # Clear file-level authoring leftovers while preserving rig and two draw max.
 bpy.ops.object.select_all(action='DESELECT');rig.select_set(True);bpy.context.view_layer.objects.active=rig
 bpy.ops.wm.save_as_mainfile(filepath=str(SOURCES/(kind+'.blend')))
 bpy.ops.export_scene.gltf(filepath=str(OUT/(kind+'.glb')),export_format='GLB',export_yup=True,export_cameras=False,export_lights=False,export_apply=False,export_skins=True,export_def_bones=True,export_materials='EXPORT',export_animations=False)
 stats[kind]['glb_bytes']=(OUT/(kind+'.glb')).stat().st_size
 stats[kind]['source_blend']=str((SOURCES/(kind+'.blend')).relative_to(ROOT));stats[kind]['reference']='art/references/'+kind+'.jpg' if kind in ['mr_shadow','tuneco','martin'] else 'Original authored identity from existing GLB and supplied text; no image reference available'
 if '--no-renders' not in sys.argv:render_views(kind,rig)
 print('OMEGA_SKIN_015',kind,json.dumps(stats[kind]),flush=True)
path=OUT/'skin_stats_015.json';previous=json.loads(path.read_text()) if path.exists() else {};previous.update(stats);path.write_text(json.dumps(previous,indent=2)+'\n')
