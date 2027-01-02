extends SceneTree
## Собирает world/mihalych_garage.tscn: гараж автомеханика Михалыча, куда загоняют машину на тюнинг.
## Кирпичная постройка с одним въездом, верстак, полки, мотор на стенде, пандус и сам Михалыч.
## Запуск из корня проекта: godot --headless --path . --script res://tools/build_mihalych_garage.gd
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Карту не трогает и о ней не знает.
##
## Оси сцены: начало в середине линии ворот на уровне пола, X вдоль фасада, Z наружу, к дороге.
## Место для машины и камеры вокруг неё (X -4.6..2, Z -7.2..0) пустое: вещи стоят только вдоль стен.

const Pile := preload("res://tools/mesh_pile.gd")
const SCENE := "res://world/mihalych_garage.tscn"
const OUT := "res://world/mihalych/"

const BRICK := preload("res://assets/materials/brick_red.tres")
const LINTEL := preload("res://assets/materials/concrete.tres")
const LIME := preload("res://assets/materials/plaster_white.tres")
const SLATE := preload("res://assets/materials/slate.tres")
const PLANK := preload("res://assets/materials/wood_dark.tres")
const WOOD := preload("res://assets/materials/wood_light.tres")
const GATE := preload("res://assets/materials/worn_green.tres")
const RUST := preload("res://assets/materials/worn_blue_rusty.tres")
const SIGN := preload("res://assets/materials/sign_blue_dark.tres")
const WHITE := preload("res://assets/materials/paint_white.tres")
const YELLOW := preload("res://assets/materials/paint_yellow.tres")

# здание: внутри X ±HALF, Z -DEEP..0, стены снаружи этого
const HALF := 5.5
const DEEP := 8.0
const WALL := 0.3
const EAVE := 3.5
const RIDGE := 5.1
const BASE := -1.2  # низ фундамента: земля вокруг неровная
const GATE_X := -1.2
const GATE_HALF := 2.2
const GATE_TOP := 3.0
const WINDOW := Rect2(3.55, 1.05, 1.5, 1.15)  # X и Y окна на фасаде
const RAMP := Vector3(5.5, 0.45, 6.0)  # ширина, перепад, длина
const PAD := 1.45  # до какого Z идёт отмостка

const TIRE := Color("1b1b1d")
const STEEL := Color("8b8f94")
const IRON := Color("3a3d41")
const ALU := Color("b4b6b4")
const RED := Color("a52f25")
const BLUE := Color("2c5a8c")
const GREEN := Color("3f6b4c")
const OCHRE := Color("c29136")
const CREAM := Color("e6dfc8")
const PANEL := Color("5f8f86")  # масляная краска по низу стен

const NO_BACK: Array[Vector3] = [Vector3.FORWARD]

var _pile := Pile.new()
var _root := Node3D.new()
var _body := StaticBody3D.new()
var _rng := RandomNumberGenerator.new()
var _triangles := 0
var _props: StandardMaterial3D  # мелочи одного материала, цвет в вершинах
var _stain: StandardMaterial3D  # пятна и грязь, прозрачность в вершинах
var _bulb: StandardMaterial3D
var _pane: StandardMaterial3D
var _floor: StandardMaterial3D


func _initialize() -> void:
	_rng.seed = 2103
	DirAccess.make_dir_recursive_absolute(OUT)
	_materials()
	_root.name = "MihalychGarage"
	_root.set_script(load("res://scripts/tuning/tuning_garage.gd"))
	_add(_root, _body, "Опора")
	_walls()
	_front()
	_roof()
	_ramp()
	_mesh("Здание", "building")
	_grime()
	_mesh("Грязь", "grime").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bench_side()
	_back_side()
	_left_side()
	_lamps()
	var inside := _mesh("Мастерская", "workshop")
	inside.visibility_range_end = 90.0  # внутрь видно только через ворота
	_outside()
	_mesh("Снаружи", "outside")
	_lights()
	_places()
	_people()
	print("Всего треугольников: ", _triangles)
	var scene := PackedScene.new()
	scene.pack(_root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	_root.free()
	quit()


func _materials() -> void:
	_props = StandardMaterial3D.new()
	_props.vertex_color_use_as_albedo = true
	_props.vertex_color_is_srgb = true
	_props.roughness = 0.62
	_props.metallic = 0.1
	_props = _save(_props, "props.tres")
	_stain = StandardMaterial3D.new()
	_stain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_stain.vertex_color_use_as_albedo = true
	_stain.vertex_color_is_srgb = true
	_stain.roughness = 0.55
	_stain = _save(_stain, "stain.tres")
	_bulb = StandardMaterial3D.new()
	_bulb.albedo_color = Color(1, 0.9, 0.7)
	_bulb.emission_enabled = true
	_bulb.emission = Color(1, 0.78, 0.48)
	_bulb.emission_energy_multiplier = 3.0
	_bulb = _save(_bulb, "bulb.tres")
	_pane = StandardMaterial3D.new()
	_pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pane.cull_mode = BaseMaterial3D.CULL_DISABLED
	_pane.albedo_color = Color(0.45, 0.5, 0.47, 0.42)  # пыльное стекло
	_pane.roughness = 0.15
	_pane = _save(_pane, "pane.tres")
	_floor = LINTEL.duplicate()  # тот же бетон, затоптанный
	_floor.albedo_color = Color(0.5, 0.48, 0.44)
	_floor = _save(_floor, "floor_concrete.tres")


# --- здание ---

func _walls() -> void:
	var out := HALF + WALL
	var t := Transform3D.IDENTITY
	# кирпич снаружи
	for side: float in [-1.0, 1.0]:
		_pile.box(BRICK, t, Vector3(side * (HALF + WALL * 0.5), EAVE * 0.5, -DEEP * 0.5), Vector3(WALL, EAVE, DEEP + WALL * 2.0), Color.WHITE, [Vector3.DOWN])
		_solid_box(t.translated(Vector3(side * (HALF + WALL * 0.5), EAVE * 0.5, -DEEP * 0.5)), Vector3(WALL, EAVE, DEEP + WALL * 2.0))
	_pile.box(BRICK, t, Vector3(0, EAVE * 0.5, -DEEP - WALL * 0.5), Vector3(HALF * 2.0, EAVE, WALL), Color.WHITE, [Vector3.DOWN])
	_solid_box(t.translated(Vector3(0, EAVE * 0.5, -DEEP - WALL * 0.5)), Vector3(HALF * 2.0, EAVE, WALL))
	# фронтоны
	var gable := PackedVector2Array([Vector2(-out, EAVE), Vector2(out, EAVE), Vector2(0, RIDGE)])
	_pile.extrude(BRICK, t, gable, 0.0, WALL)
	_pile.extrude(BRICK, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -DEEP)), gable, 0.0, WALL)
	# фундамент с цоколем и пол
	_pile.box(_floor, t, Vector3(0, BASE * 0.5, -DEEP * 0.5), Vector3(HALF * 2.0, -BASE, DEEP), Color.WHITE, [Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD])
	_solid_box(t.translated(Vector3(0, BASE * 0.5, (-DEEP - WALL) * 0.5)), Vector3(out * 2.0, -BASE, DEEP + WALL))
	var tall := 0.28 - BASE
	var y := (0.28 + BASE) * 0.5
	for side: float in [-1.0, 1.0]:
		_pile.box(LINTEL, t, Vector3(side * (out - 0.12), y, -DEEP * 0.5), Vector3(0.36, tall, DEEP + WALL * 2.0 + 0.12), Color.WHITE, [Vector3.DOWN])
	_pile.box(LINTEL, t, Vector3(0, y, -DEEP - WALL + 0.12), Vector3(out * 2.0, tall, 0.36), Color.WHITE, [Vector3.DOWN])
	# внутри низ крашеный, верх белёный
	for row: Array in [[Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-HALF, 0, 0)), DEEP, 0.0], [Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(HALF, 0, -DEEP)), DEEP, 0.0], [Transform3D(Basis.IDENTITY, Vector3(-HALF, 0, -DEEP)), HALF * 2.0, 0.0]]:
		_lining(row[0], 0.0, row[1], 0.0, EAVE)


