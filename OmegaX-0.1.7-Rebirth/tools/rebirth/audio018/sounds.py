"""Omega X 0.1.8 — desenho de cada efeito sonoro.

Cada função recebe (r: Rand, d: duração em segundos) e devolve o sinal cru; o
construtor aplica volume por categoria, limitador e loop sem emenda.
Estilo: cartoon competitivo legível (ataques claros, graves curtos, caudas de
céu aberto), pensado para alto-falante de celular e fone.
"""
from __future__ import annotations

import math

import numpy as np

from dsp import (SR, Rand, bandpass, brown, env_adsr, env_exp, env_points, fade, fit, fm, glide, grains,
                 highpass, lowpass, material_modes, modal, osc, peak, pink, place, resonator, reverb,
                 samples, saturate, slap, sweep_filter, t_axis, white)


# ============================================================ blocos reutilizáveis

def click(r: Rand, d: float, freq: float = 3200, decay: float = 0.004, material: str = "metal"):
    """Clique mecânico curto (gatilho, trava, botão)."""
    x = modal(r, d, material_modes(material, freq, 4), strike=0.0006, jitter=0.03)
    return x * env_exp(d, decay * 4, 0.0003)


def thump(r: Rand, d: float, start: float = 140, end: float = 45, decay: float = 0.06, drive: float = 1.5):
    """Grave curto com queda de altura (soco no peito do disparo/impacto)."""
    body = osc(glide(start, end, d, 0.5), d) * env_exp(d, decay, 0.001)
    return saturate(body, drive)


def noise_burst(r: Rand, d: float, lo: float, hi: float, decay: float, attack: float = 0.0008):
    return bandpass(white(r, d), lo, hi, 2) * env_exp(d, decay, attack)


def whoosh(r: Rand, d: float, lo: float = 300, hi: float = 2600, peak_at: float = 0.45, width: float = 1.0):
    """Deslocamento de ar (balanço de faca, troca de câmera, arremesso)."""
    n = pink(r, d)
    env = env_points(d, [(0, 0), (d * peak_at, 1), (d, 0)]) ** (1.4 / width)
    swept = sweep_filter(n, lo, hi, "lowpass") * 0.6 + sweep_filter(n, hi * 0.4, lo * 1.5, "highpass") * 0.4
    return swept * env


def friction(r: Rand, d: float, lo: float, hi: float, roughness: float = 0.5):
    """Atrito contínuo (deslizar, tecido, tampa)."""
    base = bandpass(pink(r, d), lo, hi, 2)
    grit = grains(r, d, 900 * roughness, (0.001, 0.004), (lo, hi))
    return base + grit * 0.6


def chime(r: Rand, d: float, notes, step: float, decay: float = 0.35, bright: float = 2.0, detune: float = 0.004):
    """Sino/plucked limpo para interface (FM suave, sem cara de bipe)."""
    out = np.zeros(samples(d))
    for i, f in enumerate(notes):
        at = i * step
        length = max(0.05, d - at)
        tone = fm(f, 2.0, bright * env_exp(length, decay * 0.4), length) * 0.7
        tone += osc(f * (1 + detune), length, "sine") * 0.35
        tone += osc(f * 2.0, length, "sine") * 0.12
        tone *= env_exp(length, decay, 0.003)
        place(out, tone, at, 1.0 / (1 + i * 0.12))
    return out


def sparkle(r: Rand, d: float, count: int = 14, lo: float = 2400, hi: float = 6800):
    out = np.zeros(samples(d))
    for _ in range(count):
        at = r.uniform(0, d * 0.7)
        f = r.uniform(lo, hi)
        length = r.uniform(0.05, 0.16)
        tone = osc(f, length) * env_exp(length, length * 0.35, 0.002)
        place(out, tone, at, r.uniform(0.25, 0.6))
    return out


def energy_hum(r: Rand, d: float, base: float, wobble: float = 0.4, bright: float = 1.0):
    """Zumbido energético (escudo, baú, tempestade)."""
    t = t_axis(d)
    lfo = 1 + 0.004 * np.sin(2 * math.pi * wobble * t)
    x = osc(base * lfo, d, "saw") * 0.35 + osc(base * 1.5 * lfo, d, "saw") * 0.18 + osc(base * 0.5, d) * 0.4
    x = lowpass(x, 900 * bright + 400 * np.mean(lfo))
    shimmer = bandpass(pink(r, d), 2500, 7000) * (0.5 + 0.5 * np.sin(2 * math.pi * wobble * 3 * t)) * 0.12 * bright
    return x + shimmer


def outdoor(x, size: float = 1.0, wet: float = 0.16, seed: int = 3):
    """Céu aberto: reflexo curto do terreno + cauda leve."""
    x = slap(x, 0.055 * size, 0.18, 2200)
    x = slap(x, 0.13 * size, 0.08, 1500)
    return reverb(x, room=0.25, decay=0.35 * size, wet=wet, seed=seed, brightness=4200)


def room(x, wet: float = 0.14, seed: int = 5):
    return reverb(x, room=0.8, decay=0.22, wet=wet, seed=seed, predelay=0.004, brightness=5200)


# ============================================================ armas

WEAPON = {
    #           crack band       body (start,end,decay)  tail   mech  tone
    "smg":     ((2500, 9000), (190, 70, 0.035), 0.16, 4200, 1.0),
    "rifle":   ((1800, 8000), (160, 55, 0.055), 0.30, 3600, 0.95),
    "shotgun": ((900, 6000), (120, 38, 0.11), 0.50, 2400, 0.8),
    "sniper":  ((1600, 11000), (140, 40, 0.10), 0.80, 3000, 0.7),
    "heavy":   ((700, 5000), (95, 30, 0.14), 0.55, 1900, 0.65),
}


