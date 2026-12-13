extends SceneTree
## Interoperabilidade do cliente Godot com o serviço Node de produção.
var checks := 0
var failures := 0
var session: Node
var rejected := false
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1;push_error(label)
func wait_for(callback: Callable, timeout := 14.0) -> bool:
	var until := Time.get_ticks_msec()+int(timeout*1000)
	while Time.get_ticks_msec()<until:
		if bool(callback.call()): return true
		await create_timer(.03).timeout
	return false
func self_state() -> Dictionary:
	for value in session.get_battle_state().get("participants",[]):
		if int(value.id)==int(session.peer_id): return value
	return {}
func run() -> void:
	session=root.get_node("Session");session.set_game_mode("battle_royale")
	session.set_battle_options({"bot_count":1,"difficulty":"normal","max_players":2})
	session.set_local_profile({"nick":"Bridge012","profile_id":"bridge_qa_012","skin":"maino","emote":"shuffle_011"})
	session.stage_event_received.connect(func(data: Dictionary):
		if data.get("kind","")=="action_rejected": rejected=true)
	check(session.connect_and_create()==OK,"Cliente Godot inicia WebSocket no serviço Node.")
	if not await wait_for(func():return session.is_in_room()):
		check(false,"Servidor confirmou protocolo e capacidades012.");finish();return
	check(session.game_mode=="battle_royale","Sala Node usa o modo Battle Royale.")
	session.start_match();check(await wait_for(func():return session.match_running and session.get_battle_state().get("total",0)==2),"Node iniciou humano e bot no mesmo domínio.")
	check(self_state().get("skin","")=="maino","Skin equipada permanece idêntica no Node e Godot.")
	check(session.last_states.size()==1,"Bots são apresentados pelo snapshot BR sem duplicar avatares humanos.")
	check(not bool(session.last_states.get(session.peer_id,{}).get("can_respawn",true)),"Contrato de morte BR informa explicitamente ausência de renascimento.")
	check(float(self_state().get("position",[0,0,0])[1])>100,"Cliente recebe nave com altitude integral.")
	check(await wait_for(func():return session.local_weapon_id=="" and session.get_stage_state().get("inventory",[]).all(func(slot: Dictionary):return slot.is_empty())),"Início desarmado usa slots vazios e munição zero.")
	check(session.get_world_state().get("figs",[]).size()==6,"Estado ambiental Node é compatível com fachada Godot.")
	check(session.get_battle_state().get("flight_config",{}).has("gravity"),"Configuração de voo possui o contrato compartilhado.")
	var clock: Dictionary=session.get_match_clock();session._send({"type":"set_time","hours":3})
	await create_timer(.2).timeout;check(is_equal_approx(float(clock.initial_hours),float(session.get_match_clock().initial_hours)),"Cliente não altera o horário autoritativo.")
	session.request_stage_action({"type":"pickup","id":999999})
	check(await wait_for(func():return rejected),"Item inexistente não é concedido por pedido do cliente.")
	check(await wait_for(func():return bool(session.get_battle_state().get("route",{}).get("jump_enabled",false))),"Contagem de salto segue no serviço dedicado.")
	session.send_battle_action({"type":"jump"});check(await wait_for(func():return self_state().get("flight_state","")=="fall"),"Ação de salto atravessa JSON até a autoridade Node.")
	session.send_battle_action({"type":"steer","direction":[.5,0]});session.send_battle_action({"type":"glider","enabled":true})
	check(await wait_for(func():return self_state().get("flight_state","")=="glide"),"Planador Node replica estado correto ao Godot.")
	var before:=float(session.get_match_clock().elapsed);await create_timer(.3).timeout
	check(float(session.get_match_clock().elapsed)>before,"Relógio continua enquanto interface permanece aberta.")
	finish()
func finish() -> void:
	print("WebSocket Godot/Node012: ",checks-failures,"/",checks," verificações aprovadas.")
	session.leave_room();await create_timer(.2).timeout;quit(1 if failures else 0)