## Отделка стены изнутри: от a до b по длине, от low до high по высоте.
func _lining(t: Transform3D, a: float, b: float, low: float, high: float) -> void:
	var n := t.basis.z
	if low < 1.4:
		var top := minf(high, 1.4)
		_pile.quad(_props, t * Vector3(a, low, 0.012), t * Vector3(b, low, 0.012), t * Vector3(b, top, 0.012), t * Vector3(a, top, 0.012), n, PANEL)
	if high > 1.4:
		var from := maxf(low, 1.4)
		_pile.quad(LIME, t * Vector3(a, from, 0.012), t * Vector3(b, from, 0.012), t * Vector3(b, high, 0.012), t * Vector3(a, high, 0.012), n)


func _front() -> void:
	var t := Transform3D.IDENTITY
	var inner := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var left := GATE_X - GATE_HALF
	var right := GATE_X + GATE_HALF
	var w := WINDOW
	# куски вокруг ворот и окна: X от и до, Y от и до
	for r: Array in [[-HALF, left, 0.0, EAVE], [left, right, GATE_TOP, EAVE], [right, w.position.x, 0.0, EAVE], [w.end.x, HALF, 0.0, EAVE], [w.position.x, w.end.x, 0.0, w.position.y], [w.position.x, w.end.x, w.end.y, EAVE]]:
		var c := Vector3((r[0] + r[1]) * 0.5, (r[2] + r[3]) * 0.5, WALL * 0.5)
		_pile.box(BRICK, t, c, Vector3(r[1] - r[0], r[3] - r[2], WALL), Color.WHITE, [Vector3.DOWN, Vector3.UP, Vector3.FORWARD])
		_lining(inner, -r[1], -r[0], r[2], r[3])
	_pile.box(LINTEL, t, Vector3(GATE_X, GATE_TOP + 0.11, WALL * 0.5), Vector3(GATE_HALF * 2.0 + 0.5, 0.22, WALL + 0.06))
	_pile.box(LINTEL, t, Vector3(w.get_center().x, w.end.y + 0.07, WALL * 0.5), Vector3(w.size.x + 0.4, 0.14, WALL + 0.05))
	_pile.box(LINTEL, t, Vector3(w.get_center().x, w.position.y - 0.04, WALL * 0.5 + 0.03), Vector3(w.size.x + 0.16, 0.08, WALL + 0.12))
	for r: Array in [[-HALF - WALL, left], [right, HALF + WALL]]:
		var wide: float = r[1] - r[0]
		var x: float = (r[0] + r[1]) * 0.5
		_pile.box(LINTEL, t, Vector3(x, (0.28 + BASE) * 0.5, WALL * 0.5 + 0.03), Vector3(wide, 0.28 - BASE, WALL + 0.06), Color.WHITE, [Vector3.DOWN, Vector3.FORWARD])
		_solid_box(t.translated(Vector3(x, (EAVE + BASE) * 0.5, WALL * 0.5 + 0.015)), Vector3(wide, EAVE - BASE, WALL + 0.03))
	_solid_box(t.translated(Vector3(GATE_X, (GATE_TOP + EAVE) * 0.5, WALL * 0.5)), Vector3(GATE_HALF * 2.0, EAVE - GATE_TOP, WALL))
	# окно
	var frame := Vector3(w.get_center().x, w.get_center().y, 0.17)
	for k in 3:
		_pile.box(WHITE, t, frame + Vector3((k - 1) * (w.size.x - 0.07) * 0.5, 0, 0), Vector3(0.07, w.size.y, 0.07))
	for y: float in [-0.5, 0.18, 0.5]:
		_pile.box(WHITE, t, frame + Vector3(0, y * (w.size.y - 0.07), 0), Vector3(w.size.x, 0.07, 0.065))
	var half := Vector2(w.size.x, w.size.y) * 0.5
	_pile.quad(_pane, frame + Vector3(-half.x, -half.y, 0), frame + Vector3(half.x, -half.y, 0), frame + Vector3(half.x, half.y, 0), frame + Vector3(-half.x, half.y, 0), Vector3.BACK)
	# решётка снаружи
	for k in 7:
		_pile.box(_props, t, Vector3(w.position.x + (k + 0.5) * w.size.x / 7.0, w.get_center().y, 0.27), Vector3(0.016, w.size.y, 0.016), IRON, [Vector3.UP, Vector3.DOWN])
	# створки распахнуты вдоль стены
	_leaf(Transform3D(Basis(Vector3.UP, deg_to_rad(6)), Vector3(left, 0, 0.4)), -1.0)
	_leaf(Transform3D(Basis(Vector3.UP, deg_to_rad(-6)), Vector3(right, 0, 0.4)), 1.0)
	_sign()


## Створка ворот: петли в начале координат, полотно уходит в сторону side.
func _leaf(t: Transform3D, side: float) -> void:
	var wide := GATE_HALF - 0.03
	var tall := GATE_TOP - 0.16
	var c := Vector3(side * wide * 0.5, 0.1 + tall * 0.5, 0.0)
	_pile.box(GATE, t, c, Vector3(wide, tall, 0.025))
	for y: float in [0.16, 1.55, 2.88]:
		_pile.box(GATE, t, Vector3(c.x, y, 0.04), Vector3(wide, 0.07, 0.06))
	for x: float in [0.035, wide - 0.035]:
		_pile.box(GATE, t, Vector3(side * x, c.y, 0.04), Vector3(0.07, tall, 0.055))
	var run := Vector2(wide - 0.1, 1.3)
	for y: float in [0.86, 2.215]:
		var turn := Basis(Vector3.BACK, atan2(run.y, run.x) * side * (1.0 if y < 1.0 else -1.0))
		_pile.box(GATE, t * Transform3D(turn, Vector3(c.x, y, 0.035)), Vector3.ZERO, Vector3(run.length(), 0.05, 0.03))
	for y: float in [0.5, 2.5]:
		_pile.lathe(_props, t * Transform3D(Basis.IDENTITY, Vector3(0, y, 0.0)), PackedVector2Array([Vector2(0.03, 0), Vector2(0.03, 0.18)]), 6, 0.0, TAU, IRON)
	_solid_box(t * Transform3D(Basis.IDENTITY, c + Vector3(0, 0, 0.02)), Vector3(wide, tall, 0.1))


## Вывеска, которую Михалыч написал сам: буквы немного пляшут.
func _sign() -> void:
	var t := Transform3D(Basis(Vector3.BACK, deg_to_rad(0.6)), Vector3(GATE_X, 3.72, WALL + 0.04))
	_pile.box(SIGN, t, Vector3.ZERO, Vector3(4.3, 0.9, 0.05), Color.WHITE, NO_BACK)
	for y: float in [-0.44, 0.44]:
		_pile.box(WOOD, t, Vector3(0, y, 0.01), Vector3(4.36, 0.05, 0.07))
	for x: float in [-2.155, 2.155]:
		_pile.box(WOOD, t, Vector3(x, 0, 0.01), Vector3(0.05, 0.93, 0.07))
	_letters(WHITE, t.translated_local(Vector3(0, 0.12, 0.03)), "МИХАЛЫЧ", 0.44, 1.0)
	_letters(YELLOW, t.translated_local(Vector3(0, -0.27, 0.03)), "РЕМОНТ • ТЮНИНГ • ЖИГУЛИ", 0.19, 0.5)


