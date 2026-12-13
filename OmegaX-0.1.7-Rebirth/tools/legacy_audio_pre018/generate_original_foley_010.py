#!/usr/bin/env python3
"""Original Project X foley: water turbulence/drops and wood contact/plank modes.

No recordings, sound library or runtime DSP. Python's standard library is enough.
Run: python tools/generate_original_foley_010.py [--output audio]
"""
from __future__ import annotations
import argparse
import hashlib
import json
import math
from pathlib import Path
import random
import struct
import wave

RATE = 22_050
TAU = math.tau
ROOT = Path(__file__).resolve().parents[1]

def lowpass(samples: list[float], cutoff: float) -> list[float]:
    alpha = 1-math.exp(-TAU*cutoff/RATE)
    previous = 0.0
    result = []
    for value in samples:
        previous += alpha*(value-previous)
        result.append(previous)
    return result

def finish(samples: list[float], peak: float) -> list[float]:
    edge=round(RATE*.005)
    weights=[max(0,min(1,i/edge,(len(samples)-1-i)/edge)) for i in range(len(samples))]
    faded=[s*w for s,w in zip(samples,weights)]
    dc=sum(faded)/max(sum(weights),1)
    result=[s-dc*w for s,w in zip(faded,weights)]
    gain=peak/max(max(abs(s) for s in result),1e-9)
    return [s*gain for s in result]

def water(seed: int, duration: float) -> list[float]:
    rng=random.Random(seed)
    count=round(duration*RATE)
    white=[rng.uniform(-1,1) for _ in range(count)]
    body=lowpass(white,135)
    mid=lowpass(white,1700)
    soft=lowpass(white,7200)
    output=[0.0]*count
    # Shoe entry, displaced water and an irregular receding swish.
    for index in range(count):
        t=index/RATE
        contact=(1-math.exp(-t*700))*math.exp(-t*26)
        splash=(1-math.exp(-t*85))*math.exp(-t*9)
        exit_t=max(0,t-.12)
        trailing=exit_t*30*math.exp(-exit_t*17) if t>.12 else 0
        output[index]=body[index]*contact*2.4+(mid[index]-body[index])*splash*.92+(soft[index]-mid[index])*(splash*.48+trailing*.16)
    # Forty-two inharmonic, falling droplet resonances avoid a single tonal beep.
    for _ in range(42):
        start=rng.uniform(.012,min(.31,duration-.09))
        length=rng.uniform(.017,.095)
        frequency=rng.uniform(650,4900)
        amplitude=rng.uniform(.016,.095)*(1-start/duration)
        phase=rng.uniform(0,TAU)
        for i in range(round(length*RATE)):
            index=round(start*RATE)+i
            if index>=count:break
            t=i/RATE
            u=t/length
            phase+=TAU*frequency*(1-.45*u)/RATE
            envelope=min(1,t*1800)*math.exp(-u*7)
            output[index]+=amplitude*envelope*(math.sin(phase)+.24*math.sin(phase*1.73))
    return finish(output,.73)

def wood(seed: int, duration: float) -> list[float]:
    rng=random.Random(seed)
    count=round(duration*RATE)
    white=[rng.uniform(-1,1) for _ in range(count)]
    bass=lowpass(white,200)
    soft=lowpass(white,4200)
    modes=[(rng.uniform(a,b),rng.uniform(.04,.12),rng.uniform(13,32),rng.uniform(0,TAU)) for a,b in [(86,115),(137,175),(215,275),(345,440),(560,790),(1000,1300)]]
    output=[]
    for index in range(count):
        t=index/RATE
        contact=(1-math.exp(-t*1100))*math.exp(-t*65)
        friction=(1-math.exp(-t*190))*math.exp(-t*21)
        sound=bass[index]*contact*2.7+(soft[index]-bass[index])*friction*.15
        for frequency,amplitude,decay,phase in modes:
            sound+=math.sin(TAU*frequency*t+phase)*amplitude*(1-math.exp(-t*800))*math.exp(-t*decay)
        creak_t=max(0,t-.055)
        creak_env=min(1,creak_t*70)*math.exp(-creak_t*22) if t>.055 else 0
        frequency=370+75*math.sin(t*16+seed)
        sound+=math.sin(TAU*frequency*t+math.sin(t*83))*.035*creak_env
        output.append(sound)
    return finish(output,.69)

def generate(output: Path) -> dict:
    output.mkdir(parents=True,exist_ok=True)
    manifest={'version':'0.1.0','author':'Project X','sample_source':'original deterministic synthesis','rate':RATE,'files':[]}
    for kind,generator,durations in [('water',water,[.43,.47,.45,.49]),('wood',wood,[.28,.31,.295])]:
        for variant,duration in enumerate(durations,1):
            samples=generator(71000+(900 if kind=='water' else 1700)+variant*131,duration)
            path=output/f'{kind}_step_{variant}.wav'
            with wave.open(str(path),'wb') as stream:
                stream.setparams((1,2,RATE,0,'NONE','not compressed'))
                stream.writeframes(b''.join(struct.pack('<h',round(s*32767)) for s in samples))
            manifest['files'].append({'name':path.name,'duration':len(samples)/RATE,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()})
    return manifest

def main() -> None:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,default=ROOT/'audio')
    args=parser.parse_args()
    manifest=generate(args.output)
    (args.output/'ORIGINAL_FOLEY_010.json').write_text(json.dumps(manifest,indent=2)+'\n')
    for item in manifest['files']:print(f"{item['name']}: {item['duration']:.3f}s original mono PCM16/{RATE}Hz")

if __name__=='__main__':main()
