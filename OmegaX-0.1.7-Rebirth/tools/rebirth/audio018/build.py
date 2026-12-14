"""Omega X 0.1.8 — gera todos os efeitos sonoros e o manifesto audio/SFX_018.json.

Uso (na raiz do projeto Godot):
    python tools/rebirth/audio018/build.py            # gera tudo
    python tools/rebirth/audio018/build.py rifle      # só arquivos cujo caminho contém "rifle"

Requer numpy e scipy. Os nomes e durações dos arquivos são os mesmos da 0.1.7,
para manter sincronia com animações e regras de jogo; o conteúdo é todo novo.
"""
from __future__ import annotations

import hashlib
import json
import os
import sys
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import dsp  # noqa: E402
import sounds as s  # noqa: E402

# Volume percebido por categoria (RMS das partes audíveis, dBFS) e teto de pico.
LEVEL = {
    "weapon shot": (-11.0, -0.8),
    "weapon reload": (-19.0, -2.0),
    "weapon empty": (-20.0, -3.0),
    "weapon equip": (-20.0, -3.0),
    "weapon melee": (-15.0, -1.5),
    "projectile": (-22.0, -4.0),
    "impact": (-17.0, -2.0),
    "footstep": (-21.0, -4.0),
    "movement": (-21.0, -4.0),
    "hit marker": (-16.0, -2.0),
    "elimination": (-14.0, -1.5),
    "ui": (-20.0, -4.0),
    "event": (-16.0, -2.0),
    "consumable": (-18.0, -3.0),
    "loot": (-17.0, -2.5),
    "explosion": (-11.0, -0.8),
    "ambient loop": (-23.0, -6.0),
    "vehicle loop": (-20.0, -5.0),
    "world": (-19.0, -3.0),
    "zombie voice": (-15.0, -2.0),
}

