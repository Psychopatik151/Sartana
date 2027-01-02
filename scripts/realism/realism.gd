class_name Realism
extends Node3D
## Реалистичная картинка поверх прежней: материалы PBR, отражения, мелочи на улицах, свечение, дымка и цвет.
## Файлы карты не меняются: всё включается в игре и так же выключается. F6 листает варианты и прежний вид.

## Вид целиком. sun, shade, haze: во сколько раз сильнее солнце, свет неба и дымка. grade: тени, середина и света.
const LOOKS: Array[Dictionary] = [
	{"title": "как было"},
	{"title": "летний день", "tone": 3, "exposure": 0.87, "agx": 1.0, "contrast": 1.0, "saturation": 1.04, "sun": 2.05, "shade": 0.95, "haze": 0.9,
		"top": Color(0.15, 0.35, 0.67), "horizon": Color(0.78, 0.82, 0.85), "gap": 0.045,
		"grade": [Color(0.006, 0.01, 0.018), Color(0.5, 0.5, 0.497), Color(1.0, 0.995, 0.975)], "vignette": 0.1, "grain": 0.0},
	{"title": "кино", "tone": 3, "exposure": 0.98, "agx": 1.0, "contrast": 1.05, "saturation": 0.98, "sun": 2.7, "shade": 0.55, "haze": 1.5,
		"top": Color(0.1, 0.27, 0.52), "horizon": Color(0.74, 0.76, 0.74), "gap": 0.03,
		"grade": [Color(0.0, 0.016, 0.034), Color(0.515, 0.5, 0.475), Color(1.0, 0.97, 0.9)], "vignette": 0.28, "grain": 0.01},
	{"title": "нулевые", "tone": 2, "exposure": 1.0, "agx": 1.0, "contrast": 1.0, "saturation": 0.72, "sun": 1.9, "shade": 0.66, "haze": 2.2,
		"top": Color(0.25, 0.37, 0.5), "horizon": Color(0.8, 0.78, 0.7), "gap": 0.0,
		"grade": [Color(0.03, 0.034, 0.026), Color(0.505, 0.5, 0.455), Color(0.985, 0.965, 0.88)], "vignette": 0.2, "grain": 0.016},
]
const FOLDER := "res://assets/realism/"
const MATERIALS := "res://assets/materials/"

## Материалы: [имя файла, карта, нормаль или "", шероховатость, металл, блеск]. Карта даёт затенение, шероховатость и металл по точкам.
## У краски и камня металл 0, у голого железа 1, промежуточных в жизни не бывает.
const PBR := [
	["brick_red brick_white brick_yellow brick_cream", "brick", "", 1.0, 0.0, 0.4],
	["concrete kerb_grey kerb_white slate_plain roof_bitumen memorial_stone plinth_grey floor_concrete", "concrete", "", 1.0, 0.0, 0.35],
	["concrete_old concrete_old_grey shed_wall whitewash_old", "concrete_old", "", 1.0, 0.0, 0.3],
	["plaster_blue plaster_cream plaster_green plaster_pink plaster_white plaster_yellow sparta_wall sparta_blue sparta_mint", "plaster", "", 1.0, 0.0, 0.35],
	["facade_school school_maroon", "facade_school", "facade_school", 1.0, 0.0, 0.35],
	["slate school_slate school_roof_hall museum_roof", "slate", "", 1.0, 0.0, 0.35],
	["wood_dark wood_light wood_green wood_blue wood_worn_green", "wood", "", 1.0, 0.0, 0.4],
	["tile_entrance", "tiles", "", 0.5, 0.0, 0.5],
	["paving paving_grey", "paving_hex", "paving_hex", 1.0, 0.0, 0.45],
	["asphalt asphalt_patch asphalt_dark gravel sand", "asphalt", "", 1.0, 0.0, 0.35],
	["asphalt_worn", "asphalt_worn", "", 1.0, 0.0, 0.4],
	["asphalt_walk", "asphalt_walk", "", 1.0, 0.0, 0.4],
	["bark", "bark", "", 1.0, 0.0, 0.2],
	["roof_metal_red roof_metal_green roof_metal_brown museum_metal", "ribs", "", 0.85, 0.0, 0.5],
	["worn_metal metal_worn worn_blue_rusty", "worn_metal", "", 1.0, 0.0, 0.5],
	["paint_white paint_blue paint_green paint_red paint_black paint_yellow paint_teal metal_dark metal_blue metal_green metal_brown sign_blue sign_blue_dark sign_cream sign_red sign_teal bump_yellow bump_black pitch_green", "paint", "paint", 0.95, 0.0, 0.5],
	["metal_grey sheet_zinc", "metal", "paint", 1.0, 1.0, 0.5],
	["car_chrome car_rim car_metal sparta_gold", "metal", "", 0.5, 1.0, 0.5],
	["glass sparta_glass pane", "glass", "glass", 1.0, 0.0, 0.75],
	["car_seat car_seat_brown sparta_cushion sparta_pillow sparta_fabric curtain flag_blue flag_yellow sparta_tent", "fabric", "fabric", 1.0, 0.0, 0.2],
]
## Дороги, на которых собираются лужи.
const WET := ["asphalt_street", "asphalt", "asphalt_worn", "asphalt_walk", "asphalt_patch", "asphalt_dark", "asphalt_broken", "paving", "paving_grey"]
const IN_PROBE := 1 << 10  # слой того, что видно в отражениях стёкол: дома и земля, без травы и мелочей
const PROBES := [[Vector3(360, 21, 310), Vector3(130, 30, 130)]]
const WINDOW_LIGHT := [Color(1.0, 0.72, 0.4), Color(1.0, 0.82, 0.58), Color(0.82, 0.9, 1.0), Color(1.0, 0.66, 0.34)]

