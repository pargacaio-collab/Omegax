extends SceneTree
## Verify actual material volumes across the entire breech: no AABB-only contact assertions.
const Gun = preload("res://scripts/simple_gun.gd")
var checks := 0
var failures := 0
var pieces: Dictionary = {}
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func prepare(parts: Array) -> void:
	pieces.clear()
	for part in parts:
		var transform := Transform3D(Basis.from_euler(part[4]),part[3])
		var faces: PackedVector3Array = part[1].get_faces()
		for n in faces.size(): faces[n] = transform * faces[n]
		pieces[str(part[0])] = {"faces":faces,"bounds":transform * part[1].get_aabb()}
func inside(label: String, at: Vector3) -> bool:
	var piece: Dictionary = pieces[label]
	if not piece.bounds.has_point(at): return false
	var faces: PackedVector3Array = piece.faces
	var hits: Array[float] = []
	var direction := Vector3(.8131,.3197,.4861).normalized()
	for n in range(0,faces.size(),3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(at,direction,faces[n],faces[n+1],faces[n+2])
		if hit == null: continue
		var distance: float = at.distance_to(hit)
		var duplicate := false
		for previous in hits:
			if absf(previous-distance) < .000001: duplicate = true; break
		if not duplicate: hits.append(distance)
	return hits.size() % 2 == 1
func overlap(a: String, b: String, center: Vector3, spread := Vector3(.035,.035,.035)) -> bool:
	for x in [-.75,-.25,.25,.75]:
		for y in [-.75,-.25,.25,.75]:
			for z in [-.75,-.25,.25,.75]:
				var point := center + spread * Vector3(x,y,z)
				if inside(a,point) and inside(b,point): return true
	# Narrow annular walls can fall between a Cartesian grid's sample rows.
	for radius in [.017,.0195,.022,.024,.027,.029,.032,.036,.041]:
		for angle_index in 12:
			var angle := TAU * (float(angle_index) + .173) / 12.0
			for dz in [-.5,0.0,.5]:
				var point := center + Vector3(cos(angle)*radius,sin(angle)*radius,dz*spread.z)
				if inside(a,point) and inside(b,point): return true
	return false
func run() -> void:
	Gun._prepare_resources()
	for id in ["rifle","smg","shotgun","sniper","heavy"]:
		prepare(Gun._shared_meshes[id])
		var front: float = pieces.Receiver.bounds.position.z
		var bore := .025 if id == "shotgun" else .016
		var radius := .032 if id == "shotgun" else (.029 if id == "sniper" else (.027 if id == "heavy" else .023))
		var midwall := (bore + radius) * .5
		var muzzle: Vector3 = Gun._muzzle_offset(id)
		check(overlap("Receiver","Barrel",Vector3(0,.09,front+.05)),id+": barrel seats inside the real receiver solid")
		check(overlap("Receiver","BarrelSocket",Vector3(0,.09,front+.035)),id+": chamber seats inside the real receiver solid")
		check(overlap("BarrelSocket","Barrel",Vector3(0,.09,front-.025)),id+": chamber and barrel have positive wall-volume intersection")
		check(overlap("Barrel","MuzzleBrake",Vector3(0,.09,muzzle.z+.035),Vector3(.044,.044,.008)),id+": muzzle brake positively overlaps the barrel wall")
		var holes := 0
		for station in 161:
			var z := lerpf(front+.065,muzzle.z+.006,float(station)/160.0)
			for angle_index in 8:
				var angle := TAU*(float(angle_index)+.137)/8.0
				var at := Vector3(cos(angle)*midwall,.09+sin(angle)*midwall,z)
				if not (inside("Receiver",at) or inside("BarrelSocket",at) or inside("Barrel",at) or inside("MuzzleBrake",at)): holes += 1
		check(holes == 0,id+": all eight material-wall tracks stay continuous along161axial stations (%d gaps)"%holes)
		var axis := Vector3(0,.09,muzzle.z+.01)
		check(not inside("MuzzleBrake",axis),id+": intentional muzzle bore remains genuinely open")
	print("Weapon solid connections P2: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
