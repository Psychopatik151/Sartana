class_name CarTuning
extends Node
## Тюнинг одной машины: что на ней стоит и что уже куплено. Лежит внутри машины.
## Меняет копию характеристик, поэтому файл в assets/cars и другие машины остаются прежними.

const WHEELS := "res://assets/models/tuning/wheels.glb"
## Начало имени материала и что это за часть машины.
const KINDS := {"car_paint": "paint", "car_seat": "seats", "car_trim": "trim", "car_headliner": "ceiling", "car_rim": "rims", "car_glass": "tint", "car_gauge": "gauges"}
const NEON_ENERGY := 4.0

var car: Car
var installed := {}  # узел: вариант, родные не записаны
var owned := {}  # "узел/вариант": true, купленное можно ставить снова бесплатно

var _stock: CarSpecs
var _shown := {}
var _parts := {}  # имя: MeshInstance3D
var _kit := {}  # имя: Mesh, детали по кузову этой машины
var _rims := {}  # имя: Mesh, диски для всех машин
var _materials := {}  # родной материал каждой части
var _springs: Array[Dictionary] = []
var _wheels: Array[MeshInstance3D] = []
var _wheel_stock: Array[Mesh] = []
var _steering: MeshInstance3D
var _steering_stock: Mesh
var _rim_radius := 0.0
var _volume := 1.0
var _neon: Array[SpotLight3D] = []
var _fog: SpotLight3D
var _fog_lens: StandardMaterial3D
var _clock: DayCycle
var _wait := 0.0


## Тюнинг этой машины, при первом обращении создаёт его.
static func of(owner_car: Car) -> CarTuning:
	var found := owner_car.get_node_or_null("Tuning") as CarTuning
	if not found:
		found = CarTuning.new()
		found.name = "Tuning"
		found.car = owner_car
		owner_car.add_child(found)
	return found


func _ready() -> void:
	_stock = car.specs
	_kit = _meshes(_stock.tuning_parts)
	_rims = _meshes(WHEELS)
	for title: String in Car.WHEELS:
		var wheel: VehicleWheel3D = car.get_node(title)
		_springs.append({"wheel": wheel, "rest": wheel.wheel_rest_length, "stiff": wheel.suspension_stiffness,
				"press": wheel.damping_compression, "relax": wheel.damping_relaxation})
		var mesh: MeshInstance3D = wheel.get_child(0)
		_wheels.append(mesh)
		_wheel_stock.append(mesh.mesh)
	_steering = car.get_node("Model/SteeringWheel")
	_steering_stock = _steering.mesh
	_rim_radius = _driver().rim_radius
	_volume = _audio().engine_volume
	for mesh in _car_meshes():
		for i in mesh.mesh.get_surface_count():
			var kind := _kind(mesh.mesh.surface_get_material(i))
			if kind and not _materials.has(kind):
				_materials[kind] = mesh.mesh.surface_get_material(i)
	if car.paint:
		_materials.paint = car.paint
	_clock = get_tree().get_first_node_in_group(&"day_cycle")


## Подходит ли вариант этой машине: есть ли для неё такие детали.
func fits(option: Dictionary) -> bool:
	for title: String in option.get("parts", []):
		if not _kit.has(title):
			return false
	return not option.has("steering") or _kit.has(option.steering)


func current(slot_id: String) -> String:
	return installed.get(slot_id, "stock")


func has_bought(slot_id: String, option_id: String) -> bool:
	return option_id == "stock" or owned.has(slot_id + "/" + option_id)


func install(slot_id: String, option_id: String) -> void:
	if option_id == "stock":
		installed.erase(slot_id)
	else:
		installed[slot_id] = option_id
		owned[slot_id + "/" + option_id] = true
	show_installed()


func show_installed() -> void:
	_apply(installed)


## Примерка: показывает машину так, будто вариант уже стоит.
func preview(slot_id: String, option_id: String) -> void:
	_apply(_with(slot_id, option_id))


## Характеристики, какими они станут с этим вариантом.
func specs_with(slot_id: String, option_id: String) -> CarSpecs:
	return _tuned(_with(slot_id, option_id))


# --- сохранение ---

func save_state() -> Dictionary:
	return {"installed": installed.duplicate(), "owned": owned.keys()}


