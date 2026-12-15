"""Omega X 0.2.2 (hotfix) — sons novos, 100% síntese própria (sem gravações de terceiros).

Uso (na raiz do projeto Godot):
    python3 tools/rebirth/audio022/hotfix_022.py          # gera tudo e atualiza audio/SFX_018.json
    python3 tools/rebirth/audio022/hotfix_022.py storm    # só arquivos cujo caminho contém "storm"

O que muda:
  * passos na areia: grãos secos e macios (antes a areia usava o som de terra);
  * nave: propulsores (jato grave contínuo + sopro + leve pulsar das turbinas);
  * mar: o mesmo mar calmo sem o "ronco" grave constante que parecia outro som
    misturado (ver tools/rebirth/audio021/ocean_calm.py);
  * tempestade: laço novo (vento elétrico rodopiando, trovão distante, estalos),
    alerta quando a zona se forma, alerta quando ela começa a fechar e um tique
    nos últimos segundos antes de fechar — inspirado no clima de jogos battle
    royale, sem copiar nenhum som de outro jogo;
  * cura: laço de escudo (borbulhas + brilho subindo) e de kit médico (pano,
    fita e um zumbido quente) tocados enquanto o item está sendo usado.

Mesmas regras do banco 0.1.8: PCM 16-bit mono 44,1 kHz, laços sem emenda,
finais limpos e o mesmo nivelamento por categoria.
"""
from __future__ import annotations

import hashlib
import importlib.util
import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "audio018"))
import dsp  # noqa: E402

SR = dsp.SR
TAU = 2.0 * math.pi

# Alvos iguais aos do banco (tools/rebirth/audio018/build.py: LEVEL).
LEVEL = {"footstep": (-19.5, -4.0), "vehicle loop": (-19.0, -5.0), "ambient loop": (-20.5, -6.0),
         "event": (-14.5, -2.0), "ui": (-19.0, -4.0), "consumable": (-18.0, -3.5)}


# ---------------------------------------------------------------- utilidades