var day: DayCycle
var weather: Weather
var world: WorldEnvironment
var look := 1

var _water: ShaderMaterial = load(MATERIALS + "water.tres")
var _beam := CylinderMesh.new()
var _beams: Array[Node3D] = []

var _saved := {}  # прежние значения, чтобы вернуть вид как был
var _env_saved := {}
var _puddle := ShaderMaterial.new()
var _shafts := ShaderMaterial.new()
var _film := ShaderMaterial.new()
var _lamp_air := ShaderMaterial.new()
var _roads: Array[Material] = []
var _wet_on := false
var _mirror: PlanarReflection
var _lut := GradientTexture1D.new()
var _details: StreetDetails
var _windows: Array[StandardMaterial3D] = []
var _probes: Array[ReflectionProbe] = []
var _probe_hour := -99.0
var _extra: Array[Node] = []  # узлы, которых раньше не было
var _shop_lights: Array[Light3D] = []


func _ready() -> void:
	process_priority = 50  # после часов и погоды
	add_to_group(&"saved")
	_remember_environment()
	_make_screen_layers()
	_make_mirror()
	_make_probes()
	_make_lamp_air()
	_make_headlight_air()
	_make_window_lights()
	_make_sign_lights()
	_details = StreetDetails.new()
	_details.terrain = get_parent().get_node("Terrain3D")
	_details.street = get_parent().get_node("StreetKurkchi")
	add_child(_details)
	_extra.append(_details)
	show_look(look)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F6:
		show_look((look + 1) % LOOKS.size())


func summary() -> String:
	return "F6 вид: " + LOOKS[look].title


func save_key() -> String:
	return "look"


func save_state() -> Dictionary:
	return {"look": look}


func load_state(state: Dictionary) -> void:
	show_look(clampi(int(state.get("look", look)), 0, LOOKS.size() - 1))


func show_look(number: int) -> void:
	look = number
	var on := look > 0
	if on:
		_use_pbr()
	else:
		_restore()
	for node in _extra:
		node.visible = on
	_beams = _beams.filter(func(beam: Variant) -> bool: return is_instance_valid(beam))
	for beam in _beams:
		beam.visible = on
	_water.set_shader_parameter(&"rough", 0.06 if on else 0.16)
	weather._show_wet(weather.wetness)
	_mirror.active = false
	_set_wet(false)
	_grade(LOOKS[look])
	day._update_light()
	day._update_sky()