def gunshot(kind: str):
    crack_band, body, tail, mech_f, tone = WEAPON[kind]

    def build(r: Rand, d: float):
        x = np.zeros(samples(d))
        # 1) estalo supersônico/pólvora: ruído brilhante muito curto
        place(x, noise_burst(r, 0.05, *crack_band, decay=0.006 if kind != "sniper" else 0.009), 0, 1.0)
        # 2) corpo: grave com queda de altura, saturado
        place(x, thump(r, min(d, 0.35), *body, drive=2.2), 0.0, 1.1)
        # 3) explosão média (boca do cano)
        place(x, noise_burst(r, 0.18, 250, 2200, decay=0.03 if kind in ("smg", "rifle") else 0.05), 0.001, 0.8)
        # 4) mecânica da arma (ferrolho/martelo)
        place(x, click(r, 0.06, mech_f, 0.006), 0.004, 0.35)
        if kind == "shotgun":
            # chumbos: vários micro-estalos defasados
            for _ in range(9):
                place(x, noise_burst(r, 0.03, 1500, 7000, decay=0.004), r.uniform(0.002, 0.018), 0.22)
        if kind == "sniper":
            # cauda longa e "chicote" no ar
            place(x, whoosh(r, 0.5, 600, 5000, 0.08) * 0.35, 0.02)
        # 5) cauda de céu aberto: ruído grave decaindo
        tail_noise = lowpass(pink(r, d), 900 * tone) * env_exp(d, min(tail * 0.45, d * 0.16), 0.01)
        place(x, tail_noise, 0.012, 0.38)
        x = saturate(x, 1.4)
        x = outdoor(x, min(0.8 + tail, d * 2.2), wet=0.1 + tail * 0.1, seed=len(kind))
        return peak(x, 2800, 0.9, 2.5)
    return build


def knife_swing(r: Rand, d: float):
    """Faca: deslocamento rápido e leve brilho metálico, sem 'tiro'."""
    x = whoosh(r, d, 700, 5200, 0.35, 1.2)
    ring = modal(r, d, material_modes("metal", 4100, 3), strike=0.0004) * env_exp(d, 0.05, 0.03)
    place(x, ring * 0.12, 0.04)
    return highpass(x, 220)


def dry_fire(kind: str):
    freq = {"smg": 3400, "rifle": 2900, "shotgun": 2200, "sniper": 2600, "heavy": 1900, "melee": 3800}[kind]

    def build(r: Rand, d: float):
        x = np.zeros(samples(d))
        place(x, click(r, 0.05, freq, 0.004), 0.0, 0.9)
        place(x, click(r, 0.05, freq * 0.62, 0.006, "plastic"), 0.018, 0.5)
        return room(x, 0.08)
    return build


def reload(kind: str):
    """Recarga em três tempos alinhados à animação: soltar, inserir, engatilhar."""
    heavy = kind in ("heavy", "shotgun", "sniper")

    def build(r: Rand, d: float):
        x = np.zeros(samples(d))
        base = {"smg": 2700, "rifle": 2300, "shotgun": 1700, "sniper": 2000, "heavy": 1500, "melee": 3000}[kind]
        if kind == "melee":
            # "recarga" da faca: girar e reencaixar no punho
            place(x, whoosh(r, 0.35, 900, 4200, 0.5), 0.05, 0.7)
            place(x, click(r, 0.06, 3600, 0.005), d * 0.62, 0.5)
            place(x, friction(r, 0.18, 1200, 5000) * env_exp(0.18, 0.06), d * 0.66, 0.25)
            return room(x)
        if kind == "shotgun":
            # cartuchos um a um + bombeada final
            shells = 3
            for i in range(shells):
                at = 0.12 + i * (d * 0.55 / shells)
                place(x, click(r, 0.07, 1300, 0.01, "plastic"), at, 0.55)
                place(x, click(r, 0.06, 2600, 0.006), at + 0.03, 0.35)
            place(x, friction(r, 0.12, 600, 3500) * env_exp(0.12, 0.05), d * 0.78, 0.5)
            place(x, click(r, 0.08, base, 0.008), d * 0.86, 0.9)
            place(x, thump(r, 0.08, 220, 120, 0.02), d * 0.86, 0.25)
            return room(x)
        # soltar o pente
        place(x, click(r, 0.06, base, 0.006), d * 0.10, 0.6)
        place(x, friction(r, 0.14, 700, 4200) * env_exp(0.14, 0.05), d * 0.12, 0.4)
        # pente batendo na mão / pente novo encostando
        place(x, click(r, 0.06, base * 0.55, 0.012, "plastic"), d * 0.42, 0.45)
        # inserir: deslizar + encaixe firme
        place(x, friction(r, 0.10, 900, 5000) * env_exp(0.10, 0.04), d * 0.50, 0.35)
        place(x, click(r, 0.07, base * 0.8, 0.009), d * 0.58, 0.95)
        place(x, thump(r, 0.07, 260 if not heavy else 180, 140, 0.018), d * 0.58, 0.3)
        # engatilhar (puxa e solta)
        place(x, click(r, 0.05, base * 1.2, 0.005), d * 0.76, 0.55)
        place(x, friction(r, 0.08, 1200, 6000) * env_exp(0.08, 0.03), d * 0.77, 0.3)
        place(x, click(r, 0.06, base * 0.95, 0.007), d * 0.86, 0.85)
        return room(x)
    return build


def equip(kind: str):
    def build(r: Rand, d: float):
        x = np.zeros(samples(d))
        place(x, friction(r, d, 400, 3200, 0.4) * env_exp(d, 0.08, 0.02), 0.0, 0.5)  # tecido/coldre
        if kind == "melee":
            place(x, whoosh(r, 0.2, 1200, 6000, 0.4), 0.02, 0.5)
            place(x, modal(r, 0.2, material_modes("metal", 3900, 4), 0.0004) * env_exp(0.2, 0.08), 0.06, 0.25)
        else:
            f = {"smg": 2600, "rifle": 2200, "shotgun": 1600, "sniper": 1900, "heavy": 1400}[kind]
            place(x, click(r, 0.07, f, 0.008), d * 0.28, 0.7)
            place(x, thump(r, 0.08, 230, 120, 0.02), d * 0.28, 0.18 if kind != "heavy" else 0.35)
            place(x, click(r, 0.05, f * 1.3, 0.005), d * 0.55, 0.45)
        return room(x, 0.1)
    return build


