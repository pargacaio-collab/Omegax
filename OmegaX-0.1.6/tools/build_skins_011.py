"""Omega X 0.1.1: five authored anime characters, one normalized humanoid rig.

Run: blender -b --threads 2 --python tools/build_skins_011.py [-- --model=kuro]
The 0.0.9 construction helpers are reused only for original outfit identity.
All five outputs are rebuilt with continuous limbs, remodeled faces/hands,
weighted joints, independent secondary hair bones and one vertex-color surface.
Coordinates in the authoring helpers are game X/right Y/up -Z/front, in meters.
"""
from pathlib import Path
import math, random, sys, json
import bpy
from mathutils import Vector, Matrix

ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT/'tools/build_skins_009.py'
ns={'__file__':str(SOURCE),'__name__':'omega_original_outfit_helpers'}
exec(compile(SOURCE.read_text().split('requested = next(')[0],str(SOURCE),'exec'),ns)
for key in ['xyz','material','pivot','mesh','loft','oval','tube','panel','ribbon','curve_lock','box','face_surface','face_patch','eye_disk','rabbit_head','human_hair','suit','human_outfit','x_emblem']:
 globals()[key]=ns[key]
OUT=ROOT/'art/models';SOURCES=OUT/'sources';OUT.mkdir(exist_ok=True);SOURCES.mkdir(exist_ok=True);(SOURCES/'.gdignore').touch()
bpy.context.preferences.filepaths.save_version=0
KINDS=['mr_shadow','tuneco','martin','kuro','maino']
HEAD=Vector((0,1.71,-.004))
FACE_RINGS=[(-.140,.018,.026,-.003),(-.121,.039,.043,-.002),(-.094,.060,.056,-.001),(-.053,.078,.070,.001),(.004,.087,.078,.004),(.055,.085,.078,.008),(.103,.067,.061,.011),(.128,.030,.031,.010),(.133,.006,.007,.008)]


def palette(kind):
 p={
  'black':material('CharcoalFabric',(.018,.020,.026)), 'ink':material('DeepBlack',(.004,.006,.010)),
  'lapel':material('SatinLapel',(.029,.034,.045)), 'seam':material('FoldHighlight',(.055,.064,.081)),
  'white':material('SoftIvory',(.86,.88,.93)), 'skin':material('PaleWarmSkin',(.79,.68,.63)),
  'skin_shadow':material('SkinWarmShade',(.54,.36,.33)), 'skin_light':material('SkinHighlight',(.91,.81,.75)),
  'lip':material('LipContour',(.37,.20,.20)), 'red':material('TunecoCrimson',(.64,.006,.018)),
  'red_light':material('ScarletBinding',(.89,.018,.029)), 'blue':material('MartinCobalt',(.012,.13,.83)),
  'metal':material('Buckles',(.24,.29,.36),.48,.35),'rubber':material('Outsole',(.008,.011,.016),.98),
  'lace':material('Laces',(.62,.66,.73)),'iris':material('Iris',(.018,.29,.70) if kind=='martin' else ((.43,.24,.025) if kind=='tuneco' else (.23,.24,.31))),
  'hair':material('Hair',(.65,.70,.83) if kind=='martin' else ((.38,.115,.66) if kind=='kuro' else (.008,.010,.016))),
  'hair_dark':material('HairShade',(.29,.34,.44) if kind=='martin' else ((.19,.040,.33) if kind=='kuro' else (.003,.004,.008))),
  'hair_light':material('HairRidge',(.85,.88,.96) if kind=='martin' else ((.51,.21,.80) if kind=='kuro' else (.024,.030,.045))),
  'ear_inner':material('EarVelvet',(.29,.075,.12)), 'eye_red':material('Ruby',(.66,.003,.018),.55), 'eye_glow':material('RubyGlint',(1,.13,.17),.55),
 }
 return p