# caminho: (desenho, categoria, duração em s, loop)
SOUNDS = {
    # ---------------- armas: disparo
    "audio/weapons/smg_shot.wav": (s.gunshot("smg"), "weapon shot", 0.24, False),
    "audio/weapons/rifle_shot.wav": (s.gunshot("rifle"), "weapon shot", 0.35, False),
    "audio/weapons/shotgun_shot.wav": (s.gunshot("shotgun"), "weapon shot", 0.65, False),
    "audio/weapons/sniper_shot.wav": (s.gunshot("sniper"), "weapon shot", 0.94, False),
    "audio/weapons/heavy_shot.wav": (s.gunshot("heavy"), "weapon shot", 0.66, False),
    "audio/weapons/melee_shot.wav": (s.knife_swing, "weapon melee", 12128 / 44100, False),
    "audio/shot.wav": (s.gunshot("smg"), "weapon shot", 0.19, False),
    # ---------------- armas: sem munição
    "audio/weapons/smg_empty.wav": (s.dry_fire("smg"), "weapon empty", 0.152, False),
    "audio/weapons/rifle_empty.wav": (s.dry_fire("rifle"), "weapon empty", 0.164, False),
    "audio/weapons/shotgun_empty.wav": (s.dry_fire("shotgun"), "weapon empty", 0.176, False),
    "audio/weapons/sniper_empty.wav": (s.dry_fire("sniper"), "weapon empty", 0.188, False),
    "audio/weapons/heavy_empty.wav": (s.dry_fire("heavy"), "weapon empty", 0.2, False),
    "audio/weapons/melee_empty.wav": (s.dry_fire("melee"), "weapon empty", 0.14, False),
    "audio/empty.wav": (s.dry_fire("rifle"), "weapon empty", 0.164, False),
    # ---------------- armas: recarga (mesma duração da animação)
    "audio/weapons/smg_reload.wav": (s.reload("smg"), "weapon reload", 0.91, False),
    "audio/weapons/rifle_reload.wav": (s.reload("rifle"), "weapon reload", 1.0, False),
    "audio/weapons/shotgun_reload.wav": (s.reload("shotgun"), "weapon reload", 1.09, False),
    "audio/weapons/sniper_reload.wav": (s.reload("sniper"), "weapon reload", 1.18, False),
    "audio/weapons/heavy_reload.wav": (s.reload("heavy"), "weapon reload", 1.27, False),
    "audio/weapons/melee_reload.wav": (s.reload("melee"), "weapon reload", 0.82, False),
    "audio/reload.wav": (s.reload("rifle"), "weapon reload", 1.0, False),
    # ---------------- armas: sacar
    "audio/omega_014/equip_smg.wav": (s.equip("smg"), "weapon equip", 11863 / 44100, False),
    "audio/omega_014/equip_rifle.wav": (s.equip("rifle"), "weapon equip", 11554 / 44100, False),
    "audio/omega_014/equip_shotgun.wav": (s.equip("shotgun"), "weapon equip", 12172 / 44100, False),
    "audio/omega_014/equip_sniper.wav": (s.equip("sniper"), "weapon equip", 12480 / 44100, False),
    "audio/omega_014/equip_heavy.wav": (s.equip("heavy"), "weapon equip", 12789 / 44100, False),
    "audio/omega_014/equip_melee.wav": (s.equip("melee"), "weapon equip", 11246 / 44100, False),
    "audio/sfx/weapons/sfx_knife_impact_016.wav": (s.impact("cloth"), "impact", 0.19, False),
    "audio/omega_014/bullet_whiz.wav": (s.bullet_whiz, "projectile", 0.22, False),
    # ---------------- impactos
    "audio/omega_014/impact_dirt.wav": (s.impact("dirt"), "impact", 0.28, False),
    "audio/omega_014/impact_stone.wav": (s.impact("stone"), "impact", 0.28, False),
    "audio/omega_014/impact_metal.wav": (s.impact("metal"), "impact", 0.42, False),
    "audio/omega_014/impact_wood.wav": (s.impact("wood"), "impact", 0.28, False),
    "audio/omega_014/impact_water.wav": (s.impact("water"), "impact", 0.28, False),
    # ---------------- passos
    "audio/grass_step_1.wav": (s.footstep("grass", 0), "footstep", 0.26, False),
    "audio/grass_step_2.wav": (s.footstep("grass", 1), "footstep", 0.26, False),
    "audio/omega_014/dirt_step_1.wav": (s.footstep("dirt", 0), "footstep", 0.26, False),
    "audio/omega_014/dirt_step_2.wav": (s.footstep("dirt", 1), "footstep", 0.26, False),
    "audio/omega_014/dirt_step_3.wav": (s.footstep("dirt", 2), "footstep", 0.26, False),
    "audio/omega_014/stone_step_1.wav": (s.footstep("stone", 0), "footstep", 0.26, False),
    "audio/omega_014/stone_step_2.wav": (s.footstep("stone", 1), "footstep", 0.26, False),
    "audio/omega_014/stone_step_3.wav": (s.footstep("stone", 2), "footstep", 0.26, False),
    "audio/world_012/rock_step.wav": (s.footstep("rock", 1), "footstep", 0.26, False),
    "audio/omega_014/metal_step_1.wav": (s.footstep("metal", 0), "footstep", 0.26, False),
    "audio/omega_014/metal_step_2.wav": (s.footstep("metal", 1), "footstep", 0.26, False),
    "audio/omega_014/metal_step_3.wav": (s.footstep("metal", 2), "footstep", 0.26, False),
    "audio/wood_step_1.wav": (s.footstep("wood", 0), "footstep", 0.178, False),
    "audio/wood_step_2.wav": (s.footstep("wood", 1), "footstep", 0.188, False),
    "audio/wood_step_3.wav": (s.footstep("wood", 2), "footstep", 0.198, False),
    "audio/wood_step_4.wav": (s.footstep("wood", 3), "footstep", 0.208, False),
    "audio/water_step_1.wav": (s.footstep("water", 0), "footstep", 0.246, False),
    "audio/water_step_2.wav": (s.footstep("water", 1), "footstep", 0.262, False),
    "audio/water_step_3.wav": (s.footstep("water", 2), "footstep", 0.278, False),
    "audio/water_step_4.wav": (s.footstep("water", 3), "footstep", 0.254, False),
    # ---------------- movimento
    "audio/jump.wav": (s.jump, "movement", 0.26, False),
    "audio/land.wav": (s.land, "movement", 0.36, False),
    "audio/omega_014/crouch_cloth.wav": (s.cloth, "movement", 0.26, False),
    "audio/omega_014/slide_grass.wav": (s.slide("grass"), "movement", 0.4, False),
    "audio/omega_014/slide_dirt.wav": (s.slide("dirt"), "movement", 0.4, False),
    "audio/omega_014/slide_stone.wav": (s.slide("stone"), "movement", 0.4, False),
    "audio/omega_014/slide_metal.wav": (s.slide("metal"), "movement", 0.4, False),
    "audio/omega_014/slide_wood.wav": (s.slide("wood"), "movement", 0.4, False),
    "audio/omega_014/slide_water.wav": (s.slide("water"), "movement", 0.4, False),
    # ---------------- acertos e eliminações
    "audio/combat_011/normal.wav": (s.hit_marker("normal"), "hit marker", 0.12, False),
    "audio/combat_011/shield.wav": (s.hit_marker("shield"), "hit marker", 0.18, False),
    "audio/combat_011/elimination.wav": (s.hit_marker("elimination"), "elimination", 0.42, False),
    "audio/sfx/ui/sfx_elimination_confirm_01.wav": (s.elimination_confirm(False), "elimination", 0.76, False),
    "audio/sfx/ui/sfx_elimination_headshot_01.wav": (s.elimination_confirm(True), "elimination", 0.82, False),
    # ---------------- interface
    "audio/menu/hover.wav": (s.ui("hover"), "ui", 0.075, False),
    "audio/menu/select.wav": (s.ui("select"), "ui", 0.14, False),
    "audio/menu/confirm.wav": (s.ui("confirm"), "ui", 0.29, False),
    "audio/menu/back.wav": (s.ui("back"), "ui", 0.19, False),
    "audio/omega_014/ui_error.wav": (s.ui("error"), "ui", 0.26, False),
    "audio/omega_014/xp_gain.wav": (s.ui("xp"), "ui", 0.22, False),
    "audio/omega_014/level_up.wav": (s.ui("level_up"), "event", 1.03, False),
    "audio/omega_014/inventory_open.wav": (s.ui("inventory_open"), "ui", 0.23, False),
    "audio/omega_014/inventory_close.wav": (s.ui("inventory_close"), "ui", 0.21, False),
    "audio/lifecycle/marker.wav": (s.ui("marker"), "ui", 0.24, False),
    "audio/omega_015/spectator_switch.wav": (s.ui("spectator"), "ui", 0.21, False),
    "audio/omega_015/emote_start.wav": (s.ui("emote_start"), "ui", 0.27, False),
    "audio/omega_015/emote_stop.wav": (s.ui("emote_stop"), "ui", 0.19, False),
    # ---------------- eventos de partida
    "audio/omega_014/match_start.wav": (s.match_start, "event", 0.93, False),
    "audio/match_012/victory.wav": (s.victory, "event", 1.46, False),
    "audio/omega_014/defeat.wav": (s.defeat, "event", 1.26, False),
    "audio/omega_014/storm_warning.wav": (s.storm_warning, "event", 1.04, False),
    "audio/omega_015/storm_hit.wav": (s.storm_hit, "event", 0.36, False),
    "audio/match_012/storm_energy.wav": (s.storm_energy, "ambient loop", 2.96, True),
    # ---------------- ciclo de vida
    "audio/lifecycle/death.wav": (s.death, "event", 0.9, False),
    "audio/lifecycle/downed.wav": (s.downed, "event", 0.64, False),
    "audio/lifecycle/revive.wav": (s.revive, "event", 0.8, False),
    "audio/lifecycle/spawn.wav": (s.spawn, "event", 0.75, False),
    # ---------------- itens e consumíveis
    "audio/loot_011/drink.wav": (s.drink, "consumable", 0.64, False),
    "audio/loot_011/medkit.wav": (s.medkit, "consumable", 0.5, False),
    "audio/loot_011/shield_break.wav": (s.shield_break, "consumable", 0.48, False),
    "audio/loot_011/shield_recover.wav": (s.shield_recover, "consumable", 0.62, False),
    "audio/omega_014/shield_start.wav": (s.shield_start, "consumable", 0.5, False),
    "audio/omega_014/shield_complete.wav": (s.shield_complete, "consumable", 0.65, False),
    "audio/omega_014/heal_start.wav": (s.heal_start, "consumable", 0.5, False),
    "audio/omega_014/heal_complete.wav": (s.heal_complete, "consumable", 0.61, False),
    "audio/omega_015/consumable_start.wav": (s.consumable_start, "consumable", 0.64, False),
    "audio/omega_015/consumable_complete.wav": (s.consumable_complete, "consumable", 0.53, False),
    "audio/omega_015/environment_heal.wav": (s.environment_heal, "consumable", 0.72, False),
    "audio/loot_011/pickup.wav": (s.pickup, "loot", 0.24, False),
    "audio/omega_014/item_drop.wav": (s.item_drop, "loot", 0.28, False),
    "audio/loot_011/chest_open.wav": (s.chest_open, "loot", 0.84, False),
    "audio/loot_011/chest_hum.wav": (s.chest_hum, "ambient loop", 2.96, True),
    "audio/loot_011/grenade_throw.wav": (s.grenade_throw, "loot", 0.28, False),
    "audio/loot_011/grenade_explode.wav": (s.grenade_explode, "explosion", 1.15, False),
    # ---------------- voo
    "audio/omega_014/flight_deploy.wav": (s.flight_deploy, "movement", 0.66, False),
    "audio/world_012/glider_deploy.wav": (s.flight_deploy, "movement", 0.66, False),
    "audio/omega_014/flight_retract.wav": (s.flight_retract, "movement", 0.42, False),
    "audio/omega_014/flight_land.wav": (s.land, "movement", 0.36, False),
    "audio/omega_014/flight_ship_engine.wav": (s.ship_engine, "vehicle loop", 2.76, True),
    "audio/world_012/ship_engine.wav": (s.ship_engine, "vehicle loop", 2.96, True),
    "audio/omega_014/flight_fall_wind.wav": (s.wind("fall"), "vehicle loop", 2.76, True),
    "audio/omega_014/flight_glide_wind.wav": (s.wind("glide"), "vehicle loop", 2.76, True),
    # ---------------- mundo
    "audio/world_012/air_wind.wav": (s.wind("air"), "ambient loop", 2.96, True),
    # 0.2.1: o mar da praia vem de tools/rebirth/audio021/ocean_calm.py (laço calmo de 20 s).
    "audio/world_012/ocean_waves.wav": (s.ocean, "ambient loop", 20.0, True),
    "audio/world_012/fig_fire.wav": (s.fire_loop, "ambient loop", 2.96, True),
    "audio/omega_014/ambient_birds.wav": (s.birds, "world", 1.45, False),
    "audio/omega_014/ambient_insects.wav": (s.insects, "world", 1.1, False),
    "audio/houses/creak_1.wav": (s.creak(0), "world", 0.84, False),
    "audio/houses/creak_2.wav": (s.creak(1), "world", 0.84, False),
    "audio/omega_015/fig_hit.wav": (s.fig("hit"), "impact", 0.28, False),
    "audio/omega_015/fig_charred.wav": (s.fig("charred"), "impact", 0.28, False),
    "audio/omega_015/fig_ignited.wav": (s.fig("ignited"), "world", 0.78, False),
    # ---------------- zumbis
    "audio/zombies/idle_1.wav": (s.zombie("idle", 0), "zombie voice", 1.25, False),
    "audio/zombies/idle_2.wav": (s.zombie("idle", 1), "zombie voice", 1.55, False),
    "audio/zombies/hurt_1.wav": (s.zombie("hurt", 0), "zombie voice", 0.43, False),
    "audio/zombies/hurt_2.wav": (s.zombie("hurt", 1), "zombie voice", 0.55, False),
    "audio/zombies/death_1.wav": (s.zombie("death", 0), "zombie voice", 1.2, False),
    "audio/zombies/death_2.wav": (s.zombie("death", 1), "zombie voice", 1.45, False),
}


