extends SceneTree
var checks := 0
var failures: Array[String] = []
func verify(ok: bool, note: String):
	checks+=1
	if not ok: failures.append(note)
func _initialize(): call_deferred("run")
func tap(launcher, control):
	var at: Vector2 = control.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = at
		event.pressed = down
		launcher._input(event)
	await process_frame
func run():
	load("res://scripts/profile_009.gd").create_nick("Touch016")
	var launcher = load("res://scripts/launcher.gd").new()
	root.add_child(launcher)
	await process_frame
	await process_frame
	launcher.open_online_lobby()
	var panel = launcher._online_panel
	panel._select_mode("direct")
	panel._select_game_mode("pvp")
	await process_frame
	await tap(launcher,panel._pvp_open)
	verify(panel._pvp_dialog.visible,"touchopensPvP")
	verify(panel.get_active_dialog() == panel._pvp_dialog,"activePvP")
	var options = panel._pvp_options
	var count_before = options._capacity.selected
	await tap(launcher,options._capacity.get_controls()[0])
	verify(options._capacity.selected != count_before,"touchchangesPvPcapacity")
	var controls = panel._pvp_dialog.get_controls()
	await tap(launcher,controls[0])
	verify(not panel._pvp_dialog.visible,"touchclosesPvP")
	await tap(launcher,panel.network_diagnostics_button)
	verify(panel._diagnostics_dialog.visible,"touchdiagnostics")
	verify(not panel.network_diagnostics_label.text.is_empty(),"actualdiagnostics")
	await tap(launcher,panel._diagnostics_dialog.get_controls()[0])
	verify(not panel._diagnostics_dialog.visible,"touchclosesdiagnostics")
	var party = [{"id":1,"nick":"Own","skin":"mr_shadow","level":2},{"id":2,"nick":"Peer","skin":"kuro","level":3}]
	for page in ["online","locker","play","online","settings","online"]:
		launcher._show_page(page)
		if page=="online": launcher._shared_preview.set_party(party,1,1)
		await process_frame
		await process_frame
	verify(launcher._shared_preview._party.size()==2 or launcher._shared_preview._party.size()==1,"partyafterreparent")
	launcher.queue_free()
	await process_frame
	await create_timer(.5).timeout
	print("ONLINE_TOUCH016 ",checks-failures.size(),"/",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
