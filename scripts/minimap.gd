class_name Minimap
extends CanvasLayer
## Мини-карта слева внизу, под ней игровое время и день недели. Поворачивается вместе с камерой.
## Спрятать её, например на время съёмки: visible = false.

@export var walk_reach := 80.0  # м от середины до края, пешком
@export var ride_reach := 110.0  # на велосипеде и в машине
@export var fast_reach := 190.0  # на полном ходу
@export var fly_reach := 420.0  # в полёте над картой

const FAST := 25.0  # м/с, с этой скорости карта отдалена полностью
const LOOK_AHEAD := 0.3  # на сколько радиуса герой сдвинут вниз, чтобы видеть дальше вперёд
const SKY_STEP := 0.5  # с, как часто меняется небо под часами
const GOLD := Color("edcc85")
const DARK := Color(0.07, 0.08, 0.1)
const MARK_COLOR := Color("ff6a5a")
const MARK_REACHED := 15.0  # м
## Какой значок у места из CONTROL_POINTS. Места без значка на мини-карте не видны.
const SIGNS := {
	"Свято-Георгиевский храм": "храм",
	"Школа №8": "школа",
	"Аграрный лицей": "школа",
	"Детсад №166": "сад",
	"Михалыч": "гараж",
	"Братская могила": "памятник",
}

var terrain: Terrain3D  # рельеф, часы, героя и места даёт main.gd
var day: DayCycle
var places := {}  # название и место, x и z

var _mark := Vector2.INF  # место, про которое герой спросил дорогу
var _hero: Node3D
var _flying := false
var _reach := 0.0
var _at := Vector2.ZERO  # середина карты в мире
var _right := Vector2.RIGHT  # куда в мире смотрит правая сторона экрана
var _cars: Array[Car] = []
var _bikes: Array[Bike] = []
var _sky_left := 0.0
var _clock := ""
var _plates := {}

@onready var _picture: MinimapPicture = $Picture
@onready var _dial: ColorRect = $Root/Dial
@onready var _dial_look: ShaderMaterial = _dial.material
@onready var _signs: Control = $Root/Dial/Signs
@onready var _sky: ColorRect = $Root/Sky
@onready var _sky_look: ShaderMaterial = _sky.material
@onready var _time: Label = $Root/Sky/Time
@onready var _weekday: Label = $Root/Sky/Weekday


func _enter_tree() -> void:
	add_to_group(&"minimap")


## Куда жители могут показать дорогу: название и место.
func destinations() -> Dictionary:
	var out := places.duplicate()
	out.erase("Въездной знак")
	var club := get_tree().current_scene.find_child("Sparta", false, false) as Node3D
	if club:
		out["Клуб «Спарта»"] = _flat(club.global_position)
	var needs := get_tree().get_first_node_in_group(&"needs") as HeroNeeds
	if needs:
		out["Магазин «Продукти»"] = _flat(needs.shop.global_position)
	return out


## Ставит флажок. Он виден и у края карты и пропадает, когда герой дошёл.
func set_mark(place: Vector2) -> void:
	_mark = place


func _ready() -> void:
	_dial_look.set_shader_parameter("map", _picture.get_texture())
	_dial_look.set_shader_parameter("size", _dial.size.x)
	_sky_look.set_shader_parameter("size", _sky.size)
	_signs.draw.connect(_draw_signs)
	refresh.call_deferred()


## Заново собирает карту по сцене: нужно, только если дома или дороги поменялись во время игры.
func refresh() -> void:
	_cars.assign(get_parent().find_children("*", "VehicleBody3D", true, false).filter(func(node: Node) -> bool: return node is Car))
	_bikes.assign(get_parent().find_children("*", "CharacterBody3D", true, false).filter(func(node: Node) -> bool: return node is Bike))
	_picture.build(get_parent(), terrain)


