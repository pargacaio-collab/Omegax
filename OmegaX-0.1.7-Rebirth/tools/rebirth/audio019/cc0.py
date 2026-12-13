"""Omega X 0.1.9 — efeitos a partir de gravações reais CC0 / domínio público.

As fontes vêm da coleção pública "free-sfx-library" (github.com/Robj1925/free-sfx-library),
que reúne pacotes com licença verificada. Só usamos pacotes CC0 1.0 ou domínio público:

  * Kenney — Impact Sounds, RPG Audio, Interface Sounds (CC0 1.0, kenney.nl)
  * Warfork / Team Forbidden — sons CC0 do jogo livre Warfork (CC0 1.0)
  * Ben Burnes — micro pacotes e pacotes mensais "bb" ("public domain (Creative Commons 0)")
  * Pacotes numerados "100 CC0 SFX", "25 CC0 bang", "80 CC0 creature", etc. (CC0 1.0)
  * Red Eclipse — ambiências CC0 (CC0 1.0)

Cada arquivo é fixado por caminho e SHA-256: o download é recusado se o conteúdo mudar.
As gravações são cortadas, ajustadas em tom, combinadas em camadas e niveladas pelo
mesmo pipeline do build 0.1.8 (tools/rebirth/audio018/build.py), mantendo os nomes e as
durações dos arquivos do jogo. O registro de licenças fica em audio/LICENSES.txt.

Requer ffmpeg (decodificação OGG/WAV) e numpy/scipy.
"""
from __future__ import annotations

import hashlib
import os
import subprocess
import urllib.parse
import urllib.request

import numpy as np
from scipy.signal import resample_poly

import dsp

BASE_URL = "https://raw.githubusercontent.com/Robj1925/free-sfx-library/main/sounds/"
CACHE = os.environ.get("OMEGAX_CC0_CACHE", os.path.join(os.path.expanduser("~"), ".cache", "omegax_cc0"))
LAV = "lavender-cc0-sounds/"

# caminho na coleção (a partir de sounds/) -> SHA-256 do arquivo original
from sources_019 import SOURCES  # noqa: E402  (gerado por make_sources.py)

_decoded: dict[str, np.ndarray] = {}


def fetch(path: str) -> str:
    """Baixa (uma vez) e confere o SHA-256 de uma fonte; devolve o caminho local."""
    digest = SOURCES[path]
    os.makedirs(CACHE, exist_ok=True)
    local = os.path.join(CACHE, digest + os.path.splitext(path)[1])
    if not os.path.exists(local):
        data = urllib.request.urlopen(BASE_URL + urllib.parse.quote(path), timeout=60).read()
        if hashlib.sha256(data).hexdigest() != digest:
            raise RuntimeError("SHA-256 diferente do registrado: " + path)
        with open(local + ".part", "wb") as handle:
            handle.write(data)
        os.replace(local + ".part", local)
    return local


def load(path: str) -> np.ndarray:
    """Fonte decodificada em mono 44,1 kHz float64, pico 1.0."""
    if path not in _decoded:
        raw = subprocess.run(["ffmpeg", "-v", "quiet", "-i", fetch(path), "-ac", "1", "-ar", str(dsp.SR),
                              "-f", "f32le", "-"], capture_output=True, check=True).stdout
        x = np.frombuffer(raw, np.float32).astype(np.float64)
        x = x - np.mean(x)
        _decoded[path] = x / (np.max(np.abs(x)) + 1e-12)
    return _decoded[path].copy()


# ---------------------------------------------------------------- utilidades de edição

def onset(x: np.ndarray, threshold: float = 0.08, pre: float = 0.003) -> np.ndarray:
    """Corta o silêncio inicial, mantendo alguns ms antes do ataque."""
    hit = np.flatnonzero(np.abs(x) > threshold * np.max(np.abs(x)))
    start = max(0, (hit[0] if len(hit) else 0) - dsp.samples(pre))
    return x[start:]


def window(x: np.ndarray, start: float, length: float) -> np.ndarray:
    return x[dsp.samples(start): dsp.samples(start + length)]


def pitch(x: np.ndarray, ratio: float) -> np.ndarray:
    """Muda o tom (e a duração) como uma fita: ratio < 1 deixa mais grave e mais longo."""
    if abs(ratio - 1.0) < 1e-3:
        return x
    up, down = int(round(1000 / ratio)), 1000
    return resample_poly(x, up, down)


