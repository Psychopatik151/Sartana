extends SceneTree
## Собирает world/sparta.tscn: развлекательный клуб «Спарта» на углу Куркчі и Партизанської.
## Здание по фотографиям 2021 года: центр досуга в два этажа, вывеска на аттике, длинное крыло под шифером.
## Летняя площадка с пивным шатром, стоянка на пять машин, ночью гости.
## Запуск из корня проекта: godot --headless --script res://tools/build_sparta.gd
## Внимание: перезаписывает сцену, ручные правки в ней пропадут. Рельеф и улицу не меняет.
##
## Оси сцены: X вдоль здания к Куркчі, Z к Партизанської. Начало в середине здания, на уровне земли у стен.

const Pile := preload("res://tools/mesh_pile.gd")
const SCENE := "res://world/sparta.tscn"
const OUT := "res://world/sparta/"
const REGION := "res://world/terrain/terrain3d_00_00.res"
const PLACE := Vector3(324.75, 13.56, 375.63)
const TURN := 0.2443

const WALL := preload("res://assets/materials/sparta_wall.tres")
const TRIM := preload("res://assets/materials/sparta_trim.tres")
const STONE := preload("res://assets/materials/sparta_stone.tres")
const DARK := preload("res://assets/materials/sparta_graphite.tres")
const MINT := preload("res://assets/materials/sparta_mint.tres")
const BLUE := preload("res://assets/materials/sparta_blue.tres")
const NAVY := preload("res://assets/materials/metal_blue.tres")
const FRAME := preload("res://assets/materials/paint_white.tres")
const RAIL := preload("res://assets/materials/paint_teal.tres")
const SLATE := preload("res://assets/materials/slate.tres")
const BRICK := preload("res://assets/materials/brick_red.tres")
const WHITE_BRICK := preload("res://assets/materials/brick_white.tres")
const GREEN := preload("res://assets/materials/sparta_window_green.tres")
const NEON_BLUE := preload("res://assets/materials/sparta_neon_blue.tres")
const GOLD := preload("res://assets/materials/sparta_gold.tres")
const GLASS := preload("res://assets/materials/sparta_glass.tres")
const WARM := preload("res://assets/materials/sparta_window_warm.tres")
const VIOLET := preload("res://assets/materials/sparta_window_violet.tres")
const PINK := preload("res://assets/materials/sparta_neon_pink.tres")
const CYAN := preload("res://assets/materials/sparta_neon_cyan.tres")
const AMBER := preload("res://assets/materials/sparta_neon_amber.tres")
const HALO := preload("res://assets/materials/sparta_halo.tres")
const WOOD := preload("res://assets/materials/wood_light.tres")
const PLANK := preload("res://assets/materials/wood_dark.tres")
const CUSHION := preload("res://assets/materials/sparta_cushion.tres")
const PILLOW := preload("res://assets/materials/sparta_pillow.tres")
const TENT_CLOTH := preload("res://assets/materials/sparta_tent.tres")
const TENT_LOGO := preload("res://assets/materials/sparta_tent_logo.tres")
const TENT_ROOF := Color("1a7432")
const TENT_LIGHT := Color("55a548")
const TENT_DARK := Color("17642b")
const TILE := preload("res://assets/materials/paving.tres")
const KERB := preload("res://assets/materials/kerb_grey.tres")
const WHITE_KERB := preload("res://assets/materials/kerb_white.tres")

const PINK_GLOW := Color(0.85, 0.08, 0.36)
const CYAN_GLOW := Color(0.04, 0.5, 0.75)
const BLUE_GLOW := Color(0.22, 0.3, 0.75)
const AMBER_GLOW := Color(0.62, 0.34, 0.1)

# здание
const EAST := 27.3
const SOUTH := 11.13
const NOTCH := Vector3(-8.28, 11.24, -1.54)  # внутренний двор: X от и до, задняя стена по Z
const BLOCK := 19.02  # ширина главного корпуса с вывеской, он на западном конце
const STEP := 1.2  # насколько он выступает вперёд
const BLOCK_TOP := 9.2
const EAVE := 8.3
const NO_BACK: Array[Vector3] = [Vector3.FORWARD]

# летняя площадка
const DECK := Vector3(16.6, 0.1, -17.7)
const DECK_HALF := Vector2(7.2, 6.55)
const TENT := Rect2(-7.1, -5.72, 14.2, 9.87)  # шатёр в осях площадки, к зданию он открыт
const TENT_EAVE := 3.0
const TENT_RISE := 3.5  # от края крыши до конька
const TENT_RIDGE := 3.4  # половина длины конька
const TENT_OUT := 0.08  # свес крыши за стенку

## Что занимает клуб, в осях сцены. Отсюда уходят деревья, трава и шиферный забор.
const AREA := [[-29, -12], [-8, -12], [7.5, -12], [7.5, -26.5], [37.6, -26.5], [37.6, 12.5], [28.5, 14], [28, 23.5], [-15.9, 23.5], [-15.9, 30.2], [-19.7, 30.2], [-19.7, 23.5], [-29, 23.5]]
## Дорожка от ворот через клумбу к тротуару Партизанской: X от и до, Z от и до.
const PATH := Rect2(-19.3, 21.9, 3.0, 8.3)
const BED := 28.3  # отсюда клумба улицы, бордюр дорожки становится белёным

var _heights: Image
var _pile := Pile.new()
var _glow := Pile.new()
var _root := Node3D.new()
var _body := StaticBody3D.new()
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 300
	_heights = (load(REGION) as Terrain3DRegion).height_map
	DirAccess.make_dir_recursive_absolute(OUT)
	_root.name = "Sparta"
	_root.position = PLACE
	_root.rotation.y = TURN
	_root.set_script(load("res://scripts/sparta.gd"))
	var outline := PackedVector2Array()
	for p: Array in AREA:
		var at := _world(p[0], p[1])
		outline.append(Vector2(at.x, at.z))
	_root.set("outline", outline)
	var gap := PackedVector2Array()
	for p: Vector2 in [Vector2(PATH.position.x, BED - 0.6), Vector2(PATH.end.x, BED - 0.6), PATH.end + Vector2(0, 0.25), Vector2(PATH.position.x, PATH.end.y + 0.25)]:
		gap.append(p)
	_root.set("gap", gap)
	_add(_root, _body, "Опора")

	_walls()
	_roofs()
	_signs()
	_mesh("Здание", "building")
	_fence()
	_mesh("Ограда", "fence")
	_paving()
	_mesh("Плитка", "paving").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_deck()
	_mesh("Площадка", "deck")
	_lounge()
	_mesh("Мебель", "lounge")
	_tent()
	_mesh("Шатёр", "tent")
	_pile = _glow
	var glow := _mesh("Сияние", "glow")
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visible = false
	_lights()
	_lamps()
	_music()
	_cars()
	_flowers()
	_trees()
	_people()
	var scene := PackedScene.new()
	scene.pack(_root)
	print(SCENE, " ", error_string(ResourceSaver.save(scene, SCENE)))
	_root.free()
	quit()


# --- здание ---

func _walls() -> void:
	var t := Transform3D.IDENTITY
	var block := Rect2(-EAST, -SOUTH, BLOCK, SOUTH * 2.0 + STEP)
	var wing := Rect2(-EAST + BLOCK, NOTCH.z, EAST * 2.0 - BLOCK, SOUTH - NOTCH.z)
	var end := Rect2(NOTCH.y, -SOUTH, EAST - NOTCH.y, SOUTH + NOTCH.z + 0.5)
	for r: Rect2 in [block, wing, end]:
		var c := r.get_center()
		var tall := BLOCK_TOP if r == block else EAVE
		_pile.box(WALL, t, Vector3(c.x, tall * 0.5 - 0.3, c.y), Vector3(r.size.x, tall + 0.6, r.size.y), Color.WHITE, [Vector3.DOWN])
		_solid_box(Transform3D(Basis.IDENTITY, Vector3(c.x, tall * 0.5, c.y)), Vector3(r.size.x, tall, r.size.y))
	_front(Transform3D(Basis.IDENTITY, Vector3(-EAST + BLOCK * 0.5, 0, SOUTH + STEP)))
	# длинное крыло: окна тройками, между ними гладкие лопатки
	var side := Transform3D(Basis.IDENTITY, Vector3(-EAST + BLOCK, 0, SOUTH))
	var length := EAST * 2.0 - BLOCK
	_edges(side, length, EAVE)
	for g in 5:
		var middle := (g + 0.5) * length / 5.0
		for k in 3:
			_bay(side, middle + (k - 1) * 2.15, true, g == 0 and k == 1)
		if g:
			_pile.box(TRIM, side, Vector3(g * length / 5.0, 4.1, 0.04), Vector3(0.62, 7.1, 0.08), Color.WHITE, NO_BACK)
	_pile.box(BLUE, side, Vector3(length - 0.42, 3.95, 0.05), Vector3(0.94, 7.9, 0.1), Color.WHITE, NO_BACK)
	# торец к Куркчі и школе: пять окон в два ряда
	var road := Transform3D(Basis(Vector3.UP, PI / 2), Vector3(EAST, 0, SOUTH))
	_edges(road, SOUTH * 2.0, EAVE)
	_pile.box(BLUE, road, Vector3(0.42, 3.95, 0.05), Vector3(0.94, 7.9, 0.1), Color.WHITE, NO_BACK)
	for k in 5:
		_bay(road, SOUTH + (k - 2) * 2.6, true, false)
	# к летней площадке
	var yard := Transform3D(Basis(Vector3.UP, PI), Vector3(EAST, 0, -SOUTH))
	_edges(yard, EAST - NOTCH.y, EAVE)
	for k in 6:
		var x := 1.8 + k * 2.5
		_window(yard, x, 4.75, 1.15, 2.35, GREEN)
		_panel(yard, x)
		if k != 3:
			_window(yard, x, 0.95, 1.15, 2.15, VIOLET if k % 2 else WARM)
	_door(yard.translated_local(Vector3(9.3, 0, 0)))
	# двор и тыл
	for row: Array in [[Vector3(NOTCH.y, 0, -SOUTH), -90.0, SOUTH + NOTCH.z, 3, EAVE], [Vector3(NOTCH.y, 0, NOTCH.z), 180.0, NOTCH.y - NOTCH.x, 7, EAVE],
			[Vector3(-EAST + BLOCK, 0, NOTCH.z), 90.0, SOUTH + NOTCH.z, 3, BLOCK_TOP], [Vector3(-EAST + BLOCK, 0, -SOUTH), 180.0, BLOCK, 6, BLOCK_TOP], [Vector3(-EAST, 0, -SOUTH), -90.0, SOUTH * 2.0 + STEP, 8, BLOCK_TOP]]:
		var back := Transform3D(Basis(Vector3.UP, deg_to_rad(row[1])), row[0])
		_edges(back, row[2], row[4])
		for i: int in row[3]:
			_bay(back, (i + 0.5) * row[2] / row[3], false, false)