def bullet_whiz(r: Rand, d: float):
    t = t_axis(d)
    center = 0.45
    doppler = 1800 * (1.35 - 0.7 / (1 + np.exp(-(t / d - center) * 14)))
    tone = osc(doppler, d) * 0.15
    air = bandpass(white(r, d), 900, 6000)
    env = np.exp(-((t / d - center) ** 2) / 0.02)
    return (air * 0.85 + tone) * env


# ============================================================ passos e movimento

def footstep(material: str, variant: int = 0):
    def build(r: Rand, d: float):
        x = np.zeros(samples(d))
        heel = 0.0
        if material == "grass":
            place(x, thump(r, 0.08, 110, 60, 0.018, 1.1), heel, 0.35)
            amp = env_exp(d, 0.07, 0.008)
            place(x, grains(r, d, 1400, (0.002, 0.009), (1800, 7500), amp) * 0.9, heel, 1.0)
            place(x, bandpass(pink(r, d), 2500, 8000) * env_exp(d, 0.05, 0.01), heel, 0.35)
        elif material == "dirt":
            place(x, thump(r, 0.09, 120, 55, 0.02, 1.3), heel, 0.5)
            amp = env_exp(d, 0.05, 0.004)
            place(x, grains(r, d, 1100, (0.002, 0.007), (900, 5000), amp) * 1.1, heel, 1.0)
        elif material in ("stone", "rock"):
            place(x, click(r, 0.05, 1900 + 180 * variant, 0.004, "stone"), heel, 0.65)
            place(x, thump(r, 0.06, 150, 80, 0.012, 1.2), heel, 0.4)
            amp = env_exp(d, 0.03, 0.002)
            place(x, grains(r, d, 600, (0.001, 0.004), (2500, 8000), amp) * 0.6, heel + 0.005, 1.0)
        elif material == "metal":
            ring = modal(r, d, material_modes("metal", 520 + 70 * variant, 5), strike=0.0008, jitter=0.02)
            place(x, ring * env_exp(d, 0.09, 0.001), heel, 0.45)
            place(x, thump(r, 0.08, 130, 70, 0.02, 1.3), heel, 0.5)
            place(x, click(r, 0.04, 3100, 0.003), heel, 0.25)
        elif material == "wood":
            hollow = modal(r, d, material_modes("wood", 210 + 25 * variant, 5), strike=0.0012, jitter=0.03)
            place(x, hollow * env_exp(d, 0.05, 0.001), heel, 0.7)
            place(x, resonator(white(r, d) * env_exp(d, 0.004), 140 + 12 * variant, 0.05) * 2.5, heel, 0.5)
            place(x, click(r, 0.04, 1500, 0.004, "wood"), heel, 0.3)
        elif material == "water":
            splash = bandpass(white(r, d), 600, 5500) * env_points(d, [(0, 0), (0.008, 1), (0.06, 0.45), (d, 0)])
            place(x, splash, heel, 0.8)
            for _ in range(5):
                at = r.uniform(0.02, d * 0.6)
                length = r.uniform(0.02, 0.05)
                f0 = r.uniform(500, 1100)
                bubble = osc(glide(f0, f0 * 1.9, length), length) * env_exp(length, length * 0.35, 0.002)
                place(x, bubble, at, r.uniform(0.15, 0.35))
            place(x, thump(r, 0.08, 100, 55, 0.02, 1.0), heel, 0.25)
        return room(x, 0.05, seed=11 + variant)
    return build


def slide(material: str):
    band = {"grass": (1500, 7000), "dirt": (700, 4500), "stone": (1500, 8000), "metal": (900, 6000),
            "wood": (300, 2500), "water": (500, 5000)}[material]

    def build(r: Rand, d: float):
        env = env_points(d, [(0, 0), (0.03, 1), (d * 0.6, 0.7), (d, 0)])
        x = friction(r, d, *band, roughness=0.8 if material in ("dirt", "stone") else 0.4) * env
        if material == "metal":
            x += modal(r, d, material_modes("metal", 880, 4), 0.003) * env * 0.08
        if material == "wood":
            x += resonator(white(r, d) * env, 180, 0.03) * 0.6
        if material == "water":
            x = bandpass(white(r, d), 400, 6000) * env * 0.8 + grains(r, d, 700, (0.005, 0.02), (400, 1800)) * env
        return room(x, 0.05)
    return build


def cloth(r: Rand, d: float):
    env = env_points(d, [(0, 0), (d * 0.25, 1), (d, 0)])
    return friction(r, d, 600, 5000, 0.5) * env


def jump(r: Rand, d: float):
    x = np.zeros(samples(d))
    place(x, cloth(r, 0.18), 0.0, 0.6)
    place(x, thump(r, 0.1, 150, 75, 0.02, 1.2), 0.0, 0.45)
    place(x, whoosh(r, 0.22, 400, 2200, 0.3) * 0.6, 0.02)
    return x


def land(r: Rand, d: float):
    x = np.zeros(samples(d))
    place(x, thump(r, 0.2, 120, 42, 0.05, 1.8), 0.0, 0.9)
    amp = env_exp(d, 0.06, 0.003)
    place(x, grains(r, d, 900, (0.002, 0.008), (900, 5000), amp), 0.0, 0.7)
    place(x, cloth(r, 0.15), 0.01, 0.35)
    return room(x, 0.06)