def human_face(head,p,kind):
 loft('AnimeHead',head,FACE_RINGS,p['skin'],40)
 details=pivot('FaceDetails',head)
 narrow=kind in ['kuro','maino']
 for side in [-1,1]:
  oval('Ear',head,(side*.087,-.019,.008),(.011,.024,.013),p['skin'],14,8)
  oval('EarConcha',details,(side*.095,-.019,-.001),(.003,.014,.002),p['skin_shadow'],10,6)
  cx=side*.039;top=.011 if narrow else .018;bottom=-.003 if narrow else -.007
  eye=[(cx-side*.025,.005),(cx-side*.014,top),(cx+side*.010,top+.001),(cx+side*.025,.006),(cx+side*.014,bottom),(cx-side*.012,bottom-.001)]
  face_patch('Sclera',details,eye,p['white'],.0014,FACE_RINGS)
  # Iris lies under the upper lid; no projecting eyeball or floating nose.
  eye_disk('Iris',details,cx,.003,.0082,.0070 if narrow else .0100,p['iris'],.0019,16,FACE_RINGS)
  eye_disk('Pupil',details,cx,.003,.0037,.0054 if narrow else .0082,p['ink'],.0023,12,FACE_RINGS)
  eye_disk('Catchlight',details,cx-.0025,.006,.0017,.0022,p['white'],.0027,8,FACE_RINGS)
  lid=[(x,y,face_surface(x,y,FACE_RINGS)-.0022) for x,y in eye[:4]]
  tube('UpperEyelid',details,lid,[.0005,.0015 if narrow else .0010,.0017,.0003],p['hair_dark'],5)
  lower=[(x,y,face_surface(x,y,FACE_RINGS)-.0016) for x,y in [eye[3],eye[4],eye[5],eye[0]]]
  tube('LowerEyelid',details,lower,[.0002,.00065,.00065,.0002],p['skin_shadow'],4)
  brow=[(cx-side*.023,.034),(cx-side*.007,.038),(cx+side*.010,.037),(cx+side*.024,.031)]
  ribbon('Eyebrow',details,[(x,y,face_surface(x,y,FACE_RINGS)-.0015) for x,y in brow],[.0008,.0023,.0020,.0003],p['hair_dark'])
  if narrow:
   ribbon('HeavyLidCrease',details,[(cx-side*.018,.020,face_surface(cx-side*.018,.020,FACE_RINGS)-.0010),(cx+side*.017,.022,face_surface(cx+side*.017,.022,FACE_RINGS)-.0010)],[.0005,.0002],p['skin_shadow'])
 def at(x,y,off=0):return(x,y,face_surface(x,y,FACE_RINGS)-off)
 mesh('IntegratedNose',head,[at(-.007,.004,-.0005),at(.007,.004,-.0005),at(-.008,-.034,.001),at(.008,-.034,.001),at(0,-.039,.0085),at(0,-.047,.001)],[(0,1,4),(0,4,2),(1,3,4),(2,4,5),(4,3,5)],p['skin'])
 if narrow:
  eye_disk('OpenMouth',details,0,-.079,.007,.0027,p['lip'],.0015,16,FACE_RINGS)
 else:
  ribbon('Mouth',details,[(x,y,face_surface(x,y,FACE_RINGS)-.0012) for x,y in [(-.015,-.077),(0,-.078),(.015,-.077)]],[.0003,.0012,.0003],p['lip'])
 ribbon('LowerLipHighlight',details,[(x,y,face_surface(x,y,FACE_RINGS)-.0011) for x,y in [(-.007,-.083),(0,-.084),(.007,-.083)]],[.0002,.0007,.0002],p['skin_light'])
 if kind=='tuneco':
  face_patch('TunecoHeart',details,[(-.071,-.025),(-.065,-.022),(-.059,-.027),(-.054,-.022),(-.048,-.028),(-.059,-.047)],p['red'],.0016,FACE_RINGS)
  tube('SilverEarring',head,[(-.096+math.sin(i*math.tau/14)*.004,-.039+math.cos(i*math.tau/14)*.007,.002) for i in range(15)],.0014,p['metal'],5)


def new_hair(head,p,kind):
 root=pivot('HairSpring',head)
 if kind not in ['kuro','maino']:
  # Original silhouettes: Martin's silver layered fringe and Tuneco's cropped curls.
  ns['human_hair'](head,p,kind)
  bpy.data.objects.remove(root,do_unlink=True)
  return
 cap=loft('HairCap',root,[(.006,.082,.074,.012),(.059,.103,.093,.012),(.117,.088,.082,.015),(.155,.044,.046,.014),(.163,.006,.008,.012)],p['hair'],24)
 for index in range(24):
  # Front opens over the eyebrows; the occipital shell reaches the nape.
  cosine=math.cos(index*math.tau/24)
  cap.data.vertices[index].co.z=.065-.195*smooth((cosine+.35)/.70)
 if kind=='kuro':
  rng=random.Random(11103)
  for layer in range(2):
   count=12 if layer==0 else 10
   for i in range(count):
    angle=i*math.tau/count+layer*.22;dx,dz=math.sin(angle),math.cos(angle)
    end_y=(-.185 if dz>.15 else -.090)+rng.uniform(-.035,.035) if layer==0 else rng.uniform(-.025,.052)
    if dz>.2:end_y-=.030
    if dz<-.35:end_y=.065+rng.uniform(-.008,.018)
    points=[(dx*.025,.152,.012+dz*.022),(dx*.082,.149,.013+dz*.070),(dx*.119,.094,.014+dz*.102),(dx*.143,.007,.019+dz*.114),(dx*(.155+rng.uniform(-.015,.018)),end_y,.027+dz*.126)]
    curve_lock('KuroBackLayer' if dz>.0 else 'KuroSideLayer',root,points,[.012,.034,.038,.030,.0006],p['hair_light'] if i%5==2 and layer==1 else(p['hair_dark'] if i%6==0 else p['hair']),7)
  for i,(x,tipy) in enumerate([(-.087,.036),(-.061,.052),(-.036,.049),(-.010,.041),(.016,.048),(.043,.039),(.070,.045),(.089,.025)]):
   curve_lock('KuroFringe',root,[(x*.58,.157,-.027),(x*.9,.122,-.075),(x,.078,-.104),(x*1.08,tipy,-.106)],[.010,.029,.024,.0005],p['hair_light'] if i in[2,5] else p['hair'],7)
  curve_lock('KuroAhoge',root,[(.011,.145,.002),(.006,.187,.010),(.038,.218,.014),(.060,.222,.013)],[.008,.012,.009,.0004],p['hair'],7)
 else:
  for i in range(13):
   angle=i*math.tau/13;dx,dz=math.sin(angle),math.cos(angle)
   curve_lock('MainoBob',root,[(dx*.016,.151,.012+dz*.020),(dx*.064,.142,.015+dz*.058),(dx*.100,.080,.019+dz*.088),(dx*.103,-.033,.021+dz*.093),(dx*.087,-.129 if dz>.0 else (.048 if dz<-.35 else -.047),.025+dz*.084)],[.010,.029,.030,.020,.0005],p['hair_light'] if i%5==2 else p['hair'],7)
  for i,(x,tipy) in enumerate([(-.080,.016),(-.053,.040),(-.029,.039),(-.003,.029),(.021,.043),(.046,.035),(.071,.019)]):
   curve_lock('MainoFringe',root,[(x*.65,.147,-.033),(x*.9,.103,-.083),(x,.052,-.103),(x*1.05,tipy,-.101)],[.010,.026,.020,.0005],p['hair_light'] if i==2 else p['hair'],7)
  for side in[-1,1]:
   group=pivot('PonyLeft' if side<0 else 'PonyRight',root,(side*.092,-.085,.030))
   oval('PonyTie',group,(0,0,0),(.014,.012,.016),p['metal'],12,6)
   for j in range(5):
    curve_lock('LowPonyLock',group,[(0,0,0),(side*.026,-.036,.006+(j-2)*.006),(side*(.050+j*.006),-.092-(j%2)*.018,.009+(j-2)*.013),(side*(.047+j*.005),-.126+(j%2)*.008,.017+(j-2)*.014)],[.010,.021,.017,.0005],p['hair_light'] if j==1 else p['hair'],7)


