class_name BodyShape
extends CanvasLayer
## Тело героя: жир и мышцы от 0 до 100. Это единственное место, где они хранятся.
## Найти из любого скрипта: get_tree().get_first_node_in_group(&"body") as BodyShape.
## Еда: body.eat(6, "Беляш"). Тренировка: body.train(2, "Штанга"). Жир сам уходит от бега и велосипеда.
## Фигуру меняет scripts/hero_body.gd у каждой модели героя: пешком, в машине и на велосипеде.

signal changed(fat: float, muscle: float)

@export_range(0.0, 100.0) var start_fat := 0.0
@export_range(0.0, 100.0) var start_muscle := 0.0
@export_group("Сколько жира уходит за километр")
@export var walk_burn := 2.0
@export var jog_burn := 8.0
@export var sprint_burn := 12.0
@export var bike_burn := 4.0
@export_group("Проверка")
@export var test_keys := true  # [ и ] худеть и толстеть, ; и ' терять и качать мышцы, в собранной игре не работают

const TEST_STEP := 10.0
const GROW_SPEED := 1.5  # как быстро фигура догоняет показатели
const VISIBLE_STEP := 0.002  # меньшее изменение фигуры не видно, модель не трогаем
const NOTE_TIME := 4.0  # с, сколько видны показатели
const NOTE_LOSS := 5.0  # показатели появляются и после такой потери жира на бегу
const MAX_PUNCH := 1.6  # сила удара качка, у обычного героя 1

var player: Player  # даёт main.gd
var transport: Transport

var fat: float:
	get:
		return _fat
var muscle: float:
	get:
		return _muscle
## Что сейчас видно на модели: x жир, y мышцы, от 0 до 1.
var figure: Vector2:
	get:
		return _figure

var _fat := 0.0
var _muscle := 0.0
var _figure := Vector2.ZERO
var _noted_fat := 0.0
var _note_left := 0.0

@onready var _panel: Control = $Panel
@onready var _title: Label = $Panel/Rows/Note
@onready var _fat_bar: ProgressBar = $Panel/Rows/Fat/Bar
@onready var _muscle_bar: ProgressBar = $Panel/Rows/Muscle/Bar


func _enter_tree() -> void:
	add_to_group(&"body")
	add_to_group(&"saved")


func _ready() -> void:
	_fat = clampf(start_fat, 0.0, 100.0)
	_muscle = clampf(start_muscle, 0.0, 100.0)
	_noted_fat = _fat
	_figure = Vector2(_fat, _muscle) / 100.0
	_panel.modulate.a = 0.0
	_show_figure()


func save_key() -> String:
	return "body"


func save_state() -> Dictionary:
	return {"fat": _fat, "muscle": _muscle}


## Вызывается один раз после загрузки игры, фигура меняется сразу.
func load_state(state: Dictionary) -> void:
	_fat = clampf(state.get("fat", _fat), 0.0, 100.0)
	_muscle = clampf(state.get("muscle", _muscle), 0.0, 100.0)
	_noted_fat = _fat
	_figure = Vector2(_fat, _muscle) / 100.0
	_show_figure()
	changed.emit(_fat, _muscle)


## Герой поел. amount показывает, на сколько из 100 вырастет жир, reason это подпись на экране.
func eat(amount: float, reason := "") -> void:
	if amount < 0.0:
		push_error("BodyShape.eat: еда не может быть меньше нуля, для расхода есть burn")
		return
	_change(amount, 0.0)
	_note(reason)


## Герой потренировался. amount показывает, на сколько из 100 вырастут мышцы.
func train(amount: float, reason := "") -> void:
	if amount < 0.0:
		push_error("BodyShape.train: тренировка не может быть меньше нуля")
		return
	_change(0.0, amount)
	_note(reason)


## Герой потратил силы. Бег и велосипед вызывают это сами.
func burn(amount: float) -> void:
	_change(-maxf(amount, 0.0), 0.0)
	if _noted_fat - _fat >= NOTE_LOSS:
		_note("Жир уходит")


func _change(more_fat: float, more_muscle: float) -> void:
	var before := Vector2(_fat, _muscle)
	_fat = clampf(_fat + more_fat, 0.0, 100.0)
	_muscle = clampf(_muscle + more_muscle, 0.0, 100.0)
	if before != Vector2(_fat, _muscle):
		changed.emit(_fat, _muscle)


func _physics_process(delta: float) -> void:
	if _fat <= 0.0 or not player:
		return
	var ridden := transport.ridden() if transport else null
	if ridden is Bike and not ridden is Moped:
		if ridden.active and ridden.pedalling:
			burn(bike_burn * (1.0 + ridden.effort) * absf(ridden.forward_speed()) * delta / 1000.0)
	elif not ridden and player.active and player.is_on_floor():
		var real := player.get_real_velocity()
		var speed := minf(Vector2(real.x, real.z).length(), player.sprint_speed)
		var per_km := remap(clampf(speed, player.walk_speed, player.jog_speed), player.walk_speed, player.jog_speed, walk_burn, jog_burn)
		if speed > player.jog_speed:
			per_km = remap(speed, player.jog_speed, player.sprint_speed, jog_burn, sprint_burn)
		burn(per_km * speed * delta / 1000.0)


func _process(delta: float) -> void:
	var goal := Vector2(_fat, _muscle) / 100.0
	if _figure.distance_to(goal) > VISIBLE_STEP:
		_figure = _figure.lerp(goal, 1.0 - exp(-GROW_SPEED * delta))
		_show_figure()
	if _note_left > 0.0:
		_note_left -= delta
		_panel.modulate.a = clampf(_note_left * 2.0, 0.0, 1.0)
		_fat_bar.value = _figure.x * 100.0
		_muscle_bar.value = _figure.y * 100.0


func _show_figure() -> void:
	get_tree().call_group(&"hero_model", &"show_body", _figure.x, _figure.y)
	get_tree().set_group(&"fists", &"strength", lerpf(1.0, MAX_PUNCH, _figure.y))


func _unhandled_key_input(event: InputEvent) -> void:
	if not test_keys or not OS.is_debug_build() or not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).physical_keycode:
		KEY_BRACKETRIGHT:
			eat(TEST_STEP, "проверка")
		KEY_BRACKETLEFT:
			burn(TEST_STEP)
			_note("проверка")
		KEY_APOSTROPHE:
			train(TEST_STEP, "проверка")
		KEY_SEMICOLON:
			_change(0.0, -TEST_STEP)
			_note("проверка")


func _note(reason: String) -> void:
	_title.text = reason
	_noted_fat = _fat
	_note_left = NOTE_TIME
