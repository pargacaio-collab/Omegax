class_name GliderPalette015
extends RefCounted
## Permanent wire/save IDs. Each actor owns its three color materials.
const IDS := ["violet", "cyan", "ember", "gold", "jade", "rose", "ice", "prism"]
# Hull, powered seams, and wing/metal trim all change together.
const COLORS := {
	"violet": [Color("5828A8"), Color("C380FF"), Color("A892E0")],
	"cyan": [Color("047491"), Color("27F5FF"), Color("58BAD2")],
	"ember": [Color("A42C13"), Color("FF8C21"), Color("EF693B")],
	"gold": [Color("AA7310"), Color("FFE44B"), Color("E7C479")],
	"jade": [Color("096F40"), Color("44FF98"), Color("6DC995")],
	"rose": [Color("A51B61"), Color("FF77C3"), Color("ED9ABD")],
	"ice": [Color("B6D2E1"), Color("C2FAFF"), Color("E5F4FF")],
	"prism": [Color("152B60"), Color("45FFCE"), Color("EF65DA")],
}
const MATERIAL_SHADER := "shader_type spatial;\nuniform vec4 primary_color : source_color;\nuniform vec4 accent_color : source_color;\nuniform vec4 trim_color : source_color;\nuniform bool energy = false;\nvarying vec3 local_point;\nvoid vertex(){ local_point = VERTEX; }\nvoid fragment(){\nfloat value = max(COLOR.r,max(COLOR.g,COLOR.b));\nfloat trim = smoothstep(0.43,0.58,value);\nfloat recess = 1.0-smoothstep(0.08,0.16,value);\nfloat gradient = clamp(0.45 + local_point.x * 0.17 + local_point.z * 0.22,0.0,1.0);\nif(energy){ vec3 tint = mix(accent_color.rgb,trim_color.rgb,gradient*0.25); ALBEDO=tint; EMISSION=tint*1.05; METALLIC=0.15; ROUGHNESS=0.26; }\nelse{ vec3 hull=mix(primary_color.rgb*0.66,primary_color.rgb,clamp(value*2.5,0.0,1.0)); vec3 tint=mix(hull,trim_color.rgb,trim*0.82); ALBEDO=mix(tint,COLOR.rgb,recess*0.82); METALLIC=0.54; ROUGHNESS=0.43; }\n}"
static var _shader: Shader

static func canonical(id: String) -> String:
	return id if id in IDS else "violet"

static func apply(glider: Node3D, id: String) -> void:
	if not is_instance_valid(glider): return
	var selected := canonical(id)
	if str(glider.get_meta("glider_color", "")) == selected: return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = MATERIAL_SHADER
	var materials: Array[ShaderMaterial] = []
	for energy in [false, true]:
		var material := ShaderMaterial.new()
		material.shader = _shader
		material.set_shader_parameter("primary_color", COLORS[selected][0])
		material.set_shader_parameter("accent_color", COLORS[selected][1])
		material.set_shader_parameter("trim_color", COLORS[selected][2])
		material.set_shader_parameter("energy", energy)
		materials.append(material)
	for node in glider.find_children("*", "MeshInstance3D", true, false):
		var energy: bool = bool(node.get_meta("glider_energy", false))
		node.material_override = materials[1 if energy else 0]
	glider.set_meta("glider_color", selected)
