#!/usr/bin/env python3
"""Original short knife air/cloth and contact recordings authored as deterministic
band-limited aperiodic synthesis; no game samples, tones or stock audio. Does not
alter the restored zombie bank or any firearm sound."""
from pathlib import Path
import sys, json, hashlib
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_weapon_hotfix_015 import Report, encoded, RATE
import wave
ROOT=Path(__file__).resolve().parents[1]

def save(path,s):
 p=ROOT/path;p.parent.mkdir(parents=True,exist_ok=True)
 pcm=encoded(s)
 with wave.open(str(p),'wb') as f:f.setparams((1,2,RATE,0,'NONE','not compressed'));f.writeframes(pcm.tobytes())
 return {'file':path,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'rate':RATE,'seconds':len(pcm)/RATE,'bytes':p.stat().st_size,'layers':s.layers,'loop':False,'source':'tools/build_knife_audio_016.py; original bandlimited aperiodic synthesis; no external samples'}

a=Report('knife_air_016',.255)
a.whoosh(.012,.165,.34,520,7800,'compact single broad blade air displacement')
a.whoosh(.015,.19,.065,130,1600,'quiet close grip and sleeve movement')
a.burst(.016,.025,.06,1800,8800,.0015,7,'soft grip tension, no metallic bell')
b=Report('knife_contact_016',.19)
b.burst(0,.068,.60,90,680,.0006,6.,'short damped physical contact body')
b.burst(.002,.026,.30,1800,10500,.0003,8.,'dry defined edge contact')
b.whoosh(.012,.09,.11,450,3200,'brief cloth/armour movement after contact')
entries=[save('audio/weapons/melee_shot.wav',a),save('audio/sfx/weapons/sfx_knife_impact_016.wav',b)]
(ROOT/'audio/sfx/weapons/ORIGINAL_KNIFE_016.json').write_text(json.dumps({'license':'Original Omega X synthesis, freely usable with this project','files':entries},indent=2)+'\n')
p=ROOT/'audio/ORIGINAL_SFX_015.json';data=json.loads(p.read_text())
for entry in data['files']:
 if entry['file']==entries[0]['file']:entry.update(entries[0])
p.write_text(json.dumps(data,indent=2)+'\n')
print('Authored 2 original short knife cues, no firearm/zombie changes')
