"""Add the missing deltoid/sleeve junction to the existing weighted surface.
Original vertices, bones and rest transforms stay intact; no runtime helper nodes.
"""
from pathlib import Path
import json,struct,math,sys
ROOT=Path(__file__).resolve().parents[1]
KINDS=['maino','kuro','martin','tuneco','mr_shadow']
def linear(hex):
 v=[int(hex[i:i+2],16)/255 for i in (0,2,4)]
 return tuple(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in v)
def data(kind):
 color=linear('E3C9C2' if kind=='maino' else ('BA1029' if kind=='tuneco' else '101010' if kind=='kuro' else '171B23'))
 positions=[];normals=[];uv=[];colors=[];indices=[];blends=[]
 for side in [-1,1]:
  start=len(positions)
  # A stitched tube bridges the torso armhole to the actual upper sleeve.
  # Endpoint rings are buried in the existing cloth/skin and use its bones.
  root=(side*.175,1.445,-.002);tip=(side*.242,1.370,-.002)
  axis=(tip[0]-root[0],tip[1]-root[1],0.);length=math.hypot(axis[0],axis[1]);normal=(-axis[1]/length,axis[0]/length,0.)
  for row in range(5):
   t=row/4
   radius=(.052*(1-t)+.043*t) if kind=='maino' else (.063*(1-t)+.058*t)
   center=tuple(root[k]+(tip[k]-root[k])*t for k in range(3))
   for col in range(17):
    angle=math.tau*col/16;n=(normal[0]*math.cos(angle),normal[1]*math.cos(angle),math.sin(angle))
    positions.append(tuple(center[k]+radius*n[k] for k in range(3)));normals.append(n);uv.append((.84,0.));colors.append(color);blends.append((side,t))
  for row in range(4):
   for col in range(16):
    a=start+row*17+col;b=a+17
    indices.extend([a,a+1,b,a+1,b+1,b])
 return positions,normals,uv,colors,indices,blends

