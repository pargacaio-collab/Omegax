#!/usr/bin/env python3
"""Original Project X synthesized ship, gravity glider, wind and ocean audio."""
from pathlib import Path
import math,random,struct,wave,json,hashlib
ROOT=Path(__file__).resolve().parents[1]
RATE=22050

def build(name,duration,kind):
 rng=random.Random(12012+len(name));low=0;values=[];count=round(duration*RATE)
 for i in range(count):
  t=i/RATE;n=rng.uniform(-1,1);low+=(n-low)*.035
  if kind=='engine':v=math.sin(math.tau*52*t)*.16+math.sin(math.tau*104*t)*.06+low*.9
  elif kind=='wind':v=low*.9+(n-low)*.045
  elif kind=='sea':v=low*(.55+.3*math.sin(math.tau*t/duration))+(n-low)*.035
  elif kind=='fire':v=low*.6+n*.035*(1+math.sin(t*31))
  elif kind=='rock':v=(n*.65+math.sin(math.tau*420*t)*.12)*math.exp(-t*23)
  else:v=(math.sin(math.tau*(340*t+180*t*t))*.32+low*.3)*math.sin(math.pi*t/duration)**2
  fade=min(1,i/(RATE*.025),(count-1-i)/(RATE*.025));values.append(round(v*fade*22000))
 data=struct.pack('<'+'h'*count,*values);p=ROOT/'audio/world_012'/f'{name}.wav';p.parent.mkdir(exist_ok=True)
 with wave.open(str(p),'wb') as f:f.setparams((1,2,RATE,0,'NONE','not compressed'));f.writeframes(data)
 return {'file':str(p.relative_to(ROOT)),'seconds':duration,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'origin':'Original procedural synthesis Project X'}
if __name__=='__main__':
 entries=[build('ship_engine',2,'engine'),build('air_wind',2,'wind'),build('ocean_waves',4,'sea'),build('glider_deploy',.65,'gravity'),build('fig_fire',2,'fire'),build('rock_step',.24,'rock')]
 (ROOT/'audio/world_012/ORIGINAL.json').write_text(json.dumps(entries,indent=2)+'\n')
