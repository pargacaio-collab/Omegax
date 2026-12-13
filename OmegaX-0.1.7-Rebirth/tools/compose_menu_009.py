#!/usr/bin/env python3
"""Project X Night — original procedural lobby score, 0.0.9.
No sampled material or melodies from third-party games.
Generate PCM master and Ogg delivery. Requires numpy and ffmpeg.
"""
from pathlib import Path
import numpy as np, wave, subprocess
OUT=Path(__file__).resolve().parents[1]/"audio/menu"
OUT.mkdir(parents=True,exist_ok=True)
SR=22050; BPM=86; BEAT=60/BPM; BARS=16; DURATION=BEAT*4*BARS
rng=np.random.default_rng(9009)
audio=np.zeros((int(DURATION*SR),2),dtype=np.float64)
def note(m): return 440*2**((m-69)/12)
def add(start,duration,freq,amp,kind="pad",pan=0.0):
 n=int(duration*SR); t=np.arange(n)/SR
 if kind=="pad":
  signal=(np.sin(2*np.pi*freq*t)+.25*np.sin(2*np.pi*freq*2.002*t)+.13*np.sin(2*np.pi*freq*.998*t))
  env=np.minimum(t/.5,1)*np.minimum((duration-t)/.8,1)
 elif kind=="pluck":
  signal=np.sin(2*np.pi*freq*t)+.23*np.sin(2*np.pi*freq*2*t)+.08*np.sin(2*np.pi*freq*3*t)
  env=(1-np.exp(-t*120))*np.exp(-t*4.5)
 elif kind=="bass":
  signal=np.sin(2*np.pi*freq*t)+.17*np.sin(2*np.pi*freq*2*t)
  env=np.minimum(t/.025,1)*np.minimum((duration-t)/.15,1)
 elif kind=="kick":
  signal=np.sin(2*np.pi*(44*t+5.8*(1-np.exp(-t*32))))
  env=np.exp(-t*16)
 else:
  noise=rng.uniform(-1,1,n); signal=np.concatenate(([0],np.diff(noise)))
  env=np.exp(-t*(55 if kind=="hat" else 19))
 signal=signal*env*amp
 idx=int(start*SR)
 if idx>=len(audio): return
 signal=signal[:len(audio)-idx]
 audio[idx:idx+len(signal),0]+=signal*np.sqrt((1-pan)*.5)
 audio[idx:idx+len(signal),1]+=signal*np.sqrt((1+pan)*.5)
# Dm(add9), Bbmaj7, Fadd9, C6, Gm7, Bbmaj7, A(sus4), Am.
progression=[[50,57,60,64],[46,53,57,62],[48,53,57,67],[48,55,57,64],[43,50,53,58],[46,53,57,62],[45,52,57,62],[45,52,55,60]]
# The motif is deliberately independent: rising pairs and a descending fifth.
melody=[(0,74),(1.5,77),(2.25,76),(3.25,69),(4.5,72),(5.25,74),(6.75,67),(7.5,69)]
for bar in range(BARS):
 chord=progression[bar%8]; start=bar*4*BEAT
 for j,m in enumerate(chord): add(start,4.6*BEAT,note(m),.095,"pad",(-.55+j*.36))
 for beat in [0,2]: add(start+beat*BEAT,1.7*BEAT,note(chord[0]-12),.15,"bass",0)
 for beat in [0,2.5]: add(start+beat*BEAT,.35,44,.2,"kick")
 for beat in [1,3]: add(start+beat*BEAT,.20,100,.028,"snare",.1)
 for beat in np.arange(0,4,.5): add(start+beat*BEAT,.11,100,.013 if beat%1 else .019,"hat",.3)
 if bar%2==0:
  transpose=[0,-2,0,-5][(bar//2)%4]
  for beat,m in melody:
   add(start+beat*BEAT,1.6*BEAT,note(m+transpose),.075,"pluck",-.28 if beat<4 else .28)
# Circular stereo echoes preserve a seamless loop and soften the synth texture.
for delay,level in [(BEAT*.75,.22),(BEAT*1.5,.11),(BEAT*3,.05)]:
 audio+=np.roll(audio,int(delay*SR),axis=0)[:,::-1]*level
peak=np.max(np.abs(audio)); audio=np.tanh(audio/peak*1.3)*.82
pcm=(audio*32767).astype('<i2')
master=OUT/'project_x_night_master.wav'
with wave.open(str(master),'wb') as w:
 w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
subprocess.run(['ffmpeg','-y','-loglevel','error','-i',str(master),'-c:a','libvorbis','-q:a','4',str(OUT/'project_x_night.ogg')],check=True)
master.unlink()
for kind,duration,freq in [('hover',.07,740),('select',.15,530),('confirm',.28,660),('back',.14,400)]:
 t=np.arange(int(SR*duration))/SR
 if kind=='confirm':
  sig=sum(np.sin(2*np.pi*f*t)*np.exp(-t*(7+i*2)) for i,f in enumerate([freq,freq*1.25,freq*1.5]))*.15
 else:
  pitch=freq*(1+(.45 if kind=='select' else -.25)*t/duration)
  sig=np.sin(2*np.pi*np.cumsum(pitch)/SR)*np.exp(-t*(35 if kind=='hover' else 20))*.33
 sig*=np.minimum(t/.003,1)
 with wave.open(str(OUT/(kind+'.wav')),'wb') as w:
  w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes((sig*32767).astype('<i2').tobytes())
print('Original score:',round(DURATION,2),'seconds; menu SFX: 4')