# ============================================================ impactos de projétil

def impact(material: str):
    def build(r: Rand, d: float):
        x = np.zeros(samples(d))
        if material == "dirt":
            place(x, thump(r, 0.1, 160, 70, 0.02, 1.4), 0, 0.6)
            place(x, grains(r, d, 1500, (0.002, 0.008), (800, 5000), env_exp(d, 0.06, 0.002)), 0, 0.9)
        elif material == "stone":
            place(x, click(r, 0.06, 2400, 0.005, "stone"), 0, 0.8)
            place(x, grains(r, d, 900, (0.001, 0.004), (2500, 9000), env_exp(d, 0.05, 0.001)), 0, 0.6)
            ric = osc(glide(3800, 2100, 0.18), 0.18) * env_exp(0.18, 0.06, 0.01) * 0.25
            place(x, bandpass(ric + white(r, 0.18) * 0.05, 1500, 6000), 0.02, 1.0)
        elif material == "metal":
            ring = modal(r, d, material_modes("metal", 1250, 6), 0.0005, 0.02) * env_exp(d, 0.16, 0.0005)
            place(x, ring, 0, 0.7)
            place(x, click(r, 0.04, 4200, 0.003), 0, 0.5)
        elif material == "wood":
            place(x, modal(r, d, material_modes("wood", 380, 5), 0.001) * env_exp(d, 0.05), 0, 0.8)
            place(x, grains(r, d, 500, (0.002, 0.01), (600, 3500), env_exp(d, 0.04, 0.002)), 0.005, 0.5)
        elif material == "water":
            place(x, bandpass(white(r, d), 500, 4000) * env_exp(d, 0.04, 0.002), 0, 0.7)
            bubble = osc(glide(650, 1500, 0.08), 0.08) * env_exp(0.08, 0.03, 0.002)
            place(x, bubble, 0.012, 0.45)
        elif material == "cloth":
            place(x, thump(r, 0.08, 200, 90, 0.015), 0, 0.6)
            place(x, noise_burst(r, 0.08, 500, 3000, 0.02), 0, 0.5)
        return outdoor(x, 0.4, 0.08)
    return build


# ============================================================ combate e retorno

def hit_marker(kind: str):
    def build(r: Rand, d: float):
        if kind == "normal":
            x = chime(r, d, [1760], 0.0, 0.03, 1.2)
            place(x, click(r, 0.03, 5200, 0.002), 0, 0.2)
            return x
        if kind == "shield":
            x = chime(r, d, [2093, 3136], 0.012, 0.05, 2.5)
            place(x, modal(r, d, material_modes("glass", 2600, 4), 0.0004) * env_exp(d, 0.06), 0, 0.25)
            return x
        # elimination: grave confirmatório + dois tons ascendentes
        x = chime(r, d, [880, 1318.5], 0.07, 0.13, 1.8)
        place(x, thump(r, 0.2, 180, 70, 0.05, 1.3), 0, 0.45)
        return x
    return build


def elimination_confirm(headshot: bool):
    def build(r: Rand, d: float):
        notes = [987.8, 1318.5, 1975.5] if headshot else [783.99, 1174.66]
        x = chime(r, d, notes, 0.06, 0.18, 2.2)
        place(x, thump(r, 0.25, 160, 55, 0.07, 1.6), 0, 0.5)
        place(x, sparkle(r, d, 6 if headshot else 3, 3000, 7000), 0.05, 0.25)
        return reverb(x, 0.3, 0.3, 0.12)
    return build


# ============================================================ interface

def ui(kind: str):
    def build(r: Rand, d: float):
        if kind == "hover":
            return chime(r, d, [2637], 0, 0.02, 0.6) * 0.6
        if kind == "select":
            return chime(r, d, [1318.5, 1975.5], 0.035, 0.05, 1.0)
        if kind == "confirm":
            return chime(r, d, [1046.5, 1318.5, 1568], 0.045, 0.09, 1.3)
        if kind == "back":
            return chime(r, d, [1318.5, 987.8], 0.04, 0.05, 0.9)
        if kind == "error":
            x = (osc(196, d, "square") * 0.3 + osc(207.7, d, "square") * 0.3)
            x = lowpass(x, 1400) * env_points(d, [(0, 0), (0.005, 1), (0.09, 0.8), (0.1, 0.1), (0.13, 0.8), (d, 0)])
            return x
        if kind == "xp":
            x = chime(r, d, [1568, 2093], 0.03, 0.06, 1.5)
            place(x, sparkle(r, d, 4, 3500, 7500), 0.0, 0.25)
            return x
        if kind == "level_up":
            x = chime(r, d, [523.25, 659.25, 783.99, 1046.5, 1318.5], 0.075, 0.35, 1.8)
            place(x, sparkle(r, d, 18), 0.25, 0.3)
            return reverb(x, 0.4, 0.5, 0.2)
        if kind == "inventory_open":
            x = cloth(r, d) * 0.7
            place(x, chime(r, 0.12, [1568], 0, 0.04, 0.8), d * 0.4, 0.35)
            return x
        if kind == "inventory_close":
            x = cloth(r, d) * 0.6
            place(x, chime(r, 0.1, [1174.7], 0, 0.035, 0.8), d * 0.3, 0.3)
            return x
        if kind == "marker":
            x = chime(r, d, [1760, 2637], 0.05, 0.07, 1.4)
            return reverb(x, 0.2, 0.25, 0.15)
        if kind == "spectator":
            x = whoosh(r, d, 600, 4500, 0.4) * 0.7
            place(x, chime(r, 0.08, [1975.5], 0, 0.03, 1.0), d * 0.45, 0.35)
            return x
        if kind == "emote_start":
            x = chime(r, d, [880, 1108.7, 1318.5], 0.04, 0.07, 1.2)
            place(x, whoosh(r, d, 800, 3500, 0.3) * 0.4, 0)
            return x
        if kind == "emote_stop":
            return chime(r, d, [1318.5, 880], 0.04, 0.05, 1.0)
        raise ValueError(kind)
    return build