def hand(elbow,p,kind,side):
 skin=p['white'] if kind=='mr_shadow' else p['skin'];h=pivot('Hand',elbow,(0,-.305,-.004))
 oval('Palm',h,(0,0,0),(.031,.040,.022),skin,18,10)
 if kind in['martin','tuneco']:
  loft('FingerlessGlove',h,[(-.022,.030,.024,0),(.015,.033,.025,0),(.031,.029,.024,0)],p['ink'],18)
  panel('GloveBack',h,[(-.024,.020,.024),(.024,.020,.024),(.026,-.018,.024),(-.026,-.018,.024)],p['black'])
 for i,name in enumerate(['Index','Middle','Ring','Pinky']):
  x=side*(i-1.5)*.014;length=[.044,.052,.048,.038][i]
  tube(name+'Finger',h,[(x,-.023,-.002),(x,-.043,-.005),(x,-.023-length,-.016),(x,-.027-length,-.010)],[.0078,.0072,.0062,.0048],skin,8)
 tube('ThumbFinger',h,[(-side*.025,.010,-.001),(-side*.040,-.007,-.003),(-side*.045,-.029,-.010)],[.010,.009,.0058],skin,8)
 if kind=='mr_shadow':
  for i in[-1,0,1]:tube('CottonPleat',h,[(i*.010,.018,-.023),(i*.010,-.012,-.024)],.0006,p['seam'],4)


def arm_model(shoulder,elbow,p,kind,side):
 # Anatomical continuous arm is weighted across elbow/wrist, never two rigid capsules.
 rings=[(.040,.024,.031,.002,-side*.022),(.016,.047,.049,.002,-side*.012),(-.025,.056,.052,.002,0),(-.105,.052,.048,.001,0),(-.205,.043,.041,.0,0),(-.275,.037,.038,.001,0),(-.310,.038,.038,.002,0),(-.365,.042,.037,.003,0),(-.440,.038,.033,.002,0),(-.515,.030,.028,0,0),(-.580,.026,.025,-.002,0),(-.609,.027,.025,-.003,0)]
 loft('ContinuousArmSkin',shoulder,rings,p['white'] if kind=='mr_shadow' else p['skin'],24)
 if kind in ['mr_shadow','martin','tuneco']:
  cloth=p['red'] if kind=='tuneco' else p['black']
  end=-.55 if kind=='mr_shadow' else -.515
  sleeve=[(.045,.062,.064,.002,-side*.030),(.022,.068,.069,.002,-side*.018),(-.015,.065,.065,.001,-side*.010),(-.095,.071,.064,.001,0),(-.180,.063,.059,.002,0),(-.260,.055,.054,.003,0),(-.315,.055,.052,.004,0),(-.36,.062,.054,.003,0),(-.41,.058,.052,.002,0),(-.46,.056,.048,.0,0),(end,.041,.039,-.001,0)]
  loft('ContinuousSuitSleeve' if kind=='mr_shadow' else 'ContinuousJacketSleeve',shoulder,sleeve,cloth,24,folds=.010 if kind=='mr_shadow' else .032)
  loft('SleeveCuff',shoulder,[(end+.010,.043,.041,-.001),(end-.020,.036,.034,-.001)],p['white'] if kind=='mr_shadow' else p['ink'],20)
  if kind!='mr_shadow':
   accent=p['blue'] if kind=='martin' else p['red_light']
   if kind=='martin':panel('IvoryShoulderPanel',shoulder,[(-.045,-.012,-.050),(.042,-.012,-.050),(.055,-.12,-.056),(-.051,-.12,-.056)],p['white'],.001)
   tube('SleeveAccent',shoulder,[(side*.043,-.035,-.053),(side*.049,-.155,-.053),(side*.036,-.265,-.048)],.0035,accent,5)
   tube('ForearmAccent',shoulder,[(side*.036,-.355,-.047),(side*.039,-.44,-.044),(side*.028,-.505,-.037)],.0032,accent,5)
   loft('ArmUtilityStrap',shoulder,[(-.16,.067,.065,.002),(-.185,.064,.062,.002)],p['ink'],20)
   box('StrapBuckle',shoulder,(side*.038,-.173,-.059),(.021,.025,.007),p['metal'],.002)
 else:
  if kind=='kuro':
   loft('OversizedTeeSleeve',shoulder,[(.041,.062,.066,.002,-side*.025),(.019,.075,.073,.001,-side*.015),(-.055,.081,.072,.001,0),(-.130,.084,.072,0,0),(-.215,.081,.068,-.001,0)],p['black'],26,folds=.018)
   loft('TeeStitchedCuff',shoulder,[(-.200,.082,.069,-.001),(-.218,.081,.068,-.001)],p['ink'],26)
   if side<0:
    loft('WhiteArmBand',shoulder,[(-.235,.048,.045,0),(-.276,.043,.042,0)],p['white'],22)
    box('ArmBandKnot',shoulder,(-.047,-.256,-.005),(.023,.018,.026),p['white'],.005)
    panel('RibbonTailA',shoulder,[(-.053,-.251,-.006),(-.104,-.225,-.009),(-.083,-.274,-.009)],p['white'],.003)
    panel('RibbonTailB',shoulder,[(-.054,-.262,-.008),(-.087,-.311,-.008),(-.050,-.289,-.010)],p['white'],.003)
 hand(elbow,p,kind,side)


