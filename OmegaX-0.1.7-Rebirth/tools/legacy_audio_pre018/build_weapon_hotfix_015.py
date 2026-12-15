#!/usr/bin/env python3
"""Rebuild the hotfix weapon reports and mechanical handling without pitched cues.

Original deterministic, band-limited pressure/friction synthesis (not recordings).
Only three attack paths and six equip paths are changed; all other audio is read
only. --check verifies the authored PCM against its reproducible manifest entry.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import math
from pathlib import Path
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
RATE = 44100
CATEGORIES = ('melee', 'rifle', 'smg', 'shotgun', 'sniper', 'heavy')
ATTACKS = ('shotgun', 'sniper', 'melee')
PATHS = tuple('audio/weapons/'+weapon+'_shot.wav' for weapon in ATTACKS) + tuple('audio/omega_014/equip_'+weapon+'.wav' for weapon in CATEGORIES)
SOURCE = 'tools/build_weapon_hotfix_015.py; original aperiodic band-limited pressure, air and mechanical friction layers; no external samples or pitched notification motifs'

class Report:
    def __init__(self, name: str, duration: float):
        seed = int.from_bytes(hashlib.sha256(('OmegaHotfixWeapon:'+name).encode()).digest()[:8], 'little')
        self.rng = np.random.default_rng(seed)
        self.data = np.zeros(round(RATE*duration), dtype=np.float64)
        self.layers = []

    def grain(self, seconds: float, low: float, high: float):
        count = max(16, round(seconds*RATE))
        raw = self.rng.normal(size=count)
        frequencies = np.fft.rfftfreq(count, 1/RATE)
        # Smooth band edges avoid a single ringing pitch; unlike the preceding
        # generator, the pressure body never uses a falling sine/chirp.
        hi = np.exp(-np.power(frequencies / high, 4))
        lo = 1-np.exp(-np.power(frequencies / max(1, low), 4)) if low else np.ones_like(hi)
        result = np.fft.irfft(np.fft.rfft(raw)*hi*lo, n=count)
        return result / max(1e-8, float(np.std(result)))

    def burst(self, at: float, duration: float, gain: float, low: float, high: float,
              attack=.0008, decay=8., label=''):
        offset = round(at*RATE)
        count = min(round(duration*RATE), len(self.data)-offset)
        if count <= 0: return
        t = np.arange(count)/RATE
        pressure = self.grain(count/RATE, low, high)
        shape = np.minimum(1, t / attack) * np.exp(-decay*t/duration)
        shape *= np.minimum(1, (count-1-np.arange(count))/max(1, RATE*.012))
        self.data[offset:offset+count] += pressure*shape*gain
        self.layers.append(label)

    def whoosh(self, at, duration, gain, low, high, label):
        offset=round(at*RATE);count=min(round(duration*RATE),len(self.data)-offset)
        t=np.arange(count)/max(1,count-1)
        shape=np.sin(np.pi*t)**2.2
        self.data[offset:offset+count]+=self.grain(count/RATE,low,high)*shape*gain
        self.layers.append(label)

    def reflections(self, dry: np.ndarray, gains_delays):
        for delay,gain in gains_delays:
            start=round(delay*RATE);count=min(len(dry),len(self.data)-start)
            self.data[start:start+count] += dry[:count]*gain
        self.layers.append('quiet decorrelated early outdoor reflections; finite fading tail')


def build(relative: str) -> Report:
    stem=Path(relative).stem
    if stem == 'sniper_shot':
        # Original bolt-action report: a hard ballistic crack followed by a
        # compact barrel punch, rather than the preceding long low rumble.
        s=Report(stem,.92)
        s.burst(0,.014,.94,1700,16800,.00012,8.5,'very short dry ballistic crack')
        s.burst(.0007,.084,.86,78,580,.00035,5.3,'compact large-calibre barrel pressure')
        s.burst(.0018,.067,.53,480,4800,.00022,5.8,'sharp broad-band barrel report')
        s.burst(.005,.032,.25,3600,14500,.0003,8.,'brief powder snap without tonal sweep')
        dry=s.data[:round(.11*RATE)].copy()
        s.reflections(dry,[(.041,.16),(.091,.085),(.173,.042),(.287,.017)])
        s.burst(.052,.66,.065,190,2500,.008,6.4,'restrained open-air reflected decay')
        # The action is separate from the discharge: two damped metal contacts
        # and a short slide, not a pitched notification or a ringing flourish.
        s.burst(.166,.024,.12,700,9400,.00025,7.6,'short bolt unlocking contact')
        s.whoosh(.181,.079,.063,850,5300,'brief damped bolt travel')
        s.burst(.263,.036,.13,520,6900,.0003,7.8,'solid bolt return and seating')
    elif stem == 'shotgun_shot':
        s=Report(stem,.65)
        s.burst(0,.033,.62,650,12000,.00025,6.,'wide short muzzle pressure transient')
        s.burst(.001,.22,.86,34,330,.00045,7.,'broad damped low chamber punch, aperiodic')
        s.burst(.004,.17,.32,260,3300,.0006,7.,'granular middle-band discharge')
        dry=s.data[:round(.18*RATE)].copy()
        s.reflections(dry,[(.024,.12),(.056,.065),(.101,.035)])
        s.burst(.027,.41,.095,180,2800,.003,7.,'short powder and room-free decay')
        s.whoosh(.245,.085,.065,380,5100,'quiet pump-slide friction')
        s.burst(.323,.058,.10,450,7600,.0005,7.,'restrained mechanical chamber seating')
    elif stem == 'melee_shot':
        # Shared with the dedicated 0.1.6 knife authoring tool; never overwrite
        # the current quiet air/cloth cut with the older metallic friction cue.
        s=Report('knife_air_016',.255)
        s.whoosh(.012,.165,.34,520,7800,'compact single broad blade air displacement')
        s.whoosh(.015,.19,.065,130,1600,'quiet close grip and sleeve movement')
        s.burst(.016,.025,.06,1800,8800,.0015,7,'soft grip tension, no metallic bell')
    else:
        weapon=stem.removeprefix('equip_')
        index=CATEGORIES.index(weapon)
        # Shorter than the old .42-second tonal cue, so handling does not mask
        # footsteps or turn a quick inventory action into a notification sting.
        s=Report(stem,.255+index*.007)
        s.whoosh(0,.11,.22,190,2900,'close cloth and grip movement')
        if weapon=='melee':
            s.whoosh(.042,.115,.30,1700,9200,'blade leaving a lined sheath')
            s.burst(.155,.053,.14,680,5700,.0008,8.,'short guard and grip seating')
        else:
            s.burst(.038,.048,.36,420-index*22,7600-index*260,.00035,8.,'dry equipment latch')
            s.whoosh(.061,.082,.13,650,4300,'damped action travel')
            s.burst(.142+index*.003,.055,.29,330-index*17,5600-index*170,.0005,7.5,'single return-to-ready seating click')
    return s


def encoded(sound: Report) -> np.ndarray:
    data=sound.data.copy()
    # Remove DC and inaudible residual tail without a loop seam or hard cut.
    fade=np.minimum(1,np.arange(len(data))/(RATE*.00065))*np.minimum(1,np.arange(len(data))[::-1]/(RATE*.014))
    data*=fade
    data-=data.sum()/max(1e-8,fade.sum())*fade
    # A soft peak limiter affects the short report transient rather than adding
    # a clipped square wave. Headroom is left for concurrent environmental audio.
    data=np.tanh(data*.83)
    data-=data.sum()/max(1e-8,fade.sum())*fade
    data*=.68/max(1e-8,float(np.max(np.abs(data))))
    return np.rint(data*32767).astype('<i2')


def write(relative: str):
    sound=build(relative);pcm=encoded(sound);path=ROOT/relative
    with wave.open(str(path),'wb') as out:
        out.setparams((1,2,RATE,0,'NONE','not compressed'));out.writeframes(pcm.tobytes())
    return sound,pcm


def entry_for(relative, sound, pcm, previous):
    values=pcm.astype(np.float64);peak=float(np.max(np.abs(values)))/32767;rms=float(np.sqrt(np.mean(values*values)))/32767
    return {**previous,'file':relative,'sha256':hashlib.sha256((ROOT/relative).read_bytes()).hexdigest(),
        'seconds':len(pcm)/RATE,'rate':RATE,'bytes':(ROOT/relative).stat().st_size,
        'layers':sound.layers,'loop':False,'peak_dbfs':round(20*math.log10(peak),3),
        'rms_dbfs':round(20*math.log10(rms),3),'dc_offset':round(float(values.mean())/32767,8),
        'seam_delta':int(abs(int(pcm[0])-int(pcm[-1]))),'source':SOURCE,
        'category':'weapon equip' if '/equip_' in relative else 'weapon shot'}


def apply():
    # Merge against the current manifest to retain concurrent zombie restoration
    # and every unrelated cue. Auxiliary per-folder manifests use identical data.
    updates={}
    for relative in PATHS:
        sound,pcm=write(relative);updates[relative]=(sound,pcm)
    for manifest in [ROOT/'audio/ORIGINAL_SFX_015.json',ROOT/'audio/omega_014/ORIGINAL.json']:
        data=json.loads(manifest.read_text());changed=False
        for index,entry in enumerate(data['files']):
            if entry['file'] not in updates:continue
            sound,pcm=updates[entry['file']]
            data['files'][index]=entry_for(entry['file'],sound,pcm,entry);changed=True
        if changed:
            data['format']='PCM signed16-bit mono; rates recorded per entry (22050/44100 Hz)'
            manifest.write_text(json.dumps(data,indent=2)+'\n')
    print('Authored hotfix weapon reports/mechanical handling:',len(updates),'real PCM files')


def check():
    manifest=json.loads((ROOT/'audio/ORIGINAL_SFX_015.json').read_text())
    listed={entry['file']:entry for entry in manifest['files']}
    for relative in PATHS:
        path=ROOT/relative
        with wave.open(str(path)) as source:
            assert (source.getnchannels(),source.getsampwidth(),source.getframerate())==(1,2,RATE),relative
            pcm=np.frombuffer(source.readframes(source.getnframes()),dtype='<i2')
        expected=encoded(build(relative))
        assert np.array_equal(pcm,expected),relative
        assert listed[relative]['sha256']==hashlib.sha256(path.read_bytes()).hexdigest(),relative
        assert pcm[0]==pcm[-1]==0,relative
        assert abs(float(pcm.astype(float).mean()))<2,relative
        assert max(abs(pcm.astype(np.int32)))<23000,relative
    print('PASS: 9 deterministic hotfix PCM paths; exact source, hashes, no loops/clipping/DC clicks')

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--check',action='store_true');args=parser.parse_args()
    if args.check:check()
    else:apply();check()