## Цоколь и карниз вдоль стены длиной length.
func _edges(t: Transform3D, length: float, top: float) -> void:
	_pile.box(TRIM, t, Vector3(length * 0.5, 0.15, 0.05), Vector3(length + 0.1, 0.9, 0.1), Color.WHITE, NO_BACK)
	_pile.box(MINT, t, Vector3(length * 0.5, top - 0.5, 0.06), Vector3(length + 0.12, 0.1, 0.12), Color.WHITE, NO_BACK)
	_pile.box(TRIM, t, Vector3(length * 0.5, top - 0.22, 0.14), Vector3(length + 0.28, 0.24, 0.28), Color.WHITE, NO_BACK)
	_pile.box(MINT, t, Vector3(length * 0.5, top - 0.01, 0.34), Vector3(length + 0.68, 0.18, 0.68), Color.WHITE, NO_BACK)


## Окна двух этажей одно над другим и филёнка между ними. show: уличная сторона, ночью окон горит больше.
func _bay(t: Transform3D, x: float, show: bool, hood: bool) -> void:
	var roll := _rng.randf()
	_window(t, x, 4.75, 1.15, 2.35, GREEN if show and roll < 0.45 else GLASS)
	_window(t, x, 0.95, 1.15, 2.15, WARM if roll > (0.55 if show else 0.85) else GLASS)
	_panel(t, x)
	if hood:
		_hood(t, x)


func _panel(t: Transform3D, x: float) -> void:
	for y: float in [3.58, 4.34]:
		_pile.box(MINT, t, Vector3(x, y, 0.02), Vector3(1.25, 0.07, 0.12), Color.WHITE, NO_BACK)
	for side: float in [-1.0, 1.0]:
		_pile.box(MINT, t, Vector3(x + side * 0.59, 3.96, 0.02), Vector3(0.07, 0.8, 0.12), Color.WHITE, NO_BACK)


## Полочка над окном первого этажа.
func _hood(t: Transform3D, x: float) -> void:
	for k in 3:
		_pile.box(TRIM, t, Vector3(x, 3.3 + k * 0.09, 0.07 + k * 0.04), Vector3(1.6 + k * 0.1, 0.09, 0.14 + k * 0.08), Color.WHITE, NO_BACK)


## Пластиковое окно: сверху фрамуга, внизу две створки.
func _window(t: Transform3D, x: float, low: float, wide: float, tall: float, glass: Material) -> void:
	_pile.box(FRAME, t, Vector3(x, low + tall * 0.5, 0.03), Vector3(wide, tall, 0.06), Color.WHITE, NO_BACK)
	var split := tall * 0.64
	_pile.box(glass, t, Vector3(x, low + (split + tall) * 0.5, 0.06), Vector3(wide - 0.14, tall - split - 0.1, 0.02), Color.WHITE, NO_BACK)
	for side: float in [-1.0, 1.0]:
		_pile.box(GLASS if glass == GREEN and side > 0.0 else glass, t, Vector3(x + side * wide * 0.235, low + split * 0.5, 0.06), Vector3(wide * 0.47 - 0.11, split - 0.13, 0.02), Color.WHITE, NO_BACK)
	_pile.box(TRIM, t, Vector3(x, low - 0.05, 0.09), Vector3(wide + 0.24, 0.1, 0.2), Color.WHITE, NO_BACK)


## Двустворчатая дверь с фрамугой.
func _door(t: Transform3D) -> void:
	_pile.box(FRAME, t, Vector3(0, 1.5, 0.07), Vector3(1.8, 2.9, 0.14), Color.WHITE, NO_BACK)
	_pile.box(WARM, t, Vector3(0, 2.62, 0.14), Vector3(1.64, 0.5, 0.02), Color.WHITE, NO_BACK)
	for side: float in [-1.0, 1.0]:
		_pile.box(WARM, t, Vector3(side * 0.43, 1.22, 0.14), Vector3(0.66, 1.96, 0.02), Color.WHITE, NO_BACK)
		_pile.box(DARK, t, Vector3(side * 0.1, 1.2, 0.18), Vector3(0.03, 0.5, 0.05))


## Главный фасад по фотографиям: пять осей, балкон над входом, аттик с вывеской. X от середины фасада.
func _front(t: Transform3D) -> void:
	var half := BLOCK * 0.5
	_edges(t.translated_local(Vector3(-half, 0, 0)), BLOCK, BLOCK_TOP)
	_pile.box(TRIM, t, Vector3(0, 8.05, 0.05), Vector3(11.2, 1.2, 0.1), Color.WHITE, NO_BACK)
	for i in 6:  # лопатки между осями
		_pile.box(TRIM, t, Vector3((i - 2.5) * 2.1, 3.95, 0.05), Vector3(0.7, 7.0, 0.1), Color.WHITE, NO_BACK)
	for k: int in [-2, -1, 1, 2]:
		_window(t, k * 2.1, 4.75, 1.25, 2.6, GREEN)
		_panel(t, k * 2.1)
		_window(t, k * 2.1, 0.95, 1.25, 2.15, WARM)
	for side: float in [-1.0, 1.0]:
		_window(t, side * 7.2, 0.95, 1.2, 2.15, GREEN if side > 0.0 else WARM)
		_hood(t, side * 7.2)
	_door(t)
	_window(t, 0.0, 4.15, 1.25, 3.2, GREEN)
	# балкон на кронштейнах
	_pile.box(TRIM, t, Vector3(0, 3.92, 0.62), Vector3(2.9, 0.2, 1.24), Color.WHITE, NO_BACK)
	_pile.box(MINT, t, Vector3(0, 4.04, 0.64), Vector3(3.0, 0.05, 1.3), Color.WHITE, NO_BACK)
	for side: float in [-1.0, 1.0]:
		for k in 4:
			_pile.box(MINT, t, Vector3(side * 1.15, 3.72 - k * 0.2, 0.5 - k * 0.12), Vector3(0.24, 0.2, 1.0 - k * 0.24), Color.WHITE, NO_BACK)
		for y: float in [4.2, 4.98]:
			_pile.box(RAIL, t, Vector3(side * 1.44, y, 0.66), Vector3(0.04, 0.05, 1.2))
		for i in 7:
			_pile.box(RAIL, t, Vector3(side * 1.44, 4.55, 0.1 + i * 0.19), Vector3(0.02, 0.84, 0.02))
	for y: float in [4.2, 4.98]:
		_pile.box(RAIL, t, Vector3(0, y, 1.24), Vector3(2.92, 0.05, 0.04))
	for i in 17:
		_pile.box(RAIL, t, Vector3((i - 8) * 0.18, 4.55, 1.24), Vector3(0.02, 0.84, 0.02))
	_pile.box(AMBER, t, Vector3(0, 3.79, 0.6), Vector3(0.24, 0.07, 0.24))  # фонарь под балконом
	_pile.box(TILE, t, Vector3(0, -0.15, 0.9), Vector3(4.2, 0.5, 1.8))  # площадка у дверей
	_solid(_frustum(_plank(2.6, 2.3, -0.1), _plank(2.1, 1.7, 0.1)), t)
	# аттик с пологим подъёмом посередине
	var attic := PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(half, 1.35), Vector2(4.5, 1.35), Vector2(3.6, 1.5), Vector2(1.2, 1.9), Vector2(0, 2.0), Vector2(-1.2, 1.9), Vector2(-3.6, 1.5), Vector2(-4.5, 1.35), Vector2(-half, 1.35)])
	var high := t.translated_local(Vector3(0, BLOCK_TOP, 0))
	_pile.extrude(TRIM, high, attic, -0.35, 0.0)
	_pile.extrude(WALL, high * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.35)), attic, -0.01, 0.01)
	for i in range(2, attic.size() - 1):
		var a := attic[i]
		var b := attic[i + 1]
		_pile.box(MINT, high * Transform3D(Basis(Vector3.BACK, (b - a).angle()), Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5 + 0.03, -0.16)), Vector3.ZERO, Vector3(a.distance_to(b) + 0.04, 0.1, 0.52))
	_pile.text(NAVY, t.translated_local(Vector3(0, 8.1, 0.16)), "ЦЕНТР ДОСУГА", 0.62, 0.1, 1.12)
	_letters(high.translated_local(Vector3(0.1, 0.42, 0.1)))
	_glow.halo(HALO, high, Vector3(0.2, 0.85, 0.06), Vector2(8.5, 3.2), BLUE_GLOW)
	_glow.halo(HALO, t, Vector3(0, 2.4, 0.2), Vector2(7.0, 6.0), AMBER_GLOW * 0.7)