def match_start(r: Rand, d: float):
    x = np.zeros(samples(d))
    riser = sweep_filter(pink(r, d * 0.55), 300, 6000) * env_points(d * 0.55, [(0, 0.3), (0.02, 0.45), (d * 0.55, 1)])
    place(x, riser, 0.0, 0.5)
    # ataque imediato: o jogador ouve o início no mesmo instante em que a partida começa
    place(x, chime(r, 0.3, [523.25, 1046.5], 0.0, 0.08, 1.2), 0.0, 0.55)
    place(x, chime(r, d * 0.5, [392, 523.25, 659.25, 783.99], 0.0, 0.4, 1.6), d * 0.5, 0.9)
    place(x, thump(r, 0.3, 140, 50, 0.09, 1.5), d * 0.5, 0.5)
    return reverb(x, 0.4, 0.45, 0.2)


def victory(r: Rand, d: float):
    x = np.zeros(samples(d))
    fanfare = [(523.25, 0.0), (659.25, 0.12), (783.99, 0.24), (1046.5, 0.40)]
    for f, at in fanfare:
        length = d - at
        tone = (osc(f, length, "saw") * 0.25 + osc(f * 2, length, "sine") * 0.15 + fm(f, 1.0, 1.2, length) * 0.4)
        tone = lowpass(tone, 3800) * env_adsr(length, 0.01, 0.15, 0.55, 0.45)
        place(x, tone, at, 0.55)
    chord = sum(osc(f, d - 0.4) for f in (523.25, 659.25, 783.99)) * env_adsr(d - 0.4, 0.05, 0.2, 0.4, 0.5)
    place(x, lowpass(chord, 2000) * 0.25, 0.4)
    place(x, sparkle(r, d, 26), 0.38, 0.35)
    place(x, thump(r, 0.35, 120, 45, 0.12, 1.4), 0.40, 0.5)
    return reverb(x, 0.5, 0.6, 0.22)


def defeat(r: Rand, d: float):
    x = np.zeros(samples(d))
    for f, at in [(392.0, 0.0), (349.23, 0.18), (311.13, 0.36), (233.08, 0.58)]:
        length = d - at
        tone = (osc(f, length, "tri") * 0.5 + osc(f * 1.003, length, "saw") * 0.12)
        tone = lowpass(tone, 1600) * env_adsr(length, 0.02, 0.2, 0.45, 0.4)
        place(x, tone, at, 0.55)
    place(x, thump(r, 0.4, 90, 35, 0.15, 1.3), 0.58, 0.45)
    return reverb(x, 0.5, 0.6, 0.22)


def storm_warning(r: Rand, d: float):
    t = t_axis(d)
    pulse = (np.sin(2 * math.pi * 3.0 * t) > -0.2).astype(float)
    pulse = lowpass(pulse, 40)
    tone = osc(glide(220, 330, d), d, "saw") * 0.35 + osc(glide(110, 165, d), d) * 0.5
    x = lowpass(tone, 1200) * pulse
    x += bandpass(pink(r, d), 1500, 5000) * 0.12 * pulse
    return reverb(x * env_adsr(d, 0.02, 0.1, 0.9, 0.2), 0.4, 0.5, 0.18)


def storm_hit(r: Rand, d: float):
    x = np.zeros(samples(d))
    zap = osc(glide(1800, 220, d, 0.6), d, "saw") * env_exp(d, 0.08, 0.002)
    place(x, lowpass(zap, 5000) * 0.6, 0)
    place(x, noise_burst(r, d, 1500, 9000, 0.03), 0, 0.5)
    place(x, thump(r, 0.15, 150, 60, 0.04, 1.4), 0, 0.35)
    return x


def storm_energy(r: Rand, d: float):
    x = energy_hum(r, d, 55, wobble=0.34, bright=0.8)
    t = t_axis(d)
    crackle = grains(r, d, 60, (0.002, 0.008), (2000, 8000)) * (0.5 + 0.5 * np.sin(2 * math.pi * 0.68 * t))
    return x + crackle * 0.4 + lowpass(brown(r, d), 200) * 0.3


# ============================================================ itens e consumíveis

def drink(r: Rand, d: float):
    x = np.zeros(samples(d))
    place(x, click(r, 0.05, 1800, 0.006, "plastic"), 0.0, 0.5)  # tampa
    for i in range(4):
        at = 0.1 + i * (d - 0.2) / 4
        length = 0.11
        gulp = resonator(white(r, length) * env_exp(length, 0.02, 0.006), 240 + 25 * i, 0.03) * 3
        place(x, gulp, at, 0.7)
        place(x, osc(glide(420, 760, 0.05), 0.05) * env_exp(0.05, 0.015), at + 0.02, 0.18)
    return room(x)


def medkit(r: Rand, d: float):
    x = np.zeros(samples(d))
    # zíper/velcro abrindo
    place(x, grains(r, 0.22, 2600, (0.0008, 0.002), (2000, 9000)) * env_points(0.22, [(0, 0.2), (0.11, 1), (0.22, 0)]), 0.0, 0.8)
    # bandagem desenrolando
    place(x, friction(r, d - 0.2, 700, 4000, 0.3) * env_exp(d - 0.2, 0.12, 0.02), 0.2, 0.5)
    return room(x)


def shield_start(r: Rand, d: float):
    x = energy_hum(r, d, 196, 2.2, 1.3) * env_adsr(d, 0.06, 0.1, 0.8, 0.2) * 0.6
    place(x, chime(r, d, [784, 1046.5], 0.12, 0.2, 2.0) * 0.5, 0.02)
    return reverb(x, 0.3, 0.3, 0.15)


