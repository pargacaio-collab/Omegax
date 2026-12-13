"""Anchor the inner shoulder seam to Spine; preserve all five meshes and rigs.
python tools/fix_shoulder_weights_015.py
blender -b --python tools/fix_shoulder_weights_015.py -- --sources
"""
from pathlib import Path
import json, math, struct, sys, hashlib
ROOT=Path(__file__).resolve().parents[1]
SKINS=['maino','kuro','martin','tuneco','mr_shadow']
def smooth(x):
 x=max(0.0,min(1.0,x));return x*x*(3.0-2.0*x)
def anchored(values,x,y):
 if y<=1.34:return values
 arm=sum(value for bone,value in values.items() if bone.endswith(('UpperArm','LowerArm','Hand')))
 if arm<1e-6:return values
 spine=values.get('Spine',0.0)
 anchor=max((1.0-smooth((abs(x)-.190)/.070))*smooth((y-1.34)/.12), smooth((y-1.395)/.065))
 target=max(spine,anchor*(spine+arm))
 if target<=spine+1e-7:return values
 factor=(1.0-target)/max(1e-9,1.0-spine)
 result={bone:value*factor for bone,value in values.items() if bone!='Spine'}
 result['Spine']=target
 return {bone:value for bone,value in result.items() if value>1e-8}
def glb(kind):
 p=ROOT/'art/models'/f'{kind}.glb';raw=p.read_bytes();jlen=struct.unpack_from('<I',raw,12)[0];doc=json.loads(raw[20:20+jlen]);start=20+jlen+8;buf=bytearray(raw[start:])
 joints=doc['skins'][0]['joints'];names=[doc['nodes'][node]['name'] for node in joints];name_ids={n:i for i,n in enumerate(names)};changed=0;allowed=[]
 for mesh in doc['meshes']:
  for prim in mesh['primitives']:
   attrs=prim['attributes']
   if 'WEIGHTS_0' not in attrs:continue
   def accessor(name):
    a=doc['accessors'][attrs[name]];v=doc['bufferViews'][a['bufferView']];return a,v.get('byteOffset',0)+a.get('byteOffset',0),v.get('byteStride')
   pa,po,ps=accessor('POSITION');ja,jo,js=accessor('JOINTS_0');wa,wo,ws=accessor('WEIGHTS_0')
   assert pa['componentType']==wa['componentType']==5126
   code='B' if ja['componentType']==5121 else 'H';jbytes=4 if code=='B' else 8
   allowed +=[(jo,jo+pa['count']*(js or jbytes)),(wo,wo+pa['count']*(ws or 16))]
   for i in range(pa['count']):
    x,y,z=struct.unpack_from('<3f',buf,po+i*(ps or 12));ids=struct.unpack_from('<4'+code,buf,jo+i*(js or jbytes));weights=struct.unpack_from('<4f',buf,wo+i*(ws or 16));values={names[k]:v for k,v in zip(ids,weights) if v>1e-8};new=anchored(values,x,y)
    if new==values:continue
    pairs=sorted(new.items(),key=lambda item:-item[1]);assert len(pairs)<=4;total=sum(v for _,v in pairs);pairs+=[(names[0],0.0)]*(4-len(pairs));ni=[name_ids[n] for n,_ in pairs];nw=[v/total for _,v in pairs]
    struct.pack_into('<4'+code,buf,jo+i*(js or jbytes),*ni);struct.pack_into('<4f',buf,wo+i*(ws or 16),*nw);changed+=1
 # JSON, inverse-bind matrices, positions, normals, indices and colors are byte-identical.
 for i,(old,new) in enumerate(zip(raw[start:],buf)):
  if old!=new:assert any(a<=i<b for a,b in allowed),i
 p.write_bytes(raw[:start]+buf)
 return {'skin':kind,'updated_vertices':changed,'mesh_positions_colors_rig_inverse_binds_preserved':True,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}
def sources():
 import bpy
 from mathutils import Vector
 results=[]
 for kind in SKINS:
  p=ROOT/'art/models/sources'/f'{kind}.blend';bpy.ops.wm.open_mainfile(filepath=str(p));changed=0
  for obj in bpy.data.objects:
   if obj.type!='MESH' or obj.name!='CharacterSurface':continue
   groups={g.index:g.name for g in obj.vertex_groups}
   for v in obj.data.vertices:
    q=obj.matrix_world@v.co;x,y=q.x,q.z;values={groups[g.group]:g.weight for g in v.groups if g.weight>1e-8};new=anchored(values,x,y)
    if new==values:continue
    for g in list(v.groups):obj.vertex_groups[g.group].remove([v.index])
    total=sum(new.values())
    for name,value in new.items():(obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)).add([v.index],value/total,'REPLACE')
    changed+=1
  bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(p));results.append({'skin':kind,'updated_source_vertices':changed})
 return results
if __name__=='__main__':
 result=sources() if '--sources' in sys.argv else [glb(kind) for kind in SKINS]
 dest=ROOT/'docs/validacao-015-p2/rig';dest.mkdir(parents=True,exist_ok=True);(dest/('shoulder-source-weights.json' if '--sources' in sys.argv else 'shoulder-runtime-weights.json')).write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result))