func _plank(half: float, deep: float, y: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-half, y, -0.1), Vector3(half, y, -0.1), Vector3(half, y, deep), Vector3(-half, y, deep)])


func _frustum(low: PackedVector3Array, high: PackedVector3Array) -> ConvexPolygonShape3D:
	var shape := ConvexPolygonShape3D.new()
	shape.points = low + high
	return shape


## Вывеска «СПАРТА» как на фото: С это стрела, её нижняя линия подчёркивает всё слово, остальные буквы угловатые.
func _letters(t: Transform3D) -> void:
	var lines := [
		[Vector2(-1.55, 1.16), Vector2(-2.3, 0.62), Vector2(-1.5, 0.0), Vector2(2.3, 0.04)],  # С
		[Vector2(-1.32, 0.2), Vector2(-1.32, 0.9), Vector2(-0.8, 0.9), Vector2(-0.8, 0.2)],  # П
		[Vector2(-0.6, 0.2), Vector2(-0.3, 0.92), Vector2(0.02, 0.2)], [Vector2(-0.47, 0.44), Vector2(-0.12, 0.44)],  # А
		[Vector2(0.24, 0.2), Vector2(0.24, 0.92), Vector2(0.68, 0.72), Vector2(0.24, 0.5)],  # Р
		[Vector2(0.8, 0.9), Vector2(1.44, 0.9)], [Vector2(1.12, 0.9), Vector2(1.12, 0.2)],  # Т
		[Vector2(1.5, 0.2), Vector2(1.8, 0.92), Vector2(2.12, 0.2)], [Vector2(1.63, 0.44), Vector2(1.98, 0.44)]]  # А
	for line: Array in lines:
		for i in line.size() - 1:
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			var m := (a + b) * 0.5
			_pile.box(NEON_BLUE, t * Transform3D(Basis(Vector3.BACK, (b - a).angle()), Vector3(m.x, m.y, 0.06)), Vector3.ZERO, Vector3(a.distance_to(b) + 0.11, 0.12, 0.12))


## Шиферные вальмовые крыши.
func _roofs() -> void:
	_hip(Rect2(-EAST, -SOUTH, BLOCK, SOUTH * 2.0 + STEP - 0.4), BLOCK_TOP + 0.1, 0.25)
	_hip(Rect2(-EAST + BLOCK - 4.0, NOTCH.z, EAST * 2.0 - BLOCK + 4.0, SOUTH - NOTCH.z).grow(0.7), EAVE + 0.1, 0.4)
	_hip(Rect2(NOTCH.y, -SOUTH, EAST - NOTCH.y, SOUTH * 2.0).grow(0.7), EAVE + 0.1, 0.4)
	for p: Vector3 in [Vector3(3.0, 10.7, 5.6), Vector3(19.3, 11.6, 2.0), Vector3(-19.0, 11.4, -3.0)]:
		_pile.box(BRICK, Transform3D(Basis.IDENTITY, p), Vector3.ZERO, Vector3(0.7, 1.9, 0.7))
		_pile.box(DARK, Transform3D(Basis.IDENTITY, p), Vector3(0, 1.0, 0), Vector3(0.86, 0.1, 0.86))


func _hip(r: Rect2, y: float, slope: float) -> void:
	var along_x := r.size.x > r.size.y
	var half := minf(r.size.x, r.size.y) * 0.5
	var c := r.get_center()
	var reach := maxf(r.size.x, r.size.y) * 0.5 - half
	var shift := Vector3(reach, 0, 0) if along_x else Vector3(0, 0, reach)
	var a := Vector3(c.x, y + half * slope, c.y) - shift
	var b := Vector3(c.x, y + half * slope, c.y) + shift
	var p: Array[Vector3] = [Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y), Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y)]
	var tops := [[a, b], [b, b], [b, a], [a, a]] if along_x else [[a, a], [a, b], [b, b], [b, a]]
	for k in 4:
		var out: Vector3 = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][k]
		var n := (out * slope + Vector3.UP).normalized()
		var side := Vector3.UP.cross(out)
		var uv := func(v: Vector3) -> Vector2: return Vector2(v.dot(side), v.dot(out) * 1.08)  # волны шифера идут вниз по скату
		var q := p[(k + 1) % 4]
		var h: Array = tops[k]
		_pile.tri(SLATE, [p[k], q, h[1]], [n, n, n], [uv.call(p[k]), uv.call(q), uv.call(h[1])])
		if h[0] != h[1]:
			_pile.tri(SLATE, [p[k], h[1], h[0]], [n, n, n], [uv.call(p[k]), uv.call(h[1]), uv.call(h[0])])
	_pile.quad(TRIM, p[0], p[1], p[2], p[3], Vector3.DOWN)


## Неоновая табличка над выходом на летнюю площадку.
func _signs() -> void:
	var yard := Transform3D(Basis(Vector3.UP, PI), Vector3(EAST, 0, -SOUTH))
	_pile.box(DARK, yard, Vector3(9.3, 3.5, 0.3), Vector3(3.9, 0.62, 0.1))
	for side: float in [-1.0, 1.0]:
		_pile.box(DARK, yard, Vector3(9.3 + side * 1.6, 3.5, 0.15), Vector3(0.06, 0.06, 0.3))
	_pile.text(CYAN, yard.translated_local(Vector3(9.3, 3.5, 0.37)), "ЛЕТНЯЯ ПЛОЩАДКА", 0.26, 0.05)
	_glow.halo(HALO, yard, Vector3(9.3, 3.5, 0.42), Vector2(5.4, 2.2), CYAN_GLOW * 0.5)


## Низкая ограда из белого кирпича с чёрной решёткой, как на фото. У входа проход.
func _fence() -> void:
	var z := SOUTH + 11.0
	for part: Array in [[-27.0, 1], [-15.4, 9]]:
		for i: int in part[1]:
			var a := _land(part[0] + i * 4.6, z, 0.0)
			var b := _land(part[0] + (i + 1) * 4.6, z, 0.0)
			var t := Transform3D(Basis.IDENTITY, Vector3((a.x + b.x) * 0.5, minf(a.y, b.y), z))
			_pile.box(WHITE_BRICK, t, Vector3(0, 0.1, 0), Vector3(4.3, 0.8, 0.26))
			_pile.box(KERB, t, Vector3(0, 0.53, 0), Vector3(4.3, 0.07, 0.34))
			for y: float in [0.68, 1.06]:
				_pile.box(DARK, t, Vector3(0, y, 0), Vector3(4.2, 0.035, 0.035))
			for k in 20:
				_pile.box(DARK, t, Vector3(-2.0 + k * 0.21, 0.86, 0), Vector3(0.02, 0.42, 0.02))
			_solid_box(t.translated_local(Vector3.UP * 0.4), Vector3(4.6, 1.4, 0.3))
			for end: Vector3 in ([a, b] if i == part[1] - 1 else [a]):
				_pile.box(WHITE_BRICK, Transform3D(Basis.IDENTITY, end), Vector3(0, 0.45, 0), Vector3(0.46, 1.5, 0.46))
				_pile.box(KERB, Transform3D(Basis.IDENTITY, end), Vector3(0, 1.24, 0), Vector3(0.6, 0.1, 0.6))


# --- земля вокруг ---