def legs(hip,knee,p,kind,side):
 skinrings=[(.045,.073,.079,.003),(-.025,.078,.081,.001),(-.12,.082,.081,.001),(-.23,.073,.070,.001),(-.34,.058,.057,.001),(-.42,.047,.047,.001),(-.47,.050,.049,.003),(-.56,.054,.051,.008),(-.66,.047,.044,.009),(-.76,.034,.033,.007),(-.87,.029,.028,.003)]
 if kind=='maino':
  loft('ContinuousLegSkin',hip,skinrings,p['skin'],24)
  # Asymmetric torn hems are modeled rather than painted over a regular cube.
  cloth=loft('RippedShorts',hip,[(.06,.080,.089,.0),(-.015,.108,.108,.0),(-.14,.113,.114,.006),(-.26,.109,.105,.006),(-.29,.106,.102,.006),(-.31,.104,.100,.005),(-.33,.102,.098,.005),(-.36,.098,.093,.004),(-.405,.095,.090,.004)],p['ink'],28,folds=.035)
  for v in cloth.data.vertices:
   # helper coordinates are Blender XYZ, game Y is Blender Z.
   if v.co.z<-.36:v.co.z-=.017*(.5+.5*math.sin(v.co.x*185+v.co.y*115+side))
  # Remove actual front faces to expose leg skin through a narrow torn slit.
  import bmesh
  bm=bmesh.new();bm.from_mesh(cloth.data)
  holes=[]
  for face in bm.faces:
   center=face.calc_center_median()
   if -.33<center.z<-.29 and center.y>.065 and abs(center.x-side*.02)<.055:holes.append(face)
  bmesh.ops.delete(bm,geom=holes,context='FACES');bm.to_mesh(cloth.data);bm.free()
  # Geometric small torn opening, backed by skin, near lateral front hem.
  x=side*.044
  panel('TornFabricEdge',hip,[(x-.027,-.30,-.099),(x-.012,-.29,-.105),(x+.024,-.307,-.100),(x+.019,-.315,-.100),(x-.010,-.307,-.104)],p['seam'],.0008)
 elif kind=='kuro':
  loft('BaggyContinuousTrouser',hip,[(y,min(width,.115),depth,z,side*.022) for y,width,depth,z in [(.06,.094,.106,.006),(-.015,.112,.123,.004),(-.11,.127,.132,.007),(-.22,.133,.132,.011),(-.34,.126,.123,.007),(-.43,.119,.117,.004),(-.52,.125,.118,.008),(-.63,.121,.115,.010),(-.74,.108,.104,.006),(-.81,.095,.093,.004),(-.875,.087,.082,.0)]],p['white'],32,folds=.055)
  for y,width in[(-.18,.104),(-.38,.102),(-.58,.102),(-.78,.086)]:
   tube('TrouserFold',hip,[(-width*.8,y+.012,-.075),(0,y-.012,-.126 if y>-.6 else -.103),(width*.7,y-.025,-.080)],.0019,p['lace'],5)
 else:
  cloth=p['black'];suit=kind=='mr_shadow';factor=.90 if suit else 1.0
  loft('ContinuousTailoredTrouser' if suit else 'ContinuousCargoTrouser',hip,[(.05,.080*factor,.086*factor,.002),(-.04,.091*factor,.096*factor,.002),(-.18,.095*factor,.098*factor,.005),(-.30,.078*factor,.081*factor,.004),(-.42,.065*factor,.066*factor,.002),(-.50,.069*factor,.064*factor,.004),(-.61,.065*factor,.059*factor,.003),(-.73,.055*factor,.051*factor,.002),(-.85,.045*factor,.043*factor,.001)],cloth,26,folds=.012 if suit else .04)
  if not suit:
   accent=p['blue'] if kind=='martin' else p['red']
   box('CargoPocket',hip,(side*.082,-.18,-.005),(.036,.125,.100),p['ink'],.009)
   panel('CargoFlap',hip,[(side*.065,-.115,-.060),(side*.110,-.118,-.063),(side*.106,-.15,-.068),(side*.071,-.159,-.070)],cloth,.003)
   loft('ThighHarness',hip,[(-.29,.080,.082,.003),(-.312,.078,.079,.003)],p['ink'],22)
   tube('CargoColorTrim',hip,[(side*.068,-.06,-.070),(side*.070,-.17,-.075),(side*.053,-.28,-.067)],.004,accent,5)
   tube('ShinColorTrim',hip,[(side*.045,-.50,-.051),(side*.041,-.63,-.047),(side*.032,-.77,-.037)],.0035,accent,5)
 ns['shoe'](knee,p,kind if kind in['mr_shadow','martin','tuneco'] else 'mr_shadow')
 if kind in['kuro','maino']:
  # Chunky black sneakers, not dress shoes: wider sole, heel and cross lacing.
  for child in list(knee.children):
   if child.type=='MESH' and any(token in child.name for token in['Outsole','Midsole','BootUpper','BootAnkle']):
    for v in child.data.vertices:v.co.x*=1.13;v.co.y*=1.05
  for i in range(4):
   z=-.055-i*.022;y=-.384-i*.011
   tube('BlackSneakerLace',knee,[(-.025,y-.003,z),(.025,y+.003,z-.010)],.0022,p['seam'],5)


