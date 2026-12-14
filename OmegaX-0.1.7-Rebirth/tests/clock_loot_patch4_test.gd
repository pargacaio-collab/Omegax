extends SceneTree
## Autoridade e apresentação do ciclo; amostra de loot usa abertura real de baús.
const Clock = preload("res://network/match_clock_011.gd")
const TimeRules = preload("res://scripts/time_rules_011.gd")
const Stage = preload("res://scripts/stage_authority_011.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(value: bool, label: String) -> void:
 checks += 1
 if not value: failures += 1; push_error(label)
func run() -> void:
 var periods := {}
 var starts: Array = []
 for index in 30:
  var clock := Clock.new()
  clock.start(10.0,7004+index,"battle_royale")
  var initial: Dictionary = clock.snapshot(10.0)
  periods[initial.initial_hours] = true
  if index < 5: starts.append(initial.initial_hours)
  check(initial.cycle_seconds == 540.0 and initial.initial_hours in Clock.START_HOURS,"Horário BR automático válido, ciclo9min")
  var later: Dictionary = clock.snapshot(145.0)
  check(is_equal_approx(later.hours,fposmod(initial.initial_hours+6.0,24.0)),"Ciclo avança6horas em135segundos sem reset")
  clock.start(500.0,9999,"zombies")
  check(clock.snapshot(145.0) == later,"Reabrir menus não sorteia hora nem velocidade novamente")
 check(periods.size() >= 4,"Partidas independentes incluem manhã/entardecer/noite")
 for mode in ["explore","pvp","zombies"]:
  var clock := Clock.new(); clock.start(0.0,7404,mode)
  check(clock.cycle_seconds==1200.0,"Ciclo anterior preservado fora do BR: "+mode)
 check(TimeRules.can_choose_time("zombies",false) and not TimeRules.can_choose_time("battle_royale",false),"SomenteZumbioffline mantém escolha manual")
 check(TimeRules.initial_hours("zombies",false,21.0)==21.0,"Preferência manual do Zumbi preservada")
 var sky := AtmosphereScript.new();root.add_child(sky)
 sky.apply_network_clock({"hours":17.75,"cycle_seconds":540.0,"cycle_enabled":true})
 sky._built=true
 # Simulação do render usa passos curtos, igual ao controlador da cena.
 for index in 1350: sky._process(.1)
 check(absf(sky.get_time_of_day()-23.75)<.01,"Iluminação passa doentardecerpara noite comvelocidade autoritativa")
 sky.apply_network_clock({"hours":23.99,"cycle_seconds":540.0,"cycle_enabled":true})
 for index in 100: sky._process(.1)
 check(sky.get_time_of_day()<1.0,"Ciclo noturno cruza meia-noite suavemente")
 sky.queue_free();await process_frame
 var stage := Stage.new()
 stage.configure(4404,"battle_royale",[Vector3.ZERO],func(_x,_z):return 0.0)
 stage.ensure_player(2,{"alive":true,"health":100,"shield":0,"damage_revision":0,"position":Vector3.ZERO})
 stage.chests={1:{"id":1,"position":Vector3.ZERO,"opened":false}}
 # 0.1.9: nove tipos equiprováveis (DMR, escopeta tática e SMG compacta entraram).
 var counts := {"rifle":0,"smg":0,"shotgun":0,"sniper":0,"heavy":0,"melee":0,"dmr":0,"tactical_shotgun":0,"compact_smg":0}
 var usable := true
 for index in 10000:
  stage.chests[1].opened=false;stage.drops.clear()
  var opened: Dictionary = stage.action(2,{"type":"open_chest","id":1},float(index))
  usable=usable and bool(opened.get("ok",false)) and stage.drops.size()==4
  if not stage.drops.is_empty(): counts[stage.drops.values()[0].item]+=1
 check(usable,"10000baús reais geram arma, recursos e munição válida")
 var balanced := true
 for amount in counts.values(): balanced = balanced and absf(float(amount)-10000.0/9.0)<190.0
 check(balanced,"Armas de fogo e faca têm seleção principal uniforme")
 check(counts.size()==9 and counts.melee>0,"Faca é um item coletável da mesma seleção dos cinco tipos de arma")
 check(Items.CHEST_WEIGHTS.sniper==Items.CHEST_WEIGHTS.melee and Items.CHEST_WEIGHTS.heavy==Items.CHEST_WEIGHTS.rifle,"Seleção secundária também mantém pesos iguais das armas")
 print("PATCH4_CLOCK_STARTS ",starts," all_periods=",periods.keys())
 print("PATCH4_WEAPON_SELECTION ",JSON.stringify(counts))
 print("Clock/loot Patch4: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