## Плитка к дороге, где стоят машины, и дорожка к главному входу. Повторяет уклон земли.
func _paving() -> void:
	var faces := PackedVector3Array()
	for part: Array in [[Rect2(27, -26.0, 10.2, 38.4), 0.055], [Rect2(-26.5, 11.5, 20, 10.4), 0.05], [Rect2(-7.0, 11.0, 34.3, 2.4), 0.05]]:
		var r: Rect2 = part[0]
		var nx := roundi(r.size.x / 0.8)
		var nz := roundi(r.size.y / 0.8)
		for i in nx:
			for j in nz:
				var c: Array[Vector3] = []
				for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
					c.append(_land(r.position.x + (i + k.x) * r.size.x / nx, r.position.y + (j + k.y) * r.size.y / nz, part[1]))
				_pile.quad(TILE, c[0], c[1], c[2], c[3], Vector3.UP)
				faces.append_array([c[0], c[1], c[2], c[0], c[2], c[3]])
	_path(faces)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	_solid(_save(shape, "paving_shape"), Transform3D.IDENTITY)
	# бордюр, кроме въездов с земляной площадки и с гравийного проезда
	_kerb(Vector2(37.2, -26.0), Vector2(37.2, 12.4))
	_kerb(Vector2(-6.5, 13.4), Vector2(-6.5, 21.9))
	_kerb(Vector2(-6.5, 13.4), Vector2(27.3, 13.4))
	_kerb(Vector2(-26.5, 12.4), Vector2(-26.5, 21.9))


## Дорожка к улице. Тротуар идёт чуть наискось, поэтому дальний край скошен.
func _path(faces: PackedVector3Array) -> void:
	var nx := 4
	var nz := 11
	for i in nx:
		for j in nz:
			var c: Array[Vector3] = []
			for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var across := (i + k.x) / nx
				var along := (j + k.y) / nz
				var far := PATH.end.y + 0.05 + (across - 0.5) * 0.1
				# над землёй клумбы дорожка выше, к тротуару выходит вровень
				c.append(_land(PATH.position.x + across * PATH.size.x, lerpf(PATH.position.y, far, along), lerpf(0.05, 0.1, smoothstep(0.4, 0.75, along))))
			_pile.quad(TILE, c[0], c[1], c[2], c[3], Vector3.UP)
			faces.append_array([c[0], c[1], c[2], c[0], c[2], c[3]])
	for x: float in [PATH.position.x, PATH.end.x]:
		_kerb(Vector2(x, PATH.position.y), Vector2(x, BED))
		_kerb(Vector2(x, BED), Vector2(x, PATH.end.y - 0.05), WHITE_KERB)


func _kerb(a: Vector2, b: Vector2, stone: Material = KERB) -> void:
	var count := roundi(a.distance_to(b))
	for i in count:
		var p := a.lerp(b, i / float(count))
		var q := a.lerp(b, (i + 1) / float(count))
		var s := _land(p.x, p.y, 0.05)
		var e := _land(q.x, q.y, 0.05)
		var way := e - s
		_pile.box(stone, Transform3D(Basis(Vector3.UP, -atan2(way.z, way.x)), (s + e) * 0.5), Vector3.ZERO, Vector3(way.length() - 0.015, 0.26, 0.14))


func _deck() -> void:
	var t := Transform3D(Basis.IDENTITY, DECK)
	var h := DECK_HALF
	var rows := roundi(h.y * 2.0 / 0.19)
	for i in rows:
		var tone := _rng.randf_range(0.72, 1.0)
		_pile.box(WOOD, t, Vector3(0, -0.03, -h.y + (i + 0.5) * h.y * 2.0 / rows), Vector3(h.x * 2.0, 0.06, h.y * 2.0 / rows - 0.012), Color(tone, tone, tone), [Vector3.DOWN])
	_pile.box(DARK, t, Vector3(0, -0.36, 0), Vector3(h.x * 2.0 - 0.06, 0.6, h.y * 2.0 - 0.06), Color.WHITE, [Vector3.DOWN])
	_pile.box(PLANK, t, Vector3(0, -0.4, -0.2), Vector3(h.x * 2.0 + 0.8, 0.44, h.y * 2.0 + 0.4), Color.WHITE, [Vector3.DOWN])
	for side: float in [-1.0, 1.0]:  # светящийся край ступени
		_pile.box(CYAN, t, Vector3(side * (h.x + 0.012), -0.1, 0), Vector3(0.03, 0.04, h.y * 2.0))
	_pile.box(CYAN, t, Vector3(0, -0.1, -h.y - 0.012), Vector3(h.x * 2.0, 0.04, 0.03))
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		low.append(Vector3(c.x * (h.x + 1.1), -0.55, c.y * h.y - (1.1 if c.y < 0 else 0.0)))
		high.append(Vector3(c.x * h.x, 0, c.y * h.y))
	_solid(_frustum(low, high), t)


# --- летняя площадка ---

func _lounge() -> void:
	var t := Transform3D(Basis.IDENTITY, DECK)
	_sofa(t * Transform3D(Basis.IDENTITY, Vector3(1.65, 0, -4.9)), 4)
	_sofa(t * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-1.75, 0, -2.2)), 3)
	_sofa(t * Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(5.05, 0, -2.2)), 3)
	_sofa(t * Transform3D(Basis(Vector3.UP, -PI * 0.62), Vector3(5.9, 0, 2.9)), 1)
	_sofa(t * Transform3D(Basis(Vector3.UP, PI), Vector3(4.3, 0, 4.9)), 1)
	for p: Vector3 in [Vector3(0.4, 0, -2.3), Vector3(2.9, 0, -2.3), Vector3(4.1, 0, 3.1)]:
		_table(t.translated_local(p))
	_bar(t * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-4.55, 0, 0.6)))
	_music_stand(t * Transform3D(Basis(Vector3.UP, PI), Vector3(0.9, 0, 5.75)))


func _pallet(t: Transform3D, size: Vector2) -> void:
	for i in 3:
		_pile.box(PLANK, t, Vector3(0, 0.06, (i - 1) * (size.y * 0.5 - 0.06)), Vector3(size.x, 0.09, 0.1))
	var count := roundi(size.y / 0.17)
	for i in count:
		var tone := _rng.randf_range(0.66, 1.0)
		_pile.box(WOOD, t, Vector3(0, 0.125, -size.y * 0.5 + (i + 0.5) * size.y / count), Vector3(size.x, 0.03, size.y / count - 0.035), Color(tone, tone, tone))


## Диван из палет: сиденье по +Z, спинка сзади. seats: сколько человек.
func _sofa(t: Transform3D, seats: int) -> void:
	var wide := seats * 1.15
	for k in 2:
		_pallet(t.translated_local(Vector3(0, k * 0.145, 0)), Vector2(wide, 0.95))
	_pallet(t * Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.16), Vector3(0, 0.62, -0.52)), Vector2(wide, 0.66))
	const TONES := [Color("b0305c"), Color("d9a441"), Color("2f8f9d"), Color("e8dfd0"), Color("6b3fa0")]
	for i in seats:
		var x := (i + 0.5) * 1.15 - wide * 0.5
		_pile.box(CUSHION, t, Vector3(x, 0.37, 0.05), Vector3(1.11, 0.15, 0.84))
		_pile.box(CUSHION, t * Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(x, 0.68, -0.33)), Vector3.ZERO, Vector3(1.09, 0.46, 0.14))
		if i % 2 == 0 or seats == 1:
			var turn := Basis(Vector3.UP, _rng.randf_range(-0.3, 0.3)) * Basis(Vector3.RIGHT, -0.3) * Basis(Vector3.BACK, 0.12)
			_pile.box(PILLOW, t * Transform3D(turn, Vector3(x - 0.36, 0.63, -0.18)), Vector3.ZERO, Vector3(0.38, 0.36, 0.11), TONES[_rng.randi() % TONES.size()])
	_pile.box(PINK, t, Vector3(0, 0.03, 0.44), Vector3(wide - 0.1, 0.025, 0.02))
	_solid_box(t.translated_local(Vector3(0, 0.22, 0)), Vector3(wide, 0.44, 0.95))
	_solid_box(t.translated_local(Vector3(0, 0.55, -0.48)), Vector3(wide, 1.1, 0.24))


## Столик из двух палет, на нём кальян, стаканы и чаша с углями.
func _table(t: Transform3D) -> void:
	for k in 2:
		_pallet(t.translated_local(Vector3(0, k * 0.145, 0)), Vector2(1.1, 0.75))
	_pile.box(GLASS, t, Vector3(0, 0.305, 0), Vector3(1.0, 0.02, 0.66))
	_hookah(t.translated_local(Vector3(0.05, 0.31, 0)), _rng.randf() * TAU)
	for i in 3:
		var a := _rng.randf() * TAU
		_pile.lathe(AMBER if i == 0 else TRIM, t.translated_local(Vector3(cos(a) * 0.38, 0.315, sin(a) * 0.24)), PackedVector2Array([Vector2(0.03, 0), Vector2(0.038, 0.11), Vector2(0, 0.1)]), 8)
	_solid_box(t.translated_local(Vector3(0, 0.16, 0)), Vector3(1.1, 0.32, 0.75))