def shield_complete(r: Rand, d: float):
    x = chime(r, d, [1046.5, 1318.5, 1568, 2093], 0.05, 0.25, 2.3)
    place(x, sparkle(r, d, 12, 3000, 8000), 0.1, 0.3)
    return reverb(x, 0.3, 0.35, 0.18)


def heal_start(r: Rand, d: float):
    x = chime(r, d, [523.25, 659.25], 0.08, 0.22, 0.9) * 0.8
    place(x, cloth(r, d) * 0.4, 0)
    return x


def heal_complete(r: Rand, d: float):
    x = chime(r, d, [659.25, 783.99, 1046.5], 0.07, 0.25, 1.1)
    return reverb(x, 0.3, 0.35, 0.15)


def shield_break(r: Rand, d: float):
    x = np.zeros(samples(d))
    glass = modal(r, d, material_modes("glass", 2300, 6), 0.0005, 0.05) * env_exp(d, 0.12, 0.0005)
    place(x, glass, 0, 0.6)
    for _ in range(16):
        place(x, click(r, 0.05, r.uniform(3000, 7500), 0.004, "glass"), r.uniform(0.005, d * 0.6), r.uniform(0.1, 0.3))
    place(x, osc(glide(900, 180, d * 0.6), d * 0.6, "saw") * env_exp(d * 0.6, 0.08) * 0.25, 0)
    place(x, thump(r, 0.15, 190, 70, 0.04), 0, 0.4)
    return reverb(x, 0.3, 0.3, 0.12)


def shield_recover(r: Rand, d: float):
    x = energy_hum(r, d, 262, 3.0, 1.4) * env_points(d, [(0, 0), (d * 0.7, 1), (d, 0)]) * 0.5
    place(x, chime(r, d * 0.5, [1568, 2093], 0.05, 0.12, 2.0), d * 0.5, 0.6)
    return x


def consumable_start(r: Rand, d: float):
    x = cloth(r, d) * 0.6
    place(x, click(r, 0.05, 1600, 0.006, "plastic"), d * 0.3, 0.5)
    return x


def consumable_complete(r: Rand, d: float):
    return chime(r, d, [783.99, 1174.66], 0.06, 0.15, 1.3)


def environment_heal(r: Rand, d: float):
    x = chime(r, d, [523.25, 783.99, 1046.5], 0.12, 0.3, 0.8) * 0.7
    place(x, sparkle(r, d, 10, 2000, 5000), 0.1, 0.3)
    return reverb(x, 0.3, 0.4, 0.2)


def pickup(r: Rand, d: float):
    x = chime(r, d, [1046.5, 1568], 0.03, 0.06, 1.3) * 0.8
    place(x, click(r, 0.04, 2400, 0.004, "plastic"), 0, 0.5)
    return x


def item_drop(r: Rand, d: float):
    x = np.zeros(samples(d))
    place(x, thump(r, 0.12, 170, 80, 0.03, 1.3), 0, 0.7)
    place(x, click(r, 0.05, 1400, 0.008, "plastic"), 0.0, 0.5)
    place(x, click(r, 0.05, 1600, 0.006, "plastic"), 0.07, 0.25)
    return room(x, 0.06)


def chest_open(r: Rand, d: float):
    x = np.zeros(samples(d))
    place(x, click(r, 0.06, 2200, 0.006), 0.0, 0.6)  # trava
    creak = creak_tone(r, 0.35, 260, 0.6)
    place(x, creak, 0.04, 0.45)
    place(x, modal(r, 0.4, material_modes("wood", 160, 4), 0.002) * env_exp(0.4, 0.08), 0.32, 0.6)
    place(x, chime(r, d - 0.3, [783.99, 987.77, 1174.66, 1567.98], 0.04, 0.25, 1.8) * 0.6, 0.3)
    place(x, sparkle(r, d - 0.3, 16), 0.32, 0.35)
    return reverb(x, 0.3, 0.35, 0.14)


def chest_hum(r: Rand, d: float):
    t = t_axis(d)
    x = energy_hum(r, d, 110, 0.68, 0.9) * 0.4
    for f in (880, 1108.7, 1318.5):
        x += osc(f * (1 + 0.003 * np.sin(2 * math.pi * 0.34 * t)), d) * 0.05 * (0.6 + 0.4 * np.sin(2 * math.pi * 0.34 * t + f))
    sparkle_layer = sparkle(r, d, 10, 3000, 7000)
    return x + sparkle_layer * 0.2


def grenade_throw(r: Rand, d: float):
    x = np.zeros(samples(d))
    place(x, click(r, 0.05, 3000, 0.004), 0, 0.6)  # pino
    place(x, whoosh(r, d - 0.03, 400, 3000, 0.4), 0.03, 0.8)
    return x


def grenade_explode(r: Rand, d: float):
    x = np.zeros(samples(d))
    place(x, noise_burst(r, 0.1, 1500, 9000, 0.01), 0, 0.8)
    place(x, saturate(thump(r, 0.8, 90, 28, 0.22), 2.5), 0, 1.0)
    rumble = lowpass(brown(r, d), 300) * env_exp(d, 0.35, 0.01)
    place(x, rumble, 0, 0.9)
    debris = grains(r, d, 700, (0.002, 0.012), (700, 5000), env_exp(d, 0.3, 0.05), 1.5)
    place(x, debris, 0.08, 0.5)
    return outdoor(x, 1.6, 0.22)


# ============================================================ voo / transporte

def flight_deploy(r: Rand, d: float):
    x = np.zeros(samples(d))
    flap = bandpass(white(r, d), 200, 3500) * env_points(d, [(0, 0), (0.03, 1), (0.08, 0.3), (0.14, 0.9), (0.22, 0.2), (d, 0)])
    place(x, flap, 0, 0.8)
    place(x, thump(r, 0.15, 120, 60, 0.04), 0.12, 0.5)
    place(x, click(r, 0.05, 2400, 0.005), 0.02, 0.3)
    return x