def mix(duration: float, *layers) -> np.ndarray:
    """layers: (sinal, início em s, ganho)."""
    out = np.zeros(dsp.samples(duration))
    for signal, at, gain in layers:
        out = dsp.place(out, signal, at, gain)
    return out


def src(name: str, **kw) -> np.ndarray:
    x = load(name)
    if kw.get("trim", True):
        x = onset(x, kw.get("threshold", 0.08))
    if "pitch" in kw:
        x = pitch(x, kw["pitch"])
    return x


K_IMPACT = LAV + "kenney_impactsounds/Audio/"
K_RPG = LAV + "kenney_rpgaudio/Audio/"
K_UI = LAV + "kenney_interfacesounds/Audio/"
WF = LAV + "warfork-cc0/sounds/"
BANG = LAV + "25-CC0-bang-sfx/"
SFX100 = LAV + "100-CC0-SFX/"
SFX100B = LAV + "100-cc0-sfx-2/"
CREATURE = LAV + "80-CC0-creature-SFX/"
CREATURE2 = LAV + "80-CC0-creature-sfx-2/"
WOOSH = LAV + "Micro Pack - Organic Wooshes/"
FANS = LAV + "bb - Fans and Drones (Jul 2021)/"
MECH = LAV + "bb - Smol Mechanisms (May 2021)/"
PILLS = LAV + "bb - Pill Bottles (Jun 2021)/"
BOTTLE = LAV + "bb - Bottle Plops (Apr 2021)/"
SPLASH = LAV + "40-cc0-water-splash-slime-sfx/"
REDECLIPSE = "redeclipse-ambience/"


# ---------------------------------------------------------------- armas

def punch(x, drive=3.0):
    """Compressão por saturação suave, como na mixagem de tiros de jogos: o estalo
    continua, mas o corpo e a cauda sobem e o disparo fica cheio e alto."""
    x = x / (np.max(np.abs(x)) + 1e-12)
    return np.tanh(drive * x) / np.tanh(drive)


def _body(x, low_gain_db=3.0, cutoff=180.0):
    """Reforça o 'corpo' grave de um disparo sem embolar os médios."""
    return x + dsp.lowpass(x, cutoff, 2) * (10 ** (low_gain_db / 20) - 1.0)


GUNS = {
    # disparo principal, camada de estalo, tom, ganho do estalo, reforço grave (dB)
    "smg": (BANG + "shot_02.ogg", SFX100 + "shot_02.ogg", 1.05, 0.35, 3.0),
    "rifle": (BANG + "shot_01.ogg", SFX100 + "shot_02.ogg", 0.97, 0.45, 4.0),
    "shotgun": (BANG + "bang_09.ogg", BANG + "shot_01.ogg", 0.92, 0.55, 5.0),
    "sniper": (BANG + "cannon_02.ogg", SFX100 + "shot_01.ogg", 1.0, 0.70, 4.0),
    "heavy": (BANG + "bang_06.ogg", BANG + "shot_03.ogg", 0.86, 0.50, 5.0),
}


def gunshot(kind: str):
    main, crack, ratio, crack_gain, low_db = GUNS[kind]

    def build(r, dur):
        body = src(main, pitch=ratio)
        snap = src(crack, pitch=1.0 + (ratio - 1.0) * 0.5)
        snap = dsp.highpass(snap, 900)
        x = mix(dur, (body, 0.0, 1.0), (snap, 0.0, crack_gain))
        x = _body(x, low_db)
        if kind == "sniper":
            # eco distante do vale: o tiro longo "volta" das encostas
            x = x + dsp.slap(x, 0.21, 0.22, 1800)
        return punch(x, 3.2 if kind in ("smg", "rifle") else 2.6)
    return build


def dry_fire(kind: str):
    ratio = {"smg": 1.12, "rifle": 1.0, "shotgun": 0.86, "sniper": 0.94, "heavy": 0.8, "melee": 1.3}[kind]

    def build(r, dur):
        if kind == "melee":
            return src(K_RPG + "handleSmallLeather.ogg", pitch=1.1)
        # gatilho seco: o primeiro estalo do "metal click" (Kenney), sem a segunda batida
        click = window(src(K_RPG + "metalClick.ogg", threshold=0.2), 0.0, 0.11)
        return pitch(click, ratio)
    return build