def build_geometry(kind):
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.materials):
  if not m.users:bpy.data.materials.remove(m)
 p=palette(kind);root=pivot('SkinRoot',None);body=pivot('Body',root)
 torso=pivot('Torso',body,(0,1.25,0));neck=pivot('Neck',body,(0,1.54,0));head=pivot('Head',body,HEAD)
 loft('Pelvis',body,[(.873,.136,.080,0),(.94,.153,.087,0),(1.02,.149,.087,0)],p['white'] if kind=='kuro' else p['black'],24)
 if kind in['mr_shadow','martin','tuneco']:
  ns['suit'](torso,p) if kind=='mr_shadow' else ns['human_outfit'](torso,p,kind)
 elif kind=='kuro':
  loft('OversizedBlackTee',torso,[(-.33,.174,.113,.004),(-.29,.187,.116,.002),(-.18,.188,.117,.002),(-.04,.191,.116,.002),(.10,.203,.111,.002),(.19,.202,.084,.003),(.235,.167,.063,.004),(.255,.058,.046,.006)],p['black'],32,folds=.021)
  loft('TeeCollar',torso,[(.245,.060,.049,.005),(.260,.057,.047,.005)],p['ink'],28)
  loft('TeeHem',torso,[(-.33,.175,.114,.004),(-.315,.181,.116,.004)],p['ink'],32)
 else:
  loft('AnatomicalTorso',torso,[(-.305,.132,.078,.003),(-.24,.130,.079,.002),(-.15,.140,.087,.001),(-.06,.154,.094,.001),(.04,.177,.101,.001),(.13,.197,.092,.002),(.20,.201,.071,.003),(.25,.070,.045,.005)],p['skin'],36)
  for side in[-1,1]:oval('DeltoidBridge',torso,(side*.198,.18,.002),(.069,.079,.061),p['skin'],24,14)
  # Low contrast anatomy follows the torso surface, avoiding plastic six-pack blobs.
  subtle=material('AnatomyShade',(.69,.54,.49))
  for side in[-1,1]:
   ribbon('Collarbone',torso,[(side*.048,.172,-.065),(side*.105,.148,-.077),(side*.152,.145,-.074)],[.0004,.0013,.0003],subtle)
   ribbon('PectoralContour',torso,[(side*.025,.044,-.100),(side*.087,.018,-.096),(side*.134,.037,-.084)],[.0003,.0013,.0003],subtle)
   ribbon('AbdominalContour',torso,[(side*.027,-.039,-.094),(side*.033,-.102,-.089),(side*.025,-.185,-.080)],[.0003,.0011,.0002],subtle)
  eye_disk('Navel',torso,0,-.218,.003,.005,subtle,.001,10,[(-.3,.137,.078,.003),(-.2,.138,.083,.002)])
 if kind!='kuro':
  loft('Belt',body,[(.982,.156,.092,0),(1.007,.151,.089,0)],p['ink'],26)
  box('BeltBuckle',body,(0,.992,-.094),(.036,.024,.007),p['metal'],.003)
 loft('NeckSkin',neck,[(-.069,.046,.044,.004),(-.025,.044,.042,.003),(.050,.041,.040,.003)],p['white'] if kind=='mr_shadow' else p['skin'],24)
 if kind=='mr_shadow':ns['rabbit_head'](head,p)
 else:human_face(head,p,kind);new_hair(head,p,kind)
 for side in[-1,1]:
  prefix='Left' if side<0 else 'Right'
  sh=pivot(prefix+'Shoulder',body,(side*.242,1.45,0));el=pivot('Elbow',sh,(0,-.31,0));hp=pivot(prefix+'Hip',body,(side*.105,.94,0));kn=pivot('Knee',hp,(0,-.43,0))
  arm_model(sh,el,p,kind,side);legs(hp,kn,p,kind,side)
 bpy.context.view_layer.update()
 # Keep the complete eye region open; long temple/back locks remain outside it.
 for obj in list(bpy.context.scene.objects):
  text=obj.name+' '+(obj.parent.name if obj.parent else '')
  if obj.type=='MESH' and any(token in text for token in['Hair','Fringe','KuroBack','KuroSide','MainoBob']):
   world=obj.matrix_world.copy();inv=world.inverted()
   for vertex in obj.data.vertices:
    gp=world_game(world@vertex.co)-HEAD
    if abs(gp.x)<.074 and gp.z<-.035 and gp.y<.032:
     gp.y=.032;vertex.co=inv@Vector(xyz(gp+HEAD))
  if obj.type=='MESH' and any(token in obj.name for token in['TrouserFold','Collarbone','PectoralContour','AbdominalContour','Navel']):bpy.data.objects.remove(obj,do_unlink=True)
 if kind=='maino':
  # Voxel-union the torso/deltoids/arms into one watertight anatomical surface.
  parts=[obj for obj in bpy.context.scene.objects if obj.type=='MESH' and any(token in obj.name for token in['AnatomicalTorso','ContinuousArmSkin','DeltoidBridge'])]
  bpy.ops.object.select_all(action='DESELECT')
  for obj in parts:
   world=obj.matrix_world.copy();obj.parent=None;obj.matrix_world=world;obj.select_set(True)
  bpy.context.view_layer.objects.active=parts[0];bpy.ops.object.join();upper=bpy.context.object;upper.name='AnatomicalUpperBody'
  bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
  upper.data.remesh_voxel_size=.0055;bpy.ops.object.voxel_remesh()
  smooth_mod=upper.modifiers.new('AnatomyRelax','SMOOTH');smooth_mod.factor=.55;smooth_mod.iterations=3;bpy.ops.object.modifier_apply(modifier=smooth_mod.name)
  tri_count=sum(len(face.vertices)-2 for face in upper.data.polygons)
  decimate=upper.modifiers.new('MobileRetopology','DECIMATE');decimate.ratio=min(1,7000/max(1,tri_count));bpy.ops.object.modifier_apply(modifier=decimate.name)
  for vertex in upper.data.vertices:
   gp=world_game(vertex.co)
   if gp.z<-.06 and 1.02<gp.y<1.30:
    envelope=math.sin((gp.y-1.02)/.28*math.pi)
    vertex.co.y-=.0014*math.exp(-(gp.x/.012)**2)*envelope
  for face in upper.data.polygons:face.use_smooth=True
 bpy.context.view_layer.update()
 return root


