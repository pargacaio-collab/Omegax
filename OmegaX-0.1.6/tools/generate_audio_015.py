#!/usr/bin/env python3
"""Omega X 0.1.5 SFX; preserve restored zombie voices and never touch music.

Offline deterministic synthesis, no old samples. Requires Python 3/numpy.
Run --check to verify shipped PCM, hashes and explicit legacy restorations.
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
BASELINE = ROOT.parent / "Omega-X-0.1.4"
RATE = 22050
SOURCE = "tools/generate_audio_015.py; original deterministic pressure, friction, resonator and oscillator synthesis; no sampled audio"
EXTRAS = ["door_open", "door_close", "fig_hit", "fig_ignited", "fig_charred", "environment_heal", "consumable_start", "consumable_complete", "emote_start", "emote_stop", "storm_hit", "spectator_switch"]
MUSIC = ["audio/menu/project_x_night.ogg", "audio/menu/omega_x_remix.mp3"]
MANIFEST = ROOT / "audio/ORIGINAL_SFX_015.json"
RESTORED_ZOMBIES = {"audio/zombies/" + kind + "_" + str(index) + ".wav"
                    for kind in ("idle", "hurt", "death") for index in (1, 2)}

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

class Sound:
    def __init__(self, name, duration):
        self.rng = np.random.default_rng(int.from_bytes(hashlib.sha256(("OMEGA015:" + name).encode()).digest()[:8], "little"))
        self.data = np.zeros(round(duration * RATE))
        self.layers = []

    def add(self, at, duration, gain, hz=90, noise=0, color=6, decay=6, sweep=0, label=""):
        offset = round(at * RATE)
        count = min(round(duration * RATE), len(self.data) - offset)
        if count <= 0: return
        t = np.arange(count) / RATE
        raw = self.rng.uniform(-1, 1, count + color - 1)
        kernel = np.exp(-np.arange(color) / max(1, color * .28))
        grain = np.convolve(raw, kernel / kernel.sum(), mode="valid")
        grain /= max(.02, float(np.std(grain))) * 3
        phase = math.tau * (hz * t + sweep * t * t * .5)
        body = np.sin(phase) + .27 * np.sin(phase * 1.417) + .13 * np.sin(phase * 2.713)
        env = np.minimum(1, t / .0018) * np.exp(-decay * t / max(.01, duration))
        env *= np.minimum(1, np.maximum(0, (duration - t) / .012))
        self.data[offset:offset + count] += gain * env * ((1 - noise) * body + noise * grain)
        self.layers.append(label or "pressure resonance and filtered friction")

    def notes(self, notes, span):
        for i, hz in enumerate(notes):
            at = i * span / len(notes)
            self.add(at, len(self.data) / RATE - at, .35, hz, .025, 4, 5, label="soft mallet partials at %.2f Hz" % hz)

def material(name):
    for key, hz, noise, color in [("grass",103,.94,8),("dirt",78,.98,14),("stone",315,.67,3),("rock",348,.73,3),("wood",177,.46,11),("metal",1043,.17,2),("water",263,.94,26)]:
        if key in name: return key,hz,noise,color
    return "cloth",130,.96,20

def loop_sound(identity):
    duration = 2.8 if "flight_" in identity else 3
    sound = Sound(identity,duration)
    n = len(sound.data)
    t = np.arange(n)/RATE
    freq = np.fft.rfftfreq(n,1/RATE)
    spec = sound.rng.normal(size=len(freq)) + 1j*sound.rng.normal(size=len(freq))
    center = 420 if "fire" in identity else (1650 if "wind" in identity else 650)
    roll = np.exp(-freq/center)/np.maximum(35,freq)**.18
    roll[freq<35]=0
    air=np.fft.irfft(spec*roll,n)
    air/=max(.00001,float(np.std(air)))
    cycles=lambda hz:np.sin(math.tau*round(hz*duration)*t/duration)
    if "engine" in identity:
        sound.data=(.38*cycles(47)+.15*cycles(94)+.07*cycles(141))*(1+.12*cycles(5))+air*.11
        sound.layers=["three low rotor harmonics","periodic exhaust turbulence","five Hz rotor flutter"]
    elif "chest" in identity:
        sound.data=(.18*cycles(193)+.12*cycles(291)+.045*cycles(581)+air*.055)*(.83+.17*cycles(1/duration))
        sound.layers=["inharmonic chest cavity hum","slow luminous modulation","filtered resonance air"]
    elif "storm" in identity:
        sound.data=air*(.26+.10*cycles(2))+.11*cycles(61)+.045*cycles(137)
        sound.layers=["low storm pressure","electrical rasp","two Hz pressure modulation"]
    elif "fire" in identity:
        sound.data=air*(.19+.07*cycles(3))
        for j in range(19): sound.add(j*duration/19,.045,.12,510+j*61,.91,2,9,label="dry twig crackle")
        sound.layers += ["filtered combustion breath"]
    elif "ocean" in identity:
        sound.data=air*(.22+.14*cycles(1/duration))+.035*cycles(82)
        sound.layers=["periodic breaking surf envelope","wide filtered sea foam","low shore wash"]
    else:
        sound.data=air*(.22+.08*cycles(1/duration))
        if "glide" in identity: sound.data+=.03*cycles(121)*(1+.3*cycles(4))
        sound.layers=["periodic wide air turbulence","slow gust envelope","canopy whistle" if "glide" in identity else "low air pressure"]
    return sound

def synthesize(path):
    name=Path(path).stem
    identity=path.removeprefix("audio/")
    is_loop=any(token in name for token in ["_wind","air_wind","ship_engine","ocean_waves","fig_fire","chest_hum","storm_energy"])
    if is_loop: return loop_sound(identity),True,"ambient loop"
    variant=1+int(hashlib.sha256(identity.encode()).hexdigest()[:4],16)%19/100
    if "/weapons/" in "/"+path or name in ["shot","reload","empty"]:
        category=name.split("_")[0] if "_" in name else "rifle"
        kind=name.split("_")[-1]
        index=["melee","smg","rifle","shotgun","sniper","heavy"].index(category)
        hz=[245,166,118,69,86,54][index]
        if kind=="shot":
            s=Sound(identity,[.3,.24,.35,.58,.74,.66][index])
            if category=="melee":
                s.add(0,.24,.72,520,.96,10,1.5,-1200,"blade air displacement")
                s.add(.08,.16,.22,1260,.12,2,5,label="steel edge ring")
            else:
                s.add(0,.04,.95,1300*variant,.96,2,7,label="short muzzle pressure crack")
                s.add(.003,.18+index*.025,.82,hz*variant,.23,11,6,-hz*2,"category sized low pressure body")
                s.add(.016,len(s.data)/RATE-.02,.48,310+index*52,.93,5+index,5,label="diffuse powder and reflected tail")
                if category in ["shotgun","heavy"]:
                    for j in range(3): s.add(.018+j*.013,.09,.19,410+j*170,.92,3,7,label="secondary chamber transient")
                s.add(.055,.09,.16,680+index*74,.41,2,7,label="action bolt return")
        elif kind=="reload":
            s=Sound(identity,.82+index*.09)
            s.add(0,.18,.25,120,.96,17,4,label="grip and sleeve friction")
            for j,at in enumerate([.045,.23+index*.025,.49+index*.045]):
                s.add(at,.13,.65 if j==2 else .42,(430+index*82)/(1+j*.21),.3,3,8,label=["magazine release","cartridge seating","mechanical lock"][j])
            if category=="melee": s.add(.25,.35,.4,710,.86,15,3,label="blade sheath friction")
        else:
            s=Sound(identity,.14+index*.012)
            s.add(0,.09,.7,670-index*66,.2,2,8,label="dry category sized firing mechanism")
            s.add(.039,.06,.25,110+index*33,.62,4,7,label="spring return")
        return s,False,"weapon "+kind
    if "step" in name or name in ["jump","land","flight_land"] or name.startswith("slide_") or "cloth" in name:
        surface,hz,noise,color=material(name)
        slide=name.startswith("slide_")
        s=Sound(identity,.40 if slide else (.36 if "land" in name else .26))
        s.add(0,.15,.50,64*variant,.24,14,6,label="heel or body contact pressure")
        s.add(.014,.35 if slide else .22,.57,hz*variant,noise,color,1.8 if slide else 5,-80 if surface=="water" else 0,surface+" friction and resonance")
        if surface=="water":
            for j in range(4): s.add(.028+j*.039,.08,.23,460+j*180,.25,14,5,-1800,"separate displaced droplets")
        else: s.add(.07,.10,.24,hz*1.72,noise,color,6,label="toe and loose grain contact")
        if name=="jump": s.add(.035,.2,.31,210,.94,20,2,label="cloth lift and shoe release")
        return s,False,"movement "+surface
    if "zombies/" in identity:
        kind=name.split("_")[0]
        duration={"idle":1.25,"hurt":.49,"death":1.45}[kind]
        s=Sound(identity,duration)
        t=np.arange(len(s.data))/RATE
        f0=(87 if name.endswith("1") else 112)*variant*(1+.045*np.sin(math.tau*5.7*t))
        if kind=="death": f0*=1-.48*t/duration
        phase=math.tau*np.cumsum(f0)/RATE
        glottis=sum(np.sin(phase*j)/j**1.2 for j in range(1,13))
        s.data=.30*glottis*np.sin(np.pi*t/duration)**.65*(1+.26*np.sin(math.tau*13*t))
        s.add(.04,duration-.05,.42,390 if kind=="hurt" else 220,.94,23,1.3,label="unvoiced rasp and exhaled breath")
        s.layers += ["nonverbal synthetic glottal harmonics","irregular throat flutter","descending expiration" if kind=="death" else "creature vocal body"]
        return s,False,"synthetic creature "+kind
    if "creak" in name or name.startswith("door_"):
        close=name=="door_close"
        s=Sound(identity,.45 if close else .84)
        s.add(0,.13,.4,180,.43,12,7,label="wood latch contact")
        s.add(.04,.65,.45,235*variant,.22,20,1.6,-130,"strained wood and hinge resonance")
        for j in range(4): s.add(.05+j*.085,.11,.23,650+j*90,.61,6,5,label="hinge stick slip")
        if close:s.add(.18,.24,.72,83,.41,14,6,label="door frame thud")
        return s,False,"wood mechanism"
    if name.startswith("equip_") or name.startswith("flight_") or name=="glider_deploy":
        s=Sound(identity,.66 if "deploy" in name else .42)
        category=name.removeprefix("equip_")
        index=["melee","rifle","smg","shotgun","sniper","heavy"].index(category) if category in ["melee","rifle","smg","shotgun","sniper","heavy"] else 2
        s.add(0,.13,.55,(730-index*65)*variant,.22,3,7,label="harness or category sized equipment latch")
        s.add(.035,.5,.68,140,.98,22,2.3,label="canopy opening fabric" if "flight" in name or "glider" in name else "grip sleeve friction")
        s.add(.16,.21,.35,93+index*31,.34,12,5,label="tensioned frame and action lock")
        return s,False,"equipment mechanism"
    if name.startswith("impact_") or name in ["fig_hit","fig_charred","item_drop","grenade_throw"]:
        surface,hz,noise,color=material("wood" if name=="fig_hit" else ("dirt" if name=="fig_charred" else name))
        s=Sound(identity,.28 if surface!="metal" else .42)
        s.add(0,.038,.8,1190,.94,2,7,label="impact transient")
        s.add(.006,len(s.data)/RATE-.01,.66,hz*variant,noise,color,5,label=surface+" resonant tail and debris")
        s.add(.056,.13,.2,hz*2.21,.65,color,6,label="secondary debris")
        return s,False,"material impact "+surface
    if name=="grenade_explode":
        s=Sound(identity,1.15)
        s.add(0,.065,1,1240,.94,3,7,label="fragmentation pressure crack")
        s.add(.003,.68,.9,46,.30,24,5,-25,"expanding low blast pressure")
        s.add(.045,1.05,.72,170,.98,14,4,label="diffuse rolling blast tail")
        for j in range(5):s.add(.1+j*.06,.12,.18,800+j*137,.93,3,6,label="fragment scattering")
        return s,False,"explosion"
    if name=="bullet_whiz":
        s=Sound(identity,.22)
        s.add(0,.21,.58,2280,.53,7,1.6,-9800,"Doppler air whip")
        s.add(.045,.14,.34,820,.99,3,3,label="passing pressure hiss")
        return s,False,"projectile displacement"
    if name in ["drink","medkit","heal_start","shield_start","consumable_start"]:
        s=Sound(identity,.64 if name in ["drink","consumable_start"] else .5)
        s.add(0,.10,.5,810,.35,3,7,label="seal or cap opening")
        s.add(.07,.42,.4,185,.93,25,2.7,label="fluid swallow" if "drink" in name or "consumable" in name else "bandage and medical wrapper friction")
        for j in range(3):s.add(.14+j*.105,.10,.24,490+j*180,.08,5,4,-800,"bottle bubbles or recovery shimmer")
        return s,False,"consumable handling"
    if name in ["ambient_birds","ambient_insects"]:
        birds=name=="ambient_birds"
        s=Sound(identity,1.45 if birds else 1.1)
        for j in range(6 if birds else 12):s.add(j*(.19 if birds else .08),.15 if birds else .055,.21,(1900+j*73) if birds else 3820,.06,2,2,2400 if j%2 else -1700,"stylized bird phrase" if birds else "insect wing pulse")
        return s,False,"synthetic wildlife"
    motifs={
        "hover":([1070],.075,.075),"select":([660,990],.14,.08),"confirm":([523.25,783.99,1046.5],.29,.12),"back":([740,493.88],.19,.09),
        "ui_error":([293.66,277.18],.26,.12),"inventory_open":([392,587.33],.23,.11),"inventory_close":([587.33,392],.21,.10),
        "normal":([1160,1740],.12,.025),"shield":([1480,2220],.18,.05),"elimination":([783.99,1174.66,1567.98],.42,.16),
        "spawn":([261.63,392,523.25],.75,.28),"downed":([220,207.65,164.81],.64,.23),"death":([196,146.83,98],.9,.36),"revive":([329.63,493.88,659.25],.8,.31),"marker":([1318.51,1760],.24,.09),
        "pickup":([783.99,1174.66],.24,.08),"chest_open":([293.66,440,587.33,880],.84,.30),"shield_break":([987.77,698.46,349.23],.48,.12),"shield_recover":([440,659.25,880],.62,.22),
        "heal_complete":([349.23,523.25,698.46],.61,.23),"shield_complete":([587.33,880,1174.66],.65,.24),"consumable_complete":([392,493.88,783.99],.53,.20),"environment_heal":([329.63,440,659.25],.72,.27),
        "storm_warning":([138.59,146.83,220],1.04,.38),"storm_hit":([97.99,138.59],.36,.06),"match_start":([293.66,440,587.33],.93,.32),"victory":([392,493.88,587.33,783.99],1.46,.56),"defeat":([293.66,246.94,196,146.83],1.26,.49),
        "xp_gain":([880,1174.66],.22,.09),"level_up":([523.25,659.25,783.99,1046.5],1.03,.40),"emote_start":([622.25,932.33],.27,.09),"emote_stop":([466.16,311.13],.19,.08),"spectator_switch":([739.99,1108.73],.21,.08),"fig_ignited":([138.59,277.18],.78,.14)}
    if name not in motifs:raise ValueError("Unclassified SFX identity: "+path)
    notes,duration,span=motifs[name]
    s=Sound(identity,duration)
    s.notes(notes,span)
    if name in ["chest_open","inventory_open","inventory_close","pickup"]:s.add(0,.20,.31,135,.91,15,4,label="latch and cloth transient")
    elif name in ["shield_break","storm_hit","fig_ignited"]:s.add(0,duration*.9,.5,410,.94,4 if name=="shield_break" else 14,3,label="electrical shards and energy pressure")
    else:s.add(0,min(duration,.085),.09,1200,.82,4,6,label="soft tactile onset")
    return s,False,"event cue"

def write(path,sound,loop):
    data=np.tanh(sound.data*1.08)
    if loop:
        count=round(.04*RATE)
        x=np.linspace(0,1,count)
        smooth=x*x*(3-2*x)
        data[:count]=data[-count:]*(1-smooth)+data[:count]*smooth
        data=data[:-count]
        data[-1]=data[0]
        data[-2]=data[-1]-(data[1]-data[0])
        data-=data.mean()
    else:
        fade=np.minimum(1,np.arange(len(data))/(RATE*.002))*np.minimum(1,np.arange(len(data))[::-1]/(RATE*.018))
        data*=fade
        data-=float(data.sum())/float(fade.sum())*fade
    data*=.68/max(.00001,float(np.max(np.abs(data))))
    pcm=np.rint(data*32767).astype("<i2")
    path.parent.mkdir(parents=True,exist_ok=True)
    with wave.open(str(path),"wb") as out:
        out.setparams((1,2,RATE,0,"NONE","not compressed"));out.writeframes(pcm.tobytes())
    previous=BASELINE/path.relative_to(ROOT)
    return {"file":str(path.relative_to(ROOT)),"seconds":len(pcm)/RATE,"sha256":digest(path),"previous_014_sha256":digest(previous) if previous.exists() else None,"bytes":path.stat().st_size,"layers":list(dict.fromkeys(sound.layers)),"loop":loop,"peak_dbfs":round(20*math.log10(float(np.max(np.abs(pcm.astype(np.int32))))/32767),3),"rms_dbfs":round(20*math.log10(float(np.sqrt(np.mean(pcm.astype(float)**2)))/32767),3),"dc_offset":round(float(pcm.mean())/32767,8),"seam_delta":int(abs(int(pcm[0])-int(pcm[-1])))}

def check():
    manifest=json.loads(MANIFEST.read_text())
    listed={e["file"] for e in manifest["files"]}
    actual={str(p.relative_to(ROOT)) for p in (ROOT/"audio").rglob("*.wav")}
    assert listed==actual,listed^actual
    hashes=set();total=0
    for entry in manifest["files"]:
        path=ROOT/entry["file"];current=digest(path)
        assert current==entry["sha256"] and current not in hashes,path
        hashes.add(current)
        previous=BASELINE/entry["file"]
        if entry.get("restored_legacy", False):
            assert entry["file"] in RESTORED_ZOMBIES and current==entry["previous_014_sha256"],"Restored zombie voice changed: "+str(path)
        elif entry["previous_014_sha256"] is not None:
            assert current!=entry["previous_014_sha256"],"Old SFX retained: "+str(path)
        if previous.exists():assert digest(previous)==entry["previous_014_sha256"],"Baseline changed: "+str(path)
        with wave.open(str(path)) as source:
            assert (source.getnchannels(),source.getsampwidth(),source.getframerate())==(1,2,entry.get("rate", RATE)),path
            pcm=np.frombuffer(source.readframes(source.getnframes()),dtype="<i2").astype(np.int32)
        assert 1000<len(pcm)<4*RATE,path
        assert 18000<np.max(np.abs(pcm))<27000,path
        assert abs(float(pcm.mean()))<8,path
        assert np.sqrt(np.mean(pcm.astype(float)**2))>300,path
        assert pcm[0]==pcm[-1],path
        if not entry["loop"] and not entry.get("restored_legacy",False):assert pcm[0]==0,path
        total+=path.stat().st_size
    for entry in manifest["preserved_music"]:
        assert digest(ROOT/entry["file"])==entry["sha256"],"Music changed"
        if (BASELINE/entry["file"]).exists():assert digest(BASELINE/entry["file"])==entry["sha256"],"Music differs from 0.1.4"
    assert total<5_000_000,total
    restored=sum(bool(e.get('restored_legacy',False)) for e in manifest['files'])
    print(f"PASS: {len(hashes)} distinct SFX; {restored} legacy zombie voices restored; {total:,} bytes; music byte-identical")

def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument("--check",action="store_true");args=parser.parse_args()
    if args.check:check();return
    preserved=[{"file":p,"sha256":digest(ROOT/p)} for p in MUSIC]
    paths=sorted({str(p.relative_to(ROOT)) for p in (ROOT/"audio").rglob("*.wav")}|{"audio/omega_015/"+name+".wav" for name in EXTRAS})
    entries=[]
    current_entries={e["file"]:e for e in json.loads(MANIFEST.read_text())["files"]}
    for relative in paths:
        if relative in RESTORED_ZOMBIES:
            entry=current_entries[relative]
            assert entry.get("restored_legacy") and digest(ROOT/relative)==entry["sha256"],"Restore zombie voice before rebuilding: "+relative
            entries.append(entry)
            continue
        sound,loop,category=synthesize(relative);entry=write(ROOT/relative,sound,loop);entry["category"]=category;entries.append(entry)
    common={"version":"0.1.5","author":"Omega X project original synthesis","source":SOURCE,"format":"PCM signed 16-bit mono 22050 Hz","perceptual_review":"Not auditioned in this environment. Numerical PCM, loop, import and runtime tests do not establish subjective listening quality."}
    MANIFEST.write_text(json.dumps({**common,"files":entries,"preserved_music":preserved,"replacement_policy":"SFX revised in place; six original zombie voices intentionally restored and preserved; music preserved byte for byte.","baseline_sfx_count":sum(e["previous_014_sha256"] is not None for e in entries)},indent=2)+"\n")
    for relative in ["audio/omega_014/ORIGINAL.json","audio/loot_011/ORIGINAL.json","audio/world_012/ORIGINAL.json","audio/match_012/ORIGINAL.json","audio/lifecycle/ORIGINAL_LIFECYCLE_010.json","audio/ORIGINAL_FOLEY_010.json"]:
        target=ROOT/relative;prefix=str(target.parent.relative_to(ROOT))+"/";bank=[e for e in entries if e["file"].startswith(prefix)]
        if relative.endswith("ORIGINAL_FOLEY_010.json"):bank=[e for e in entries if e["category"].startswith("movement")]
        target.write_text(json.dumps({**common,"files":bank,"complete_manifest":"audio/ORIGINAL_SFX_015.json"},indent=2)+"\n")
    # Preserve the separately authored non-tonal hotfix weapon reports/handling.
    from build_weapon_hotfix_015 import apply as apply_weapon_hotfix
    apply_weapon_hotfix()
    check()

if __name__=="__main__":main()