func _letters(material: Material, t: Transform3D, line: String, tall: float, shake: float) -> void:
	var font := ThemeDB.fallback_font
	var scale := tall / 23.0  # как в Pile.text
	var x := -font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x * 0.5
	for i in line.length():
		var step := font.get_string_size(line[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
		if line[i] != " ":
			var turn := Basis(Vector3.BACK, _rng.randf_range(-0.05, 0.05) * shake).scaled(Vector3.ONE * _rng.randf_range(0.96, 1.05))
			_pile.text(material, t * Transform3D(turn, Vector3((x + step * 0.5) * scale, _rng.randf_range(-0.02, 0.02) * shake, 0)), line[i], tall, 0.0, 1.06)
		x += step


func _roof() -> void:
	var out := HALF + WALL + 0.4
	var slope := (RIDGE - EAVE) / (HALF + WALL)
	var front := WALL + 0.45
	var back := -DEEP - WALL - 0.35
	for side: float in [-1.0, 1.0]:
		var n := Vector3(side * slope, 1, 0).normalized()
		var top := Vector3(0, RIDGE + 0.1, 0)
		var low := Vector3(side * out, RIDGE + 0.1 - out * slope, 0)
		var a := Vector3(0, 0, front)
		var b := Vector3(0, 0, back)
		var far := top.distance_to(low)
		_pile.quad(SLATE, top + a, low + a, low + b, top + b, n, Color.WHITE, [Vector2(front, 0), Vector2(front, far), Vector2(back, far), Vector2(back, 0)])
		var under := Vector3(0, -0.07, 0)
		_pile.quad(PLANK, top + a + under, low + a + under, low + b + under, top + b + under, -n)
		# ветровые доски и свес
		for z: float in [front, back]:
			var face := Vector3(0, 0, signf(z + 4.0))
			var edge := Vector3(0, 0, z)
			_pile.quad(PLANK, top + edge, low + edge, low + edge - Vector3(0, 0.16, 0), top + edge - Vector3(0, 0.16, 0), face)
		_pile.quad(PLANK, low + a, low + b, low + b + under, low + a + under, Vector3(side, 0, 0))
		var middle := (top + low) * 0.5
		_solid_box(Transform3D(Basis(Vector3.BACK, -side * atan(slope)), middle + Vector3(0, -0.06, (front + back) * 0.5)), Vector3(far, 0.12, front - back))
	_pile.box(LINTEL, Transform3D.IDENTITY, Vector3(0, RIDGE + 0.1, (front + back) * 0.5), Vector3(0.34, 0.07, front - back))
	# потолок из досок на балках
	var y := EAVE - 0.005
	_pile.quad(WOOD, Vector3(-HALF, y, 0.0), Vector3(HALF, y, 0.0), Vector3(HALF, y, -DEEP), Vector3(-HALF, y, -DEEP), Vector3.DOWN)
	for k in 5:
		_pile.box(PLANK, Transform3D.IDENTITY, Vector3(0, EAVE - 0.08, -0.8 - k * 1.6), Vector3(HALF * 2.0, 0.16, 0.13), Color.WHITE, [Vector3.UP, Vector3.LEFT, Vector3.RIGHT])


## Пандус от пола вниз без порожка и отмостка по бокам от него.
func _ramp() -> void:
	var h := RAMP.x * 0.5
	var l := GATE_X - h
	var r := GATE_X + h
	var n := Vector3(0, RAMP.z, RAMP.y).normalized()
	_pile.quad(_floor, Vector3(l, 0, 0), Vector3(r, 0, 0), Vector3(r, -RAMP.y, RAMP.z), Vector3(l, -RAMP.y, RAMP.z), n)
	for x: float in [l, r]:
		_pile.quad(_floor, Vector3(x, 0, 0), Vector3(x, -RAMP.y, RAMP.z), Vector3(x, BASE, RAMP.z), Vector3(x, BASE, 0), Vector3(signf(x - GATE_X), 0, 0))
	_pile.quad(_floor, Vector3(l, -RAMP.y, RAMP.z), Vector3(r, -RAMP.y, RAMP.z), Vector3(r, BASE, RAMP.z), Vector3(l, BASE, RAMP.z), Vector3.BACK)
	_pile.quad(_floor, Vector3(l, BASE, 0), Vector3(r, BASE, 0), Vector3(r, BASE, RAMP.z), Vector3(l, BASE, RAMP.z), Vector3.DOWN)
	var thick := 0.7
	var far := Vector2(RAMP.y, RAMP.z).length()
	var turn := Basis(Vector3.RIGHT, atan2(RAMP.y, RAMP.z))
	_solid_box(Transform3D(turn, Vector3(GATE_X, -RAMP.y * 0.5, RAMP.z * 0.5) - n * thick * 0.5), Vector3(RAMP.x, thick, far))
	for p: Rect2 in [Rect2(-5.85, 0.3, l + 5.85, PAD - 0.3), Rect2(r, 0.3, 6.75 - r, PAD - 0.3), Rect2(5.8, -3.2, 0.95, 3.5)]:
		var c := Vector3(p.get_center().x, (BASE - 0.1) * 0.5, p.get_center().y)
		var size := Vector3(p.size.x, -BASE - 0.1, p.size.y)
		_pile.box(_floor, Transform3D.IDENTITY, c, size, Color.WHITE, [Vector3.DOWN])
		_solid_box(Transform3D(Basis.IDENTITY, c), size)


# --- грязь ---

func _grime() -> void:
	# масло на полу
	for row: Array in [[-1.2, -2.7, 0.62, 0.75], [-0.75, -3.5, 0.3, 0.6], [-1.7, -5.1, 0.42, 0.55], [0.9, -5.9, 0.5, 0.5], [3.1, -5.6, 0.55, 0.75], [-3.6, -1.5, 0.35, 0.4], [3.9, -3.2, 0.5, 0.5], [-4.2, -6.3, 0.45, 0.5], [2.7, -1.9, 0.3, 0.4]]:
		_blot(Vector3(row[0], 0.005, row[1]), Vector3.RIGHT, Vector3.BACK, row[2], row[3], Color("16130f"))
	# две накатанные колеи через ворота
	for x: float in [-0.68, 0.68]:
		var c := Color("2a2622")
		for z: Array in [[-5.4, 0.0, 0.0, 0.35], [0.0, 5.6, 0.35, 0.0]]:
			for s: float in [-1.0, 1.0]:
				var p := func(w: float, at: float) -> Vector3: return Vector3(GATE_X + x + w * 0.13 * s, 0.006 - maxf(at, 0.0) * RAMP.y / RAMP.z, at)
				_fade([p.call(0, z[0]), p.call(0, z[1]), p.call(1, z[1]), p.call(1, z[0])], [Color(c, z[2]), Color(c, z[3]), Color(c, 0), Color(c, 0)], Vector3.UP)
	# подтёки и пыль по низу стен
	var out := HALF + WALL + 0.065
	for row: Array in [[Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-out, 0, -DEEP - WALL)), DEEP + WALL * 2.0], [Transform3D(Basis(Vector3.UP, PI / 2), Vector3(out, 0, WALL)), DEEP + WALL * 2.0], [Transform3D(Basis(Vector3.UP, PI), Vector3(HALF + WALL, 0, -DEEP - WALL - 0.065)), (HALF + WALL) * 2.0]]:
		_band(row[0], 0.0, row[1], -1.0, 0.3, Color("3d3325"), 0.6)
		_band(row[0].translated_local(Vector3(0, 0, -0.06)), 0.0, row[1], 0.28, 1.0, Color("3d3325"), 0.45)
	_band(Transform3D(Basis.IDENTITY, Vector3(0, 0, WALL + 0.008)), -5.8, GATE_X - GATE_HALF - 0.01, 0.28, 1.1, Color("3d3325"), 0.5)
	_band(Transform3D(Basis.IDENTITY, Vector3(0, 0, WALL + 0.008)), GATE_X + GATE_HALF + 0.01, 5.8, 0.28, 0.98, Color("3d3325"), 0.5)
	for row: Array in [[Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-HALF + 0.02, 0, 0)), DEEP], [Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(HALF - 0.02, 0, -DEEP)), DEEP], [Transform3D(Basis.IDENTITY, Vector3(-HALF, 0, -DEEP + 0.02)), HALF * 2.0]]:
		_band(row[0], 0.0, row[1], 0.0, 0.55, Color("241f19"), 0.6)


