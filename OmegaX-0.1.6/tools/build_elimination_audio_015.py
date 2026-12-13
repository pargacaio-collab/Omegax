#!/usr/bin/env python3
"""Original Omega X confirmation sound: pressure impact, alloy and rising energy.

Offline deterministic synthesis, Python3/numpy; no recordings or external samples.
Replaces only the two confirmation cues and their entries in the audio manifest.
"""
from pathlib import Path
import hashlib
import json
import math
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'audio/sfx/ui'
RATE = 44100
SOURCE = 'tools/build_elimination_audio_015.py; original pressure impact, damped alloy modal resonators and ascending filtered energy; no external samples'


def synthesize(headshot):
    seconds = .82 if headshot else .76
    t = np.arange(round(RATE * seconds)) / RATE
    rng = np.random.default_rng(0x0A15F004 + int(headshot))
    sample = np.zeros_like(t)

    def envelope(start, attack, decay):
        q = np.maximum(0, t - start)
        return np.where(t >= start, (1 - np.exp(-q / attack)) * np.exp(-q / decay), 0)

    def band_noise(low, high):
        # Smooth Gaussian spectral skirts, rather than aliased random clicks.
        spectrum = np.fft.rfft(rng.standard_normal(len(t)))
        frequencies = np.fft.rfftfreq(len(t), 1 / RATE)
        centre = math.sqrt(low * high)
        spread = math.log(high / low) / 2.2
        shape = np.exp(-.5 * (np.log(np.maximum(frequencies, 1) / centre) / spread) ** 2)
        shape[0] = 0
        noise = np.fft.irfft(spectrum * shape, len(t))
        return noise / max(1.e-9, np.std(noise))

    # A compact non-repeating pressure strike; the pitch settles into bass,
    # while the upper transient supplies definition on small phone speakers.
    bass_phase = 2 * math.pi * (49 * t + 75 * .024 * (1 - np.exp(-t / .024)))
    sample += .67 * np.sin(bass_phase) * envelope(0, .0011, .063)
    sample += .15 * band_noise(140, 690) * envelope(0, .0008, .022)
    sample += .075 * band_noise(1700, 5300) * envelope(.002, .00065, .011)
    sample += .15 * np.sin(2 * math.pi * 183 * t) * envelope(.004, .0018, .052)

    # A struck alloy response, with deliberately inharmonic partials and
    # different damping rates. Headshots add a bright, shorter second edge.
    lift = 1.16 if headshot else 1.0
    for hz, gain, decay in [(648.3,.13,.100),(1083.7,.11,.079),(1739.2,.070,.055),(2548.1,.035,.035)]:
        vibration = np.sin(2 * math.pi * hz * lift * t + .07 * np.sin(2 * math.pi * 23 * t))
        sample += gain * vibration * envelope(.006,.0009,decay)
    if headshot:
        sample += .075 * band_noise(2100,6200) * envelope(.029,.001,.031)

    # The energetic finish rises in spectral colour, not a piercing whistle.
    # Overlapping soft bands give a short upwards exhale with a clear endpoint.
    for start, low, high, gain in [(.040,310,740,.070),(.105,510,1190,.062),(.185,820,1730,.048),(.270,1250,2440,.027)]:
        sample += gain * band_noise(low,high) * envelope(start,.018,.085)
    q = np.maximum(0,t-.07)
    shimmering = np.sin(2 * math.pi * (315*q+245*q*q))
    sample += .045 * shimmering * envelope(.07,.027,.115)

    # Very small early reflections add depth without a long reverb masking
    # footsteps. They are copied from this new synthesis, never an old cue.
    dry = sample.copy()
    for delay, gain in [(.013,.12),(.027,.068),(.043,.035)]:
        shift = round(RATE*delay)
        sample[shift:] += dry[:-shift]*gain
    sample = np.tanh(sample*1.35)
    sample *= np.minimum(1,t/.0015) * np.minimum(1,np.maximum(0,(seconds-t)/.050))
    sample -= sample.mean()
    sample *= .79 / max(abs(sample))
    sample[0] = sample[-1] = 0
    pcm = np.round(sample*32767).astype('<i2')
    return pcm


def build():
    OUT.mkdir(parents=True,exist_ok=True)
    entries=[]
    for headshot in [False,True]:
        path=OUT/('sfx_elimination_headshot_01.wav' if headshot else 'sfx_elimination_confirm_01.wav')
        pcm=synthesize(headshot)
        with wave.open(str(path),'wb') as output:
            output.setnchannels(1);output.setsampwidth(2);output.setframerate(RATE)
            output.writeframes(pcm.tobytes())
        data=pcm.astype(float)/32768
        entry={
            'file':path.relative_to(ROOT).as_posix(), 'seconds':round(len(pcm)/RATE,3),
            'rate':RATE, 'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),
            'previous_014_sha256':None, 'bytes':path.stat().st_size,
            'layers':['pressure/sub impact','phone-range transient','damped inharmonic alloy','ascending filtered energy','short early reflections'],
            'loop':False, 'peak_dbfs':round(20*math.log10(max(abs(data))),3),
            'rms_dbfs':round(20*math.log10(float(np.sqrt(np.mean(data**2)))),3),
            'dc_offset':round(float(data.mean()),8), 'seam_delta':0,
            'category':'confirmed competitive elimination', 'source':SOURCE,
        }
        entries.append(entry)
        print(path.relative_to(ROOT),entry['seconds'],'s',entry['rms_dbfs'],'dBFS RMS',entry['sha256'])
    manifest=ROOT/'audio/ORIGINAL_SFX_015.json'
    if manifest.exists():
        data=json.loads(manifest.read_text())
        replaced={e['file'] for e in entries}
        data['files']=[e for e in data['files'] if e['file'] not in replaced]+entries
        data['files'].sort(key=lambda e:e['file'])
        data['elimination_patch4_source']=SOURCE
        data['format']='PCM signed16-bit mono; 22050Hz bank, 44100Hz dedicated elimination confirmations'
        manifest.write_text(json.dumps(data,indent=2)+'\n')


if __name__=='__main__':build()