def world_game(point):return Vector((point.x,point.z,-point.y))
def smooth(value):value=max(0,min(1,value));return value*value*(3-2*value)

def skin_category(obj):
 names=[];cur=obj
 while cur is not None:names.append(cur.name);cur=cur.parent
 text='/'.join(names)
 if 'AnatomicalUpperBody' in text:return 'Anatomical'
 side='Left' if 'LeftShoulder' in text or 'LeftHip' in text else 'Right'
 if 'EarLeft' in text:return 'EarLeft'
 if 'EarRight' in text:return 'EarRight'
 if 'Hair' in text or 'Pony' in text or 'Fringe' in text or 'CrownLayer' in text or 'TempleLayer' in text:
  if 'PonyLeft' in text:return 'HairLeft'
  if 'PonyRight' in text:return 'HairRight'
  center=world_game(obj.matrix_world @ (sum((v.co for v in obj.data.vertices),Vector())/max(1,len(obj.data.vertices))))-HEAD
  if 'Fringe' in text:return 'HairFront'
  if center.z<-.045:return 'HairFront'
  if center.x<-.060:return 'HairLeft'
  if center.x>.060:return 'HairRight'
  return 'HairBack'
 if 'Head' in text:return 'Head'
 if 'Neck' in text:return 'Neck'
 if 'Shoulder' in text:
  for n in ['Index','Middle','Ring','Pinky','Thumb']:
   if n+'Finger' in text:return side+n
  if '/Hand' in text or 'Palm' in text or 'Glove' in text:return side+'Hand'
  return side+'Arm'
 if 'Hip' in text:
  if any(n in text for n in['Boot','Outsole','Midsole','Shoe','Sneaker','Lace','ToeCap','AnkleBinding','Tongue']):return side+'Foot'
  return side+'Leg'
 if 'Torso' in text:return 'Spine'
 return 'Hips'