func _hookah(t: Transform3D, turn: float) -> void:
	_pile.lathe(VIOLET, t, PackedVector2Array([Vector2(0.1, 0), Vector2(0.13, 0.05), Vector2(0.12, 0.12), Vector2(0.05, 0.22), Vector2(0.045, 0.27)]), 12)
	_pile.lathe(GOLD, t, PackedVector2Array([Vector2(0.055, 0.26), Vector2(0.055, 0.3), Vector2(0.02, 0.33), Vector2(0.035, 0.42), Vector2(0.018, 0.48), Vector2(0.018, 0.6), Vector2(0.12, 0.61), Vector2(0.12, 0.625), Vector2(0.025, 0.63)]), 10)
	_pile.lathe(DARK, t, PackedVector2Array([Vector2(0.025, 0.63), Vector2(0.055, 0.7), Vector2(0.055, 0.72), Vector2(0, 0.72)]), 10)
	_pile.lathe(AMBER, t, PackedVector2Array([Vector2(0.035, 0.72), Vector2(0.03, 0.745), Vector2(0, 0.75)]), 6)
	var hose := []
	for i in 9:
		var k := i / 8.0
		hose.append(Vector3(0.05 + k * 0.5, 0.3 + 0.12 * sin(k * PI) - 0.28 * k, 0.16 * sin(k * 5.0)))
	_pile.tube(DARK, t * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO), hose, 0.012, 5)


## Бар: стойка по X, гости со стороны +Z, бармен и полки за ней.
func _bar(t: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		for z: float in [-2.3, 0.45]:
			_pile.box(DARK, t, Vector3(side * 2.45, 1.4, z), Vector3(0.1, 2.8, 0.1))
			_solid_box(t.translated_local(Vector3(side * 2.45, 1.4, z)), Vector3(0.14, 2.8, 0.14))
	_pile.box(DARK, t, Vector3(0, 2.86, -0.92), Vector3(5.3, 0.14, 3.1))
	_pile.box(PINK, t, Vector3(0, 2.86, 0.65), Vector3(5.3, 0.06, 0.03))
	for i in 9:  # рейки под крышей
		_pile.box(WOOD, t, Vector3(0, 2.76, -2.2 + i * 0.33), Vector3(4.9, 0.06, 0.1))
	# стойка из стоячих палетных досок
	_pile.box(PLANK, t, Vector3(0, 0.52, -0.06), Vector3(4.4, 1.04, 0.5))
	for i in 24:
		var tone := _rng.randf_range(0.6, 1.0)
		_pile.box(WOOD, t, Vector3(-2.11 + i * 0.1835, 0.52, 0.205), Vector3(0.155, 1.0, 0.03), Color(tone, tone, tone))
	_pile.box(DARK, t, Vector3(0, 1.08, 0.02), Vector3(4.6, 0.08, 0.78))
	_pile.box(CYAN, t, Vector3(0, 1.0, 0.24), Vector3(4.4, 0.05, 0.03))
	_pile.box(PINK, t, Vector3(0, 0.05, 0.24), Vector3(4.4, 0.03, 0.03))
	_solid_box(t.translated_local(Vector3(0, 0.56, 0.0)), Vector3(4.5, 1.12, 0.6))
	# полки с бутылками и кальянами
	_pile.box(PLANK, t, Vector3(0, 1.15, -2.2), Vector3(4.7, 2.3, 0.08))
	_solid_box(t.translated_local(Vector3(0, 1.15, -2.1)), Vector3(4.7, 2.3, 0.4))
	const TONES := [Color("2e6b3a"), Color("8a4b1a"), Color("c9d6d8"), Color("7a1f2b"), Color("d8a23a"), Color("27486b")]
	for row in 3:
		var y := 0.85 + row * 0.45
		_pile.box(WOOD, t, Vector3(0, y, -2.02), Vector3(4.6, 0.035, 0.3))
		_pile.box(AMBER, t, Vector3(0, y - 0.028, -1.88), Vector3(4.6, 0.02, 0.02))
		for i in 15:
			if row == 0 and i % 5 == 2:
				_hookah(t.translated_local(Vector3(-2.05 + i * 0.293, y + 0.02, -2.0)).scaled_local(Vector3.ONE * 0.52), i)
				continue
			var s := _rng.randf_range(0.85, 1.15)
			_pile.lathe(PILLOW, t.translated_local(Vector3(-2.05 + i * 0.293, y + 0.018, -2.0)).scaled_local(Vector3(1, s, 1)), PackedVector2Array([Vector2(0.038, 0), Vector2(0.038, 0.17), Vector2(0.014, 0.22), Vector2(0.014, 0.29), Vector2(0, 0.29)]), 7, 0.0, TAU, TONES[_rng.randi() % TONES.size()])
	_hookah(t.translated_local(Vector3(-1.75, 1.12, 0.0)), 1.0)
	for i in 5:
		_pile.lathe(TRIM if i % 2 else AMBER, t.translated_local(Vector3(-0.9 + i * 0.5, 1.12, 0.12)), PackedVector2Array([Vector2(0.03, 0), Vector2(0.038, 0.12), Vector2(0, 0.11)]), 8)
	for i in 4:
		var s := t.translated_local(Vector3(-1.65 + i * 1.1, 0, 0.85))
		_pile.lathe(DARK, s, PackedVector2Array([Vector2(0.2, 0), Vector2(0.2, 0.02), Vector2(0.025, 0.04), Vector2(0.025, 0.72)]), 10)
		_pile.lathe(CUSHION, s, PackedVector2Array([Vector2(0.02, 0.72), Vector2(0.18, 0.73), Vector2(0.18, 0.79), Vector2(0, 0.8)]), 12)
	_pile.text(PINK, t.translated_local(Vector3(0, 3.28, 0.55)), "КАЛЬЯН · БАР", 0.46, 0.06)
	for x: float in [-1.7, 0.0, 1.7]:
		_pile.box(DARK, t, Vector3(x, 3.1, 0.5), Vector3(0.04, 0.5, 0.04))
	_glow.halo(HALO, t, Vector3(0, 3.28, 0.5), Vector2(6.4, 2.2), PINK_GLOW * 0.55)
	_glow.halo(HALO, t, Vector3(0, 1.55, -2.1), Vector2(5.0, 2.6), AMBER_GLOW * 0.6)


## Пульт и две колонки у стены, перед ними танцуют.
func _music_stand(t: Transform3D) -> void:
	_pile.box(DARK, t, Vector3(0, 0.5, 0), Vector3(1.7, 1.0, 0.6))
	_pile.box(PINK, t, Vector3(0, 0.5, 0.31), Vector3(1.5, 0.05, 0.02))
	_pile.box(CYAN, t, Vector3(0, 0.7, 0.31), Vector3(1.1, 0.05, 0.02))
	_pile.box(CYAN, t, Vector3(0, 0.3, 0.31), Vector3(1.1, 0.05, 0.02))
	for side: float in [-1.0, 1.0]:
		_pile.lathe(STONE, t.translated_local(Vector3(side * 0.5, 1.0, 0)), PackedVector2Array([Vector2(0.19, 0), Vector2(0.19, 0.04), Vector2(0, 0.05)]), 16)
		_pile.box(DARK, t, Vector3(side * 1.5, 0.8, 0), Vector3(0.62, 1.6, 0.56))
		for k in 2:
			_pile.lathe(STONE, t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(side * 1.5, 0.5 + k * 0.7, 0.28)), PackedVector2Array([Vector2(0.25, 0), Vector2(0.23, 0.03), Vector2(0.08, 0.01), Vector2(0, 0.03)]), 16)
	_solid_box(t.translated_local(Vector3(0, 0.8, 0)), Vector3(3.6, 1.6, 0.6))