func _process(_delta: float) -> void:
	if look == 0:
		return
	var dark := day.darkness()
	var storm := day.overcast
	# лужи и зеркало нужны только на мокром, в сухую погоду не стоят ничего
	_set_wet(weather.wetness > 0.03)
	if _wet_on:
		_puddle.set_shader_parameter(&"wetness", weather.wetness)
		_puddle.set_shader_parameter(&"rain", weather.rain)
		_puddle.set_shader_parameter(&"sky_color", day.sky_horizon_color.srgb_to_linear())
	world.environment.tonemap_exposure = float(LOOKS[look].exposure) * (1.0 + 0.3 * storm * (1.0 - dark) + 0.58 * dark)  # в тучах глаз привыкает к сумраку
	_aim_shafts(storm)
	_lamp_air.set_shader_parameter(&"strength", dark * (0.04 + 0.05 * storm))
	for i in _windows.size():
		_windows[i].emission_energy_multiplier = dark * (0.9 + 0.35 * (i % 3))
	for lamp in _shop_lights:
		lamp.visible = dark > 0.01
		lamp.light_energy = float(lamp.get_meta(&"power")) * dark
	# отражения окружения обновляются раз в игровой час, а не каждый кадр
	if absf(day.hour - _probe_hour) > 1.0:
		_probe_hour = day.hour
		for probe in _probes:
			probe.position.y += 0.01 if int(day.hour) % 2 == 0 else -0.01  # сдвиг заставляет пробу сняться заново


# --- Материалы -------------------------------------------------------------------------------------------------

func _use_pbr() -> void:
	if not _saved.is_empty():
		return
	for row: Array in PBR:
		var map: Texture2D = load(FOLDER + row[1] + "_orm.png")
		for title: String in row[0].split(" "):
			if not ResourceLoader.exists(MATERIALS + title + ".tres"):
				continue
			var m := load(MATERIALS + title + ".tres") as StandardMaterial3D
			if not m:
				continue
			_keep(m, [&"roughness", &"metallic", &"metallic_specular", &"roughness_texture", &"metallic_texture", &"ao_enabled", &"ao_texture",
					&"ao_light_affect", &"normal_enabled", &"normal_texture", &"normal_scale", &"roughness_texture_channel", &"metallic_texture_channel", &"albedo_color"])
			m.roughness = row[3]
			m.roughness_texture = map
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.metallic = row[4]
			m.metallic_specular = row[5]
			if row[4] > 0.0:
				m.metallic_texture = map
				m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
			m.ao_enabled = true
			m.ao_texture = map
			m.ao_light_affect = 0.35
			if row[2] != "":
				m.normal_enabled = true
				m.normal_texture = load(FOLDER + row[2] + "_n.png")
				m.normal_scale = {"paint": 0.5, "glass": 0.16, "fabric": 0.6}.get(row[2], 0.8)
			if row[1] == "glass":
				m.albedo_color = Color(0.035, 0.042, 0.046)


func _keep(resource: Resource, names: Array) -> void:
	var old := {}
	for key: StringName in names:
		old[key] = resource.get(key)
	_saved[resource] = old


func _restore() -> void:
	for resource: Resource in _saved:
		for key: StringName in _saved[resource]:
			resource.set(key, _saved[resource][key])
	_saved.clear()


# --- Цвет, дымка, свечение -------------------------------------------------------------------------------------

func _remember_environment() -> void:
	for key: StringName in [&"tonemap_mode", &"tonemap_exposure", &"tonemap_agx_contrast", &"glow_enabled", &"adjustment_enabled", &"adjustment_contrast",
			&"adjustment_saturation", &"adjustment_color_correction", &"fog_aerial_perspective", &"fog_sun_scatter", &"ssao_radius",
			&"ssao_intensity", &"ssao_light_affect", &"glow_intensity", &"glow_hdr_threshold", &"glow_bloom", &"glow_blend_mode", &"glow_hdr_scale", &"glow_hdr_luminance_cap"]:
		_env_saved[key] = world.environment.get(key)


