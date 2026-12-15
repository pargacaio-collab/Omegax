#!/usr/bin/env python3
"""Bake Project X lifecycle cues with the formula previously run during gameplay.

The waveform is kept; producing it offline avoids thousands of GDScript samples
and sin() calls on the first spawn, death or map marker after entering a match.
"""
import hashlib
import json
import math
from pathlib import Path
import struct
import wave

ROOT = Path(__file__).resolve().parents[1]
RATE = 22_050


def bake(kind: str) -> bytes:
    duration = .55 if kind in ['death', 'spawn'] else .27
    count = int(RATE*duration)
    phase = 0.0
    pcm = bytearray(count*2)
    for index in range(count):
        t = index/RATE
        progress = t/duration
        frequency = 620+(130-620)*progress if kind in ['death', 'downed'] else 280+(960-280)*progress
        if kind == 'marker': frequency = 880 if progress < .5 else 1174.66
        phase += math.tau*frequency/RATE
        envelope = min(1,t*70)*(1-progress)**1.7
        value = (math.sin(phase)*.65+math.sin(phase*2.003)*.18+math.sin(phase*.5)*.12)*envelope
        struct.pack_into('<h',pcm,index*2,int(max(-1,min(1,value))*22000))
    return bytes(pcm)


def main() -> None:
    output = ROOT/'audio/lifecycle'
    output.mkdir(exist_ok=True)
    manifest = {'version':'0.1.0','author':'Project X','source':'original synthesis, same lifecycle formula as 0.0.9','rate':RATE,'files':[]}
    for kind in ['spawn','death','downed','revive','marker']:
        pcm = bake(kind)
        path = output/(kind+'.wav')
        with wave.open(str(path),'wb') as stream:
            stream.setparams((1,2,RATE,0,'NONE','not compressed'))
            stream.writeframes(pcm)
        manifest['files'].append({'name':path.name,'samples':len(pcm)//2,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()})
        print(path.name,len(pcm),'bytes PCM')
    (output/'ORIGINAL_LIFECYCLE_010.json').write_text(json.dumps(manifest,indent=2)+'\n')


if __name__ == '__main__': main()