# Recarga: soltar carregador, retirar, inserir, ferrolho — tempos casam com a animação.
RELOAD_STEPS = {
    "smg": [(K_RPG + "metalLatch.ogg", 0.06, 1.15, 0.9), (K_RPG + "beltHandle1.ogg", 0.24, 1.1, 0.6),
            (K_RPG + "metalClick.ogg", 0.50, 1.15, 1.0), (MECH + "Spring Loaded Blade 2.wav", 0.70, 1.25, 0.8)],
    "rifle": [(K_RPG + "metalLatch.ogg", 0.07, 1.0, 0.9), (K_RPG + "beltHandle1.ogg", 0.27, 1.0, 0.6),
              (K_RPG + "metalClick.ogg", 0.55, 1.0, 1.0), (MECH + "Spring Loaded Blade 1.wav", 0.77, 1.0, 0.9)],
    "shotgun": [(K_RPG + "metalClick.ogg", 0.05, 0.9, 0.8), (K_RPG + "metalClick.ogg", 0.33, 0.95, 0.8),
                (K_RPG + "metalClick.ogg", 0.58, 0.9, 0.8), (MECH + "Spring Loaded Plastic 1.wav", 0.80, 0.75, 1.0)],
    "sniper": [(MECH + "Spring Loaded Blade 3.wav", 0.05, 0.85, 0.9), (K_RPG + "metalLatch.ogg", 0.34, 0.9, 0.8),
               (K_RPG + "metalClick.ogg", 0.62, 0.9, 1.0), (MECH + "Spring Loaded Blade 4.wav", 0.86, 0.85, 0.9)],
    "heavy": [(K_RPG + "metalLatch.ogg", 0.08, 0.78, 1.0), (K_RPG + "clothBelt.ogg", 0.30, 0.9, 0.6),
              (K_RPG + "metalClick.ogg", 0.66, 0.78, 1.0), (MECH + "Spring Loaded Blade 5.wav", 0.95, 0.75, 1.0)],
    "melee": [(K_RPG + "cloth3.ogg", 0.04, 1.0, 0.7), (K_RPG + "handleSmallLeather2.ogg", 0.36, 1.0, 0.8)],
}


def reload(kind: str):
    def build(r, dur):
        return mix(dur, *[(src(name, pitch=ratio), at, gain) for name, at, ratio, gain in RELOAD_STEPS[kind]])
    return build


def equip(kind: str):
    ratio = {"smg": 1.12, "rifle": 1.0, "shotgun": 0.92, "sniper": 0.95, "heavy": 0.82, "melee": 1.0}[kind]

    def build(r, dur):
        if kind == "melee":
            return src(K_RPG + "drawKnife2.ogg")
        return mix(dur, (src(K_RPG + "handleSmallLeather2.ogg", pitch=ratio), 0.0, 0.6),
                   (src(K_RPG + "metalLatch.ogg", pitch=ratio), 0.07, 0.9))
    return build


def knife_swing(r, dur):
    return src(WOOSH + "Swish 3.wav", pitch=1.1)


def knife_impact(r, dur):
    return mix(dur, (src(K_RPG + "knifeSlice.ogg"), 0.0, 0.8), (src(K_IMPACT + "impactPunch_medium_000.ogg"), 0.0, 0.7))


# ---------------------------------------------------------------- impactos e passos

def impact(material: str):
    def build(r, dur):
        if material == "dirt":
            return mix(dur, (src(K_IMPACT + "impactSoft_heavy_001.ogg"), 0.0, 1.0),
                       (dsp.highpass(src(K_IMPACT + "footstep_snow_002.ogg"), 600), 0.0, 0.6))
        if material == "stone":
            return src(K_IMPACT + "impactMining_002.ogg")
        if material == "metal":
            return src(K_IMPACT + "impactMetal_medium_001.ogg")
        if material == "wood":
            return mix(dur, (src(K_IMPACT + "impactWood_medium_002.ogg"), 0.0, 1.0),
                       (src(K_IMPACT + "impactPlank_medium_001.ogg"), 0.0, 0.5))
        return src(SPLASH + "splash_10.ogg", pitch=1.15)  # água
    return build