## Пивной шатёр «Оболонь»: крыша с прогибом к коньку, стенки с арочными окнами, два входа. К зданию стенки нет.
func _tent() -> void:
	var deck := Transform3D(Basis.IDENTITY, DECK)
	var c := TENT.get_center()
	var half := TENT.size * 0.5
	var sides := [
		[Transform3D(Basis(Vector3.UP, PI), Vector3(c.x, 0, TENT.position.y)), half.x, half.y, 5, 3],  # к дороге, вход в четвёртом пролёте
		[Transform3D(Basis(Vector3.UP, PI / 2), Vector3(TENT.end.x, 0, c.y)), half.y, half.x, 3, 1],  # к стоянке, вход посередине
		[Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(TENT.position.x, 0, c.y)), half.y, half.x, 3, -1],
		[Transform3D(Basis.IDENTITY, Vector3(c.x, 0, TENT.end.y)), half.x, half.y, 3, -2]]
	var roof := PackedVector3Array()
	for side: Array in sides:
		var t: Transform3D = deck * side[0]
		var wide: float = side[1] * 2.0
		_tent_slope(t, side[1], side[2], roof)
		_tent_valance(t, side[1])
		var bay: float = wide / side[3]
		for i: int in side[3] + 1:
			var x: float = i * bay - side[1]
			_pile.box(FRAME, t, Vector3(x, 1.5, 0), Vector3(0.07, 3.0, 0.07), Color.WHITE, [Vector3.DOWN])
			if side[4] == -2:
				_solid_box(t.translated_local(Vector3(x, 1.5, 0)), Vector3(0.1, 3.0, 0.1))
		if side[4] == -2:
			continue
		for i: int in side[3]:
			var at := t.translated_local(Vector3((i + 0.5) * bay - side[1], 0, 0))
			if i == side[4]:
				_tent_door(at, bay)
			else:
				_tent_window(at, bay, i % 2 == 0)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(roof)
	_solid(_save(shape, "tent_shape"), Transform3D.IDENTITY)
	# каркас под крышей, по нему светодиодная лента
	var ends := [Vector3(c.x - TENT_RIDGE, _tent_height(0.0) - 0.05, c.y), Vector3(c.x + TENT_RIDGE, _tent_height(0.0) - 0.05, c.y)]
	_pile.tube(FRAME, deck, ends, 0.035, 6)
	_pile.tube(AMBER, deck, [ends[0] + Vector3.DOWN * 0.05, ends[1] + Vector3.DOWN * 0.05], 0.014, 4)
	for i in 4:
		var top: Vector3 = ends[i % 2]
		var foot := Vector3(TENT.end.x if i % 2 else TENT.position.x, 0, TENT.end.y if i > 1 else TENT.position.y)
		var line := []
		var strip := []
		for k in 7:
			var p := Vector3(lerpf(top.x, foot.x, k / 6.0), _tent_height(k / 6.0) - 0.07, lerpf(top.z, foot.z, k / 6.0))
			line.append(p)
			strip.append(p + Vector3.DOWN * 0.05)
		_pile.tube(FRAME, deck, line, 0.03, 6)
		_pile.tube(AMBER, deck, strip, 0.014, 4)
	# гирлянды: под крышей и от края шатра к стене над танцполом
	for x: float in [-1.0, 1.0]:
		_garland(deck, Vector3(c.x + x * TENT_RIDGE, 5.9, c.y), Vector3(c.x + x * 2.4, 3.0, TENT.position.y + 0.1))
		_garland(deck, Vector3(c.x + x * TENT_RIDGE, 5.9, c.y), Vector3(c.x + x * 2.4, 3.0, TENT.end.y - 0.1))
	for p: Vector2 in [Vector2(-6.9, -4.6), Vector2(-2.4, -3.6), Vector2(-2.4, 0.2), Vector2(2.4, 1.6), Vector2(2.4, 4.6), Vector2(6.9, 6.0)]:
		_garland(deck, Vector3(p.x, 3.0, TENT.end.y + 0.1), Vector3(p.y, 4.9, 6.3))


## Высота крыши: k от 0 на коньке до 1 на краю.
func _tent_height(k: float) -> float:
	return TENT_EAVE + TENT_RISE * pow(1.0 - k, 1.35)


## Скат над стороной: run это расстояние от стенки до середины шатра, конёк есть только у длинных сторон.
func _tent_slope(t: Transform3D, half: float, run: float, faces: PackedVector3Array) -> void:
	var ridge := TENT_RIDGE if half > run else 0.0
	var reach := run + TENT_OUT if half > run else run - TENT_RIDGE + TENT_OUT
	var at := func(x: float, k: float) -> Vector3: return t * Vector3(x, _tent_height(k), TENT_OUT - reach * (1.0 - k))
	var normal := func(k: float) -> Vector3:
		return (t.basis * Vector3(0, reach, TENT_RISE * 1.35 * pow(1.0 - k, 0.35))).normalized()
	var wide := func(k: float) -> float: return lerpf(ridge, half + TENT_OUT, k)
	const STEPS := 8
	for i in STEPS:
		var k := i / float(STEPS)
		var l := (i + 1) / float(STEPS)
		var a: Vector3 = at.call(-wide.call(k), k)
		var b: Vector3 = at.call(wide.call(k), k)
		var c: Vector3 = at.call(wide.call(l), l)
		var d: Vector3 = at.call(-wide.call(l), l)
		var n: Vector3 = normal.call(k)
		var m: Vector3 = normal.call(l)
		var uv := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		_pile.tri(TENT_CLOTH, [a, c, d], [n, m, m], uv, TENT_ROOF)
		faces.append_array([a, c, d])
		if ridge or i:
			_pile.tri(TENT_CLOTH, [a, b, c], [n, n, m], uv, TENT_ROOF)
			faces.append_array([a, b, c])
	# слово и над ним эмблема, лежат на ткани
	var size := 6.0 if ridge else 3.0
	var low := 0.84 if ridge else 0.9
	for part: Array in [[size, size * 224.0 / 1024.0, Rect2(0, 0, 1, 0.4375)], [size * 0.5, size * 0.5 * 288.0 / 512.0, Rect2(0, 0.4375, 0.5, 0.5625)]]:
		var slope := Vector2(reach, TENT_RISE * 1.35 * pow(1.0 - low + 0.1, 0.35)).length()
		var high: float = low - part[1] / slope
		var uv: Rect2 = part[2]
		for i in 4:
			var k := lerpf(high, low, i / 4.0)
			var l := lerpf(high, low, (i + 1) / 4.0)
			var n: Vector3 = normal.call(k)
			var m: Vector3 = normal.call(l)
			var w: float = part[0] * 0.5
			var p := [at.call(-w, k) + n * 0.02, at.call(w, k) + n * 0.02, at.call(w, l) + m * 0.02, at.call(-w, l) + m * 0.02]
			var v := uv.position.y + uv.size.y * i / 4.0
			var u := uv.position.y + uv.size.y * (i + 1) / 4.0
			_pile.tri(TENT_LOGO, [p[0], p[1], p[2]], [n, n, m], [Vector2(uv.position.x, v), Vector2(uv.end.x, v), Vector2(uv.end.x, u)])
			_pile.tri(TENT_LOGO, [p[0], p[2], p[3]], [n, m, m], [Vector2(uv.position.x, v), Vector2(uv.end.x, u), Vector2(uv.position.x, u)])
		low = high - 0.02


## Свисающий край крыши со словами в ряд.
func _tent_valance(t: Transform3D, half: float) -> void:
	var w := half + TENT_OUT
	_sheet(t.translated_local(Vector3(0, 0, TENT_OUT)), PackedVector2Array([Vector2(-w, 2.62), Vector2(w, 2.62), Vector2(w, TENT_EAVE), Vector2(-w, TENT_EAVE)]), TENT_DARK)
	_pile.box(FRAME, t, Vector3(0, 2.62, TENT_OUT), Vector3(w * 2.0, 0.025, 0.02))
	var count := roundi(w * 2.0 / 2.0)
	for i in count:
		_tent_logo(t, Vector3((i + 0.5) * w * 2.0 / count - w, 2.81, TENT_OUT + 0.012), 1.45, false)


func _tent_logo(t: Transform3D, at: Vector3, wide: float, emblem: bool) -> void:
	var h := Vector2(wide, wide * (288.0 / 512.0 if emblem else 224.0 / 1024.0)) * 0.5
	var uv := Rect2(0, 0.4375, 0.5, 0.5625) if emblem else Rect2(0, 0, 1, 0.4375)
	_pile.quad(TENT_LOGO, t * (at + Vector3(-h.x, -h.y, 0)), t * (at + Vector3(h.x, -h.y, 0)), t * (at + Vector3(h.x, h.y, 0)), t * (at + Vector3(-h.x, h.y, 0)),
		t.basis.z, Color.WHITE, [Vector2(uv.position.x, uv.end.y), uv.end, Vector2(uv.end.x, uv.position.y), uv.position])


## Плоский кусок ткани, виден с обеих сторон.
func _sheet(t: Transform3D, shape: PackedVector2Array, tone: Color) -> void:
	var list := Geometry2D.triangulate_polygon(shape)
	for i in range(0, list.size(), 3):
		var p := []
		for k in 3:
			p.append(t * Vector3(shape[list[i + k]].x, shape[list[i + k]].y, 0))
		_pile.tri(TENT_CLOTH, p, [t.basis.z, t.basis.z, t.basis.z], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], tone)


func _tent_window(t: Transform3D, bay: float, emblem: bool) -> void:
	var b := bay * 0.5
	var w := bay * 0.34
	const SILL := 1.02
	const SPRING := 1.72
	const TOP := 2.42
	_sheet(t, PackedVector2Array([Vector2(-b, 0.02), Vector2(b, 0.02), Vector2(b, 0.85), Vector2(-b, 0.85)]), TENT_DARK)
	_pile.box(FRAME, t, Vector3(0, 0.85, 0), Vector3(bay, 0.03, 0.03))
	_tent_logo(t, Vector3(0, 0.3 if emblem else 0.44, 0.015), bay * (0.42 if emblem else 0.62), false)
	if emblem:
		_tent_logo(t, Vector3(0, 0.6, 0.015), 0.62, true)
	var outline := [Vector3(-w, SILL, 0), Vector3(-w, SPRING, 0)]
	for side: float in [-1.0, 1.0]:
		var half := PackedVector2Array([Vector2(side * b, 0.85), Vector2(0, 0.85), Vector2(0, SILL), Vector2(side * w, SILL), Vector2(side * w, SPRING)])
		for i in range(1, 7):
			var a := PI * 0.5 * i / 6.0
			half.append(Vector2(side * w * cos(a), SPRING + (TOP - SPRING) * sin(a)))
		half.append_array([Vector2(0, 2.64), Vector2(side * b, 2.64)])
		_sheet(t, half, TENT_LIGHT)
	for i in range(1, 13):
		var a := PI * (1.0 - i / 12.0)
		outline.append(Vector3(w * cos(a), SPRING + (TOP - SPRING) * sin(a), 0))
	outline.append_array([Vector3(w, SILL, 0), Vector3(-w, SILL, 0)])
	_pile.tube(FRAME, t, outline, 0.025, 4)
	for x: float in [-0.5, 0.0, 0.5]:
		var top := SPRING + (TOP - SPRING) * sqrt(1.0 - x * x)
		_pile.box(FRAME, t, Vector3(x * w, (SILL + top) * 0.5, 0), Vector3(0.014, top - SILL, 0.014))
	for y: float in [1.37, SPRING]:
		_pile.box(FRAME, t, Vector3(0, y, 0), Vector3(w * 2.0, 0.014, 0.014))
	_solid_box(t.translated_local(Vector3(0, 1.32, 0)), Vector3(bay, 2.64, 0.08))