## Полоса грязи: внизу густая, кверху сходит на нет неровным краем.
func _band(t: Transform3D, a: float, b: float, low: float, high: float, tone: Color, strong: float) -> void:
	var n := maxi(2, roundi((b - a) / 0.7))
	var was := _rng.randf_range(0.5, 1.0)
	for i in n:
		var now := _rng.randf_range(0.5, 1.0)
		var x := lerpf(a, b, i / float(n))
		var y := lerpf(a, b, (i + 1) / float(n))
		_fade([t * Vector3(x, low, 0), t * Vector3(y, low, 0), t * Vector3(y, lerpf(low, high, now), 0), t * Vector3(x, lerpf(low, high, was), 0)],
			[Color(tone, strong * was), Color(tone, strong * now), Color(tone, 0), Color(tone, 0)], t.basis.z)
		was = now


func _fade(p: Array, tones: Array, n: Vector3) -> void:
	for k: Array in [[0, 1, 2], [0, 2, 3]]:
		_soft(p[k[0]], p[k[1]], p[k[2]], tones[k[0]], tones[k[1]], tones[k[2]], n)


func _soft(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, n: Vector3) -> void:
	var rows := [[a, ca], [b, cb], [c, cc]]
	if (b - a).cross(c - a).dot(n) > 0.0:
		rows.reverse()
	var made: SurfaceTool = _pile.tool(_stain)
	for row: Array in rows:
		made.set_color(row[1])
		made.set_normal(n)
		made.set_uv(Vector2.ZERO)
		made.add_vertex(row[0])


func _blot(at: Vector3, u: Vector3, v: Vector3, r: float, strong: float, tone: Color) -> void:
	var n := v.cross(u).normalized()
	var k := 14
	var inner: Array[Vector3] = []
	var outer: Array[Vector3] = []
	for i in k:
		var a := TAU * i / k
		var far := r * _rng.randf_range(0.7, 1.15)
		var d := u * cos(a) + v * sin(a)
		inner.append(at + d * far * 0.6)
		outer.append(at + d * far)
	for i in k:
		var j := (i + 1) % k
		var full := Color(tone, strong)
		var none := Color(tone, 0.0)
		_soft(at, inner[i], inner[j], full, full, full, n)
		_soft(inner[i], outer[i], outer[j], full, none, none, n)
		_soft(inner[i], outer[j], inner[j], full, none, full, n)


# --- мастерская ---

func _bench_side() -> void:
	# верстак вдоль правой стены: X по длине стены, Z от стены
	var t := Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(HALF - 0.02, 0, -3.9))
	_pile.box(WOOD, t, Vector3(0, 0.87, 0.36), Vector3(2.8, 0.07, 0.72))
	_pile.box(PLANK, t, Vector3(0, 0.25, 0.36), Vector3(2.6, 0.04, 0.6))
	for x: float in [-1.3, 0.0, 1.3]:
		for z: float in [0.07, 0.65]:
			_pile.box(PLANK, t, Vector3(x, 0.42, z), Vector3(0.09, 0.84, 0.09), Color.WHITE, [Vector3.UP, Vector3.DOWN])
	_pile.box(WOOD, t, Vector3(0.72, 0.68, 0.38), Vector3(1.1, 0.26, 0.6))
	for x: float in [0.45, 0.99]:
		_pile.box(_props, t, Vector3(x, 0.68, 0.69), Vector3(0.14, 0.025, 0.03), IRON)
	_solid_box(t * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0.36)), Vector3(2.8, 0.9, 0.72))
	_vice(t * Transform3D(Basis.IDENTITY, Vector3(-0.95, 0.905, 0.5)))
	_toolbox(t * Transform3D(Basis(Vector3.UP, 0.15), Vector3(0.95, 0.905, 0.3)), RED)
	_can(t, Vector3(0.3, 0.905, 0.2), 0.05, 0.16, OCHRE)
	_can(t, Vector3(0.43, 0.905, 0.16), 0.045, 0.2, BLUE)
	_wrench(t * Transform3D(Basis(Vector3.RIGHT, -PI / 2).rotated(Vector3.UP, 0.5), Vector3(-0.3, 0.91, 0.48)), 0.26)
	_wrench(t * Transform3D(Basis(Vector3.RIGHT, -PI / 2).rotated(Vector3.UP, 0.9), Vector3(-0.1, 0.91, 0.42)), 0.2)
	_pile.box(_props, t * Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.1, 0.915, 0.5)), Vector3.ZERO, Vector3(0.3, 0.02, 0.22), Color("8a6f5c"))  # ветошь
	# поршни, которые Михалыч никак не выбросит
	for k in 2:
		_pile.lathe(_props, t.translated_local(Vector3(0.62 - k * 0.13, 0.905, 0.52 - k * 0.1)), PackedVector2Array([Vector2(0.04, 0), Vector2(0.04, 0.055), Vector2(0.037, 0.058), Vector2(0.04, 0.062), Vector2(0.04, 0.08), Vector2(0, 0.08)]), 12, 0.0, TAU, ALU)
	# щит с инструментом
	var board := t.translated_local(Vector3(0, 1.72, 0.02))
	_pile.box(PLANK, board, Vector3(0, 0, 0.01), Vector3(2.5, 1.0, 0.03), Color.WHITE, NO_BACK)
	for k in 8:
		_wrench(board * Transform3D(Basis.IDENTITY, Vector3(-1.1 + k * 0.1, 0.36 - (0.34 - k * 0.022), 0.035)), 0.34 - k * 0.022)
	for k in 5:
		var at := board.translated_local(Vector3(-0.18 + k * 0.09, 0.4, 0.05))
		_pile.lathe(_props, at, PackedVector2Array([Vector2(0.0, -0.13), Vector2(0.016, -0.12), Vector2(0.018, -0.02), Vector2(0, 0)]), 6, 0.0, TAU, [RED, OCHRE, RED, GREEN, BLUE][k])
		_pile.lathe(_props, at, PackedVector2Array([Vector2(0.005, -0.3 + k * 0.02), Vector2(0.005, -0.12)]), 5, 0.0, TAU, STEEL)
	_hammer(board.translated_local(Vector3(0.42, 0.33, 0.06)), 0.32)
	_hammer(board.translated_local(Vector3(0.62, 0.3, 0.06)), 0.26)
	# ножовка
	_pile.box(_props, board, Vector3(0.98, 0.16, 0.045), Vector3(0.4, 0.02, 0.006), STEEL)
	_pile.tube(_props, board, [Vector3(0.78, 0.16, 0.045), Vector3(0.78, 0.27, 0.045), Vector3(1.16, 0.27, 0.045), Vector3(1.18, 0.16, 0.045)], 0.007, 4, IRON)
	_pile.box(_props, board, Vector3(1.19, 0.12, 0.045), Vector3(0.03, 0.12, 0.025), RED)
	# ремни и кольца проводов
	for k in 3:
		_ring(board * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-0.95 + k * 0.33, -0.25, 0.045)), 0.13 - k * 0.015, 0.011, [TIRE, TIRE, RED][k], 14, 4)
	# головки в ряд
	_pile.box(WOOD, board, Vector3(0.55, -0.28, 0.06), Vector3(1.15, 0.03, 0.08))
	for k in 9:
		_pile.lathe(_props, board.translated_local(Vector3(0.06 + k * 0.12, -0.265, 0.065)), PackedVector2Array([Vector2(0.014 + k * 0.0022, 0), Vector2(0.014 + k * 0.0022, 0.045 + k * 0.003), Vector2(0, 0.045 + k * 0.003)]), 8, 0.0, TAU, STEEL)
	# стол с чайником под окном
	var tea := Transform3D(Basis.IDENTITY, Vector3(4.55, 0, -0.48))
	_pile.box(WOOD, tea, Vector3(0, 0.72, 0), Vector3(1.3, 0.04, 0.7))
	for x: float in [-0.58, 0.58]:
		for z: float in [-0.28, 0.28]:
			_pile.box(WOOD, tea, Vector3(x, 0.35, z), Vector3(0.05, 0.7, 0.05), Color.WHITE, [Vector3.UP, Vector3.DOWN])
	_solid_box(tea.translated_local(Vector3(0, 0.37, 0)), Vector3(1.3, 0.74, 0.7))
	_kettle(tea.translated_local(Vector3(-0.35, 0.74, 0.08)))
	for x: float in [0.0, 0.2]:
		_pile.lathe(_props, tea.translated_local(Vector3(x, 0.74, -0.1 - x * 0.4)), PackedVector2Array([Vector2(0.028, 0), Vector2(0.036, 0.09), Vector2(0.031, 0.09), Vector2(0.025, 0.02), Vector2(0, 0.02)]), 10, 0.0, TAU, CREAM if x < 0.1 else BLUE)
	_radio(tea * Transform3D(Basis(Vector3.UP, PI + 0.35), Vector3(0.42, 0.74, 0.12)))
	# табурет
	var stool := Transform3D(Basis(Vector3.UP, 0.3), Vector3(4.2, 0, -1.25))
	_pile.box(WOOD, stool, Vector3(0, 0.44, 0), Vector3(0.36, 0.04, 0.36))
	for x: float in [-0.14, 0.14]:
		for z: float in [-0.14, 0.14]:
			_pile.box(PLANK, stool, Vector3(x, 0.21, z), Vector3(0.04, 0.42, 0.04), Color.WHITE, [Vector3.UP, Vector3.DOWN])
	_calendar(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(HALF - 0.03, 1.75, -1.55)))
	_engine(Transform3D(Basis(Vector3.UP, 0.5), Vector3(3.25, 0, -6.1)))


