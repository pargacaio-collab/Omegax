extends SceneTree
## Regras reais, sem UI e sem resultados de combate fornecidos pelo cliente.
const Catalog = preload("res://scripts/item_catalog_011.gd")
const Inventory = preload("res://scripts/inventory_011.gd")
const Authority = preload("res://scripts/stage_authority_011.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(value: bool, caption: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(caption)


func _run() -> void:
	var inventory := Inventory.new()
	check(inventory.slots.size() == 6 and inventory.has_weapon("rifle") and inventory.has_weapon("melee"),"Inventário mantém seis slots e as armas iniciais reais.")
	var copy := inventory.snapshot()
	copy[1].count = 800
	check(int(inventory.slots[1].count) == 1,"Snapshots públicos não alteram o estado autoritativo.")
	check(inventory.add_item(Catalog.make_stack("mini_shield",5)).ok,"Mini escudos entram em uma pilha real.")
	check(inventory.add_item(Catalog.make_stack("mini_shield",5)).accepted == 5,"Pilhas excedentes ocupam outro slot livre.")
	check(inventory.slots[2].count == 6 and inventory.slots[3].count == 4,"Limite de seis minis é aplicado por slot.")
	inventory.add_item(Catalog.make_stack("medkit",3))
	inventory.add_item(Catalog.make_stack("grenade",6))
	check(not inventory.add_item(Catalog.make_stack("sniper")).ok,"Inventário cheio não descarta armas por acidente.")
	var swap: Dictionary = inventory.add_item(Catalog.make_stack("sniper"),4,true)
	check(swap.ok and swap.dropped.id == "medkit" and inventory.slots[4].id == "sniper","Troca explícita devolve a pilha substituída para cair no chão.")
	check(not inventory.move(-1,2) and inventory.move(4,3),"Arrastar valida índices e troca os itens.")
	check(inventory.take_ammo("rifle",100) == 90 and inventory.take_ammo("rifle",10) == 0,"Recarga retira munição finita do calibre correto.")
	check(inventory.add_item(Catalog.make_stack("ammo_medium",30)).accepted == 30 and inventory.reserves.medium == 30,"Munição coletada alimenta a reserva, sem ocupar o hotbar.")
	check(Catalog.ammo_for_weapon("shotgun") == "shells" and Catalog.ammo_for_weapon("heavy") == "belt","Calibres distinguem as armas existentes.")
	check(not Catalog.can_use("mini_shield",100,50) and Catalog.can_use("mini_shield",100,49),"Mini só pode ser iniciado abaixo de cinquenta.")
	check(Catalog.apply_consumable("mini_shield",75,40).shield == 50,"Mini respeita teto cinquenta.")
	check(Catalog.apply_consumable("big_shield",75,90).shield == 100,"Escudo grande respeita teto cem.")
	var healed := Catalog.apply_consumable("medkit",25,30)
	check(healed.health == 100 and healed.shield == 30,"Kit recupera apenas HP.")
	var rules := Authority.new()
	var points: Array = []
	for index in 12: points.append(Vector3(index*4,0,-4))
	rules.configure(1101,"zombies",points,func(_x,_z): return 0.0)
	var state := {"health":100,"shield":0,"alive":true,"position":Vector3.ZERO}
	rules.ensure_player(7,state)
	var first: Dictionary = rules.chests.values()[0]
	state.position = first.position + Vector3(20,0,0)
	check(not rules.action(7,{"type":"open_chest","id":first.id},0).ok,"Baú não abre a distância.")
	state.position = first.position + Vector3(0,0,1)
	check(rules.action(7,{"type":"open_chest","id":first.id},0).ok,"Baú alcançável abre e sorteia loot autoritativo.")
	check(first.opened and rules.drops.size() == 4,"Baú aberto fica aberto e gera arma, recurso, consumível e munição.")
	check(not rules.action(7,{"type":"open_chest","id":first.id},0.5).ok,"Mesmo baú não pode ser saqueado duas vezes.")
	var drop: Dictionary = rules.drops.values()[0]
	state.position = drop.position
	check(not rules.action(7,{"type":"pickup","id":drop.id},0.2).ok,"Loot respeita o curto tempo da animação de queda.")
	check(rules.action(7,{"type":"pickup","id":drop.id},0.5).ok,"Item é coletado a curta distância após a queda.")
	check(not rules.drops.has(drop.id),"Item coletado deixa de existir no chão, sem duplicação.")
	var owned: RefCounted = rules.inventories[7]
	owned.add_item(Catalog.make_stack("mini_shield",3))
	var mini: int = owned.find_item("mini_shield")
	check(rules.action(7,{"type":"use","slot":mini},1.0).ok,"Uso de mini começa sem conceder escudo antecipadamente.")
	rules.step(0.1,2.9)
	check(state.shield == 0,"Escudo não é aplicado antes da conclusão.")
	var completed := rules.step(0.1,3.1)
	check(state.shield == 25 and owned.slots[mini].count == 2 and completed[0].kind == "consume_completed","Conclusão consome exatamente uma unidade e aplica vinte e cinco.")
	rules.action(7,{"type":"use","slot":mini},4.0)
	state.position += Vector3(1,0,0)
	rules.step(0.1,6.1)
	check(not rules.actions.has(7) and state.shield == 25 and owned.slots[mini].count == 2,"Movimento cancela consumo sem gastar item.")
	rules.action(7,{"type":"use","slot":mini},7.0)
	var damage := rules.apply_damage(7,35)
	check(damage.shield_damage == 25 and damage.health_damage == 10 and damage.shield_broken,"Dano quebra o escudo antes de atingir HP.")
	check(state.health == 90 and state.shield == 0 and not rules.actions.has(7),"Dano modifica a referência original e interrompe uso.")
	owned.add_item(Catalog.make_stack("medkit",1))
	var medkit: int = owned.find_item("medkit")
	rules.action(7,{"type":"use","slot":medkit},8.0)
	state.damage_revision += 1
	rules.step(0.1,17.0)
	check(state.health == 90 and owned.find_item("medkit") == medkit,"Revisão de dano externa também cancela kits.")
	owned.add_item(Catalog.make_stack("grenade",2))
	check(not rules.action(7,{"type":"throw_grenade","direction":[0,0,0]},18.0).ok,"Servidor rejeita arremesso sem direção válida.")
	var tossed: Dictionary = rules.action(7,{"type":"throw_grenade","direction":[1,0,0]},18.0)
	check(tossed.ok and rules.grenades.size() == 1,"Arremesso retira uma granada da pilha e cria projétil.")
	var grenade: Dictionary = rules.grenades.values()[0]
	var previous: Vector3 = grenade.position
	rules.step(0.1,18.1)
	check((grenade.position as Vector3).x > previous.x and (grenade.velocity as Vector3).y < 4.5,"Projétil progride com velocidade e gravidade.")
	var exploded := rules.step(0.1,21.1)
	check(rules.grenades.is_empty() and exploded[0].kind == "explosion" and exploded[0].owner == 7,"Fusível gera um evento de área autoritativo e remove o projétil.")
	var external := rules.snapshot(7)
	external.inventory.clear()
	external.reserves.medium = 99999
	check(rules.inventories[7].slots.size() == 6 and rules.inventories[7].reserves.medium < 99999,"Snapshot de rede não expõe referências mutáveis.")
	check(not rules.action(7,{"type":"pickup","id":[]},22.0).ok,"Ação malformada é rejeitada sem converter arrays em índices.")
	var blocked := Authority.new()
	blocked.configure(1101,"zombies",points,func(_x,_z): return 0.0,func(from,to): return {"position":from.lerp(to,0.5),"normal":Vector3.BACK})
	blocked.ensure_player(7,state)
	var chest: Dictionary = blocked.chests.values()[0]
	state.position = chest.position + Vector3(0,0,1)
	check(not blocked.action(7,{"type":"open_chest","id":chest.id},0.0).ok,"Parede bloqueia interação mesmo dentro do raio.")
	var twin := Authority.new()
	twin.configure(1101,"zombies",points,func(_x,_z): return 0.0)
	check(twin.chests.keys() == rules.chests.keys(),"Mesma semente reproduz a distribuição de baús.")
	print("Loot e consumíveis 0.1.1: ",_checks-_failures,"/",_checks," verificações aprovadas.")
	quit(1 if _failures else 0)