def make_rig(kind):
 arm=bpy.data.armatures.new('OmegaHumanoid011');rig=bpy.data.objects.new('OmegaRig',arm);bpy.context.collection.objects.link(rig)
 bpy.context.view_layer.objects.active=rig;rig.select_set(True);bpy.ops.object.mode_set(mode='EDIT')
 bones={}
 def bone(name,head,tail,parent=None):
  b=arm.edit_bones.new(name);b.head=xyz(head);b.tail=xyz(tail)
  if parent:b.parent=bones[parent]
  b.use_deform=True;bones[name]=b
 bone('Hips',(0,.94,0),(0,1.08,0))
 bone('Spine',(0,1.25,0),(0,1.47,0),'Hips');bone('Neck',(0,1.54,0),(0,1.61,0),'Spine');bone('Head',HEAD,(0,1.84,-.004),'Neck')
 for side in[-1,1]:
  prefix='Left' if side<0 else 'Right';x=side*.242
  bone(prefix+'UpperArm',(x,1.45,0),(x,1.14,0),'Spine');bone(prefix+'LowerArm',(x,1.14,0),(x,.835,-.004),prefix+'UpperArm');bone(prefix+'Hand',(x,.835,-.004),(x,.795,-.007),prefix+'LowerArm')
  for i,n in enumerate(['Index','Middle','Ring','Pinky']):
   fx=x+side*(i-1.5)*.014;bone(prefix+n,(fx,.812,-.006),(fx,.772,-.017),prefix+'Hand')
  bone(prefix+'Thumb',(x-side*.026,.845,-.005),(x-side*.044,.806,-.014),prefix+'Hand')
  bone(prefix+'UpperLeg',(side*.105,.94,0),(side*.105,.51,0),'Hips');bone(prefix+'LowerLeg',(side*.105,.51,0),(side*.105,.045,-.055),prefix+'UpperLeg');bone(prefix+'Foot',(side*.105,.045,-.055),(side*.105,.045,-.17),prefix+'LowerLeg')
 if kind=='mr_shadow':
  bone('EarLeft',(-.056,1.825,.009),(-.10,2.14,.025),'Head');bone('EarRight',(.056,1.825,.009),(.10,2.14,.025),'Head')
 else:
  for name,head,tail in [('HairFront',(0,1.84,-.065),(0,1.68,-.105)),('HairBack',(0,1.83,.072),(0,1.53,.13)),('HairLeft',(-.083,1.79,.012),(-.15,1.55,.025)),('HairRight',(.083,1.79,.012),(.15,1.55,.025))]:bone(name,head,tail,'Head')
 bpy.ops.object.mode_set(mode='OBJECT');rig.select_set(False)
 return rig


def weight_values(category,p):
 y=p.y
 if category=='Anatomical':
  arm=smooth((abs(p.x)-.155)/.075)
  torso=weight_values('Spine',p)
  values={name:value*(1-arm) for name,value in torso.items()}
  for name,value in weight_values(('Left' if p.x<0 else 'Right')+'Arm',p).items():values[name]=values.get(name,0)+value*arm
  return values
 if category=='Spine':
  spine=smooth((y-1.00)/.18);return {'Hips':1-spine,'Spine':spine}
 if category=='Neck':
  head=smooth((y-1.565)/.045);return {'Neck':1-head,'Head':head}
 if category in['Head','Hips','EarLeft','EarRight']:return {category:1.0}
 if category.startswith('Hair'):
  amount=.32+.68*smooth((1.83-y)/.17)
  return {'Head':1-amount,category:amount}
 if category.endswith('Arm'):
  side=category[:-3];lower=smooth((1.20-y)/.12)
  wrist=smooth((.875-y)/.065)
  shoulder=(1-smooth((abs(p.x)-.17)/.07))*smooth((y-1.36)/.10)*.35
  return {'Spine':shoulder,side+'UpperArm':(1-lower)*(1-shoulder),side+'LowerArm':lower*(1-wrist)*(1-shoulder),side+'Hand':wrist*(1-shoulder)}
 if category.endswith('Leg'):
  side=category[:-3];lower=smooth((.585-y)/.15)
  hips=smooth((y-.925)/.09)*.4
  return {'Hips':hips,side+'UpperLeg':(1-lower)*(1-hips),side+'LowerLeg':lower*(1-hips)}
 if any(category.endswith(n) for n in['Index','Middle','Ring','Pinky','Thumb']):
  side='Left' if category.startswith('Left') else 'Right';amount=smooth((.828-y)/.045)
  return {side+'Hand':1-amount,category:amount}
 return {category:1.0}