func _back_side() -> void:
	# стеллаж у задней стены справа и слева
	_shelf(Transform3D(Basis.IDENTITY, Vector3(4.35, 0, -DEEP + 0.03)), 2.1)
	_shelf(Transform3D(Basis.IDENTITY, Vector3(-3.4, 0, -DEEP + 0.03)), 2.4)
	# покрышки стопкой, лысая сверху наискось
	for k in 4:
		_tire(Transform3D(Basis(Vector3.UP, k * 0.7), Vector3(2.45, 0.09 + k * 0.175, -7.62)), false)
	_solid_box(Transform3D(Basis.IDENTITY, Vector3(2.45, 0.36, -7.62)), Vector3(0.6, 0.72, 0.6))
	# колёса прислонены к стене
	for k in 3:
		_tire(Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.16), Vector3(-1.55 + k * 0.66, 0.3, -7.72)), true)
	_solid_box(Transform3D(Basis.IDENTITY, Vector3(-0.9, 0.3, -7.75)), Vector3(2.0, 0.6, 0.4))
	# капот на стене
	var hood := Transform3D(Basis(Vector3.BACK, 0.03), Vector3(-0.9, 1.95, -DEEP + 0.05))
	_pile.extrude(_props, hood, PackedVector2Array([Vector2(-0.6, -0.4), Vector2(0.6, -0.4), Vector2(0.66, 0.3), Vector2(0.58, 0.4), Vector2(-0.58, 0.4), Vector2(-0.66, 0.3)]), 0.0, 0.05, OCHRE)
	for x: float in [-0.34, 0.34]:
		_pile.box(_props, hood, Vector3(x, 0, 0.055), Vector3(0.03, 0.74, 0.02), OCHRE.darkened(0.15), NO_BACK)
	# рулевое колесо
	var wheel := Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(1.05, 1.95, -DEEP + 0.08))
	_ring(wheel, 0.2, 0.013, TIRE, 20, 6)
	_pile.box(_props, wheel, Vector3.ZERO, Vector3(0.38, 0.015, 0.05), IRON)
	_pile.lathe(_props, wheel.translated_local(Vector3(0, -0.01, 0)), PackedVector2Array([Vector2(0.05, 0), Vector2(0.045, 0.03), Vector2(0, 0.035)]), 12, 0.0, TAU, IRON)


func _left_side() -> void:
	# бочка масла с кружкой
	var drum := Transform3D(Basis.IDENTITY, Vector3(-5.1, 0, -6.55))
	_drum(drum, BLUE)
	_solid_box(drum.translated_local(Vector3(0, 0.44, 0)), Vector3(0.58, 0.88, 0.58))
	# железный шкаф
	var t := Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-HALF + 0.02, 0, -4.9))
	_pile.box(_props, t, Vector3(0, 0.95, 0.22), Vector3(1.1, 1.9, 0.44), Color("6f7f78"))
	_pile.box(_props, t, Vector3(0, 0.95, 0.445), Vector3(0.012, 1.8, 0.01), IRON, NO_BACK)
	for x: float in [-0.08, 0.08]:
		_pile.box(_props, t, Vector3(x, 1.0, 0.455), Vector3(0.02, 0.14, 0.02), STEEL, NO_BACK)
	_toolbox(t * Transform3D(Basis(Vector3.UP, -0.1), Vector3(-0.2, 1.9, 0.22)), GREEN)
	_solid_box(t * Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 0.22)), Vector3(1.1, 1.9, 0.44))
	# дверь Жигулей у стены
	_door(Transform3D(Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, -0.13), Vector3(-HALF + 0.19, 0.0, -3.3)), _props, CREAM)
	_solid_box(Transform3D(Basis.IDENTITY, Vector3(-5.36, 0.5, -3.3)), Vector3(0.26, 1.0, 1.1))
	_jack(Transform3D(Basis(Vector3.UP, 1.9), Vector3(-4.95, 0, -2.1)))
	_solid_box(Transform3D(Basis.IDENTITY, Vector3(-5.05, 0.1, -2.1)), Vector3(0.8, 0.2, 0.45))
	# канистры и подставки
	for k in 2:
		_jerrycan(Transform3D(Basis(Vector3.UP, 1.5 + k * 0.2), Vector3(-5.2, 0, -1.25 + k * 0.33)), [GREEN, RED][k])
	_solid_box(Transform3D(Basis.IDENTITY, Vector3(-5.2, 0.23, -1.08)), Vector3(0.45, 0.46, 0.6))
	# ремни и шланг на гвоздях
	for k in 2:
		_ring(Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-HALF + 0.05, 1.75, -1.5 - k * 0.5)), 0.24, 0.02, [TIRE, Color("7a2d22")][k], 18, 5)
		_ring(Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-HALF + 0.09, 1.72, -1.52 - k * 0.5)), 0.24, 0.02, [TIRE, Color("7a2d22")][k], 18, 5)


func _shelf(t: Transform3D, wide: float) -> void:
	for x: float in [-wide * 0.5 + 0.03, wide * 0.5 - 0.03]:
		for z: float in [0.04, 0.46]:
			_pile.box(_props, t, Vector3(x, 1.05, z), Vector3(0.04, 2.1, 0.04), IRON, [Vector3.DOWN])
	for y: float in [0.3, 0.9, 1.5, 2.06]:
		_pile.box(PLANK, t, Vector3(0, y, 0.25), Vector3(wide, 0.035, 0.48))
		var x := -wide * 0.5 + 0.16
		while x < wide * 0.5 - 0.16:
			var tone: Color = [RED, BLUE, GREEN, OCHRE, CREAM, STEEL, IRON][_rng.randi() % 7]
			var kind := _rng.randi() % 6
			if kind < 3:
				_can(t, Vector3(x, y + 0.018, _rng.randf_range(0.16, 0.34)), _rng.randf_range(0.05, 0.085), _rng.randf_range(0.13, 0.28), tone)
				x += 0.21
			elif kind < 5:
				var size := Vector3(_rng.randf_range(0.2, 0.32), _rng.randf_range(0.14, 0.3), 0.3)
				_pile.box(_props, t * Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.12, 0.12)), Vector3(x + 0.08, y + 0.018 + size.y * 0.5, 0.25)), Vector3.ZERO, size, [Color("9c7d55"), Color("a98a60"), tone.darkened(0.2)][_rng.randi() % 3], [Vector3.DOWN])
				x += 0.4
			else:
				x += 0.15
	_solid_box(t.translated_local(Vector3(0, 1.05, 0.25)), Vector3(wide, 2.1, 0.5))


