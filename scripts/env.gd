extends Node3D
## 背景：影廳（全部由烘焙光照的場景畫）或 Quest 通透模式（看到真實房間，只留銀幕與桌子）。

var mode := ""
var we: WorldEnvironment
var env: Environment
var sun: DirectionalLight3D


func _ready() -> void:
	we = WorldEnvironment.new()
	env = Environment.new()
	we.environment = env
	add_child(we)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.002, 0.003, 0.006)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.5, 0.45)
	env.ambient_light_energy = 0.5
	sun = DirectionalLight3D.new()        # 只照小道具（機械臂、杯子、虛擬手機）
	sun.rotation_degrees = Vector3(-58, 28, 0)
	sun.light_energy = 0.55
	sun.light_color = Color(1.0, 0.9, 0.78)
	add_child(sun)


func set_passthrough(on: bool) -> void:
	if on and not App.pass_allowed():
		return
	App.settings.env = "passthrough" if on else "hall"
	App.save()
	apply(App.settings.env)


func is_passthrough() -> bool:
	return mode == "passthrough"


func apply(m: String) -> void:
	if m != "passthrough" or not App.xr or not App.pass_allowed():
		m = "hall"
	App.passthrough = false
	if App.xr:
		var xri: XRInterface = XRServer.find_interface("OpenXR")
		if m == "passthrough" and xri and XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND in xri.get_supported_environment_blend_modes():
			xri.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
			App.passthrough = true
		elif xri:
			xri.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_OPAQUE
		if m == "passthrough" and not App.passthrough:
			m = "hall"                        # 這台頭盔不支援通透
	mode = m
	get_viewport().transparent_bg = App.passthrough
	env.background_color = Color(0, 0, 0, 0) if App.passthrough else Color(0.002, 0.003, 0.006)
	if App.main and App.main.stage:
		App.main.stage.passthrough_changed()