def flight_retract(r: Rand, d: float):
    x = friction(r, d, 300, 3000, 0.5) * env_points(d, [(0, 0), (0.05, 1), (d, 0)])
    place(x, click(r, 0.05, 2600, 0.005), d * 0.7, 0.5)
    return x


def ship_engine(r: Rand, d: float):
    t = t_axis(d)
    rot = 1 + 0.01 * np.sin(2 * math.pi * 0.34 * t)
    turbine = osc(92 * rot, d, "saw") * 0.3 + osc(184 * rot, d) * 0.2 + osc(46, d) * 0.4
    turbine = lowpass(turbine, 700)
    whine = osc(1380 * rot, d) * 0.03
    air = lowpass(brown(r, d), 500) * 0.45 + bandpass(pink(r, d), 800, 3000) * 0.08
    return turbine + whine + air


def wind(level: str):
    def build(r: Rand, d: float):
        t = t_axis(d)
        base = brown(r, d) if level != "air" else pink(r, d)
        gust = 0.65 + 0.35 * np.sin(2 * math.pi * (0.34 if level != "fall" else 1.02) * t + 0.7)
        if level == "fall":
            x = lowpass(base, 900) * 1.2 + bandpass(white(r, d), 900, 4500) * 0.3
        elif level == "glide":
            x = lowpass(base, 650) + bandpass(pink(r, d), 600, 2500) * 0.18
        else:
            x = bandpass(base, 150, 1400) + bandpass(pink(r, d), 2000, 6000) * 0.05
        return x * gust
    return build


# ============================================================ mundo

def ocean(r: Rand, d: float):
    t = t_axis(d)
    swell = 0.5 + 0.5 * np.sin(2 * math.pi * (1 / d) * 2 * t - 1.2) ** 2
    wash = lowpass(brown(r, d), 700) * 0.7 + bandpass(pink(r, d), 900, 5000) * 0.25 * swell
    fizz = grains(r, d, 900, (0.002, 0.01), (2500, 8000)) * swell * 0.15
    return wash * (0.6 + 0.4 * swell) + fizz


def fire_loop(r: Rand, d: float):
    roar = lowpass(brown(r, d), 380) * 0.6
    crackle = grains(r, d, 160, (0.001, 0.006), (1200, 8000))
    pops = np.zeros(samples(d))
    for _ in range(9):
        place(pops, click(r, 0.03, r.uniform(1500, 3500), 0.003, "wood"), r.uniform(0, d - 0.05), r.uniform(0.3, 0.7))
    return roar + crackle * 0.6 + pops * 0.5


def birds(r: Rand, d: float):
    """Pássaros sintetizados: chilros FM com glissando (não são gravações)."""
    x = np.zeros(samples(d))
    for _ in range(7):
        at = r.uniform(0.0, d - 0.25)
        length = r.uniform(0.06, 0.14)
        f0 = r.uniform(2800, 4200)
        f1 = f0 * r.uniform(1.15, 1.45)
        chirp = fm(glide(f0, f1, length), 1.5, 0.6, length) * env_points(length, [(0, 0), (length * 0.2, 1), (length, 0)])
        place(x, chirp, at, r.uniform(0.3, 0.7))
        if r.uniform() > 0.5:
            place(x, chirp[::-1] * 0.6, at + length + 0.03, 1.0)
    return reverb(x, 0.2, 0.6, 0.3)


def insects(r: Rand, d: float):
    t = t_axis(d)
    trill = (0.5 + 0.5 * np.sin(2 * math.pi * 38 * t)) ** 3
    x = bandpass(white(r, d), 4200, 6800) * trill * env_points(d, [(0, 0), (0.15, 1), (d - 0.2, 0.9), (d, 0)])
    return x


def creak_tone(r: Rand, d: float, base: float = 220, roughness: float = 0.8):
    """Rangido por atrito 'gruda-solta' (pulsos irregulares ressonando na madeira)."""
    n = samples(d)
    x = np.zeros(n)
    t = 0.0
    rate = glide(base * 0.12, base * 0.2, d)
    while t < d:
        idx = int(t * SR)
        if idx >= n:
            break
        x[idx] = r.uniform(0.5, 1.0)
        t += 1.0 / max(5.0, rate[idx] * r.uniform(1 - roughness * 0.3, 1 + roughness * 0.3))
    body = resonator(x, base, 0.02) + resonator(x, base * 2.3, 0.012) * 0.5 + resonator(x, base * 3.9, 0.008) * 0.3
    return body * env_points(d, [(0, 0), (0.04, 1), (d * 0.8, 0.8), (d, 0)])


def creak(variant: int):
    def build(r: Rand, d: float):
        return room(creak_tone(r, d, 190 + 40 * variant, 0.9), 0.12)
    return build


def door(open_: bool):
    def build(r: Rand, d: float):
        x = np.zeros(samples(d))
        if open_:
            place(x, click(r, 0.06, 1800, 0.006), 0, 0.7)  # trinco
            place(x, creak_tone(r, d - 0.1, 240, 0.7), 0.06, 0.5)
            place(x, friction(r, d - 0.1, 300, 2000, 0.3) * env_exp(d - 0.1, 0.3, 0.05), 0.06, 0.3)
        else:
            place(x, friction(r, 0.15, 300, 2200, 0.3) * env_exp(0.15, 0.08), 0, 0.4)
            place(x, modal(r, d, material_modes("wood", 120, 5), 0.002) * env_exp(d, 0.09), 0.12, 0.9)
            place(x, thump(r, 0.15, 130, 55, 0.04, 1.6), 0.12, 0.7)
            place(x, click(r, 0.06, 1900, 0.006), 0.16, 0.5)
        return room(x, 0.18)
    return build


