class_name CarLights
extends Node3D
## Фары и габариты. L переключает: ближний свет, дальний, выключено. Машина добавляет этот узел сама,
## места фар берутся из модели: это стёкла с материалом car_lens впереди. Разбитая фара не горит.

const LENS := "car_lens.tres"
const LOW := {"range": 38.0, "energy": 9.0, "tilt": -5.5, "angle": 36.0}
const HIGH := {"range": 95.0, "energy": 20.0, "tilt": -1.2, "angle": 24.0}
const DUSK := 20.5  # с этого часа машины жителей едут с фарами
const DAWN := 5.5

var mode := 0  # 0 выключены, 1 ближний, 2 дальний

var _car: Car
var _beams: Array[SpotLight3D] = [null, null]  # левая и правая
var _glows: Array[MeshInstance3D] = []
var _sides: Array[int] = []
var _check := 0.0


func _ready() -> void:
	_car = get_parent()
	var glow := QuadMesh.new()
	glow.size = Vector2.ONE
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	light.albedo_color = Color(1.6, 1.45, 1.1)
	light.albedo_texture = _round_spot()
	glow.material = light
	var middles := [Vector3.ZERO, Vector3.ZERO]
	var counts := [0, 0]
	for lamp in _find_lamps():
		var side := 0 if lamp.position.x > 0.0 else 1
		middles[side] += lamp.position
		counts[side] += 1
		var spot := MeshInstance3D.new()
		spot.mesh = glow
		spot.scale = Vector3.ONE * lamp.size.x * 1.5
		spot.position = lamp.position + Vector3(0.0, 0.0, 0.025)
		spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(spot)
		_glows.append(spot)
		_sides.append(side)
	for side in 2:
		var beam := SpotLight3D.new()
		beam.light_color = Color(1.0, 0.89, 0.7)
		beam.shadow_enabled = side == 0  # тени от одной фары: от второй разницы не видно, а стоят они вдвое дороже
		beam.spot_attenuation = 0.9
		beam.distance_fade_enabled = true
		beam.distance_fade_begin = 120.0
		var place: Vector3 = middles[side] / counts[side] if counts[side] > 0 else Vector3(0.55 - side * 1.1, 0.6, 1.75)
		beam.position = place + Vector3(0.0, 0.0, 0.12)
		add_child(beam)
		_beams[side] = beam
	_show()


func switch() -> void:
	mode = (mode + 1) % 3
	$Click.play()
	_show()


func _unhandled_input(event: InputEvent) -> void:
	if _car.active and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_L:
		switch()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.25
	if _car.pilot:
		var day: DayCycle = get_tree().get_first_node_in_group(&"day_cycle")
		mode = 1 if day and day.is_between(DUSK, DAWN) else 0
	_show()


func _show() -> void:
	var broken: Array = _car.damage.broken_lamps if _car.damage else [false, false]
	var look: Dictionary = HIGH if mode == 2 else LOW
	for side in 2:
		var beam := _beams[side]
		beam.visible = mode > 0 and not broken[side]
		beam.spot_range = look.range
		beam.light_energy = look.energy
		beam.spot_angle = look.angle
		beam.rotation_degrees = Vector3(look.tilt, 180.0 + (1.5 if side == 0 else -3.0), 0.0)
	for i in _glows.size():
		_glows[i].visible = mode > 0 and not broken[_sides[i]]


## Стёкла передних фар: место и размер каждого круга.
func _find_lamps() -> Array[AABB]:
	var lamps: Array[AABB] = []
	for node: MeshInstance3D in _car.get_node("Model").find_children("*", "MeshInstance3D", true, false):
		for i in node.mesh.get_surface_count():
			var material := node.mesh.surface_get_material(i)
			if not material or not material.resource_path.ends_with(LENS):
				continue
			for vertex: Vector3 in node.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				var at := _car.to_local(node.to_global(vertex))
				if at.z < 1.0:
					continue
				var mine := -1
				for k in lamps.size():
					if lamps[k].grow(0.035).has_point(at):
						mine = k
				if mine < 0:
					lamps.append(AABB(at, Vector3.ZERO))
				else:
					lamps[mine] = lamps[mine].expand(at)
	# куски одного круга, которые сначала попали в разные наборы
	var merged := true
	while merged:
		merged = false
		for a in lamps.size():
			for b in range(a + 1, lamps.size()):
				if not merged and lamps[a].intersects(lamps[b].grow(0.004)):
					lamps[a] = lamps[a].merge(lamps[b])
					lamps.remove_at(b)
					merged = true
	for k in lamps.size():  # в position дальше нужна середина
		lamps[k] = AABB(lamps[k].get_center(), lamps[k].size)
	return lamps


func _round_spot() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	var picture := GradientTexture2D.new()
	picture.gradient = fade
	picture.fill = GradientTexture2D.FILL_RADIAL
	picture.fill_from = Vector2(0.5, 0.5)
	picture.fill_to = Vector2(0.5, 0.0)
	return picture