def periodic_noise(rng: np.random.Generator, n: int, slope: float, low: float, high: float) -> np.ndarray:
    """Ruído periódico (o laço emenda perfeitamente) com inclinação 1/f^slope e banda suave."""
    spectrum = np.fft.rfft(rng.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    f = np.maximum(freqs, 1.0)
    shape = f ** (-slope / 2.0)
    shape *= 1.0 / np.sqrt(1.0 + (low / f) ** 4)
    shape *= 1.0 / np.sqrt(1.0 + (f / high) ** 4)
    shape[0] = 0.0
    x = np.fft.irfft(spectrum * shape, n)
    return x / (np.sqrt(np.mean(x * x)) + 1e-12)


def periodic_lfo(rng: np.random.Generator, n: int, cycles_max: int, smooth_power: float = 1.6) -> np.ndarray:
    """Variação lenta periódica (só harmônicos inteiros do laço) entre -1 e 1."""
    t = np.arange(n) / n
    out = np.zeros(n)
    for k in range(1, cycles_max + 1):
        out += rng.uniform(0.3, 1.0) / k ** smooth_power * np.sin(TAU * k * t + rng.uniform(0, TAU))
    return out / (np.max(np.abs(out)) + 1e-12)


def circular_bump(n: int, at: float, rise: float, fall: float) -> np.ndarray:
    """Envelope circular (o laço continua igual na volta): sobe em `rise` s, cai em `fall` s."""
    seconds = n / SR
    t = np.arange(n) / SR
    d = (t - at + seconds / 2) % seconds - seconds / 2
    return np.where(d < 0, np.exp(-((d / rise) ** 2) * 2.2), np.exp(-d / fall))


def circular_filter(x: np.ndarray, low: float, high: float) -> np.ndarray:
    """Passa-banda no domínio da frequência (circular: não quebra a emenda do laço)."""
    n = len(x)
    f = np.maximum(np.fft.rfftfreq(n, 1.0 / SR), 1.0)
    shape = (1.0 / np.sqrt(1.0 + (low / f) ** 4)) * (1.0 / np.sqrt(1.0 + (f / high) ** 4))
    shape[0] = 0.0
    return np.fft.irfft(np.fft.rfft(x) * shape, n)


def level(x: np.ndarray, category: str) -> np.ndarray:
    rms_db, ceiling = LEVEL[category]
    return dsp.loudness(x, rms_db, ceiling)


def tail_release(x: np.ndarray, fraction: float = 0.3) -> np.ndarray:
    n = len(x)
    c = max(8, int(n * fraction))
    t = np.linspace(0.0, 1.0, c)
    y = x.copy()
    y[n - c:] *= (1.0 - t) ** 2.2 * (0.5 + 0.5 * np.cos(np.pi * t))
    a = dsp.samples(0.0015)
    y[:a] *= np.linspace(0.0, 1.0, a)
    return y


def loop_fix(x: np.ndarray) -> np.ndarray:
    """Remove DC sem quebrar a emenda (laços já são periódicos)."""
    return x - np.mean(x)


# ---------------------------------------------------------------- passos na areia

def sand_step(variant: int) -> np.ndarray:
    """Pé afundando na areia seca: um "chff" curto e macio, feito de muitos grãos
    minúsculos (cada grão é um clique filtrado), com um baque grave bem leve do
    calcanhar. Sem tom e sem estalo de pedra."""
    rng = np.random.default_rng(2200 + variant)
    dur = 0.30
    n = dsp.samples(dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    # dois contatos: calcanhar e ponta (como os outros passos do jogo)
    for start, weight, spread in [(0.004, 1.0, 0.085), (0.060 + 0.01 * variant, 0.62, 0.11)]:
        count = int(420 * weight)
        times = start + rng.gamma(1.6, spread / 3.2, count)
        for at in times:
            i = int(at * SR)
            if i >= n - 64:
                continue
            g = rng.uniform(0.2, 1.0) * weight * math.exp(-(at - start) / (spread * 0.9))
            length = int(rng.uniform(0.0006, 0.0022) * SR)
            grain = rng.standard_normal(length) * np.hanning(length)
            out[i:i + length] += grain * g
    # 0.2.2b: areia mais abafada (o chiado agudo soava alto no celular).
    out = dsp.bandpass(out, 500 + 80 * variant, 3600, order=2)
    # chiado contínuo de areia deslizando sob o pé
    hiss = rng.standard_normal(n)
    hiss = dsp.bandpass(hiss, 700, 3000, order=2)
    hiss_env = np.exp(-((t - 0.07) / 0.06) ** 2) + 0.5 * np.exp(-((t - 0.13) / 0.05) ** 2)
    out += hiss * hiss_env * 0.10
    # baque abafado do calcanhar (o corte do celular tira o que estiver abaixo de 100 Hz)
    thump = dsp.lowpass(rng.standard_normal(n), 420, order=2) * np.exp(-t / 0.025)
    out += thump * 0.9
    out = dsp.highpass(out, 110, order=2)
    # 6 dB abaixo dos outros passos: areia é um chão macio e silencioso.
    out = level(out, "footstep") * 0.5
    return tail_release(out, 0.35)


# ---------------------------------------------------------------- nave: propulsores

def ship_thrusters(seconds: float, seed: int) -> np.ndarray:
    """Propulsores da nave: jato contínuo (ruído com corpo médio, não estrondoso),
    um "rugido" que respira devagar, sopro de ar aquecido e um leve zumbido de
    turbina que oscila. Tudo periódico: o laço não marca a emenda."""
    rng = np.random.default_rng(seed)
    n = dsp.samples(seconds)
    t = np.arange(n) / SR
    jet = periodic_noise(rng, n, 1.25, 140.0, 2400.0)          # corpo do jato
    roar = periodic_noise(rng, n, 1.8, 110.0, 600.0)           # rugido grave controlado
    hiss = periodic_noise(rng, n, 0.6, 2200.0, 6500.0)         # ar saindo do bocal
    breathe = periodic_lfo(rng, n, 4)                          # respiração lenta
    flutter = periodic_lfo(rng, n, 60, 0.4)                    # tremor rápido de combustão
    jet *= 1.0 + 0.10 * breathe + 0.06 * flutter
    roar *= 1.0 + 0.16 * breathe
    hiss *= 1.0 + 0.22 * periodic_lfo(rng, n, 7)
    # zumbido de turbina: frequências inteiras por laço (emenda perfeita), oscilando de leve
    whine = np.zeros(n)
    base = round(310.0 * seconds) / seconds
    wobble = periodic_lfo(rng, n, 3)
    phase = np.cumsum(TAU * base * (1.0 + 0.004 * wobble)) / SR
    # corrige a fase para fechar o ciclo exatamente no fim do laço
    phase *= round(phase[-1] / TAU) * TAU / phase[-1]
    for harmonic, gain in [(1, 1.0), (2, 0.35), (3, 0.12)]:
        whine += gain * np.sin(harmonic * phase)
    out = jet * 0.55 + roar * 0.45 + hiss * 0.16 + whine * 0.035
    out = circular_filter(out, 120.0, 5200.0)
    return loop_fix(level(out, "vehicle loop"))


# ---------------------------------------------------------------- mar

def ocean() -> np.ndarray:
    spec = importlib.util.spec_from_file_location("ocean_calm", os.path.join(HERE, "..", "audio021", "ocean_calm.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.build()


# ---------------------------------------------------------------- tempestade

def storm_loop(seconds: float = 12.0) -> np.ndarray:
    """Dentro/perto da tempestade: vento energizado rodopiando (o filtro passeia
    lentamente), um zumbido elétrico grave pulsando, trovões abafados ao longe e
    estalos de energia esparsos."""
    rng = np.random.default_rng(2207)
    n = dsp.samples(seconds)
    t = np.arange(n) / SR
    # vento: dois ruídos em bandas diferentes trocando de força = sensação de giro
    low_wind = periodic_noise(rng, n, 1.4, 160.0, 900.0)
    high_wind = periodic_noise(rng, n, 0.9, 700.0, 3600.0)
    swirl = periodic_lfo(rng, n, 5)
    swirl2 = periodic_lfo(rng, n, 9)
    wind = low_wind * (0.55 + 0.30 * swirl) + high_wind * (0.30 + 0.22 * swirl2)
    # zumbido elétrico grave (frequências inteiras por laço)
    hum_f = round(118.0 * seconds) / seconds
    pulse = 0.5 + 0.5 * np.sin(TAU * round(0.75 * seconds) / seconds * t)
    hum = (np.sin(TAU * hum_f * t) + 0.45 * np.sin(TAU * 2 * hum_f * t) + 0.25 * np.sin(TAU * 3 * hum_f * t))
    hum *= 0.35 + 0.65 * pulse ** 2
    # roncos/trovões distantes (envelopes circulares)
    thunder = np.zeros(n)
    rumble = periodic_noise(rng, n, 2.0, 120.0, 420.0)
    for at, strength in [(2.1, 1.0), (7.4, 0.75), (10.6, 0.55)]:
        thunder += strength * circular_bump(n, at, 0.35, 1.6)
    thunder = rumble * thunder
    # estalos de energia: pequenos arcos com cauda curta
    crackle = np.zeros(n)
    for _ in range(26):
        at = rng.uniform(0, seconds)
        i = int(at * SR)
        length = int(rng.uniform(0.01, 0.05) * SR)
        burst = rng.standard_normal(length) * np.exp(-np.linspace(0, 6, length))
        idx = (np.arange(length) + i) % n
        crackle[idx] += burst * rng.uniform(0.3, 1.0)
    crackle = circular_filter(crackle, 1800.0, 7000.0)
    out = wind * 0.6 + hum * 0.10 + thunder * 0.55 + crackle * 0.22
    out = circular_filter(out, 110.0, 7000.0)
    return loop_fix(level(out, "ambient loop"))


def _chord_swell(dur: float, freqs, attack: float, decay: float, rng, detune: float = 0.004) -> np.ndarray:
    n = dsp.samples(dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f in freqs:
        for d in (-detune, 0.0, detune):
            out += np.sin(TAU * f * (1 + d) * t + rng.uniform(0, TAU)) * (1.0 if d == 0 else 0.6)
            out += 0.35 * np.sin(TAU * 2 * f * (1 + d) * t)
    env = np.minimum(1.0, t / attack) * np.exp(-np.maximum(0.0, t - attack) / decay)
    return out * env


def storm_forming() -> np.ndarray:
    """Zona nova se formando: um "whoosh" que sobe, um acorde grave marcante e um
    brilho metálico no fim. Curto e fácil de reconhecer no meio da partida."""
    rng = np.random.default_rng(2208)
    dur = 2.4
    n = dsp.samples(dur)
    t = np.arange(n) / SR
    rise = dsp.sweep_filter(rng.standard_normal(n), 300, 4200, "lowpass")
    # 0.2.3: o alerta já começa audível (antes subia do silêncio por meio segundo e
    # o começo do aviso se perdia); 6 ms de entrada evitam estalo.
    rise *= (0.32 + 0.68 * np.clip(t / 0.75, 0, 1) ** 2) * np.clip(t / 0.006, 0, 1) * np.exp(-np.maximum(0, t - 0.75) / 0.18)
    impact_at = 0.74
    i0 = dsp.samples(impact_at)
    # acorde grave (lá menor com quinta) com ataque firme
    chord = _chord_swell(dur - impact_at, [110.0, 164.8, 220.0, 261.6], 0.015, 0.75, rng)
    boom = dsp.lowpass(rng.standard_normal(n - i0), 260, order=2) * np.exp(-np.arange(n - i0) / SR / 0.22)
    shimmer = _chord_swell(dur - impact_at, [1318.5, 1760.0, 2093.0], 0.05, 0.55, rng, 0.003)
    out = rise * 0.55
    out[i0:] += chord * 0.32 + boom * 0.9 + shimmer * 0.06
    out = dsp.reverb(out, room=0.7, decay=0.6, wet=0.26, seed=22)
    out = dsp.highpass(out, 70)
    out = level(out, "event")
    return tail_release(out, 0.35)


def storm_shrinking() -> np.ndarray:
    """A tempestade começa a fechar: pulso grave duplo ("vuum-vuum") que desce de
    tom, com vento rodopiando por cima. Diferente do alerta de formação."""
    rng = np.random.default_rng(2209)
    dur = 2.2
    n = dsp.samples(dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for at, f0 in [(0.0, 196.0), (0.48, 174.6)]:
        i = dsp.samples(at)
        m = n - i
        tt = np.arange(m) / SR
        freq = f0 * (1.0 - 0.22 * np.clip(tt / 0.9, 0, 1))
        phase = np.cumsum(TAU * freq) / SR
        tone = np.sin(phase) + 0.5 * np.sin(2 * phase) + 0.22 * np.sin(3 * phase + 0.4)
        env = np.minimum(1.0, tt / 0.02) * np.exp(-tt / 0.42)
        out[i:] += tone * env * 0.5
    wind = dsp.sweep_filter(rng.standard_normal(n), 2600, 500, "lowpass")
    wind *= np.clip(t / 0.3, 0, 1) * np.exp(-np.maximum(0, t - 0.6) / 0.6)
    out += wind * 0.35
    out = dsp.reverb(out, room=0.6, decay=0.55, wet=0.24, seed=23)
    out = dsp.highpass(out, 80)
    out = level(out, "event")
    return tail_release(out, 0.4)


def storm_tick() -> np.ndarray:
    """Tique de contagem regressiva (últimos segundos antes de fechar)."""
    rng = np.random.default_rng(2210)
    dur = 0.32
    n = dsp.samples(dur)
    t = np.arange(n) / SR
    tone = np.sin(TAU * 880.0 * t) + 0.4 * np.sin(TAU * 1320.0 * t) + 0.25 * np.sin(TAU * 1760.0 * t + 0.3)
    env = np.minimum(1.0, t / 0.003) * np.exp(-t / 0.075)
    click = dsp.bandpass(rng.standard_normal(n), 2000, 6000) * np.exp(-t / 0.006)
    out = tone * env * 0.6 + click * 0.2
    out = dsp.highpass(out, 200)
    out = level(out, "ui")
    return tail_release(out, 0.3)


def storm_hit() -> np.ndarray:
    """Dano da tempestade: choque elétrico curto e abafado."""
    rng = np.random.default_rng(2211)
    dur = 0.42
    n = dsp.samples(dur)
    t = np.arange(n) / SR
    buzz_f = 96.0
    buzz = np.sign(np.sin(TAU * buzz_f * t)) * 0.5 + np.sin(TAU * buzz_f * 2 * t) * 0.3
    buzz = dsp.bandpass(buzz, 150, 2400)
    zap = dsp.bandpass(rng.standard_normal(n), 1200, 6500) * (0.6 + 0.4 * np.sin(TAU * 31 * t))
    env = np.minimum(1.0, t / 0.004) * np.exp(-t / 0.11)
    thud = dsp.lowpass(rng.standard_normal(n), 300) * np.exp(-t / 0.05)
    out = (buzz * 0.55 + zap * 0.35) * env + thud * 0.5
    out = dsp.highpass(out, 80)
    out = level(out, "event")
    return tail_release(out, 0.35)


# ---------------------------------------------------------------- cura (enquanto usa)

def shield_use_loop(seconds: float = 2.8) -> np.ndarray:
    """Bebendo escudo: goles/borbulhas suaves e um brilho cristalino subindo e
    voltando (arpejo leve), com um zumbido azul de energia por baixo."""
    rng = np.random.default_rng(2212)
    n = dsp.samples(seconds)
    t = np.arange(n) / SR
    out = np.zeros(n)
    # zumbido de energia (frequências inteiras por laço)
    for f, g in [(220.0, 0.5), (330.0, 0.32), (440.0, 0.2)]:
        ff = round(f * seconds) / seconds
        out += g * np.sin(TAU * ff * t)
    out *= 0.35 + 0.15 * np.sin(TAU * round(1.0 * seconds) / seconds * t)
    # borbulhas: senoides curtas com altura que sobe (bolha subindo no líquido)
    for _ in range(34):
        at = rng.uniform(0, seconds)
        length = int(rng.uniform(0.025, 0.06) * SR)
        tt = np.arange(length) / SR
        f0 = rng.uniform(500, 1100)
        freq = f0 * (1 + 2.2 * tt / tt[-1])
        bubble = np.sin(np.cumsum(TAU * freq) / SR) * np.sin(np.pi * np.arange(length) / length) ** 2
        idx = (np.arange(length) + int(at * SR)) % n
        out[idx] += bubble * rng.uniform(0.15, 0.4)
    # brilho: arpejo cristalino que sobe a cada meia volta
    notes = [1046.5, 1318.5, 1568.0, 2093.0, 1568.0, 1318.5, 1568.0, 2637.0]
    step = seconds / len(notes)
    for k, f in enumerate(notes):
        i = int(k * step * SR)
        length = int(0.5 * SR)
        tt = np.arange(length) / SR
        ping = (np.sin(TAU * f * tt) + 0.3 * np.sin(TAU * f * 2.01 * tt)) * np.exp(-tt / 0.16) * np.minimum(1, tt / 0.004)
        idx = (np.arange(length) + i) % n
        out[idx] += ping * 0.16
    out = circular_filter(out, 150.0, 9000.0)
    return loop_fix(level(out, "consumable"))


def medkit_use_loop(seconds: float = 2.8) -> np.ndarray:
    """Usando kit médico (0.2.2b, sem nota musical): mexer no kit e na gaze
    (farfalhar de tecido com toques de mão), um rasgo de fita/velcro, a atadura
    sendo esticada e enrolada (atrito "zzt" curto) e estalinhos de embalagem.
    Tudo periódico: o laço não marca a emenda."""
    rng = np.random.default_rng(2223)
    n = dsp.samples(seconds)
    t = np.arange(n) / SR
    # farfalhar de tecido: ruído médio com "mãos" mexendo (vários toques suaves)
    cloth = periodic_noise(rng, n, 0.9, 350.0, 4200.0)
    handling = np.full(n, 0.05)
    for k in range(7):
        handling += rng.uniform(0.35, 0.8) * circular_bump(n, rng.uniform(0, seconds), 0.03, rng.uniform(0.08, 0.18))
    cloth *= handling
    # rasgo de fita/velcro: rajada de microestalos bem juntos (~0,25 s)
    rip = np.zeros(n)
    rip_at = 0.35 * seconds
    count = 240
    for at in rip_at + np.sort(rng.uniform(0, 0.26, count)):
        i = int(at * SR) % n
        length = int(0.0012 * SR)
        rip[(np.arange(length) + i) % n] += rng.standard_normal(length) * np.hanning(length) * rng.uniform(0.4, 1.0)
    rip = circular_filter(rip, 900.0, 6000.0) * circular_bump(n, rip_at + 0.12, 0.02, 0.2)
    # atadura sendo enrolada: dois puxões com atrito (ruído modulado rápido)
    wrap = np.zeros(n)
    for at in (0.68 * seconds, 0.86 * seconds):
        env = circular_bump(n, at, 0.06, 0.16)
        grit = periodic_noise(rng, n, 0.4, 900.0, 3800.0)
        am = 0.55 + 0.45 * np.sin(TAU * round(38 * seconds) / seconds * t + rng.uniform(0, TAU))
        wrap += grit * am * env
    # estalinhos de embalagem plástica
    crinkle = np.zeros(n)
    for k in range(9):
        i = int(rng.uniform(0, seconds) * SR)
        length = int(0.006 * SR)
        crinkle[(np.arange(length) + i) % n] += rng.standard_normal(length) * np.exp(-np.linspace(0, 6, length)) * rng.uniform(0.3, 1.0)
    crinkle = circular_filter(crinkle, 2500.0, 7500.0)
    out = cloth * 0.55 + rip * 0.9 + wrap * 0.35 + crinkle * 0.25
    out = circular_filter(out, 180.0, 7000.0)
    return loop_fix(level(out, "consumable"))


# ---------------------------------------------------------------- catálogo

# caminho: (gerador, categoria, laço)
SOUNDS = {
    "audio/omega_022/sand_step_1.wav": (lambda: sand_step(0), "footstep", False),
    "audio/omega_022/sand_step_2.wav": (lambda: sand_step(1), "footstep", False),
    "audio/omega_022/sand_step_3.wav": (lambda: sand_step(2), "footstep", False),
    "audio/omega_014/flight_ship_engine.wav": (lambda: ship_thrusters(8.0, 2201), "vehicle loop", True),
    "audio/world_012/ship_engine.wav": (lambda: ship_thrusters(8.0, 2202), "vehicle loop", True),
    "audio/world_012/ocean_waves.wav": (ocean, "ambient loop", True),
    "audio/match_012/storm_energy.wav": (storm_loop, "ambient loop", True),
    "audio/omega_014/storm_warning.wav": (storm_forming, "event", False),
    "audio/omega_022/storm_shrink.wav": (storm_shrinking, "event", False),
    "audio/omega_022/storm_tick.wav": (storm_tick, "ui", False),
    "audio/omega_015/storm_hit.wav": (storm_hit, "event", False),
    "audio/omega_022/shield_use_loop.wav": (shield_use_loop, "consumable", True),
    "audio/omega_022/medkit_use_loop.wav": (medkit_use_loop, "consumable", True),
}


def active_rms_db(x) -> float:
    frame = dsp.samples(0.02)
    frames = len(x) // frame
    blocks = np.asarray(x[:frames * frame]).reshape(frames, frame)
    energies = np.sqrt(np.mean(blocks ** 2, axis=1))
    active = energies[energies >= np.max(energies) * 0.1]
    return round(float(20 * np.log10(np.sqrt(np.mean(active ** 2)) + 1e-12)), 3)


def main(argv) -> None:
    root = os.getcwd()
    if not os.path.exists(os.path.join(root, "project.godot")):
        raise SystemExit("Rode na raiz do projeto Godot (onde fica project.godot).")
    only = argv[1] if len(argv) > 1 else ""
    manifest_path = os.path.join(root, "audio", "SFX_018.json")
    manifest = json.load(open(manifest_path, encoding="utf-8"))
    entries = {e["file"]: e for e in manifest["files"]}
    order = [e["file"] for e in manifest["files"]]
    for path, (build, category, loop) in SOUNDS.items():
        if only and only not in path:
            continue
        x = np.asarray(build(), dtype=float)
        target = os.path.join(root, path)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        dsp.write_wav(target, x)
        data = open(target, "rb").read()
        info = {"seconds": len(x) / SR, "rate": SR, "loop": loop, "category": category}
        info.update(dsp.stats(x))
        if loop:
            info["seam_delta"] = round(float(abs(x[0] - x[-1])), 6)
        info["active_rms_dbfs"] = active_rms_db(x)
        info["origin"] = "synth"
        info.update({"file": path, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()})
        entries[path] = info
        if path not in order:
            order.append(path)
        print(f"{path:48s} {info['seconds']:6.2f}s pico {info['peak_dbfs']:6.1f} ativo {info['active_rms_dbfs']:6.1f}")
    manifest["files"] = [entries[p] for p in order]
    json.dump(manifest, open(manifest_path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(len(manifest["files"]), "sons no manifesto")


if __name__ == "__main__":
    main(sys.argv)
