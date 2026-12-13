extends SceneTree
## Real saved settings and live Engine/DisplayServer state; no FPS claims for mobile hardware.
const Settings = preload("res://scripts/user_settings.gd")
const Pause = preload("res://scripts/pause_menu_009.gd")
var checks := 0
var failures := 0
var vsync_switching_supported := false
func _initialize() -> void: call_deferred("run")
func check(ok: bool, caption: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(caption)
func run() -> void:
	if "--reload" in OS.get_cmdline_user_args():
		check(int(Settings.get_value("fps_limit")) == 0, "Unlimited survives a fresh process")
		check(not bool(Settings.get_value("vsync")), "VSync off survives a fresh process")
		Settings.apply_display()
		check(Engine.max_fps == 0, "Fresh startup applies saved unlimited cap")
	else:
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
			var can_enable := DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_ENABLED
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			vsync_switching_supported = can_enable and DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED
			if not vsync_switching_supported:
				print("VSync switching unsupported by this driver; preference and application requests verified, refresh policy requires device validation.")
		var physics_hz := Engine.physics_ticks_per_second
		var max_steps := Engine.max_physics_steps_per_frame
		for quality in ["economy", "balanced", "high", "ultra"]:
			set_meta("graphics_quality", quality)
			for cap in Settings.FPS_LIMITS:
				for sync in [false, true]:
					check(Settings.set_value("fps_limit", cap) == OK, "Save FPS cap")
					check(Settings.set_value("vsync", sync) == OK, "Save independent VSync")
					Settings.apply_display()
					check(Engine.max_fps == cap, quality + " preserves selected cap " + str(cap))
					check(Engine.physics_ticks_per_second == physics_hz and Engine.max_physics_steps_per_frame == max_steps, "FPS selection preserves simulation cadence")
					check(str(get_meta("graphics_quality")) == quality, "FPS selection preserves graphics quality")
					if vsync_switching_supported:
						check(DisplayServer.window_get_vsync_mode() == (DisplayServer.VSYNC_ENABLED if sync else DisplayServer.VSYNC_DISABLED), "Window applies live VSync")
		Settings.set_value("fps_limit", -45)
		check(Engine.max_fps == 60, "Invalid cap safely falls back to 60")
		Settings.set_value("fps_limit", "garbage")
		check(Engine.max_fps == 60, "Malformed cap cannot silently select unlimited")
		var menu := Pause.new()
		var column := VBoxContainer.new()
		menu.add_child(column)
		menu._build_display_controls(column)
		var choice: Node = column.get_node("FrameRateLimit016")
		choice.select(3)
		choice._step(1)
		check(Engine.max_fps == 0, "Real in-game choice applies unlimited immediately")
		choice._step(-1)
		check(Engine.max_fps == 120, "Real in-game choice applies 120 immediately")
		var sync_toggle: CheckBox = column.get_node("VSync016")
		sync_toggle.button_pressed = false
		check(not bool(Settings.get_value("vsync")), "Real in-game VSync toggle saves immediately")
		menu.free()
		Settings.set_value("fps_limit", 0)
		Settings.set_value("vsync", false)
		var config := ConfigFile.new()
		check(config.load(Settings.PATH) == OK, "Settings written to existing profile file")
		check(config.get_value("settings", "fps_limit", -1) == 0 and config.get_value("settings", "vsync", true) == false, "On-disk cap and VSync are independent")
	print("DISPLAY_SETTINGS_016 ", checks - failures, "/", checks, " backend=", DisplayServer.get_name(), " physics_hz=", Engine.physics_ticks_per_second, " vsync_switching_supported=", vsync_switching_supported)
	quit(1 if failures else 0)