## Вход: белая рама, створки распахнуты наружу и прижаты к стенке.
func _tent_door(t: Transform3D, bay: float) -> void:
	const OPEN := 0.78  # половина проёма
	const TALL := 2.25
	var b := bay * 0.5
	_sheet(t, PackedVector2Array([Vector2(-b, TALL), Vector2(b, TALL), Vector2(b, 2.64), Vector2(-b, 2.64)]), TENT_LIGHT)
	_pile.box(FRAME, t, Vector3(0, TALL, 0), Vector3(OPEN * 2.0 + 0.08, 0.08, 0.08))
	for side: float in [-1.0, 1.0]:
		var middle := side * (b + OPEN) * 0.5
		_sheet(t, PackedVector2Array([Vector2(side * b, 0.02), Vector2(side * OPEN, 0.02), Vector2(side * OPEN, TALL), Vector2(side * b, TALL)]), TENT_LIGHT)
		_pile.box(FRAME, t, Vector3(side * OPEN, TALL * 0.5, 0), Vector3(0.08, TALL, 0.08), Color.WHITE, [Vector3.DOWN])
		_solid_box(t.translated_local(Vector3(middle, 1.32, 0)), Vector3(b - OPEN, 2.64, 0.08))
		var leaf := t.translated_local(Vector3(side * (OPEN + 0.36), 0, 0.075))
		_pile.box(FRAME, leaf, Vector3(0, 0.45, 0), Vector3(0.64, 0.8, 0.03))
		_pile.box(FRAME, leaf, Vector3(0, 2.14, 0), Vector3(0.64, 0.08, 0.04))
		for x: float in [-0.3, 0.3]:
			_pile.box(FRAME, leaf, Vector3(x, 1.1, 0), Vector3(0.06, 2.1, 0.04))
		_pile.box(FRAME, leaf, Vector3(0, 1.45, 0), Vector3(0.6, 0.03, 0.03))


func _garland(t: Transform3D, a: Vector3, b: Vector3) -> void:
	var line := []
	var count := roundi(a.distance_to(b) / 0.6)
	for i in count + 1:
		var k := i / float(count)
		line.append(a.lerp(b, k) + Vector3.DOWN * 0.07 * a.distance_to(b) * 4.0 * k * (1.0 - k) * 0.8)
	_pile.tube(DARK, t, line, 0.008, 3)
	for p: Vector3 in line.slice(1, -1):
		_pile.lathe(AMBER, t.translated_local(p + Vector3.DOWN * 0.12), PackedVector2Array([Vector2(0, 0), Vector2(0.045, 0.045), Vector2(0.02, 0.11)]), 5)


# --- ночь ---

func _lights() -> void:
	var group := Node3D.new()
	_add(_root, group, "Свет")
	for row: Array in [
			["ВШатре", DECK + Vector3(0.8, 3.0, -1.2), Color(1.0, 0.74, 0.46), 9.5, 2.6],
			["УБара", DECK + Vector3(-3.3, 2.2, 0.8), Color(1.0, 0.25, 0.6), 6.5, 2.2],
			["Танцы", DECK + Vector3(1.0, 2.9, 3.4), Color(0.25, 0.7, 1.0), 6.5, 2.4],
			["Фасад", Vector3(-EAST + BLOCK * 0.5, 8.6, SOUTH + 6.0), Color(0.6, 0.7, 1.0), 11.0, 1.6],
			["Стоянка", Vector3(EAST + 4.2, 4.0, 3.5), Color(1.0, 0.68, 0.4), 12.0, 2.2],
			["Вход", Vector3(-EAST + BLOCK * 0.5, 3.0, SOUTH + 4.0), Color(1.0, 0.8, 0.55), 8.0, 1.8]]:
		var light := OmniLight3D.new()
		light.position = row[1]
		light.light_color = row[2]
		light.omni_range = row[3]
		light.light_energy = row[4]
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 70.0
		light.distance_fade_length = 25.0
		light.visible = false
		_add(group, light, row[0])


## Фонарики в простенках, светят по стене вверх и вниз.
func _lamps() -> void:
	var node := Node3D.new()
	node.set_script(load("res://scripts/facade_lights.gd"))
	_add(_root, node, "Фонари")
	var kit: RefCounted = load("res://tools/facade_lamps.gd").new()
	var front := Transform3D(Basis.IDENTITY, Vector3(-EAST + BLOCK * 0.5, 3.95, SOUTH + STEP + 0.1))
	for x: float in [-8.6, -5.25, -3.15, 3.15, 5.25, 8.6]:
		kit.add(front.translated_local(Vector3(x, 0, 0.0 if absf(x) < 8.0 else -0.1)), 4.6, 3.0)
	var length := EAST * 2.0 - BLOCK
	for g in range(1, 5):
		kit.add(Transform3D(Basis.IDENTITY, Vector3(-EAST + BLOCK + g * length / 5.0, 3.95, SOUTH + 0.08)), 4.0, 3.0)
	var road := Transform3D(Basis(Vector3.UP, PI / 2), Vector3(EAST, 3.95, SOUTH))
	for x: float in [2.6, 7.23, 9.83, 12.43, 15.03, 19.6]:
		kit.add(road.translated_local(Vector3(x, 0, 0)), 4.0, 3.0)
	var yard := Transform3D(Basis(Vector3.UP, PI), Vector3(EAST, 3.95, -SOUTH))
	for k in 5:
		if k not in [2, 3]:
			kit.add(yard.translated_local(Vector3(3.05 + k * 2.5, 0, 0)), 4.0, 2.6, PINK_GLOW if k % 2 else CYAN_GLOW)
	kit.lamp(Vector3(2.0, 3.6, SOUTH + 3.5), 10.0, 1.6)
	kit.lamp(Vector3(19.0, 3.6, SOUTH + 3.5), 10.0, 1.6)
	kit.build(node, OUT, _add)


func _music() -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = load("res://assets/audio/music/sparta_night.ogg")
	player.position = DECK + Vector3(0.9, 1.5, 5.3)
	player.bus = &"Фон"
	player.unit_size = 9.0
	player.max_db = 3.0
	player.max_distance = 130.0
	player.attenuation_filter_cutoff_hz = 2500.0
	_add(_root, player, "Музыка")


func _cars() -> void:
	var group := Node3D.new()
	_add(_root, group, "Машины")
	var car: PackedScene = load("res://scenes/car_parked.tscn")
	var rows := [[31.4, 8.4, -92.0, "1f2a44"], [31.2, 5.2, -88.0, "d9d4c7"], [31.5, 2.1, -91.0, "7c1f26"], [31.3, -1.2, 89.0, "2f5d4a"], [31.0, -19.0, -152.0, "c98f2e"]]
	for i in rows.size():
		var row: Array = rows[i]
		var turn := Basis(Vector3.UP, deg_to_rad(row[2]))
		# колёса стоят на плитке, поэтому машина наклонена вместе с ней
		var ahead := turn.z * 1.2
		var side := turn.x * 0.7
		var at := func(p: Vector3) -> Vector3: return _land(row[0] + p.x, row[1] + p.z, 0.055)
		var z: Vector3 = (at.call(ahead) - at.call(-ahead)).normalized()
		var x: Vector3 = (at.call(side) - at.call(-side)).normalized()
		var y := z.cross(x).normalized()
		var node: Node3D = car.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		node.transform = Transform3D(Basis(y.cross(z), y, z), at.call(Vector3.ZERO))
		node.set("paint", Color(row[3]))
		_add(group, node, "Машина%d" % (i + 1))