# Fração final do som usada para o decaimento natural (evita cortes secos no fim do arquivo).
RELEASE = {"weapon shot": 0.45, "weapon reload": 0.07, "weapon empty": 0.3, "weapon equip": 0.18,
           "hit marker": 0.35, "ui": 0.3, "footstep": 0.35, "zombie voice": 0.25, "explosion": 0.4}


def release(x: np.ndarray, fraction: float) -> np.ndarray:
    n = len(x)
    c = max(8, int(n * fraction))
    t = np.linspace(0.0, 1.0, c)
    curve = (1.0 - t) ** 2.2 * (0.5 + 0.5 * np.cos(np.pi * t))
    y = x.copy()
    y[n - c:] *= curve
    y[: dsp.samples(0.0008)] *= np.linspace(0.0, 1.0, dsp.samples(0.0008))
    return y


def _ocean_calm_021() -> tuple[np.ndarray, dict]:
    import importlib.util
    spec = importlib.util.spec_from_file_location("ocean_calm", os.path.join(os.path.dirname(__file__), "..", "audio021", "ocean_calm.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    x = module.build()
    info = {"seconds": len(x) / dsp.SR, "rate": dsp.SR, "loop": True, "category": "ambient loop"}
    info.update(dsp.stats(x))
    info["seam_delta"] = round(float(abs(x[0] - x[-1])), 6)
    info["active_rms_dbfs"] = info["rms_dbfs"]
    info["origin"] = "synth"
    return x, info


def _mystic_nature_021():
    import importlib.util
    spec = importlib.util.spec_from_file_location("mystic_nature", os.path.join(os.path.dirname(__file__), "..", "audio021", "mystic_nature.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# 0.2.1: árvore de cura, Floresta Corrompida e florestas normais (laços longos).
NATURE_021 = ["audio/world_021/heal_tree_hum.wav", "audio/world_021/corrupted_forest_night.wav", "audio/world_021/forest_day.wav"]


def _nature_021(path: str) -> tuple[np.ndarray, dict]:
    x = _mystic_nature_021().build(path)
    info = {"seconds": len(x) / dsp.SR, "rate": dsp.SR, "loop": True, "category": "ambient loop"}
    info.update(dsp.stats(x))
    info["seam_delta"] = round(float(abs(x[0] - x[-1])), 6)
    info["active_rms_dbfs"] = info["rms_dbfs"]
    info["origin"] = "synth"
    return x, info


def render(path: str) -> tuple[np.ndarray, dict]:
    if path == "audio/world_012/ocean_waves.wav":
        return _ocean_calm_021()
    if path in NATURE_021:
        return _nature_021(path)
    build, category, duration, loop = SOUNDS[path]
    seed = zlib.crc32(path.encode())
    r = dsp.Rand(seed)
    if loop:
        crossfade = 0.25
        raw = build(r, duration + crossfade)
        raw = dsp.fit(raw, duration + crossfade)
        raw = dsp.highpass(raw, 25)
        x = dsp.loop_seamless(raw, crossfade)
    else:
        raw = build(r, duration)
        x = dsp.fit(raw, duration)
        x = dsp.highpass(x, 25)
        x = dsp.fade(x, 0.0015, min(0.03, duration * 0.12))
    x = dsp.fit(x, duration)
    rms_db, ceiling = LEVEL[category]
    x = dsp.loudness(x, rms_db, ceiling)
    if not loop:
        x = release(x, RELEASE.get(category, 0.22))
    info = {"seconds": len(x) / dsp.SR, "rate": dsp.SR, "loop": loop, "category": category}
    info.update(dsp.stats(x))
    if loop:
        info["seam_delta"] = round(float(abs(x[0] - x[-1])), 6)
    return x, info


def main(argv):
    root = os.getcwd()
    if not os.path.exists(os.path.join(root, "project.godot")):
        raise SystemExit("Rode na raiz do projeto Godot (onde fica project.godot).")
    only = argv[1] if len(argv) > 1 else ""
    manifest_path = os.path.join(root, "audio", "SFX_018.json")
    manifest = {"version": "0.1.8", "generator": "tools/rebirth/audio018/build.py",
                "source": "Síntese original (ruído filtrado, síntese modal, FM, grãos, reverberação sintética). Nenhuma amostra externa.",
                "format": "PCM 16-bit mono 44100 Hz", "files": []}
    if only and os.path.exists(manifest_path):
        manifest = json.load(open(manifest_path, encoding="utf-8"))
    entries = {e["file"]: e for e in manifest.get("files", [])}
    for path in list(SOUNDS) + NATURE_021:
        if only and only not in path:
            continue
        x, info = render(path)
        target = os.path.join(root, path)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        dsp.write_wav(target, x)
        data = open(target, "rb").read()
        info.update({"file": path, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()})
        entries[path] = info
        print(f"{path:58s} {info['seconds']:.3f}s pico {info['peak_dbfs']:6.1f} rms {info['rms_dbfs']:6.1f}")
    # 0.2.1: com filtro, mantém também as entradas da 0.1.9 (tools/rebirth/audio019).
    ordered = list(SOUNDS) + NATURE_021
    manifest["files"] = [entries[p] for p in ordered if p in entries] + ([e for p, e in entries.items() if p not in ordered] if only else [])
    json.dump(manifest, open(manifest_path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(len(manifest["files"]), "sons no manifesto")


if __name__ == "__main__":
    main(sys.argv)