## За кем следит карта: герой, машина, велосипед или камера полёта.
func follow(hero: Node3D, flying: bool) -> void:
	_hero = hero
	_flying = flying


func _process(delta: float) -> void:
	_sky_left -= delta
	if _sky_left <= 0.0:
		_sky_left = SKY_STEP
		_update_sky()
	var clock := day.clock()
	if clock != _clock:
		_clock = clock
		_time.text = clock
		_weekday.text = day.weekday_name()
	var camera := get_viewport().get_camera_3d()
	if not visible or _hero == null or camera == null:
		return
	var side := Vector2(camera.global_basis.x.x, camera.global_basis.x.z)
	if side.length() > 0.01:
		_right = side.normalized()
	var wanted := _wanted_reach()
	_reach = lerpf(_reach, wanted, 1.0 - exp(-1.5 * delta)) if _reach > 0.0 else wanted
	_at = _flat(_hero.get_global_transform_interpolated().origin) + _ahead() * _reach * LOOK_AHEAD
	_picture.cover(_at, maxf(_reach, _step(wanted)))
	_dial_look.set_shader_parameter("centre", (_at - _picture.centre) / _picture.span + Vector2(0.5, 0.5))
	_dial_look.set_shader_parameter("right_axis", _right)
	_dial_look.set_shader_parameter("reach", _reach / _picture.span)
	_signs.queue_redraw()


func _wanted_reach() -> float:
	if _flying:
		return fly_reach
	if _hero is Player:
		return walk_reach
	return lerpf(ride_reach, fast_reach, clampf(absf(_hero.forward_speed()) / FAST, 0.0, 1.0))


## Снимок делается с запасом на весь диапазон, иначе он перерисовывался бы при каждой смене скорости.
func _step(reach: float) -> float:
	return fly_reach if reach > fast_reach else fast_reach


func _ahead() -> Vector2:
	return Vector2(_right.y, -_right.x)


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _update_sky() -> void:
	var night := _night()
	_sky_look.set_shader_parameter("top", day.sky_top_color)
	_sky_look.set_shader_parameter("horizon", day.sky_horizon_color)
	_sky_look.set_shader_parameter("night", night)
	_dial_look.set_shader_parameter("night", night)
	_dial_look.set_shader_parameter("tint", day.sky_horizon_color)
	# солнце идёт слева направо с 5 до 21, месяц с 21 до 5
	var light := (day.hour - 5.0) / 16.0 if day.is_between(5.0, 21.0) else fposmod(day.hour - 21.0, 24.0) / 8.0
	var room := _sky.size
	_sky_look.set_shader_parameter("light_at", Vector2(
			lerpf(room.x * 0.5, room.x - 16.0, light), room.y * (0.95 - 0.6 * sin(light * PI))))


## 0 днём, 1 ночью, с плавными сумерками.
func _night() -> float:
	return 1.0 - smoothstep(4.0, 6.0, day.hour) * (1.0 - smoothstep(20.0, 22.0, day.hour))


## Место в мире переводит в точку на экране карты, считая от её середины.
func _on_dial(at: Vector2) -> Vector2:
	var away := (at - _at) / _reach * _dial.size.x * 0.5
	return Vector2(away.dot(_right), -away.dot(_ahead()))


## Поворот на экране для того, кто в мире смотрит в сторону facing.
func _turn(facing: Vector2) -> float:
	return Vector2(facing.dot(_right), -facing.dot(_ahead())).angle() + PI * 0.5


func _draw_signs() -> void:
	if _reach <= 0.0:
		return
	var middle := _dial.size * 0.5
	var radius := middle.x
	for title: String in places:
		if SIGNS.has(title):
			var at := _on_dial(places[title])
			if at.length() < radius * 0.86:
				_draw_place(middle + at, SIGNS[title])
	for bike in _bikes:
		if bike != _hero:
			_draw_bike(middle, _on_dial(_flat(bike.global_position)), radius, bike)
	for car in _cars:
		if car != _hero:
			var at := _on_dial(_flat(car.global_position))
			if at.length() < radius * 0.88:
				_draw_car(middle + at, _turn(_flat(car.global_basis.z)))
	_draw_mark(middle, radius)
	_draw_compass(middle, radius)
	_draw_hero(middle + _on_dial(_flat(_hero.get_global_transform_interpolated().origin)))
	_signs.draw_set_transform(Vector2.ZERO)