func _can(t: Transform3D, at: Vector3, r: float, tall: float, tone: Color) -> void:
	var p := t.translated_local(at)
	_pile.lathe(_props, p, PackedVector2Array([Vector2(r, 0), Vector2(r, tall * 0.2)]), 10, 0.0, TAU, STEEL)
	_pile.lathe(_props, p, PackedVector2Array([Vector2(r, tall * 0.2), Vector2(r, tall * 0.85)]), 10, 0.0, TAU, tone)
	_pile.lathe(_props, p, PackedVector2Array([Vector2(r, tall * 0.85), Vector2(r, tall), Vector2(0, tall)]), 10, 0.0, TAU, STEEL)


## Кольцо в плоскости XZ.
func _ring(t: Transform3D, r: float, thick: float, tone: Color, sides := 16, cut := 6) -> void:
	var profile := PackedVector2Array()
	for k in cut + 1:
		var a := TAU * k / cut
		profile.append(Vector2(r + cos(a) * thick, sin(a) * thick))
	_pile.lathe(_props, t, profile, sides, 0.0, TAU, tone)


## Покрышка на 13 дюймов, лежит. rim: со штампованным диском.
func _tire(t: Transform3D, rim: bool) -> void:
	_pile.lathe(_props, t, PackedVector2Array([Vector2(0.17, -0.06), Vector2(0.2, -0.085), Vector2(0.27, -0.085), Vector2(0.3, -0.06), Vector2(0.3, 0.06), Vector2(0.27, 0.085), Vector2(0.2, 0.085), Vector2(0.17, 0.06), Vector2(0.17, -0.06)]), 18, 0.0, TAU, TIRE)
	if rim:
		_pile.lathe(_props, t, PackedVector2Array([Vector2(0.175, 0.07), Vector2(0.15, 0.03), Vector2(0.1, 0.02), Vector2(0.07, 0.05), Vector2(0, 0.05)]), 16, 0.0, TAU, STEEL)


func _drum(t: Transform3D, tone: Color) -> void:
	_pile.lathe(_props, t, PackedVector2Array([Vector2(0.285, 0), Vector2(0.285, 0.28), Vector2(0.298, 0.295), Vector2(0.285, 0.31), Vector2(0.285, 0.57), Vector2(0.298, 0.585), Vector2(0.285, 0.6), Vector2(0.285, 0.87), Vector2(0.27, 0.87), Vector2(0.27, 0.855), Vector2(0, 0.855)]), 20, 0.0, TAU, tone)
	_pile.lathe(_props, t.translated_local(Vector3(0.16, 0.855, 0.05)), PackedVector2Array([Vector2(0.03, 0), Vector2(0.03, 0.02), Vector2(0, 0.02)]), 8, 0.0, TAU, IRON)
	_can(t, Vector3(-0.08, 0.855, 0.0), 0.05, 0.11, CREAM)


func _vice(t: Transform3D) -> void:
	_pile.box(_props, t, Vector3(0, 0.025, 0), Vector3(0.2, 0.05, 0.2), BLUE)
	_pile.box(_props, t, Vector3(0, 0.09, -0.03), Vector3(0.11, 0.1, 0.18), BLUE)
	_pile.box(_props, t, Vector3(0, 0.17, -0.02), Vector3(0.19, 0.07, 0.07), BLUE)
	_pile.box(_props, t, Vector3(0, 0.15, 0.11), Vector3(0.19, 0.11, 0.06), BLUE)
	for z: float in [0.022, 0.072]:
		_pile.box(_props, t, Vector3(0, 0.2, z), Vector3(0.18, 0.03, 0.018), STEEL)
	_pile.tube(_props, t, [Vector3(0, 0.11, 0.05), Vector3(0, 0.11, 0.25)], 0.016, 8, STEEL)
	_pile.tube(_props, t, [Vector3(-0.11, 0.07, 0.235), Vector3(0.11, 0.15, 0.235)], 0.008, 6, STEEL)


func _toolbox(t: Transform3D, tone: Color) -> void:
	_pile.box(_props, t, Vector3(0, 0.1, 0), Vector3(0.46, 0.2, 0.22), tone)
	_pile.box(_props, t, Vector3(0, 0.215, 0), Vector3(0.47, 0.03, 0.23), tone.darkened(0.25))
	_pile.tube(_props, t, [Vector3(-0.12, 0.22, 0), Vector3(-0.1, 0.28, 0), Vector3(0.1, 0.28, 0), Vector3(0.12, 0.22, 0)], 0.009, 5, IRON)


## Рожковый ключ длиной long, висит вдоль Y от начала вверх.
func _wrench(t: Transform3D, long: float) -> void:
	var w := long * 0.045
	_pile.box(_props, t, Vector3(0, long * 0.5, 0), Vector3(w * 2.0, long * 0.8, 0.007), STEEL, NO_BACK)
	var r := long * 0.1
	var jaw := PackedVector2Array()
	for a: float in [-240.0, -200.0, -160.0, -120.0, -80.0, -40.0, 0.0, 40.0]:
		jaw.append(Vector2.from_angle(deg_to_rad(a + 10.0)) * r)
	jaw.append(Vector2(r * 0.35, r * 0.1))
	jaw.append(Vector2(-r * 0.35, r * 0.1))
	_pile.extrude(_props, t.translated_local(Vector3(0, long * 0.93, 0)), jaw, -0.004, 0.006, STEEL)
	_pile.extrude(_props, t * Transform3D(Basis(Vector3.BACK, PI), Vector3(0, long * 0.07, 0)), jaw, -0.004, 0.006, STEEL)


func _hammer(t: Transform3D, long: float) -> void:
	_pile.box(_props, t, Vector3(0, -long * 0.5, 0), Vector3(0.024, long, 0.02), Color("a98a60"))
	_pile.box(_props, t, Vector3(0.01, 0, 0), Vector3(0.13, 0.035, 0.035), IRON)


func _kettle(t: Transform3D) -> void:
	_pile.lathe(_props, t, PackedVector2Array([Vector2(0.095, 0), Vector2(0.105, 0.04), Vector2(0.095, 0.11), Vector2(0.06, 0.15), Vector2(0.02, 0.16), Vector2(0.012, 0.185), Vector2(0, 0.187)]), 16, 0.0, TAU, RED)
	_pile.tube(_props, t, [Vector3(-0.09, 0.06, 0), Vector3(-0.15, 0.1, 0), Vector3(-0.175, 0.15, 0)], 0.014, 6, RED)
	_pile.tube(_props, t, [Vector3(-0.07, 0.14, 0), Vector3(-0.06, 0.22, 0), Vector3(0.06, 0.22, 0), Vector3(0.07, 0.14, 0)], 0.007, 5, IRON)


## Приёмник лицом по +Z.
func _radio(t: Transform3D) -> void:
	_pile.box(_props, t, Vector3(0, 0.1, 0), Vector3(0.34, 0.2, 0.09), Color("5b3a24"))
	_pile.box(_props, t, Vector3(0, 0.1, 0.047), Vector3(0.32, 0.18, 0.006), CREAM, NO_BACK)
	for k in 7:
		_pile.box(_props, t, Vector3(-0.07, 0.035 + k * 0.021, 0.052), Vector3(0.15, 0.009, 0.006), IRON, NO_BACK)
	_pile.box(_props, t, Vector3(0.085, 0.145, 0.052), Vector3(0.12, 0.04, 0.006), Color("2f4a3a"), NO_BACK)
	for x: float in [0.055, 0.115]:
		_pile.lathe(_props, t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 0.07, 0.05)), PackedVector2Array([Vector2(0.02, 0), Vector2(0.018, 0.014), Vector2(0, 0.014)]), 10, 0.0, TAU, IRON)
	_pile.tube(_props, t, [Vector3(0.14, 0.2, -0.03), Vector3(0.32, 0.56, -0.05)], 0.003, 4, STEEL)