## Кадки с цветами у ступеней и по краю площадки.
func _flowers() -> void:
	var group := Node3D.new()
	_add(_root, group, "Кадки")
	for p: Vector3 in [Vector3(-20.9, 0, SOUTH + 1.9), Vector3(-14.7, 0, SOUTH + 1.9), DECK + Vector3(-5.0, 0, -6.1), DECK + Vector3(-0.6, 0, -6.1), DECK + Vector3(3.8, 0, -6.1), DECK + Vector3(6.6, 0, -6.1)]:
		if p.y == 0.0:
			p = _land(p.x, p.z, 0.0)
		_pile.box(DARK, Transform3D(Basis.IDENTITY, p), Vector3(0, 0.24, 0), Vector3(1.3 if p.x < 22.5 else 0.5, 0.52, 0.5))
		_solid_box(Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.26), Vector3(1.3 if p.x < 22.5 else 0.5, 0.52, 0.5))
		for i in (3 if p.x < 22.5 else 1):
			var plant: Node3D = (load("res://assets/models/vegetation/flowers_clump.glb") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
			plant.position = p + Vector3((i - 1) * 0.4 if p.x < 22.5 else 0.0, 0.48, 0)
			plant.rotation.y = i * 1.7
			_add(group, plant, "Цветы")
	_mesh("Ящики", "boxes")


## Деревья и ели перед крылом.
func _trees() -> void:
	var group := Node3D.new()
	_add(_root, group, "Деревья")
	for row: Array in [["tree_acacia", -2.5, 17.2, 0.8], ["tree_apricot", 5.5, 17.8, 0.9], ["tree_spruce", 11.0, 16.6, 0.6], ["tree_acacia", 17.0, 18.2, 0.75], ["tree_spruce", 23.0, 17.4, 0.7], ["bush_a", -4.6, 15.6, 0.8], ["bush_a", 8.3, 15.4, 0.7], ["bush_a", 14.0, 15.8, 0.8]]:
		var tree: Node3D = (load("res://assets/models/vegetation/%s.glb" % row[0]) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		tree.transform = Transform3D(Basis(Vector3.UP, row[1]).scaled(Vector3.ONE * row[3]), _land(row[1], row[2], 0.0))
		_add(group, tree, "Дерево")


func _people() -> void:
	var crowd := Node3D.new()
	crowd.set_script(load("res://scripts/npc/npc_crowd.gd"))
	_add(_root, crowd, "Гости")
	var sofa := 0.28  # от середины дивана вперёд: человек сидит позади своей точки
	var north := DECK + Vector3(1.65, 0, -4.9 + sofa)
	# модель, место, поворот в градусах, занятия, сидит, имя, реплики
	_guest(crowd, "Бармен", "black", DECK + Vector3(-5.5, 0, 0.3), 90.0, [&"Stand", &"Stand", &"Talk"], false, "Рустам, бармен",
		"Добро пожаловать в «Спарту»! Присаживайся, где свободно.\nКальян есть на яблоке, есть на мяте. Но тебе сначала паспорт.\nЛимонад могу сделать. Домашний, с базиликом.\nВнутри пока ремонт, так что гуляем на улице.\nОтдыхай!")
	_guest(crowd, "УСтойки", "strong", DECK + Vector3(-3.35, 0, 1.3), -100.0, [&"Talk", &"Stand", &"Phone"], false, "Макс",
		"О, здорово! Тоже на музыку пришёл?\nЯ после зала сюда. Воду пью, честно.\nЗдание видел? Вывеску ночью аж от школы видно.\nЛадно, давай, не теряйся.")
	_guest(crowd, "НаДиване1", "shirt", north + Vector3(-1.15, 0, 0), 4.0, [&"Sit_Talk", &"Sit"], true, "Саня",
		"Привет! Садись, места всем хватит.\nДиваны из палет сами сколачивали, представляешь?\nУ сестры завтра свадьба, а я тут сижу.\nДавай, увидимся!")
	_guest(crowd, "НаДиване2", "suit", north + Vector3(0.0, 0, 0), -6.0, [&"Sit", &"Sit_Talk"], true, "Вероника",
		"Добрый вечер.\nЯ на минутку зашла, а уже третий час сижу.\nМузыка хорошая, только соседям, наверное, не спится.\nХорошего вечера!")
	_guest(crowd, "СКальяном", "beard", DECK + Vector3(-1.75 + sofa, 0, -2.2), 90.0, [&"Sit_Smoke", &"Sit"], true, "Борода",
		"Тихо. Слышишь бас? Красота.\nЯ этот шатёр помогал ставить. Вчетвером еле подняли.\n{На мі каньсь хасавєть!|Не переживай!} Всё будет.\nБывай.")
	_guest(crowd, "Напротив", "wine", DECK + Vector3(5.05 - sofa, 0, -1.05), -90.0, [&"Sit_Talk", &"Sit"], true, "Женёк",
		"Здорово! Пятёрка у входа вся наша, кстати.\nМоя тёмно-синяя. Не царапай, понял?\nШучу. Смотри сколько хочешь.\nДавай!")
	_guest(crowd, "Танцует1", "polo", DECK + Vector3(0.1, 0, 2.9), 50.0, [&"Dance"], false, "Владос",
		"Давай к нам! Тут все танцуют!\nНе умеешь? Я тоже не умею!\nГлавное в бочку попадать!")
	_guest(crowd, "Танцует2", "blouse", DECK + Vector3(1.5, 0, 3.5), -110.0, [&"Dance"], false, "Кристина",
		"Обожаю этот трек!\nЯ по четвергам бачату веду. Приходи!\n{Омурфу!|Красиво!} Огоньки как звёзды!")
	_guest(crowd, "Танцует3", "burgundy", DECK + Vector3(0.9, 0, 1.6), 10.0, [&"Dance", &"Dance", &"Stand"], false, "Тётя Света",
		"А что, мне нельзя? Мне только сорок пять!\nВ молодости у нас дискотека в клубе была. Вот где танцевали!\n{Оф, мана!|Ох, мама!} Спина!")
	_guest(crowd, "УМашин1", "olive", Vector3(33.9, 0, 0.5), -60.0, [&"Talk", &"Stand", &"Smoke"], false, "Тохан",
		"Тише, не хлопай дверью.\nАккумулятор сел, пока музыку слушали. Прикуришь потом?\nЛадно, сами справимся.")
	_guest(crowd, "УМашин2", "boss", Vector3(33.0, 0, 1.3), 130.0, [&"Smoke", &"Stand", &"Talk"], false, "Юрий Палыч",
		"Вечер добрый.\nЯ этому зданию фасад белил. Три раза. Он всё равно облазит.\nБалкон видел? Держится, не бойся.\nНу, отдыхай.")
	var talks := Node.new()
	_add(crowd, talks, "Разговоры")
	_talk(crowd, talks, "НаДиване", "НаДиване1", "НаДиване2", "А кальян на чём?\nНа яблоке. И не на чём, а с чем.\nУчительница, я понял.\nПотанцуй лучше, пока музыка хорошая.")
	_talk(crowd, talks, "УМашин", "УМашин1", "УМашин2", "Палыч, а буква С почему стрелкой?\nЭто щит такой. Спарта же.\nСолидно вышло.\nЦентр досуга, Тоха! Это тебе не гараж.")


func _guest(crowd: Node, title: String, model: String, at: Vector3, degrees: float, clips: Array, seated: bool, who: String, lines: String) -> void:
	var npc: Node3D = (load("res://scenes/npc/%s.tscn" % model) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	npc.position = at if at.y > 0.0 else _land(at.x, at.z, 0.06)
	npc.rotation.y = deg_to_rad(degrees)
	var list: Array[StringName] = []
	list.assign(clips)
	npc.set("busy_clips", list)
	npc.set("seated", seated)
	npc.set("busy_time", Vector2(8, 18))
	var words := NpcDialogue.new()
	words.title = who
	words.text = lines
	npc.set("dialogue", words)
	_add(crowd, npc, title)


func _talk(crowd: Node, parent: Node, title: String, first: String, second: String, lines: String) -> void:
	var node := Node.new()
	node.set_script(load("res://scripts/npc/npc_conversation.gd"))
	_add(parent, node, title)
	node.set("first", crowd.get_node(first))
	node.set("second", crowd.get_node(second))
	node.set("text", lines)


# --- общее ---

func _mesh(title: String, file: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := _pile.commit()
	print(title, ": треугольников ", mesh.get_faces().size() / 3, ", материалов ", mesh.get_surface_count())
	node.mesh = _save(mesh, file)
	_add(_root, node, title)
	return node


func _solid(shape: Shape3D, t: Transform3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = t
	_add(_body, node, "Форма")


func _solid_box(t: Transform3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_solid(shape, t)


func _save(resource: Resource, file: String) -> Resource:
	var path := OUT + file + ".res"
	ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS)
	resource.take_over_path(path)
	return resource


func _world(x: float, z: float) -> Vector3:
	return PLACE + Vector3(x, 0, z).rotated(Vector3.UP, TURN)


## Точка земли в осях сцены, выше рельефа на lift.
func _land(x: float, z: float, lift: float) -> Vector3:
	var p := _world(x, z)
	var i := floori(p.x)
	var j := floori(p.z)
	var near := lerpf(_heights.get_pixel(i, j).r, _heights.get_pixel(i + 1, j).r, p.x - i)
	var far := lerpf(_heights.get_pixel(i, j + 1).r, _heights.get_pixel(i + 1, j + 1).r, p.x - i)
	return Vector3(x, lerpf(near, far, p.z - j) - PLACE.y + lift, z)


func _add(parent: Node, node: Node, title: String) -> void:
	node.name = title
	parent.add_child(node, true)
	node.owner = _root