func load_state(state: Dictionary) -> void:
	installed.clear()
	owned.clear()
	var was: Dictionary = state.get("installed", {})
	for slot_id: String in was:
		var choice := TuningCatalog.option(slot_id, str(was[slot_id]))
		if not choice.is_empty() and choice.id != "stock" and fits(choice):
			installed[slot_id] = choice.id
	for bought in state.get("owned", []):
		owned[str(bought)] = true
	show_installed()


# --- как это ставится на машину ---

func _with(slot_id: String, option_id: String) -> Dictionary:
	var out := installed.duplicate()
	out[slot_id] = option_id
	return out


func _tuned(chosen: Dictionary) -> CarSpecs:
	var specs: CarSpecs = _stock.duplicate()
	for slot_id: String in chosen:
		var choice := TuningCatalog.option(slot_id, chosen[slot_id])
		var mul: Dictionary = choice.get("mul", {})
		for field: String in mul:
			specs.set(field, specs.get(field) * mul[field])
		var fixed: Dictionary = choice.get("set", {})
		for field: String in fixed:
			specs.set(field, PackedFloat32Array(fixed[field]) if fixed[field] is Array else fixed[field])
	specs.drift_hold = minf(specs.drift_hold, 1.0)
	return specs


func _apply(chosen: Dictionary) -> void:
	if chosen == _shown:
		return
	_shown = chosen.duplicate()
	var picks := {}
	for slot_id: String in chosen:
		picks[slot_id] = TuningCatalog.option(slot_id, chosen[slot_id])
	car.specs = _tuned(chosen)
	car.mass = car.specs.mass
	_set_springs(picks.get("suspension", {}))
	_audio().engine_volume = _volume * float(picks.get("exhaust", {}).get("loud", 1.0))
	_set_meshes(picks)
	_set_materials(picks)
	_set_neon(picks.get("neon", {}).get("color", Color.BLACK))
	_set_fog(_parts.has("FogLights"))
	# стоящую машину двигатель физики усыпляет, а новая подвеска должна сработать сразу
	car.sleeping = false


func _set_springs(choice: Dictionary) -> void:
	var stiff: float = choice.get("stiff", 1.0)
	for spring in _springs:
		var wheel: VehicleWheel3D = spring.wheel
		wheel.wheel_rest_length = spring.rest - float(choice.get("drop", 0.0))
		wheel.suspension_stiffness = spring.stiff * stiff
		wheel.damping_compression = spring.press * sqrt(stiff)
		wheel.damping_relaxation = spring.relax * sqrt(stiff)


func _set_meshes(picks: Dictionary) -> void:
	var wanted := {}
	for choice: Dictionary in picks.values():
		for title: String in choice.get("parts", []):
			if _kit.has(title):
				wanted[title] = true
	for title: String in _parts.keys():
		if not wanted.has(title):
			_parts[title].queue_free()
			_parts.erase(title)
	for title: String in wanted:
		if not _parts.has(title):
			var part := MeshInstance3D.new()
			part.name = title
			part.mesh = _kit[title]
			if title in ["Dice", "AirTree", "Icons", "RoseKnob", "BucketSeats"]:
				part.visibility_range_end = 25.0
			car.get_node("Model").add_child(part)
			_parts[title] = part
	var rim: Mesh = _rims.get(picks.get("wheels", {}).get("wheel", ""))
	for i in _wheels.size():
		_wheels[i].mesh = rim if rim else _wheel_stock[i]
		# лицевая сторона дисков смотрит влево, на правом борту колесо развёрнуто
		_wheels[i].basis = Basis(Vector3.UP, PI) if rim and i % 2 == 1 else Basis.IDENTITY
	var steering: Dictionary = picks.get("steering", {})
	_steering.mesh = _kit.get(steering.get("steering", ""), _steering_stock)
	_driver().rim_radius = steering.get("rim", _rim_radius)