def consolidate(rig):
 shared=material('ProjectX_CelVertexSurface',(1,1,1),.82)
 nodes=shared.node_tree.nodes;bs=nodes.get('Principled BSDF');vc=nodes.new('ShaderNodeVertexColor');vc.layer_name='SkinColor';shared.node_tree.links.new(vc.outputs['Color'],bs.inputs['Base Color'])
 meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
 for obj in meshes:
  bpy.ops.object.select_all(action='DESELECT');obj.select_set(True);bpy.context.view_layer.objects.active=obj
  for modifier in list(obj.modifiers):bpy.ops.object.modifier_apply(modifier=modifier.name)
  category=skin_category(obj);data=obj.data
  for layer in list(data.uv_layers):data.uv_layers.remove(layer)
  attr=data.color_attributes.new(name='SkinColor',type='FLOAT_COLOR',domain='CORNER');uv=data.uv_layers.new(name='SurfaceParams');attr=data.color_attributes['SkinColor']
  for poly in data.polygons:
   mat=data.materials[poly.material_index];bs=mat.node_tree.nodes.get('Principled BSDF');color=bs.inputs['Base Color'].default_value
   for loop in poly.loop_indices:attr.data[loop].color=(*color[:3],1);uv.data[loop].uv=(float(bs.inputs['Roughness'].default_value),float(bs.inputs['Metallic'].default_value))
   poly.material_index=0
  data.materials.clear();data.materials.append(shared);data.color_attributes.active_color=attr;data.color_attributes.render_color_index=data.color_attributes.find('SkinColor');data.uv_layers.active=uv
  matrix=obj.matrix_world.copy()
  for vertex in data.vertices:
   values={bone:weight for bone,weight in weight_values(category,world_game(matrix@vertex.co)).items() if weight>.00001 and bone in rig.data.bones}
   total=sum(values.values())
   if not total:raise ValueError((obj.name,category,values))
   for bone,weight in values.items():
    group=obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone);group.add([vertex.index],weight/total,'REPLACE')
  obj.parent=None;obj.matrix_world=matrix
 bpy.ops.object.select_all(action='DESELECT')
 for obj in meshes:obj.select_set(True)
 bpy.context.view_layer.objects.active=meshes[0];bpy.ops.object.join();character=bpy.context.object;character.name='CharacterSurface'
 bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
 character.parent=rig
 armature=character.modifiers.new('HumanoidSkinning','ARMATURE');armature.object=rig;armature.use_deform_preserve_volume=True
 # Remove construction empties; the exported model is a real skinned rig, not rigid segments.
 for obj in list(bpy.context.scene.objects):
  if obj.type=='EMPTY':bpy.data.objects.remove(obj,do_unlink=True)
 mesh_data=character.data
 # glTF exporter can preserve one shared surface without per-joint mesh splitting.
 triangles=sum(len(poly.vertices)-2 for poly in mesh_data.polygons)
 mixed=sum(sum(1 for g in vertex.groups if g.weight>.01)>1 for vertex in mesh_data.vertices)
 assert mixed>100, 'Weighted articulation regions missing'
 assert all(abs(sum(g.weight for g in vertex.groups)-1)<.0001 for vertex in mesh_data.vertices)
 return {'triangles':triangles,'vertices':len(mesh_data.vertices),'bones':len(rig.data.bones),'weighted_transition_vertices':mixed,'surfaces':1}


def render(kind):
 scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=20;scene.cycles.use_denoising=False
 scene.render.resolution_x=512;scene.render.resolution_y=512;scene.render.resolution_percentage=100;scene.render.film_transparent=True;scene.world.color=(.1,.1,.1);scene.view_settings.view_transform='Standard';scene.render.image_settings.file_format='PNG'
 camera_data=bpy.data.cameras.new('PortraitCamera');camera=bpy.data.objects.new('PortraitCamera',camera_data);bpy.context.collection.objects.link(camera);camera.location=(0,2.6,1.7);target=Vector((0,0,1.68 if kind=='mr_shadow' else 1.68));camera.rotation_euler=(target-camera.location).to_track_quat('-Z','Y').to_euler();camera_data.type='ORTHO';camera_data.ortho_scale=1.10 if kind=='mr_shadow' else .72;scene.camera=camera
 for name,loc,energy,color,size in [('Key',(2,3,3),150,(.91,.94,1),3),('Fill',(-2,2,2),130,(1,.88,.81),2),('Rim',(0,-2,2.5),150,(.68,.62,1),2)]:
  data=bpy.data.lights.new(name,'AREA');data.energy=energy;data.color=color;data.size=size;o=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector((0,0,1.5))-o.location).to_track_quat('-Z','Y').to_euler()
 scene.render.filepath=str(OUT/(kind+'_portrait.png'));bpy.ops.render.render(write_still=True)


requested=next((arg.split('=',1)[1] for arg in sys.argv if arg.startswith('--model=')),'')
selected=[requested] if requested in KINDS else KINDS
stats={}
for kind in selected:
 build_geometry(kind);rig=make_rig(kind);stats[kind]=consolidate(rig)
 bpy.ops.object.select_all(action='DESELECT');rig.select_set(True);bpy.context.view_layer.objects.active=rig
 bpy.ops.wm.save_as_mainfile(filepath=str(SOURCES/(kind+'.blend')))
 bpy.ops.export_scene.gltf(filepath=str(OUT/(kind+'.glb')),export_format='GLB',export_yup=True,export_cameras=False,export_lights=False,export_apply=False,export_skins=True,export_def_bones=True,export_materials='EXPORT',export_animations=False)
 if '--no-portraits' not in sys.argv:render(kind)
 print('OMEGA_SKIN_011',kind,json.dumps(stats[kind]),flush=True)
previous=json.loads((OUT/'skin_stats_011.json').read_text()) if (OUT/'skin_stats_011.json').exists() else {}
previous.update(stats)
(OUT/'skin_stats_011.json').write_text(json.dumps(previous,indent=2)+'\n')