func _grade(now: Dictionary) -> void:
	var env := world.environment
	if look == 0:
		for key: StringName in _env_saved:
			env.set(key, _env_saved[key])
		day.sun_gain = 1.0
		day.shade_gain = 1.0
		day.haze_gain = 1.0
		day.day_top = DayCycle.DAY_TOP
		day.day_horizon = DayCycle.DAY_HORIZON
		day.cloud_gap = 0.0
		_film.set_shader_parameter(&"vignette", 0.0)
		_film.set_shader_parameter(&"grain", 0.0)
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		return
	day.sun_gain = now.sun
	day.shade_gain = now.shade
	day.haze_gain = now.haze
	day.day_top = now.top
	day.day_horizon = now.horizon
	day.cloud_gap = now.gap
	env.tonemap_mode = now.tone
	env.tonemap_exposure = now.exposure
	env.tonemap_agx_contrast = now.agx
	env.adjustment_enabled = true
	env.adjustment_contrast = now.contrast
	env.adjustment_saturation = now.saturation
	var curve := Gradient.new()
	curve.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_LINEAR
	curve.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	curve.colors = PackedColorArray(now.grade)
	_lut.gradient = curve
	_lut.width = 1024
	_lut.use_hdr = true
	env.adjustment_color_correction = _lut
	# светится только то, что ярче белого: лампы, неон, фары, солнце
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_intensity = 0.8
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.15
	env.glow_hdr_luminance_cap = 6.0
	env.fog_aerial_perspective = 0.5
	env.fog_sun_scatter = 0.18
	env.ssao_radius = 0.9
	env.ssao_intensity = 2.4
	env.ssao_light_affect = 0.12
	_film.set_shader_parameter(&"vignette", now.vignette)
	_film.set_shader_parameter(&"grain", now.grain)
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA


func _make_screen_layers() -> void:
	_shafts.shader = load(FOLDER + "sun_shafts.gdshader")
	_shafts.render_priority = 100
	var quad := MeshInstance3D.new()
	quad.name = "Лучи"
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2, 2)
	quad.mesh = mesh
	quad.material_override = _shafts
	quad.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.layers = PlanarReflection.NOT_IN_MIRROR
	add_child(quad)
	_extra.append(quad)
	_film.shader = load(FOLDER + "film.gdshader")
	var canvas := CanvasLayer.new()
	canvas.layer = -1
	canvas.add_to_group(&"keep")
	var sheet := ColorRect.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.material = _film
	canvas.add_child(sheet)
	add_child(canvas)