func _set_materials(picks: Dictionary) -> void:
	var tuned := {}
	for kind: String in _materials:
		tuned[kind] = _painted(kind, picks.get(kind, {}), picks.get("finish", {}))
	for mesh in _car_meshes():
		for i in mesh.mesh.get_surface_count():
			var kind := _kind(mesh.mesh.surface_get_material(i))
			if kind and tuned.has(kind):
				mesh.set_surface_override_material(i, tuned[kind])
	if _parts.has("BucketSeats"):  # родные сиденья и диван нарисованы одной поверхностью кузова
		var body: MeshInstance3D = car.get_node("Model/Body")
		for i in body.mesh.get_surface_count():
			if _kind(body.mesh.surface_get_material(i)) == "seats":
				body.set_surface_override_material(i, preload("res://assets/materials/tuning_hidden.tres"))


func _painted(kind: String, choice: Dictionary, finish: Dictionary) -> Material:
	var look: Dictionary = finish.get("look", {}) if kind == "paint" else {}
	if not choice.has("color") and look.is_empty():
		return _materials[kind]
	var made: StandardMaterial3D = _materials[kind].duplicate()
	if choice.has("color"):
		made.albedo_color = choice.color
		if kind == "gauges":
			made.emission_enabled = true
			made.emission = choice.color
			made.emission_energy_multiplier = 0.9
	for field: String in look:
		made.set(field, look[field])
	return made


func _set_neon(color: Color) -> void:
	for light in _neon:
		light.queue_free()
	_neon.clear()
	if color == Color.BLACK:
		return
	for z: float in [1.5, 0.0, -1.5]:
		for x: float in [0.5, -0.5]:
			var light := SpotLight3D.new()  # светит только вниз, иначе неон просвечивает в салон
			light.position = Vector3(x, 0.3, z)
			light.rotation = Vector3(-PI / 2, 0.0, 0.0)
			light.light_color = color
			light.light_energy = NEON_ENERGY
			light.light_specular = 0.2
			light.spot_range = 1.9
			light.spot_angle = 78.0
			light.spot_angle_attenuation = 0.6
			light.distance_fade_enabled = true
			light.distance_fade_begin = 45.0
			light.distance_fade_length = 15.0
			car.add_child(light)
			_neon.append(light)


## Противотуманки светят по-настоящему, когда темно и за рулём кто-то есть.
func _set_fog(on: bool) -> void:
	if not on:
		if _fog:
			_fog.queue_free()
			_fog = null
		return
	if not _fog:
		_fog = SpotLight3D.new()
		_fog.position = Vector3(0.0, 0.55, 2.0)
		_fog.rotation = Vector3(-0.1, PI, 0.0)
		_fog.light_color = Color(1.0, 0.8, 0.35)
		_fog.spot_range = 26.0
		_fog.spot_angle = 46.0
		_fog.spot_attenuation = 0.8
		car.add_child(_fog)
	var part: MeshInstance3D = _parts.FogLights
	for i in part.mesh.get_surface_count():
		if part.mesh.surface_get_material(i).resource_path.ends_with("tuning_fog.tres"):
			_fog_lens = part.mesh.surface_get_material(i).duplicate()
			part.set_surface_override_material(i, _fog_lens)
	_wait = 0.0


func _process(delta: float) -> void:
	_wait -= delta
	if not _fog or _wait > 0.0:
		return
	_wait = 0.25
	var on := car.is_running() and _clock != null and (_clock.darkness() > 0.2 or _clock.overcast > 0.6)
	_fog.light_energy = 5.0 if on else 0.0
	_fog.visible = on
	_fog_lens.emission_energy_multiplier = 3.0 if on else 0.0


func _kind(material: Material) -> String:
	if material:
		var title := material.resource_path.get_file()
		for start: String in KINDS:
			if title.begins_with(start):
				return KINDS[start]
	return ""


func _car_meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node: MeshInstance3D in car.get_node("Model").find_children("*", "MeshInstance3D", true, false):
		if not node.is_queued_for_deletion():
			out.append(node)
	out.append_array(_wheels)
	return out


func _driver() -> CarDriver:
	return car.get_node("Driver")


func _audio() -> CarAudio:
	return car.get_node("CarAudio")


static func _meshes(path: String) -> Dictionary:
	var out := {}
	if path.is_empty() or not ResourceLoader.exists(path):
		return out
	var scene: Node = (load(path) as PackedScene).instantiate()
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		out[String(node.name)] = node.mesh
	scene.free()
	return out