def footstep(surface: str, variant: int):
    def build(r, dur):
        v = variant
        if surface == "grass":
            return dsp.lowpass(src(K_IMPACT + "footstep_grass_00%d.ogg" % (v * 2)), 7000)
        if surface == "dirt":
            return mix(dur, (src(K_IMPACT + "footstep_snow_00%d.ogg" % v, pitch=0.85), 0.0, 0.8),
                       (src(K_IMPACT + "footstep_concrete_00%d.ogg" % (v + 1), pitch=0.8), 0.0, 0.45))
        if surface in ("stone", "rock"):
            return src(K_IMPACT + "footstep_concrete_00%d.ogg" % (v + 2 if surface == "stone" else 0))
        if surface == "metal":
            return src(WF + "world/ft_step_met%d.ogg" % (v + 1))
        if surface == "wood":
            # passo em assoalho: baque oco do salto + textura da tábua
            return mix(dur, (src(K_IMPACT + "footstep_wood_00%d.ogg" % v), 0.0, 1.0),
                       (dsp.highpass(src(SFX100B + "sfx100v2_footstep_wood_0%d.ogg" % (v + 1), threshold=0.2), 250), 0.004, 0.3))
        # água rasa
        wet = src(SFX100B + "sfx100v2_footstep_wet_0%d.ogg" % (v % 3 + 1))
        return mix(dur, (wet, 0.0, 1.0), (src(SPLASH + "splash_%02d.ogg" % (9 + v), pitch=1.2), 0.01, 0.35))
    return build


def jump(r, dur):
    return mix(dur, (src(K_RPG + "cloth1.ogg"), 0.0, 0.8), (src(K_IMPACT + "footstep_concrete_001.ogg", pitch=0.8), 0.0, 0.5))


def land(r, dur):
    return mix(dur, (src(K_IMPACT + "impactSoft_heavy_000.ogg"), 0.0, 1.0), (src(K_RPG + "cloth2.ogg"), 0.01, 0.5))


def cloth(r, dur):
    return src(K_RPG + "cloth4.ogg")


# ---------------------------------------------------------------- interface (Kenney Interface Sounds)

UI = {
    "hover": ("tick_002.ogg", 1.0),
    "select": ("click_002.ogg", 1.0),
    "confirm": ("confirmation_001.ogg", 1.0),
    "back": ("back_002.ogg", 1.0),
    "error": ("error_006.ogg", 1.0),
    "inventory_open": ("open_002.ogg", 1.0),
    "inventory_close": ("close_002.ogg", 1.0),
    "marker": ("drop_002.ogg", 1.0),
    "spectator": ("switch_003.ogg", 1.0),
    "emote_start": ("maximize_006.ogg", 1.0),
    "emote_stop": ("minimize_006.ogg", 1.0),
}


def ui(kind: str):
    name, ratio = UI[kind]

    def build(r, dur):
        return src(K_UI + name, pitch=ratio, threshold=0.03)
    return build


# ---------------------------------------------------------------- mundo, casas e itens

def creak(variant: int):
    def build(r, dur):
        return src(K_RPG + "creak1.ogg" if variant == 0 else K_RPG + "creak3.ogg", threshold=0.03)
    return build


def door(opening: bool):
    def build(r, dur):
        if opening:
            return mix(dur, (src(K_RPG + "doorOpen_1.ogg", threshold=0.03), 0.0, 1.0),
                       (src(K_RPG + "creak2.ogg", threshold=0.03, pitch=0.9), 0.12, 0.45))
        return src(K_RPG + "doorClose_4.ogg", threshold=0.06)
    return build


def chest_open(r, dur):
    return mix(dur, (src(K_RPG + "metalLatch.ogg", pitch=0.9), 0.0, 0.8),
               (src(SFX100 + "wooded_box_open.ogg", threshold=0.04), 0.08, 1.0))


def pickup(r, dur):
    return mix(dur, (src(K_RPG + "handleSmallLeather.ogg"), 0.0, 0.8), (src(K_RPG + "metalClick.ogg", pitch=1.2), 0.04, 0.5))


def item_drop(r, dur):
    return src(K_RPG + "dropLeather.ogg")


def grenade_throw(r, dur):
    return src(WOOSH + "Swish 5.wav", pitch=0.95)


def grenade_explode(r, dur):
    boom = src(WF + "weapons/gren_strong_explosion1.ogg", pitch=0.92)
    crack = src(LAV + "50-cc0-sci-fi-sfx/explosion_01.ogg")
    return punch(_body(mix(dur, (boom, 0.0, 1.0), (crack, 0.0, 0.55)), 4.0, 120.0), 2.2)


