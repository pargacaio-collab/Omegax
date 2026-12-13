extends SceneTree
## Decode and mix every actual shipped SFX through Godot's audio server.
## Dummy output is machine verification, never a claim of subjective audition.
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://audio/ORIGINAL_SFX_015.json"))
	var entries: Array = manifest.files
	if "--wood-only" in OS.get_cmdline_user_args():
		entries = entries.filter(func(entry: Dictionary) -> bool: return str(entry.file).begins_with("audio/wood_step_"))
	if "--water-only" in OS.get_cmdline_user_args():
		entries = entries.filter(func(entry: Dictionary) -> bool: return str(entry.file).begins_with("audio/water_step_"))
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, &"SFX015RenderTest")
	AudioServer.set_bus_send(bus, &"Master")
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 0.4
	AudioServer.add_bus_effect(bus, capture)
	var player := AudioStreamPlayer.new()
	player.bus = &"SFX015RenderTest"
	root.add_child(player)
	await process_frame
	var energy_min := 1.0
	var energy_max := 0.0
	for entry in entries:
		var stream := load("res://" + str(entry.file)) as AudioStreamWAV
		check(stream != null and stream.mix_rate == int(entry.get("rate",22050)) and not stream.stereo, "PCM imports: " + str(entry.file))
		if stream == null: continue
		check(absf(stream.get_length() - float(entry.seconds)) < .001, "Imported duration: " + str(entry.file))
		player.stop()
		# Drain the preceding playback command before clearing the capture. The
		# dummy driver's mixer runs on its own clock, independently of render FPS.
		await create_timer(.045).timeout
		capture.clear_buffer()
		# 0.1.7: a fixed wait could still capture the previous stream's tail
		# summed with this one (0.1.6 already measured 0.94 here for a 0.68 file).
		# Wait until the bus is actually silent; the per-file thresholds are unchanged.
		for _attempt in 20:
			await create_timer(.03).timeout
			var tail := capture.get_buffer(capture.get_frames_available())
			var loud := 0.0
			for frame in tail:
				loud = maxf(loud, maxf(absf(frame.x), absf(frame.y)))
			if loud < .001:
				break
		capture.clear_buffer()
		player.stream = stream
		player.play()
		await create_timer(.21).timeout
		var frames := capture.get_buffer(capture.get_frames_available())
		var energy := 0.0
		var peak := 0.0
		for frame in frames:
			energy += frame.length_squared()
			peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
		var rms := sqrt(energy / maxf(1.0, frames.size() * 2.0))
		check(frames.size() > 200 and rms > .005 and peak < .95, "Actual decoded mixer energy: " + str(entry.file) + " frames=" + str(frames.size()) + " rms=" + str(rms) + " peak=" + str(peak))
		energy_min = minf(energy_min, rms)
		energy_max = maxf(energy_max, rms)
	player.stop()
	player.stream = null
	await create_timer(.1).timeout
	player.queue_free()
	AudioServer.remove_bus(bus)
	capture = null
	await process_frame
	print("Audio render 0.1.5: ", checks - failures, "/", checks, "; ", entries.size(), " actual streams; RMS range ", energy_min, "..", energy_max)
	call_deferred("quit", 1 if failures else 0)