## Календарь: сверху море и солнце, снизу июль 2021 года.
func _calendar(t: Transform3D) -> void:
	_pile.box(_props, t, Vector3.ZERO, Vector3(0.42, 0.62, 0.008), Color("efeadb"), NO_BACK)
	var z := 0.006
	var strip := func(low: float, high: float, tone: Color) -> void:
		_pile.quad(_props, t * Vector3(-0.19, low, z), t * Vector3(0.19, low, z), t * Vector3(0.19, high, z), t * Vector3(-0.19, high, z), t.basis.z, tone)
	strip.call(0.02, 0.06, Color("d9bf84"))
	strip.call(0.06, 0.13, Color("2f7f9c"))
	strip.call(0.13, 0.2, Color("f2c27a"))
	strip.call(0.2, 0.29, Color("7fb6d6"))
	var sun := PackedVector2Array()
	for k in 9:
		sun.append(Vector2(0.06, 0.13) + Vector2.from_angle(PI * k / 8.0) * 0.035)
	_pile.extrude(_props, t, sun, z, z + 0.002, Color("f6e6a0"))
	for day in 31:
		var cell := day + 3  # 1 июля 2021 это четверг
		var at := Vector3(-0.165 + (cell % 7) * 0.055, -0.07 - floorf(cell / 7.0) * 0.045, z)
		_pile.box(_props, t, at, Vector3(0.026, 0.02, 0.002), RED if cell % 7 > 4 else IRON, [Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN])
	_pile.text(SIGN, t.translated_local(Vector3(0, -0.015, z + 0.001)), "ИЮЛЬ 2021", 0.032, 0.0)


## Жигулёвский мотор на стенде, коленвал вдоль X.
func _engine(t: Transform3D) -> void:
	for z: float in [-0.3, 0.3]:
		_pile.box(_props, t, Vector3(0, 0.07, z), Vector3(0.9, 0.06, 0.06), RED)
		for x: float in [-0.4, 0.4]:
			_pile.lathe(_props, t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 0.035, z - 0.015)), PackedVector2Array([Vector2(0, 0), Vector2(0.035, 0), Vector2(0.035, 0.03), Vector2(0, 0.03)]), 8, 0.0, TAU, IRON)
	_pile.box(_props, t, Vector3(-0.4, 0.07, 0), Vector3(0.06, 0.06, 0.6), RED)
	_pile.box(_props, t, Vector3(0.4, 0.07, 0), Vector3(0.06, 0.06, 0.6), RED)
	for x: float in [-0.33, 0.33]:
		for z: float in [-0.24, 0.24]:
			_pile.tube(_props, t, [Vector3(x, 0.09, z * 1.2), Vector3(x * 0.8, 0.6, z * 0.6)], 0.02, 6, RED)
	var e := t.translated_local(Vector3(0, 0.55, 0))
	_pile.box(_props, e, Vector3(0, 0.0, 0), Vector3(0.46, 0.14, 0.2), IRON)  # поддон
	_pile.box(_props, e, Vector3(0, 0.17, 0), Vector3(0.52, 0.22, 0.26), Color("4a5a66"))  # блок
	_pile.box(_props, e, Vector3(0, 0.335, 0), Vector3(0.54, 0.11, 0.23), ALU)  # головка
	_pile.box(_props, e, Vector3(0, 0.42, 0), Vector3(0.52, 0.06, 0.17), ALU.darkened(0.12))
	_pile.box(_props, e, Vector3(0, 0.462, 0), Vector3(0.48, 0.03, 0.12), ALU.darkened(0.05))
	_pile.lathe(_props, e.translated_local(Vector3(-0.15, 0.47, 0)), PackedVector2Array([Vector2(0.03, 0), Vector2(0.03, 0.03), Vector2(0, 0.03)]), 10, 0.0, TAU, IRON)
	var along := Basis(Vector3.BACK, -PI / 2)  # ось вращения по X
	_pile.lathe(_props, e * Transform3D(along, Vector3(0.27, 0.07, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.14, 0), Vector2(0.14, 0.03), Vector2(0.05, 0.035), Vector2(0, 0.035)]), 18, 0.0, TAU, STEEL)  # маховик
	_pile.lathe(_props, e * Transform3D(along, Vector3(-0.33, 0.06, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.07, 0), Vector2(0.06, 0.02), Vector2(0.07, 0.04), Vector2(0, 0.04)]), 14, 0.0, TAU, IRON)
	_pile.lathe(_props, e * Transform3D(along, Vector3(-0.33, 0.27, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.055, 0), Vector2(0.045, 0.02), Vector2(0.055, 0.04), Vector2(0, 0.04)]), 12, 0.0, TAU, IRON)
	for k in 4:  # выпуск с одной стороны, свечи с другой
		var x := -0.19 + k * 0.125
		_pile.tube(_props, e, [Vector3(x, 0.33, 0.11), Vector3(x, 0.32, 0.18), Vector3(x * 0.5, 0.2, 0.21), Vector3(0.02, 0.08, 0.21)], 0.02, 6, Color("7d4a33"))
		_pile.tube(_props, e, [Vector3(x, 0.3, -0.11), Vector3(x, 0.33, -0.17), Vector3(x * 0.6, 0.4, -0.2)], 0.007, 4, TIRE)
	_pile.lathe(_props, e.translated_local(Vector3(0.05, 0.36, 0.17)), PackedVector2Array([Vector2(0.045, 0), Vector2(0.045, 0.14), Vector2(0.13, 0.15), Vector2(0.13, 0.21), Vector2(0.12, 0.22), Vector2(0, 0.22)]), 18, 0.0, TAU, BLUE.darkened(0.35))  # кастрюля воздушного фильтра
	_solid_box(t.translated_local(Vector3(0, 0.5, 0)), Vector3(0.9, 1.0, 0.66))


## Подкатной домкрат носом по +Z.
func _jack(t: Transform3D) -> void:
	for x: float in [-0.12, 0.12]:
		_pile.box(_props, t, Vector3(x, 0.09, 0), Vector3(0.02, 0.1, 0.62), RED)
		for z: float in [-0.24, 0.27]:
			_pile.lathe(_props, t * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(x + 0.03, 0.045, z)), PackedVector2Array([Vector2(0, 0), Vector2(0.045, 0), Vector2(0.045, 0.03), Vector2(0, 0.03)]), 10, 0.0, TAU, IRON)
	_pile.box(_props, t * Transform3D(Basis(Vector3.RIGHT, -0.15), Vector3(0, 0.12, 0.05)), Vector3.ZERO, Vector3(0.08, 0.05, 0.44), RED)
	_pile.lathe(_props, t.translated_local(Vector3(0, 0.15, 0.25)), PackedVector2Array([Vector2(0.05, 0), Vector2(0.055, 0.025), Vector2(0, 0.02)]), 12, 0.0, TAU, IRON)
	_pile.box(_props, t, Vector3(0, 0.1, -0.2), Vector3(0.2, 0.08, 0.16), IRON)
	_pile.tube(_props, t, [Vector3(0, 0.14, -0.24), Vector3(0, 0.95, -0.52)], 0.014, 6, STEEL)
	_pile.tube(_props, t, [Vector3(0, 0.83, -0.48), Vector3(0, 0.96, -0.523)], 0.02, 6, IRON)