def drink(r, dur):
    return mix(dur, (src(PILLS + "Twist Cap 1.wav", threshold=0.05), 0.0, 0.6),
               (src(BOTTLE + "Plop - Airy 2.wav", threshold=0.05), 0.22, 1.0))


def medkit(r, dur):
    return mix(dur, (src(K_RPG + "clothBelt2.ogg"), 0.0, 0.8), (src(PILLS + "Cap Click 1.wav", threshold=0.05), 0.26, 0.7))


def fire_loop(r, dur):
    x = load(REDECLIPSE + "fire_loop.ogg")
    reps = int(np.ceil(dsp.samples(dur) / len(x))) + 1
    return np.tile(x, reps)


def ship_engine(r, dur):
    """Nave de transporte: zumbido contínuo de turbina (unidade de ar externa em tom mais
    grave) e o sopro do rotor (ventilador grande), com um leve batimento lento."""
    hum = window(load(FANS + "Outdoor AC Unit.wav"), 8.0, dur + 1.0)
    hum = pitch(hum, 0.78)
    wash = window(load(FANS + "Large Fan.wav"), 12.0, dur + 1.0)
    wash = dsp.lowpass(pitch(wash, 0.85), 2200)
    n = dsp.samples(dur)
    t = np.arange(n) / dsp.SR
    # batimento inteiro no comprimento do loop para não marcar a emenda
    beat = 1.0 + 0.08 * np.sin(2 * np.pi * round(dur * 1.6) / dur * t)
    x = (dsp.highpass(hum[:n], 45) * 0.9 + wash[:n] * 0.55) * beat
    return x


# ---------------------------------------------------------------- zumbis (vozes de criatura, tom mais grave)

ZOMBIE = {
    ("idle", 0): (CREATURE + "grunt_01.ogg", 0.78),
    ("idle", 1): (CREATURE + "monster_03.ogg", 0.7),
    ("hurt", 0): (CREATURE2 + "monster_10.ogg", 0.86),
    ("hurt", 1): (CREATURE + "grunt_03.ogg", 0.84),
    ("death", 0): (CREATURE2 + "die_01.ogg", 0.62),
    ("death", 1): (CREATURE + "roar_02.ogg", 0.72),
}


def zombie(kind: str, variant: int):
    name, ratio = ZOMBIE[(kind, variant)]

    def build(r, dur):
        voice = src(name, pitch=ratio, threshold=0.04)
        # corpo rouco: um pouco mais de graves e menos brilho
        return dsp.lowpass(_body(voice, 3.0, 250.0), 5200)
    return build