func _aim_shafts(storm: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var to_sun := day.sun.global_basis.z
	var ahead := -camera.global_basis.z.dot(to_sun)
	var strength := 0.0
	if ahead > 0.05 and day.darkness() < 0.5:
		var low := 1.0 - smoothstep(18.0, 45.0, rad_to_deg(asin(clampf(to_sun.y, -1.0, 1.0))))
		strength = smoothstep(0.05, 0.5, ahead) * lerpf(0.05, 0.22, low) * (1.0 - storm)
		_shafts.set_shader_parameter(&"sun_at", camera.unproject_position(camera.global_position + to_sun * 100.0) / get_viewport().get_visible_rect().size)
		_shafts.set_shader_parameter(&"sun_color", day.sun.light_color.srgb_to_linear())
	_shafts.set_shader_parameter(&"strength", strength)
	get_node("Лучи").visible = strength > 0.0


# --- Отражения -------------------------------------------------------------------------------------------------

func _make_mirror() -> void:
	_mirror = PlanarReflection.new()
	_mirror.world_environment = world
	_mirror.terrain = get_parent().get_node("Terrain3D")
	add_child(_mirror)
	_puddle.shader = load(FOLDER + "puddle.gdshader")
	_puddle.set_shader_parameter(&"puddles", load(FOLDER + "puddles.png"))
	_puddle.set_shader_parameter(&"mirror", _mirror.get_texture())
	for title: String in WET:
		if ResourceLoader.exists(MATERIALS + title + ".tres"):
			_roads.append(load(MATERIALS + title + ".tres"))
	# дороги убраны из зеркала: иначе картинка отражала бы сама себя
	for node: GeometryInstance3D in get_parent().find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if not mesh:
			continue
		for i in mesh.get_surface_count():
			if node.get_active_material(i) in _roads:
				node.layers = PlanarReflection.NOT_IN_MIRROR | (node.layers & IN_PROBE)
				break


func _set_wet(on: bool) -> void:
	if on == _wet_on:
		return
	_wet_on = on
	_mirror.active = on
	for material in _roads:
		material.next_pass = _puddle if on else null


func _mark(group: Node, layer: int) -> void:
	for node: GeometryInstance3D in group.find_children("*", "GeometryInstance3D", true, false) + ([group] if group is GeometryInstance3D else []):
		node.layers |= layer


func _make_probes() -> void:
	var street := get_parent().get_node("StreetKurkchi")
	for group: String in ["Дома", "ДомаНаФоне", "Дорога"]:
		_mark(street.get_node(group), IN_PROBE)
	# в лужах видны дома, деревья и столбы, а трава и мелочи нет: так зеркало вдвое дешевле
	for group: String in ["Дома", "ДомаНаФоне", "Деревья", "Столбы", "Заборы"]:
		_mark(street.get_node(group), PlanarReflection.IN_MIRROR)
	for title: String in ["SchoolGate", "Sparta"]:
		if get_parent().has_node(title):
			_mark(get_parent().get_node(title), PlanarReflection.IN_MIRROR)
	for spot: Array in PROBES:
		var probe := ReflectionProbe.new()
		probe.size = spot[1]
		probe.position = spot[0]
		probe.origin_offset = Vector3(0, -3.0, 0)
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		probe.enable_shadows = false
		probe.max_distance = 120.0
		probe.mesh_lod_threshold = 6.0
		probe.blend_distance = 8.0
		probe.cull_mask = IN_PROBE
		add_child(probe)
		_probes.append(probe)
		_extra.append(probe)


# --- Источники света -------------------------------------------------------------------------------------------

## Конусы в воздухе под уличными фонарями, одна сетка на все, и перед фарами машин.
func _make_lamp_air() -> void:
	_lamp_air.shader = load(FOLDER + "light_cone.gdshader")
	var cone := CylinderMesh.new()
	cone.top_radius = 0.12
	cone.bottom_radius = 3.6
	cone.height = 6.6
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 20
	cone.rings = 1
	var spots: Array[Transform3D] = []
	var night := get_parent().get_node("StreetNight")
	for lamp: SpotLight3D in night.lamps:
		if lamp.spot_range < 30.0:  # мачты стадиона светят далеко, им конус не нужен
			spots.append(Transform3D(Basis.IDENTITY, lamp.global_position + Vector3.DOWN * 3.3))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = cone
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.name = "ВоздухПодФонарями"
	node.multimesh = many
	node.material_override = _lamp_air
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_extra.append(node)


## Лучи перед фарами машин и мопедов. Машины появляются по ходу игры, поэтому луч добавляется каждой новой фаре.
func _make_headlight_air() -> void:
	_beam.top_radius = 0.07
	_beam.bottom_radius = 1.5
	_beam.height = 8.0
	_beam.cap_top = false
	_beam.cap_bottom = false
	_beam.radial_segments = 16
	_beam.rings = 1
	for lamp in get_parent().find_children("*", "SpotLight3D", true, false):
		_light_air(lamp)
	get_tree().node_added.connect(_light_air)


func _light_air(node: Node) -> void:
	var lamp := node as SpotLight3D
	if not lamp or not (lamp is Headlights or lamp.get_parent() is CarLights or lamp.get_parent() is Moped):
		return
	var beam := MeshInstance3D.new()
	beam.mesh = _beam
	beam.material_override = _lamp_air
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.rotation.x = PI / 2  # конус смотрит туда же, куда фара
	beam.position.z = -4.0
	beam.visible = look > 0
	lamp.add_child.call_deferred(beam)
	_beams.append(beam)


## В каждом третьем доме вечером горит окно, у всех свой оттенок.
func _make_window_lights() -> void:
	var glass: StandardMaterial3D = load(MATERIALS + "glass.tres")
	for color: Color in WINDOW_LIGHT:
		var lit := glass.duplicate() as StandardMaterial3D
		lit.emission_enabled = true
		lit.emission = color
		lit.emission_energy_multiplier = 0.0
		_windows.append(lit)
	var number := 0
	for house in get_parent().get_node("StreetKurkchi/Дома").get_children():
		for node: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false) + ([house] if house is MeshInstance3D else []):
			for i in node.mesh.get_surface_count():
				if node.mesh.surface_get_material(i) == glass:
					number += 1
					if number % 3 == 0:
						node.set_surface_override_material(i, _windows[(number / 3) % _windows.size()])


## Свет от вывесок и витрин падает на стену и крыльцо тем же цветом.
func _make_sign_lights() -> void:
	for label: Label3D in get_parent().find_children("*", "Label3D", true, false):
		if not label.text in ["ПРОДУКТИ", "АССОРТИ", "БУТИК"]:
			continue
		label.shaded = false
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.8, 0.55)
		lamp.omni_range = 7.0
		lamp.omni_attenuation = 1.4
		lamp.shadow_enabled = false
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 60.0
		lamp.set_meta(&"power", 1.6)
		add_child(lamp)
		lamp.global_position = label.global_position + label.global_basis.z.normalized() * 1.1
		_shop_lights.append(lamp)
		_extra.append(lamp)
