#!/usr/bin/env python3
"""Original tiling construction textures and quiet wooden-house foley for Omega X.
Textures are technical procedural material maps; no photographs or external assets.
"""
from pathlib import Path
import math, wave, struct
import numpy as np
from PIL import Image
ROOT = Path(__file__).resolve().parents[1]
N=512
rng=np.random.default_rng(8008)
y,x=np.mgrid[:N,:N]
noise=rng.normal(0,1,(N,N))

def save(name,base):
    a=np.clip(base,0,255).astype('uint8')
    Image.fromarray(np.dstack([a,a,a]),'RGB').save(ROOT/'art/houses'/name)
    # Tangent normal map derived from the height detail; reusable on all pieces.
    gy,gx=np.gradient(base/255.)
    n=np.dstack([-gx*4,-gy*4,np.ones_like(gx)])
    n=n/np.linalg.norm(n,axis=2,keepdims=True)
    Image.fromarray(np.clip((n*.5+.5)*255,0,255).astype('uint8'),'RGB').save(ROOT/'art/houses'/(name[:-4]+'_normal.png'))

# Painted clapboard with recessed seams, fine grain, weathering and occasional knots.
row=y%64
siding=231+7*np.sin(x*.18+np.sin(y*.07))*np.sin(y*.10)+noise*2.3
siding-=np.where(row<4,48,0)+np.where((row>=4)&(row<8),14,0)
siding+=np.where(row>59,10,0)
for cx,cy in [(91,92),(348,283),(195,430)]:
    r=np.sqrt(((x-cx+N/2)%N-N/2)**2/4+(((y-cy+N/2)%N-N/2)*3)**2)
    siding-=np.exp(-r*.04)*(np.sin(r*.65)*8+8)
save('siding.png',siding)
row=y%64
stagger=((y//64)%2)*32
col=(x+stagger)%64
roof=208+noise*3+np.sin(x*.5)*2
roof-=np.where((row<5)|(col<4),72,0)
roof+=np.where((row>53)&(row<60),17,0)
roof-=row*.17
save('roof_tiles.png',roof)
row=y%64
col=(x+((y//64)%2)*64)%128
brick=211+noise*5+7*np.sin(x*.13+y*.22)
brick=np.where((row<6)|(col<7),126+noise*3,brick)
save('brick.png',brick)
row=x%64
wood=200+12*np.sin(y*.08+np.sin(x*.09))*np.sin(x*.6)+noise*2
wood-=np.where(row<3,52,0)
wood-=np.where((y+((x//64)%3)*170)%512<3,35,0)
save('timber.png',wood)

rate=22050
for variant in (1,2):
    duration=.68+variant*.08
    t=np.arange(int(duration*rate))/rate
    prng=np.random.default_rng(8000+variant)
    rough=prng.normal(0,1,t.size)
    filtered=np.convolve(rough,np.ones(17)/17,mode='same')
    f=270+variant*48+70*np.sin(t*5.3)
    phase=np.cumsum(f)*2*np.pi/rate
    wav=(np.sin(phase)*.55+np.sin(phase*1.98)*.18+filtered*.35)
    envelope=np.sin(np.pi*np.minimum(t/duration,1))**1.8
    wav=wav*envelope*(.65+.35*np.sin(t*25)**2)
    wav=wav/(np.max(np.abs(wav))+.001)*.57
    wav[:128]*=np.linspace(0,1,128);wav[-256:]*=np.linspace(1,0,256)
    with wave.open(str(ROOT/'audio/houses'/f'creak_{variant}.wav'),'wb') as f:
        f.setparams((1,2,rate,0,'NONE','not compressed'))
        f.writeframes((wav*32767).astype('<i2').tobytes())
print('Created eight tiling material maps and two original house creaks.')