# caminho do arquivo do jogo -> desenho (assinatura (r, duração) como no build 0.1.8)
RECIPES = {
    "audio/weapons/smg_shot.wav": gunshot("smg"),
    "audio/weapons/rifle_shot.wav": gunshot("rifle"),
    "audio/weapons/shotgun_shot.wav": gunshot("shotgun"),
    "audio/weapons/sniper_shot.wav": gunshot("sniper"),
    "audio/weapons/heavy_shot.wav": gunshot("heavy"),
    "audio/weapons/melee_shot.wav": knife_swing,
    "audio/shot.wav": gunshot("smg"),
    "audio/weapons/smg_empty.wav": dry_fire("smg"),
    "audio/weapons/rifle_empty.wav": dry_fire("rifle"),
    "audio/weapons/shotgun_empty.wav": dry_fire("shotgun"),
    "audio/weapons/sniper_empty.wav": dry_fire("sniper"),
    "audio/weapons/heavy_empty.wav": dry_fire("heavy"),
    "audio/weapons/melee_empty.wav": dry_fire("melee"),
    "audio/empty.wav": dry_fire("rifle"),
    "audio/weapons/smg_reload.wav": reload("smg"),
    "audio/weapons/rifle_reload.wav": reload("rifle"),
    "audio/weapons/shotgun_reload.wav": reload("shotgun"),
    "audio/weapons/sniper_reload.wav": reload("sniper"),
    "audio/weapons/heavy_reload.wav": reload("heavy"),
    "audio/weapons/melee_reload.wav": reload("melee"),
    "audio/reload.wav": reload("rifle"),
    "audio/omega_014/equip_smg.wav": equip("smg"),
    "audio/omega_014/equip_rifle.wav": equip("rifle"),
    "audio/omega_014/equip_shotgun.wav": equip("shotgun"),
    "audio/omega_014/equip_sniper.wav": equip("sniper"),
    "audio/omega_014/equip_heavy.wav": equip("heavy"),
    "audio/omega_014/equip_melee.wav": equip("melee"),
    "audio/sfx/weapons/sfx_knife_impact_016.wav": knife_impact,
    "audio/omega_014/impact_dirt.wav": impact("dirt"),
    "audio/omega_014/impact_stone.wav": impact("stone"),
    "audio/omega_014/impact_metal.wav": impact("metal"),
    "audio/omega_014/impact_wood.wav": impact("wood"),
    "audio/omega_014/impact_water.wav": impact("water"),
    "audio/grass_step_1.wav": footstep("grass", 0),
    "audio/grass_step_2.wav": footstep("grass", 1),
    "audio/omega_014/dirt_step_1.wav": footstep("dirt", 0),
    "audio/omega_014/dirt_step_2.wav": footstep("dirt", 1),
    "audio/omega_014/dirt_step_3.wav": footstep("dirt", 2),
    "audio/omega_014/stone_step_1.wav": footstep("stone", 0),
    "audio/omega_014/stone_step_2.wav": footstep("stone", 1),
    "audio/omega_014/stone_step_3.wav": footstep("stone", 2),
    "audio/world_012/rock_step.wav": footstep("rock", 0),
    "audio/omega_014/metal_step_1.wav": footstep("metal", 0),
    "audio/omega_014/metal_step_2.wav": footstep("metal", 1),
    "audio/omega_014/metal_step_3.wav": footstep("metal", 2),
    "audio/wood_step_1.wav": footstep("wood", 0),
    "audio/wood_step_2.wav": footstep("wood", 1),
    "audio/wood_step_3.wav": footstep("wood", 2),
    "audio/wood_step_4.wav": footstep("wood", 3),
    "audio/water_step_1.wav": footstep("water", 0),
    "audio/water_step_2.wav": footstep("water", 1),
    "audio/water_step_3.wav": footstep("water", 2),
    "audio/water_step_4.wav": footstep("water", 3),
    "audio/jump.wav": jump,
    "audio/land.wav": land,
    "audio/omega_014/crouch_cloth.wav": cloth,
    "audio/omega_014/flight_land.wav": land,
    "audio/menu/hover.wav": ui("hover"),
    "audio/menu/select.wav": ui("select"),
    "audio/menu/confirm.wav": ui("confirm"),
    "audio/menu/back.wav": ui("back"),
    "audio/omega_014/ui_error.wav": ui("error"),
    "audio/omega_014/inventory_open.wav": ui("inventory_open"),
    "audio/omega_014/inventory_close.wav": ui("inventory_close"),
    "audio/lifecycle/marker.wav": ui("marker"),
    "audio/omega_015/spectator_switch.wav": ui("spectator"),
    "audio/omega_015/emote_start.wav": ui("emote_start"),
    "audio/omega_015/emote_stop.wav": ui("emote_stop"),
    "audio/loot_011/drink.wav": drink,
    "audio/loot_011/medkit.wav": medkit,
    "audio/loot_011/pickup.wav": pickup,
    "audio/omega_014/item_drop.wav": item_drop,
    "audio/loot_011/chest_open.wav": chest_open,
    "audio/loot_011/grenade_throw.wav": grenade_throw,
    "audio/loot_011/grenade_explode.wav": grenade_explode,
    "audio/omega_014/flight_ship_engine.wav": ship_engine,
    "audio/world_012/ship_engine.wav": ship_engine,
    "audio/world_012/fig_fire.wav": fire_loop,
    "audio/houses/creak_1.wav": creak(0),
    "audio/houses/creak_2.wav": creak(1),
    "audio/omega_015/door_open.wav": door(True),
    "audio/omega_015/door_close.wav": door(False),
    "audio/zombies/idle_1.wav": zombie("idle", 0),
    "audio/zombies/idle_2.wav": zombie("idle", 1),
    "audio/zombies/hurt_1.wav": zombie("hurt", 0),
    "audio/zombies/hurt_2.wav": zombie("hurt", 1),
    "audio/zombies/death_1.wav": zombie("death", 0),
    "audio/zombies/death_2.wav": zombie("death", 1),
}


def used_sources() -> list[str]:
    """Fontes registradas (para o registro de licenças)."""
    return sorted(SOURCES)
