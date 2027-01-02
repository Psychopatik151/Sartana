class_name TuningGarage
extends ClearGround
## Гараж Михалыча. Заезжаешь, останавливаешься, открывается меню тюнинга.
##
## Гараж можно двигать и поворачивать где угодно: высоту он берёт с рельефа, свой участок от деревьев
## и травы улицы расчищает сам, значок на мини-карте переезжает следом.
## Тюнинг всех машин сохраняется отсюда: узел в группе saved.

@export var terrain: Terrain3D
@export var drive_length := 9.0  # м накатанной земли от пандуса до дороги

const DRIVE := Vector2(-4.4, 2.0)  # края заезда, X
const RAMP_END := 5.2
const LOT := Rect2(-7.5, -9.5, 15.5, 22.0)  # участок гаража в его осях: X и Z
const FLOOR := Rect2(-5.9, -8.4, 12.7, 9.9)  # здесь пол должен быть выше земли
const BAY := Rect2(-2.9, -6.6, 3.4, 5.6)  # где остановиться
const LEAVE := 1.5  # м от ворот, дальше машина считается уехавшей
const STOPPED := 0.4  # м/с
const SLOW := 9.0  # м/с, кто едет мимо быстрее, того не зовём
const NEAR := 22.0  # м, ближе видна подсказка

var _menu: TuningMenu
var _served := false  # меню уже показали, снова само откроется, когда машина выедет и вернётся
var _leaving := false  # только что уехал от Михалыча, звать обратно рано
var _transport: Transport
var _hint := Label.new()

@onready var _place: Marker3D = $"МестоМашины"


func _enter_tree() -> void:
	add_to_group(&"tuning_garage")
	add_to_group(&"saved")


func _ready() -> void:
	outline = PackedVector2Array()
	for corner: Vector2 in [LOT.position, Vector2(LOT.end.x, LOT.position.y), LOT.end, Vector2(LOT.position.x, LOT.end.y)]:
		var at := to_global(Vector3(corner.x, 0.0, corner.y))
		outline.append(Vector2(at.x, at.z))
	super()
	_stand_on_ground()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -140.0
	_hint.offset_bottom = -90.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 32)
	_hint.add_theme_constant_override("outline_size", 8)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)


## Ставит пол чуть выше самой высокой точки земли под гаражом, фундамент закрывает остальное.
func _stand_on_ground() -> void:
	if not terrain or not terrain.data:
		return
	var top := -INF
	for i in 9:
		for k in 9:
			var at := to_global(Vector3(lerpf(FLOOR.position.x, FLOOR.end.x, i / 8.0), 0.0, lerpf(FLOOR.position.y, FLOOR.end.y, k / 8.0)))
			var land := terrain.data.get_height(at)
			if not is_nan(land):
				top = maxf(top, land)
	if top > -INF:
		global_position.y = top + 0.06
		_lay_drive()


## Накатанная земля от пандуса к дороге, лежит по рельефу и сходит на нет по краям.
func _lay_drive() -> void:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	made.set_material(preload("res://assets/materials/dirt_worn.tres"))
	var along := ceili(drive_length)
	const ACROSS := 8
	for k in along + 1:
		for i in ACROSS + 1:
			var side := i / float(ACROSS)
			var wobble := sin(k * 1.7) * 0.25 + sin(k * 0.6 + 2.0) * 0.3
			var at := Vector3(lerpf(DRIVE.x, DRIVE.y, side) + wobble * absf(side * 2.0 - 1.0), 0.0, RAMP_END + k)
			var spot := to_global(at)
			at = to_local(Vector3(spot.x, terrain.data.get_height(spot) + 0.03, spot.z))
			var fade := smoothstep(0.0, 0.3, minf(side, 1.0 - side)) * smoothstep(0.0, 1.5, along - k)
			made.set_color(Color(1, 1, 1, fade * 0.85))
			made.set_uv(Vector2(at.x, at.z) * 0.5)
			made.add_vertex(at)
	for k in along:
		for i in ACROSS:
			var a := k * (ACROSS + 1) + i
			var b := a + ACROSS + 1
			for index: int in [a, a + 1, b, a + 1, b + 1, b]:
				made.add_index(index)
	made.generate_normals()
	made.generate_tangents()
	var mesh := MeshInstance3D.new()
	mesh.name = "Заезд"
	mesh.mesh = made.commit()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


# --- сохранение ---

func save_key() -> String:
	return "tuning"


func save_state() -> Dictionary:
	var out := {}
	for car in _cars():
		var tuning := car.get_node_or_null("Tuning") as CarTuning
		if tuning and not tuning.owned.is_empty():
			out[String(car.name)] = tuning.save_state()
	return out


func load_state(state: Dictionary) -> void:
	for car in _cars():
		if state.has(String(car.name)):
			CarTuning.of(car).load_state(state[String(car.name)])


func _cars() -> Array[Car]:
	var out: Array[Car] = []
	for node in get_parent().find_children("*", "VehicleBody3D", true, false):
		if node is Car:
			out.append(node)
	return out


# --- меню ---

func _physics_process(_delta: float) -> void:
	_hint.text = ""
	if _menu:
		return
	if not _transport:
		_transport = get_tree().get_first_node_in_group(&"transport")
		return
	var car := _transport.ridden() as Car
	if not car or not car.active:
		_served = false
		return
	var at := to_local(car.global_position)
	if at.z > LEAVE or absf(at.y) > 3.0:
		_served = false
		var away := Vector2(at.x, at.z).length()
		if away > NEAR:
			_leaving = false
		elif not _leaving and car.linear_velocity.length() < SLOW:
			_hint.text = "Заезжай к Михалычу в гараж"
		return
	if not BAY.has_point(Vector2(at.x, at.z)) or absf(at.y) > 3.0:
		return
	if _served:
		_hint.text = "F  тюнинг у Михалыча"
	elif _police_here():
		_hint.text = "Михалыч: «Сначала с полицией разберись!»"
	elif car.linear_velocity.length() < STOPPED and Player.arrows > 0.0:
		open_menu(car)  # с открытым телефоном стрелки заняты
	else:
		_hint.text = "Останови машину"


func _police_here() -> bool:
	var police := get_tree().get_first_node_in_group(&"police") as Police
	return police != null and police.state != Police.State.QUIET


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F \
			and not _menu and _served and _hint.text.begins_with("F"):
		var car := _transport.ridden() as Car
		if car and not _police_here() and car.linear_velocity.length() < 2.0:
			open_menu(car)
			get_viewport().set_input_as_handled()


func open_menu(car: Car) -> void:
	_served = true
	_leaving = true
	_hint.text = ""
	_menu = TuningMenu.new()
	_menu.car = car
	_menu.place = _place
	_menu.terrain = terrain if terrain else car.terrain
	_menu.mechanic = get_node_or_null("Люди/Михалыч")
	_menu.closed.connect(func() -> void: _menu = null)
	# последним в дереве, чтобы клавиши сначала получало меню, а не телефон и пауза
	get_tree().root.add_child(_menu)


func _exit_tree() -> void:
	if _menu:
		_menu.queue_free()