def fig(kind: str):
    def build(r: Rand, d: float):
        if kind == "hit":
            x = modal(r, d, material_modes("wood", 300, 5), 0.0015) * env_exp(d, 0.05)
            place(x, grains(r, d, 400, (0.002, 0.008), (1500, 6000), env_exp(d, 0.04)), 0, 0.4)
            return outdoor(x, 0.4, 0.08)
        if kind == "charred":
            x = grains(r, d, 1200, (0.001, 0.005), (1500, 8000), env_exp(d, 0.08)) * 0.8
            place(x, thump(r, 0.12, 140, 70, 0.03), 0, 0.4)
            return x
        # ignited: ignição em "fuuump" + crepitar
        x = np.zeros(samples(d))
        place(x, sweep_filter(brown(r, d), 150, 2000) * env_points(d, [(0, 0), (0.12, 1), (d, 0.25)]), 0, 0.9)
        place(x, grains(r, d, 220, (0.001, 0.006), (1500, 8000)) * env_points(d, [(0, 0), (0.2, 1), (d, 0.5)]), 0, 0.5)
        return outdoor(x, 0.8, 0.15)
    return build


# ============================================================ ciclo de vida

def death(r: Rand, d: float):
    x = np.zeros(samples(d))
    place(x, thump(r, 0.4, 150, 40, 0.12, 2.0), 0, 0.8)
    tone = osc(glide(392, 98, d, 0.7), d, "tri") * env_exp(d, 0.35, 0.01)
    place(x, lowpass(tone, 1400), 0.02, 0.6)
    place(x, noise_burst(r, 0.3, 300, 2500, 0.08), 0, 0.3)
    return reverb(x, 0.4, 0.5, 0.2)


def downed(r: Rand, d: float):
    x = np.zeros(samples(d))
    place(x, thump(r, 0.3, 120, 50, 0.08, 1.6), 0, 0.7)
    t = t_axis(d)
    wobble = osc(glide(330, 220, d) * (1 + 0.02 * np.sin(2 * math.pi * 7 * t)), d, "tri") * env_exp(d, 0.25)
    place(x, lowpass(wobble, 1500), 0.03, 0.5)
    return reverb(x, 0.3, 0.4, 0.15)


def revive(r: Rand, d: float):
    x = chime(r, d, [392, 523.25, 659.25, 783.99], 0.11, 0.3, 1.4)
    place(x, energy_hum(r, d, 131, 2.0) * env_points(d, [(0, 0), (d * 0.5, 1), (d, 0)]) * 0.3, 0)
    return reverb(x, 0.3, 0.4, 0.2)


def spawn(r: Rand, d: float):
    x = np.zeros(samples(d))
    place(x, sweep_filter(pink(r, d * 0.6), 400, 7000) * env_points(d * 0.6, [(0, 0), (d * 0.6, 1)]) * 0.6, 0)
    place(x, chime(r, d * 0.5, [523.25, 783.99, 1046.5], 0.0, 0.25, 1.6), d * 0.45, 0.8)
    place(x, thump(r, 0.2, 140, 60, 0.05), d * 0.45, 0.4)
    return reverb(x, 0.3, 0.4, 0.2)


# ============================================================ zumbis (voz sintetizada)

FORMANTS = {"a": (730, 1090, 2440), "o": (570, 840, 2410), "u": (300, 870, 2240), "e": (530, 1840, 2480)}


def voice(r: Rand, d: float, pitch_curve, vowels, rasp: float = 0.6, breath: float = 0.3):
    """Voz grave rouca: pulsos glotais irregulares + formantes que mudam no tempo."""
    n = samples(d)
    jitter = 1 + 0.03 * lowpass(r.normal(n), 30) * 40
    f = np.asarray(pitch_curve)[:n] * jitter
    phase = np.cumsum(f) / SR
    glottal = (phase % 1.0) ** 3 - 0.25
    source = glottal * (1 + rasp * lowpass(r.normal(n), 120) * 6) + white(r, d) * breath * 0.2
    out = np.zeros(n)
    segments = len(vowels)
    for i in range(3):
        targets = [FORMANTS[v][i] for v in vowels]
        curve = np.interp(np.linspace(0, segments - 1, n), np.arange(segments), targets)
        # formante variável: banco de blocos com ressonador por bloco
        block = samples(0.02)
        for start in range(0, n, block):
            seg = source[start:start + block + samples(0.02)]
            res = resonator(seg, curve[start], 0.004 + 0.002 * i)
            end = min(n, start + len(res))
            out[start:end] += res[:end - start] * np.hanning(len(res))[:end - start] * (1.0, 0.55, 0.25)[i]
    return saturate(out * 6, 1.6)


def zombie(kind: str, variant: int):
    def build(r: Rand, d: float):
        base = 82 + 9 * variant
        if kind == "idle":
            pitch = glide(base * 1.05, base * 0.85, d) * (1 + 0.04 * np.sin(np.linspace(0, 9, samples(d))))
            x = voice(r, d, pitch, ["u", "o", "a", "o", "u"], 0.7)
            env = env_points(d, [(0, 0), (0.15, 0.8), (d * 0.5, 1), (d * 0.85, 0.6), (d, 0)])
        elif kind == "hurt":
            pitch = glide(base * 1.6, base * 1.1, d)
            x = voice(r, d, pitch, ["a", "e", "o"], 0.9)
            env = env_points(d, [(0, 0), (0.02, 1), (d * 0.6, 0.5), (d, 0)])
        else:
            pitch = glide(base * 1.3, base * 0.55, d, 0.8)
            x = voice(r, d, pitch, ["a", "o", "o", "u", "u"], 0.8, 0.5)
            env = env_points(d, [(0, 0), (0.04, 1), (d * 0.5, 0.75), (d, 0)])
        x = lowpass(highpass(x * env, 70), 4200)
        return room(x, 0.12, seed=31 + variant)
    return build
