extends Node
## Все фонари используют одни игровые часы. Уличный свет тёплый, на поле холодный.
@onready var clock: DayCycle = $"../DayCycle"
@onready var gate: SchoolGate = $"../SchoolGate"
@onready var pitch: Node3D = $"../FootballPitch"
@onready var street: Node3D = $"../StreetKurkchi"
var lamps: Array[SpotLight3D] = []
var bulbs := StandardMaterial3D.new()
var flood := StandardMaterial3D.new()
var steel := preload("res://assets/materials/metal_grey.tres")
var dark := preload("res://assets/materials/metal_dark.tres")
var hinges: Array[Dictionary] = []
var _level := -1.0
var _delay := 0.0
var _open := 0.0
@onready var crowd: NpcCrowd = $"../NpcKurkchi"

func _ready() -> void:
	for material in [bulbs, flood]:
		material.emission_enabled = true
		material.albedo_color = Color(0.82, 0.83, 0.8)
	bulbs.emission = Color(1.0, 0.73, 0.24)
	flood.emission = Color(0.77, 0.89, 1.0)
	for pole: Node3D in street.get_node("Столбы").get_children():
		var fixture := Node3D.new()
		pole.add_child(fixture)
		if pole.name.begins_with("pole_concrete"):
			fixture.rotation.y = PI / 2
			_box(fixture, Vector3(0,7.02,0.12), Vector3(0.19,0.43,0.11), dark)
			_box(fixture, Vector3(0,7.31,0.82), Vector3(0.06,0.06,1.56), steel).rotation.x = -0.39
			_box(fixture, Vector3(0,7.64,1.73), Vector3(0.24,0.12,0.59), steel)
		var lens := _box(fixture, Vector3(0,7.547,1.77), Vector3(0.18,0.073,0.43), bulbs)
		lens.rotation.x = -0.105
		_light(fixture, Vector3(0,7.48,1.77), Vector3(0,0,5), false)
	for side in [-1,1]:
		_mast(side)
	_gates()
	_open = 1.0 if clock.is_between(gate.opens_at,gate.closes_at) else 0.0
	_move_gates()
	_update_lights()

func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	n.mesh = mesh
	n.position = at
	parent.add_child(n)
	return n

func _light(parent: Node3D, at: Vector3, target: Vector3, field: bool) -> void:
	var light := SpotLight3D.new()
	parent.add_child(light)
	light.position = at
	light.look_at(parent.to_global(target))
	light.light_color = flood.emission if field else bulbs.emission
	light.spot_range = 42.0 if field else 19.0
	light.spot_angle = 44.0 if field else 62.0
	light.spot_attenuation = 0.75
	light.spot_angle_attenuation = 0.65
	light.distance_fade_enabled = true
	light.distance_fade_begin = 135 if field else 75
	light.distance_fade_length = 36
	light.shadow_enabled = false
	light.set_meta("power", 16.0 if field else 9.0)
	lamps.append(light)

func _mast(side: int) -> void:
	var base := StaticBody3D.new()
	base.name = "FloodEast" if side > 0 else "FloodWest"
	pitch.add_child(base)
	base.position = Vector3(11.76 * side,0,8.75 * side)
	var shaft := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.bottom_radius = 0.16
	tube.top_radius = 0.088
	tube.height = 15.0
	tube.material = steel
	shaft.mesh = tube
	shaft.position.y = 6.5
	base.add_child(shaft)
	var hit := CollisionShape3D.new()
	var body := CylinderShape3D.new()
	body.radius = 0.17
	body.height = 15.0
	hit.shape = body
	hit.position.y = 6.5
	base.add_child(hit)
	_box(base, Vector3(0,13.93,0), Vector3(0.19,0.18,2.4), dark)
	for j in [-1,1]:
		var head := Node3D.new()
		base.add_child(head)
		head.position = Vector3(0,14.4,j * 0.65)
		var target := Vector3(-side * 12.0,0,j * 10.0 - base.position.z)
		head.look_at(base.to_global(target))
		_box(head,Vector3.ZERO,Vector3(1.02,0.64,0.21),dark)
		_box(head,Vector3(0,0,-0.115),Vector3(0.93,0.55,0.03),flood)
		_light(base, head.position, target, true)

func _update_lights() -> void:
	var amount := smoothstep(20.5,21.0,clock.hour) if clock.hour > 12 else 1.0 - smoothstep(5.5,6.0,clock.hour)
	if is_equal_approx(amount,_level): return
	_level = amount
	bulbs.emission_energy_multiplier = amount * 4.5
	flood.emission_energy_multiplier = amount * 6.0
	for light in lamps:
		light.visible = amount > 0
		light.light_energy = float(light.get_meta("power")) * amount

func _gates() -> void:
	var fence := street.get_node("Школьная ограда")
	var left: Node3D = fence.get_node("gate_school")
	# Обе створки главных ворот остаются в закрытом положении из сцены.
	_hinge(fence.get_node("wicket_school"),left.rotation.y,1.25)
	for suffix in ["","2"]:
		var frame: Node3D = pitch.get_node("Забор/Калитка"+suffix)
		_hinge(pitch.get_node("Забор/Створка"+suffix),frame.rotation.y,deg_to_rad(172.0))

func _hinge(leaf: Node3D, closed: float, swing: float) -> void:
	hinges.append({"leaf":leaf, "closed":closed, "swing":swing})

func _move_gates() -> void:
	for h in hinges:
		var leaf: Node3D = h.leaf
		leaf.rotation.y = h.closed + h.swing * _open

func _physics_process(delta: float) -> void:
	_delay -= delta
	if _delay <= 0:
		_delay = 0.25
		_update_lights()
	var target := 1.0 if clock.is_between(gate.opens_at,gate.closes_at) else 0.0
	var weather := get_tree().get_first_node_in_group(&"weather") as Weather
	var pouring := weather != null and weather.is_pouring()  # в ливень со двора уходят все
	for npc in crowd.people:
		if npc.route and npc.name != &"Sweeper": continue
		# У дальних турников путь длиннее. Остальные расходятся группами.
		var early := 138.0 if npc.name in [&"Strong",&"Tank",&"Chubby"] else 87.0  # секунд на дорогу до закрытия
		var start := gate.closes_at - clock.hours_in(early - (npc.get_index() % 11) * 3.3)
		npc.school_schedule(target > 0.0, pouring or clock.is_between(start,gate.closes_at), delta)
	if _open != target:
		_open = move_toward(_open,target,delta / gate.swing_time)
		_move_gates()