func _jerrycan(t: Transform3D, tone: Color) -> void:
	_pile.extrude(_props, t, PackedVector2Array([Vector2(-0.17, 0), Vector2(0.17, 0), Vector2(0.17, 0.36), Vector2(0.08, 0.42), Vector2(-0.17, 0.42)]), -0.08, 0.08, tone)
	_pile.extrude(_props, t * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), PackedVector2Array([Vector2(0.17, 0), Vector2(-0.17, 0), Vector2(-0.17, 0.36), Vector2(-0.08, 0.42), Vector2(0.17, 0.42)]), 0.0, 0.08, tone)
	_pile.tube(_props, t, [Vector3(-0.13, 0.42, 0), Vector3(-0.12, 0.46, 0), Vector3(0.03, 0.46, 0), Vector3(0.04, 0.42, 0)], 0.01, 5, tone.darkened(0.2))
	_pile.lathe(_props, t * Transform3D(Basis(Vector3.BACK, -0.6), Vector3(0.12, 0.38, 0)), PackedVector2Array([Vector2(0.026, 0), Vector2(0.026, 0.05), Vector2(0, 0.05)]), 8, 0.0, TAU, IRON)


## Дверь Жигулей: низ с ручкой и рамка окна. Стоит на Y=0, наружной стороной по +Z.
func _door(t: Transform3D, material: Material, tone: Color) -> void:
	_pile.extrude(material, t, PackedVector2Array([Vector2(-0.5, 0.06), Vector2(-0.44, 0), Vector2(0.46, 0), Vector2(0.5, 0.06), Vector2(0.5, 0.62), Vector2(-0.5, 0.62)]), -0.04, 0.04, tone)
	_pile.quad(_props, t * Vector3(-0.5, 0.03, -0.04), t * Vector3(0.5, 0.03, -0.04), t * Vector3(0.5, 0.62, -0.04), t * Vector3(-0.5, 0.62, -0.04), -t.basis.z, IRON)
	for run: Array in [[Vector3(-0.48, 0.62, 0), Vector3(-0.3, 1.04, 0)], [Vector3(-0.3, 1.04, 0), Vector3(0.46, 1.04, 0)], [Vector3(0.46, 1.04, 0), Vector3(0.48, 0.62, 0)], [Vector3(-0.2, 1.04, 0), Vector3(-0.2, 0.62, 0)]]:
		_pile.tube(material, t, run, 0.018, 5, tone)
	_pile.box(_props, t, Vector3(0, 0.44, 0.045), Vector3(1.0, 0.02, 0.012), STEEL, NO_BACK)
	_pile.box(_props, t, Vector3(0.38, 0.54, 0.05), Vector3(0.15, 0.025, 0.03), STEEL, NO_BACK)


func _lamps() -> void:
	for at: Vector3 in [Vector3(GATE_X, 2.92, -2.3), Vector3(GATE_X, 2.92, -5.9), Vector3(4.6, 2.75, -3.9)]:
		var t := Transform3D(Basis.IDENTITY, at)
		_pile.tube(_props, t, [Vector3(0, 0.18, 0), Vector3(0, EAVE - at.y, 0)], 0.008, 4, IRON)
		_pile.lathe(_props, t, PackedVector2Array([Vector2(0.21, 0), Vector2(0.19, 0.05), Vector2(0.06, 0.13), Vector2(0.04, 0.2), Vector2(0, 0.2)]), 18, 0.0, TAU, GREEN)
		# изнанка плафона светлая: профиль сверху вниз
		_pile.lathe(_props, t, PackedVector2Array([Vector2(0, 0.12), Vector2(0.055, 0.12), Vector2(0.185, 0.045), Vector2(0.209, 0)]), 18, 0.0, TAU, CREAM)
		_pile.lathe(_bulb, t, PackedVector2Array([Vector2(0, 0.0), Vector2(0.03, 0.01), Vector2(0.04, 0.04), Vector2(0.025, 0.08), Vector2(0.015, 0.11)]), 10)


# --- снаружи ---

func _outside() -> void:
	var y := -0.1
	# две старые покрышки слева от ворот
	for k in 2:
		_tire(Transform3D(Basis(Vector3.UP, k), Vector3(-5.35 + k * 0.05, y + 0.09 + k * 0.175, 1.0 + k * 0.04)), false)
	_solid_box(Transform3D(Basis.IDENTITY, Vector3(-5.33, y + 0.18, 1.02)), Vector3(0.58, 0.36, 0.58))
	# лавка под окном
	var bench := Transform3D(Basis.IDENTITY, Vector3(4.35, y, 0.78))
	for k in 3:
		_pile.box(WOOD, bench, Vector3(0, 0.45, -0.13 + k * 0.13), Vector3(1.7, 0.04, 0.115))
	for x: float in [-0.65, 0.65]:
		_pile.box(PLANK, bench, Vector3(x, 0.215, 0), Vector3(0.1, 0.43, 0.34), Color.WHITE, [Vector3.UP, Vector3.DOWN])
	_solid_box(bench.translated_local(Vector3(0, 0.235, 0)), Vector3(1.7, 0.47, 0.4))
	# ржавая дверь и бочка у правой стены
	_door(Transform3D(Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, -0.16), Vector3(HALF + WALL + 0.27, y, -0.75)), RUST, Color.WHITE)
	_solid_box(Transform3D(Basis.IDENTITY, Vector3(5.97, y + 0.5, -0.75)), Vector3(0.3, 1.0, 1.05))
	var drum := Transform3D(Basis.IDENTITY, Vector3(6.25, y, -2.0))
	_drum(drum, Color("6b4630"))
	_solid_box(drum.translated_local(Vector3(0, 0.44, 0)), Vector3(0.58, 0.88, 0.58))


func _lights() -> void:
	var group := Node3D.new()
	_add(_root, group, "Свет")
	for row: Array in [["УВорот", Vector3(GATE_X + 0.6, 2.75, -2.3)], ["ВГлубине", Vector3(GATE_X + 1.4, 2.75, -5.7)]]:
		var light := OmniLight3D.new()
		light.position = row[1]
		light.light_color = Color(1.0, 0.8, 0.55)
		light.omni_range = 7.0
		light.light_energy = 1.6
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 70.0
		light.distance_fade_length = 25.0
		_add(group, light, row[0])


## Метки для тюнинга: где стоит машина и где Михалыч.
func _places() -> void:
	var car := Marker3D.new()
	car.position = Vector3(GATE_X, 0, -3.3)  # носом к воротам
	_add(_root, car, "МестоМашины")
	var master := Marker3D.new()
	master.position = Vector3(2.35, 0, -1.3)
	master.rotation.y = deg_to_rad(-50)  # лицом к машине и воротам
	_add(_root, master, "МестоМихалыча")


func _people() -> void:
	var crowd := Node3D.new()
	crowd.set_script(load("res://scripts/npc/npc_crowd.gd"))
	_add(_root, crowd, "Люди")
	var npc: Node3D = (load("res://scenes/npc/mihalych.tscn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	npc.transform = (_root.get_node("МестоМихалыча") as Node3D).transform
	npc.set("busy_time", Vector2(8, 18))
	_add(crowd, npc, "Михалыч")


# --- общее ---

func _mesh(title: String, file: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := _pile.commit()
	var count := mesh.get_faces().size() / 3
	_triangles += count
	print(title, ": треугольников ", count, ", материалов ", mesh.get_surface_count())
	node.mesh = _save(mesh, file + ".res")
	_add(_root, node, title)
	return node


func _solid_box(t: Transform3D, size: Vector3) -> void:
	var node := CollisionShape3D.new()
	node.shape = BoxShape3D.new()
	(node.shape as BoxShape3D).size = size
	node.transform = t
	_add(_body, node, "Форма")


func _save(resource: Resource, file: String) -> Resource:
	ResourceSaver.save(resource, OUT + file, ResourceSaver.FLAG_COMPRESS)
	resource.take_over_path(OUT + file)
	return resource


func _add(parent: Node, node: Node, title: String) -> void:
	node.name = title
	parent.add_child(node, true)
	node.owner = _root