func _draw_mark(middle: Vector2, radius: float) -> void:
	if not _mark.is_finite():
		return
	if _flat(_hero.global_position).distance_to(_mark) < MARK_REACHED and not _flying:
		_mark = Vector2.INF
		return
	_signs.draw_set_transform(middle + _on_dial(_mark).limit_length(radius * 0.84))
	_signs.draw_circle(Vector2.ZERO, 12.0, DARK, true, -1.0, true)
	_signs.draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 32, MARK_COLOR, 1.5, true)
	_signs.draw_line(Vector2(-3.0, 7.0), Vector2(-3.0, -7.0), Color.WHITE, 1.8, true)
	_signs.draw_colored_polygon(PackedVector2Array([Vector2(-2, -7), Vector2(6, -3.5), Vector2(-2, 0)]), MARK_COLOR)


func _draw_compass(middle: Vector2, radius: float) -> void:
	_signs.draw_set_transform(middle)
	for k in 4:
		var way := Vector2.UP.rotated(TAU * k / 4.0)  # север, восток, юг, запад
		var at := Vector2(way.dot(_right), -way.dot(_ahead())) * radius * 0.95
		if k > 0:
			_signs.draw_circle(at, 3.5, DARK, true, -1.0, true)
			_signs.draw_circle(at, 2.0, GOLD, true, -1.0, true)
			continue
		_signs.draw_circle(at, 13.0, DARK, true, -1.0, true)
		_signs.draw_arc(at, 13.0, 0.0, TAU, 32, GOLD, 1.5, true)
		_signs.draw_string(_time.get_theme_font("font"), at + Vector2(-10.0, 6.0), "С",
				HORIZONTAL_ALIGNMENT_CENTER, 20.0, 17, Color.WHITE)


func _draw_hero(at: Vector2) -> void:
	var facing := -_flat(_hero.global_basis.z) if _flying else _flat(_hero.global_basis.z)
	if _hero is Player:
		facing = _flat((_hero.get_node("Visual/Model") as Node3D).global_basis.z)
	_signs.draw_set_transform(at, _turn(facing))
	_signs.draw_circle(Vector2.ZERO, 17.0, Color(1.0, 0.85, 0.4, 0.22), true, -1.0, true)
	_signs.draw_colored_polygon(PackedVector2Array([Vector2(0, -15), Vector2(11.5, 12), Vector2(0, 6), Vector2(-11.5, 12)]), DARK)
	_signs.draw_colored_polygon(PackedVector2Array([Vector2(0, -11), Vector2(8, 8.5), Vector2(0, 4)]), Color("f2a93b"))
	_signs.draw_colored_polygon(PackedVector2Array([Vector2(0, -11), Vector2(0, 4), Vector2(-8, 8.5)]), Color("ffd069"))


func _draw_car(at: Vector2, turn: float) -> void:
	_signs.draw_set_transform(at, turn)
	_signs.draw_style_box(_plate(DARK, 5), Rect2(-7.5, -13.0, 15.0, 26.0))
	_signs.draw_style_box(_plate(Color("6fa8dc"), 4), Rect2(-5.5, -11.0, 11.0, 22.0))
	_signs.draw_rect(Rect2(-4.0, -5.0, 8.0, 3.0), DARK)
	_signs.draw_rect(Rect2(-4.0, 5.0, 8.0, 2.5), DARK)