def glb(kind):
 p=ROOT/'art/models'/f'{kind}.glb';raw=p.read_bytes();n=struct.unpack_from('<I',raw,12)[0];doc=json.loads(raw[20:20+n]);b=bytearray(raw[28+n:]);prim=doc['meshes'][0]['primitives'][0]
 if doc.get('extras',{}).get('omegaShoulderSeam015P2'):return {'skin':kind,'already_added':True}
 pos,norm,uv,color,indices,blends=data(kind);oldcount=doc['accessors'][prim['attributes']['POSITION']]['count'];spine=[doc['nodes'][j]['name'] for j in doc['skins'][0]['joints']].index('Spine')
 names=[doc['nodes'][j]['name'] for j in doc['skins'][0]['joints']]
 arrays={'POSITION':pos,'NORMAL':norm,'TEXCOORD_0':uv,'COLOR_0':color,'JOINTS_0':[(spine,names.index(('Left' if side<0 else 'Right')+'UpperArm'),0,0) for side,t in blends],'WEIGHTS_0':[(1.-t,t,0.,0.) for side,t in blends]}
 def extend_accessor(index,values,is_indices=False):
  a=doc['accessors'][index];v=doc['bufferViews'][a['bufferView']];offset=v.get('byteOffset',0)+a.get('byteOffset',0);ct=a['componentType'];code={5121:'B',5123:'H',5125:'I',5126:'f'}[ct];width={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']];st=struct.calcsize('<'+code*width);stride=v.get('byteStride',st)
  old=b''.join(b[offset+i*stride:offset+i*stride+st] for i in range(a['count']))
  vals=values if not is_indices else [(x+oldcount,) for x in values]
  appended=b''.join(struct.pack('<'+code*width,*x) for x in vals)
  while len(b)%4:b.append(0)
  view={'buffer':0,'byteOffset':len(b),'byteLength':len(old)+len(appended),'target':34963 if is_indices else 34962};b.extend(old+appended);doc['bufferViews'].append(view);a['bufferView']=len(doc['bufferViews'])-1;a.pop('byteOffset',None);a['count']+=len(vals)
  if 'min'in a:
   for k in range(width):a['min'][k]=min(a['min'][k],min(x[k] for x in vals));a['max'][k]=max(a['max'][k],max(x[k] for x in vals))
 for name,values in arrays.items():extend_accessor(prim['attributes'][name],values)
 extend_accessor(prim['indices'],indices,True)
 doc.setdefault('extras',{})['omegaShoulderSeam015P2']=True
 # Remove superseded accessor storage; keep only views referenced by accessors.
 used=sorted({a['bufferView'] for a in doc['accessors'] if 'bufferView'in a});packed=bytearray();views=[];mapping={}
 for old_id in used:
  view=dict(doc['bufferViews'][old_id]);offset=view.get('byteOffset',0);payload=b[offset:offset+view['byteLength']]
  while len(packed)%4:packed.append(0)
  view['byteOffset']=len(packed);mapping[old_id]=len(views);views.append(view);packed.extend(payload)
 for a in doc['accessors']:
  if 'bufferView'in a:a['bufferView']=mapping[a['bufferView']]
 doc['bufferViews']=views;b=packed;doc['buffers'][0]['byteLength']=len(b)
 j=json.dumps(doc,separators=(',',':')).encode();j+=b' '*((-len(j))%4);b+=b'\0'*((-len(b))%4)
 result=struct.pack('<III',0x46546c67,2,28+len(j)+len(b))+struct.pack('<II',len(j),0x4e4f534a)+j+struct.pack('<II',len(b),0x004e4942)+b;p.write_bytes(result)
 return {'skin':kind,'added_vertices':len(pos),'added_triangles':len(indices)//3,'surfaces':len(doc['meshes'][0]['primitives']),'original_vertices_and_bones_retained':True}

def sources():
 import bpy
 out=[]
 for kind in KINDS:
  p=ROOT/'art/models/sources'/f'{kind}.blend';bpy.ops.wm.open_mainfile(filepath=str(p));obj=bpy.data.objects.get('CharacterSurface')
  if obj.get('omegaShoulderSeam015P2'):continue
  pos,norm,uv,color,indices,blends=data(kind);inverse=obj.matrix_world.inverted();from mathutils import Vector
  # Append through bmesh so existing deform weights and named color layers survive.
  import bmesh
  bm=bmesh.new();bm.from_mesh(obj.data);deform=bm.verts.layers.deform.verify();spine=obj.vertex_groups.get('Spine').index
  color_layer=bm.loops.layers.float_color.get('Color') or next(iter(bm.loops.layers.float_color.values()),None)
  if color_layer is None:color_layer=bm.loops.layers.color.get('Color') or next(iter(bm.loops.layers.color.values()),None)
  uv_layer=bm.loops.layers.uv.get('SurfaceParams') or bm.loops.layers.uv.verify()
  vertices=[]
  for at,(side,t) in zip(pos,blends):
   v=bm.verts.new(inverse@Vector((at[0],-at[2],at[1])));v[deform][spine]=1.-t;v[deform][obj.vertex_groups[('Left' if side<0 else 'Right')+'UpperArm'].index]=t;vertices.append(v)
  for i in range(0,len(indices),3):
   try:f=bm.faces.new([vertices[indices[i+j]] for j in range(3)])
   except ValueError:continue
   f.smooth=True
   for loop in f.loops:
    if color_layer:loop[color_layer]=(*color[0],1.)
    loop[uv_layer].uv=(.84,0.)
  bm.to_mesh(obj.data);bm.free();obj['omegaShoulderSeam015P2']=True
  bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(p));out.append({'skin':kind,'source_added_vertices':len(pos)})
 return out
if __name__=='__main__':
 result=sources() if '--sources'in sys.argv else [glb(k) for k in KINDS]
 dest=ROOT/'docs/validacao-015-p2/rig';dest.mkdir(parents=True,exist_ok=True);(dest/('shoulder-seam-sources.json' if '--sources'in sys.argv else 'shoulder-seam-runtime.json')).write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result))
