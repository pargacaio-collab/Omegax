#!/usr/bin/env python3
"""Original Project X Foley/synthesis for chests, shield bottles and grenades."""
from pathlib import Path
import hashlib, json, math, random, struct, wave
RATE=22050
ROOT=Path(__file__).resolve().parents[1]
SPECS={'chest_hum':1.0,'chest_open':0.65,'pickup':0.18,'drink':0.65,'medkit':0.7,'shield_recover':0.45,'shield_break':0.48,'grenade_throw':0.22,'grenade_explode':1.3}
def make(kind,duration):
    rng=random.Random(11000+sum(map(ord,kind)))
    samples=[]; low=0.0
    for i in range(round(RATE*duration)):
        t=i/RATE; noise=rng.uniform(-1,1);low+=(noise-low)*0.10
        if kind=='chest_hum':
            value=(math.sin(math.tau*110*t)*.5+math.sin(math.tau*165*t)*.2+math.sin(math.tau*220*t)*.1)*(.8+.2*math.cos(math.tau*2*t))
        elif kind=='chest_open':
            value=noise*math.exp(-t*18)*.27+sum(math.sin(math.tau*f*t)*math.exp(-t*(4+j))*.2 for j,f in enumerate((440,660,880,1100)))
        elif kind=='pickup':value=math.sin(math.tau*(700*t+1700*t*t))*math.sin(math.pi*t/duration)*.5
        elif kind=='drink':
            pulse=max(0,math.sin(t*math.tau*7))**4
            value=(low*.65+math.sin(math.tau*(200*t+360*t*t))*.22)*pulse
        elif kind=='medkit':value=noise*.12*math.exp(-((t-.15)/.12)**2)+math.sin(math.tau*530*t)*math.exp(-((t-.52)/.045)**2)*.4
        elif kind=='shield_recover':value=(math.sin(math.tau*(300*t+600*t*t))*.4+math.sin(math.tau*880*t)*.1)*math.sin(math.pi*t/duration)
        elif kind=='shield_break':value=(noise*.23+sum(math.sin(math.tau*f*t)*.15 for f in (510,790,1320)))*math.exp(-t*8)
        elif kind=='grenade_throw':value=low*math.sin(math.pi*t/duration)*.8+noise*.14*math.exp(-((t-.17)/.012)**2)
        else:value=(low*1.9+noise*.35)*math.exp(-t*5)+math.sin(math.tau*(60*t-12*t*t))*math.exp(-t*6)*.6
        if kind!='chest_hum':value*=min(1,t/.006,max(0,(duration-t)/.018))
        samples.append(value)
    peak=max(abs(v) for v in samples) or 1
    pcm=b''.join(struct.pack('<h',round(v/peak*23000)) for v in samples)
    target=ROOT/'audio/loot_011'/f'{kind}.wav';target.parent.mkdir(exist_ok=True)
    with wave.open(str(target),'wb') as f:f.setnchannels(1);f.setsampwidth(2);f.setframerate(RATE);f.writeframes(pcm)
    return {'file':str(target.relative_to(ROOT)),'seconds':duration,'sha256':hashlib.sha256(target.read_bytes()).hexdigest()}
if __name__=='__main__':
    manifest={'author':'Project X','copyright':'2026 Project X','source':'Original deterministic synthesis; no samples','files':[make(k,v) for k,v in SPECS.items()]}
    (ROOT/'audio/loot_011/ORIGINAL.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print('Generated',len(SPECS),'original cues')