## Свой велосипед виден всегда: когда он далеко, значок стоит у края. Чужие только рядом.
func _draw_bike(middle: Vector2, at: Vector2, radius: float, bike: Bike) -> void:
	var edge := radius * 0.84
	if not bike.own:
		if at.length() < radius * 0.9 and not _flying:
			_signs.draw_set_transform(middle + at)
			_signs.draw_circle(Vector2.ZERO, 4.0, DARK, true, -1.0, true)
			_signs.draw_circle(Vector2.ZERO, 2.7, Color("8fd0b5"), true, -1.0, true)
		return
	_signs.draw_set_transform(middle + at.limit_length(edge))
	_signs.draw_circle(Vector2.ZERO, 12.0, DARK, true, -1.0, true)
	_signs.draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 32, Color("8fd0b5"), 1.5, true)
	for x: float in [-5.0, 5.0]:
		_signs.draw_arc(Vector2(x, 2.5), 3.2, 0.0, TAU, 16, Color.WHITE, 1.3, true)
	_signs.draw_polyline(PackedVector2Array([Vector2(-5, 2.5), Vector2(-2, -2.5), Vector2(3, -2.5), Vector2(0, 2.5), Vector2(-5, 2.5)]), Color.WHITE, 1.2, true)
	_signs.draw_polyline(PackedVector2Array([Vector2(5, 2.5), Vector2(2.5, -5), Vector2(5, -5.5)]), Color.WHITE, 1.2, true)


func _draw_place(at: Vector2, kind: String) -> void:
	_signs.draw_set_transform(at)
	_signs.draw_circle(Vector2.ZERO, 13.0, DARK, true, -1.0, true)
	_signs.draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 32, GOLD, 1.5, true)
	match kind:
		"храм":
			_signs.draw_line(Vector2(0, -9), Vector2(0, -3), GOLD, 1.6, true)
			_signs.draw_line(Vector2(-2.5, -7), Vector2(2.5, -7), GOLD, 1.6, true)
			_signs.draw_colored_polygon(PackedVector2Array([Vector2(0, -4), Vector2(4.5, 0), Vector2(4.5, 7), Vector2(-4.5, 7), Vector2(-4.5, 0)]), Color.WHITE)
		"памятник":
			_signs.draw_colored_polygon(PackedVector2Array([Vector2(-1.6, -7.5), Vector2(1.6, -7.5), Vector2(3, 3), Vector2(-3, 3)]), Color.WHITE)
			_signs.draw_rect(Rect2(-5, 3.5, 10, 3), GOLD)
		"школа":
			_signs.draw_colored_polygon(PackedVector2Array([Vector2(0, -6), Vector2(9, -2), Vector2(0, 2), Vector2(-9, -2)]), Color.WHITE)
			_signs.draw_colored_polygon(PackedVector2Array([Vector2(-5, 1), Vector2(0, 3.4), Vector2(5, 1), Vector2(5, 5), Vector2(0, 7), Vector2(-5, 5)]), Color.WHITE)
			_signs.draw_line(Vector2(7.5, -1.5), Vector2(7.5, 4.5), GOLD, 1.4, true)
		"гараж":  # гаечный ключ
			_signs.draw_line(Vector2(-5.5, 5.5), Vector2(3, -3), Color.WHITE, 3.0, true)
			_signs.draw_arc(Vector2(4.5, -4.5), 3.4, deg_to_rad(0), deg_to_rad(270), 14, Color.WHITE, 2.2, true)
		"сад":
			for part: Array in [[Vector2(-5.5, 0), Color("e57368")], [Vector2(0.5, 0), Color("7db7e8")], [Vector2(-2.5, -6), GOLD]]:
				_signs.draw_rect(Rect2(part[0], Vector2(5, 5)), part[1])


func _plate(color: Color, corner: int) -> StyleBoxFlat:
	var key := "%s %d" % [color.to_html(), corner]
	if not _plates.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = color
		style.set_corner_radius_all(corner)
		_plates[key] = style
	return _plates[key]
