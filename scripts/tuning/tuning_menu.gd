class_name TuningMenu
extends CanvasLayer
## Меню тюнинга: слева список, вокруг машины камера. Вариант сразу виден на машине, платишь по Enter.
## Товары и цены в tuning_catalog.gd.

signal closed

const ROWS := 11  # сколько строк видно сразу
const WIDTH := 560.0
const ROW := 46.0
const ORANGE := Color(1.0, 0.62, 0.16)
const GREEN := Color(0.5, 0.92, 0.45)
const RED := Color(1.0, 0.42, 0.36)
const GREY := Color(0.66, 0.68, 0.72)
const ROOM := AABB(Vector3(-4.4, 0.25, -7.1), Vector3(7.6, 2.8, 6.8))  # где в гараже есть место камере
const GATE := Vector2(-2.9, 0.5)  # через ворота камера может выехать на улицу
const OUTSIDE := 2.5

## Виды в осях машины: куда смотрим, с какой стороны (0 спереди, 90 слева, 180 сзади), наклон, расстояние.
const VIEWS := {
	"front": [Vector3(0, 0.62, 0.3), 35.0, 11.0, 4.5],
	"side": [Vector3(0, 0.6, 0.1), 101.0, 9.0, 4.2],
	"nose": [Vector3(0, 0.5, 1.6), 24.0, 9.0, 2.7],
	"tail": [Vector3(0, 0.65, -1.5), 146.0, 15.0, 3.0],
	"high": [Vector3(0, 1.1, -0.2), 52.0, 24.0, 4.0],
	"low": [Vector3(0, 0.4, 0.2), 48.0, 4.0, 4.2],
	"wheel": [Vector3(0.7, 0.36, 1.21), 62.0, 9.0, 1.7],
	# из салона
	"dash": [Vector3(0.12, 0.92, 0.45), 176.0, 17.0, 0.95],
	"seats": [Vector3(0, 0.66, -0.75), 2.0, 22.0, 1.15],
	"doors": [Vector3(-0.68, 0.66, 0.0), 112.0, 24.0, 1.0],
	"knob": [Vector3(0, 0.68, 0.37), 160.0, 36.0, 0.5],
	"mirror": [Vector3(0, 1.04, 0.45), 177.0, 4.0, 0.72],
}
const ASIDE := 0.16  # доля ширины экрана, на которую машина сдвинута вправо, из-под списка
const NEAR := 0.02
const FOV := 62.0
const CABIN_FOV := 72.0
const INSIDE := ["dash", "seats", "doors", "knob", "mirror"]
const HELLO: Array[String] = ["Ну, показывай ласточку. Что делать будем?", "Глуши. Сейчас сделаем красоту.", "О, заехал! Чайник только закипел, выбирай пока."]
const SOLD: Array[String] = ["Готово. Сам бы ездил, да жена не пускает.", "Сделано на совесть, а не на скотч.", "Вот, совсем другое дело!", "Прикрутил. Лишних болтов всего два.", "Красота! Вся Сартана обернётся."]
const BROKE: Array[String] = ["Э, нет, в долг только соль. Подзаработай и приезжай.", "Не хватает, родной. Деталь подождёт."]
const AGAIN := "Это уже твоё, ставлю бесплатно."
const STOCK := "Вернул, как было. Деталь твоя, полежит у меня."

var car: Car
var place: Marker3D  # где стоит машина, нос смотрит по +Z
var terrain: Terrain3D
var mechanic: Node3D

var _tuning: CarTuning
var _wallet: Wallet
var _path: Array[int] = []  # открытые раздел и узел
var _picked := 0
var _top := 0
var _was: Array[int] = []  # где стоял выбор на предыдущих страницах
var _busy := true
var _hidden: Array[CanvasLayer] = []
var _camera := Camera3D.new()
var _view := "front"
var _now: Array = []  # цель, сторона, наклон, расстояние; плавно идёт за _goal
var _goal: Array = []
var _fov := FOV
var _dragging := false

var _stage := Control.new()
var _panel := PanelContainer.new()
var _title := Label.new()
var _count := Label.new()
var _list := VBoxContainer.new()
var _note := Label.new()
var _speech := Label.new()
var _bars := {}
var _black := ColorRect.new()
var _tick := AudioStreamPlayer.new()


func _ready() -> void:
	layer = 5
	_tuning = CarTuning.of(car)
	_wallet = get_tree().get_first_node_in_group(&"wallet")
	_build()
	_panel.hide()
	_speech.hide()
	car.set_active(false)
	_black.modulate.a = 0.0
	var fade := create_tween()
	fade.tween_property(_black, "modulate:a", 1.0, 0.25)
	fade.tween_callback(_enter)
	fade.tween_interval(0.35)
	fade.tween_property(_black, "modulate:a", 0.0, 0.35)


func _enter() -> void:
	for node in get_tree().current_scene.find_children("*", "CanvasLayer", true, false) if get_tree().current_scene else []:
		if node is CanvasLayer and node.visible and not node is Wallet:
			node.hide()
			_hidden.append(node)
	car.put_on_wheels(place.global_position, place.global_basis)
	car.show_driver(false)
	place.add_child(_camera)
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.make_current()
	terrain.set_camera(_camera)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_look("front")
	_now = _goal.duplicate()
	_panel.show()
	_say(HELLO.pick_random())
	_fill()
	_busy = false


func close() -> void:
	if _busy:
		return
	_busy = true
	_tuning.show_installed()
	_panel.hide()
	_speech.hide()
	var fade := create_tween()
	fade.tween_property(_black, "modulate:a", 1.0, 0.2)
	fade.tween_callback(_leave)
	fade.tween_property(_black, "modulate:a", 0.0, 0.3)
	fade.tween_callback(queue_free)


func _leave() -> void:
	for node in _hidden:
		if is_instance_valid(node):
			node.show()
	_hidden.clear()
	car.show_driver(true)
	if mechanic:
		mechanic.show()
	car.set_active(true)
	_camera.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


# --- клавиши и мышь ---

func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	get_viewport().set_input_as_handled()  # пока открыто меню, остальная игра клавиш не слышит
	if not event.pressed or _busy:
		return
	match event.physical_keycode:
		KEY_UP, KEY_W: _step(-1)
		KEY_DOWN, KEY_S: _step(1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E, KEY_RIGHT, KEY_D:
			if not event.echo:
				_accept()
		KEY_ESCAPE, KEY_BACKSPACE, KEY_LEFT, KEY_A:
			if not event.echo:
				_back()


func _on_stage(event: InputEvent) -> void:
	if _busy:
		return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT: _dragging = event.pressed
			MOUSE_BUTTON_RIGHT:
				if event.pressed:
					_back()
			MOUSE_BUTTON_WHEEL_UP: _goal[3] = maxf(_goal[3] * 0.92, VIEWS[_view][3] * 0.6)
			MOUSE_BUTTON_WHEEL_DOWN: _goal[3] = minf(_goal[3] / 0.92, VIEWS[_view][3] * 1.3)
	elif event is InputEventMouseMotion and _dragging:
		_goal[1] -= event.relative.x * 0.3
		_goal[2] += event.relative.y * 0.2
		if _view in INSIDE:
			_goal[1] = clampf(_goal[1], VIEWS[_view][1] - 30.0, VIEWS[_view][1] + 30.0)
			_goal[2] = clampf(_goal[2], VIEWS[_view][2] - 12.0, VIEWS[_view][2] + 12.0)
		else:
			_goal[2] = clampf(_goal[2], 0.0, 45.0)


func _step(way: int) -> void:
	_pick(posmod(_picked + way, _items().size()))


func _pick(index: int) -> void:
	if index == _picked:
		return
	_picked = index
	_tick.play()
	_fill()


func _accept() -> void:
	if _path.size() < 2:
		_was.append(_picked)
		_path.append(_picked)
		_picked = 0
		if _path.size() == 2:
			var slot := _slot()
			var choices := _items()
			for i in choices.size():
				if choices[i].id == _tuning.current(slot.id):
					_picked = i
			_look(slot.camera)
		_tick.play()
		_fill()
		return
	_buy(_slot(), _items()[_picked])


func _back() -> void:
	if _path.is_empty():
		close()
		return
	_path.pop_back()
	_picked = _was.pop_back()
	_tuning.show_installed()
	if _path.is_empty():
		_look("front")
	_tick.play()
	_fill()


func _buy(slot: Dictionary, choice: Dictionary) -> void:
	if _tuning.current(slot.id) == choice.id:
		return
	if choice.id == "stock":
		_say(STOCK)
	elif _tuning.has_bought(slot.id, choice.id):
		_say(AGAIN)
	elif not _wallet or not _wallet.spend(choice.price, "Михалыч"):
		_say(BROKE.pick_random())
		return
	else:
		_say(SOLD.pick_random())
	_tuning.install(slot.id, choice.id)
	_fill()


# --- страницы ---

func _slot() -> Dictionary:
	return _slots()[_path[1]]


## Узлы раздела, для которых у этой машины есть хотя бы одна деталь.
func _slots() -> Array:
	return TuningCatalog.GROUPS[_path[0]].slots.filter(func(slot: Dictionary) -> bool: return _choices(slot).size() > 1)


func _choices(slot: Dictionary) -> Array:
	return slot.options.filter(func(choice: Dictionary) -> bool: return _tuning.fits(choice))


func _items() -> Array:
	match _path.size():
		0: return TuningCatalog.GROUPS
		1: return _slots()
	return _choices(_slot())


func _fill() -> void:
	var items := _items()
	_title.text = "Гараж Михалыча"
	if _path.size() > 0:
		_title.text = TuningCatalog.GROUPS[_path[0]].title if _path.size() == 1 else _slot().title
	_count.text = "%d / %d" % [_picked + 1, items.size()]
	_top = clampi(_top, maxi(0, _picked - ROWS + 1), _picked)
	_top = mini(_top, maxi(0, items.size() - ROWS))
	for row in _list.get_children():
		_list.remove_child(row)
		row.queue_free()
	for i in range(_top, mini(_top + ROWS, items.size())):
		_add_row(i, items[i])
	if _path.size() == 2:
		_tuning.preview(_slot().id, items[_picked].id)
	_note.text = ["Колесо мыши и зажатая левая кнопка крутят камеру", "Enter  открыть      Esc  назад", "Enter  поставить      Esc  назад"][_path.size()]
	_show_bars()
	_panel.reset_size()


func _add_row(index: int, item: Dictionary) -> void:
	var on := index == _picked
	var row := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = ORANGE if on else Color(1, 1, 1, 0.04)
	style.set_corner_radius_all(4)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	row.add_theme_stylebox_override("panel", style)
	row.custom_minimum_size = Vector2(WIDTH - 36.0, ROW)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var ink := Color(0.08, 0.06, 0.03) if on else Color.WHITE
	if item.has("color"):
		var swatch := ColorRect.new()
		swatch.color = Color(item.color, 1.0)
		swatch.custom_minimum_size = Vector2(26, 26)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(swatch)
	var title := _label(line, 25, ink)
	title.text = item.title
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var side := _label(line, 22, ink)
	if _path.size() == 1:
		var has := TuningCatalog.option(item.id, _tuning.current(item.id))
		side.text = has.title if has.id != "stock" else ""
		side.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		side.custom_minimum_size.x = 210.0 if side.text else 0.0
		side.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if not on:
			side.add_theme_color_override("font_color", GREY)
	elif _path.size() == 2:
		var slot_id: String = _slot().id
		if _tuning.current(slot_id) == item.id:
			side.text = "стоит"
		elif _tuning.has_bought(slot_id, item.id):
			side.text = "бесплатно" if item.id == "stock" else "куплено"
		else:
			side.text = Wallet.in_hryvnias(item.price)
			if not on:
				side.add_theme_color_override("font_color", GREEN if _wallet and _wallet.can_pay(item.price) else RED)
	row.mouse_entered.connect(func() -> void:
		if not _busy and not _dragging:
			_pick.call_deferred(index))
	row.gui_input.connect(_on_row.bind(index))
	_list.add_child(row)


func _on_row(event: InputEvent, index: int) -> void:
	if not event is InputEventMouseButton or not event.pressed or _busy:
		return
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			_picked = index
			_accept.call_deferred()  # строка, по которой щёлкнули, сейчас будет удалена
		MOUSE_BUTTON_RIGHT: _back.call_deferred()
		MOUSE_BUTTON_WHEEL_UP: _step.call_deferred(-1)
		MOUSE_BUTTON_WHEEL_DOWN: _step.call_deferred(1)


## Полоски характеристик. Зелёный кусок прибавка от выбранного варианта, красный потеря.
func _show_bars() -> void:
	var now := _rate(_tuning.specs_with("", ""))
	var then := now
	if _path.size() == 2:
		then = _rate(_tuning.specs_with(_slot().id, _items()[_picked].id))
	for title: String in _bars:
		var bar: Control = _bars[title]
		bar.set_meta("now", now[title])
		bar.set_meta("then", then[title])
		bar.queue_redraw()


func _rate(specs: CarSpecs) -> Dictionary:
	var push := specs.drive_force / specs.mass / 8.0 * 0.4 + specs.power / specs.mass / 170.0 * 0.6
	return {
		"Скорость": clampf((specs.max_speed - 60.0) / 180.0, 0.0, 1.0),
		"Разгон": clampf(push, 0.0, 1.0),
		"Тормоза": clampf((specs.braking - 4.0) / 11.0, 0.0, 1.0),
		"Управление": clampf((specs.front_grip + specs.rear_grip - 2.0) / 1.7 + (0.25 - specs.body_roll) * 0.4, 0.0, 1.0),
	}


func _draw_bar(bar: Control) -> void:
	var now: float = bar.get_meta("now", 0.0)
	var then: float = bar.get_meta("then", 0.0)
	var box := bar.size
	bar.draw_rect(Rect2(Vector2.ZERO, box), Color(1, 1, 1, 0.14))
	bar.draw_rect(Rect2(0, 0, box.x * minf(now, then), box.y), Color.WHITE)
	if absf(now - then) > 0.001:
		bar.draw_rect(Rect2(box.x * minf(now, then), 0, box.x * absf(then - now), box.y), GREEN if then > now else RED)


func _say(line: String) -> void:
	_speech.text = "Михалыч: " + line
	_speech.show()


# --- камера ---

func _look(view: String) -> void:
	_view = view
	var turn: float = _now[1] if _now else 0.0
	_goal = VIEWS[view].duplicate()
	_goal[1] = turn + wrapf(_goal[1] - turn, -180.0, 180.0)


func _process(delta: float) -> void:
	if _now.is_empty() or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return
	var ease_in := 1.0 - exp(-6.0 * delta)
	for i in 4:
		_now[i] = lerp(_now[i], _goal[i], ease_in)
	var body := place.global_transform.affine_inverse() * car.get_global_transform_interpolated()
	var target: Vector3 = body * (_now[0] as Vector3)
	var way := Vector3.BACK.rotated(Vector3.LEFT, deg_to_rad(_now[2])).rotated(Vector3.UP, deg_to_rad(_now[1]))
	var eye := target + way * float(_now[3])
	if not _view in INSIDE:
		eye = _inside_room(eye)
	_fov = lerpf(_fov, CABIN_FOV if _view in INSIDE else FOV, ease_in)
	# сдвигается только кадр, сама камера остаётся на месте и не заезжает в стену
	var tall := 2.0 * NEAR * tan(deg_to_rad(_fov) * 0.5)
	var screen := get_viewport().get_visible_rect().size
	_camera.set_frustum(tall, Vector2(-ASIDE * tall * screen.aspect(), 0.0), NEAR, 2000.0)
	if mechanic:  # камера может подъехать вплотную к Михалычу
		mechanic.visible = mechanic.global_position.distance_to(place.to_global(eye) + Vector3.DOWN) > 1.3
	if eye.distance_to(target) > 0.05:
		_camera.look_at_from_position(place.to_global(eye), place.to_global(target))


## Не даёт камере уйти в стену. Через открытые ворота выехать можно.
func _inside_room(eye: Vector3) -> Vector3:
	var at := eye + place.position
	var open := smoothstep(0.0, 0.7, minf(at.x - GATE.x, GATE.y - at.x))
	at = Vector3(clampf(at.x, ROOM.position.x, ROOM.end.x), clampf(at.y, ROOM.position.y, ROOM.end.y),
			clampf(at.z, ROOM.position.z, lerpf(ROOM.end.z, OUTSIDE, open)))
	return at - place.position


# --- вид меню ---

func _build() -> void:
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.gui_input.connect(_on_stage)
	add_child(_stage)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.055, 0.07, 0.86)
	back.set_corner_radius_all(8)
	back.set_content_margin_all(18.0)
	_panel.add_theme_stylebox_override("panel", back)
	_panel.position = Vector2(48, 48)
	_panel.custom_minimum_size.x = WIDTH
	add_child(_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	_panel.add_child(rows)
	var head := HBoxContainer.new()
	rows.add_child(head)
	_header(head, _title, 36, ORANGE)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header(head, _count, 22, GREY)
	_list.add_theme_constant_override("separation", 4)
	rows.add_child(_list)
	_header(rows, _note, 19, GREY)
	for title: String in ["Скорость", "Разгон", "Тормоза", "Управление"]:
		var line := HBoxContainer.new()
		rows.add_child(line)
		var name_label := _label(line, 21, Color.WHITE)
		name_label.text = title
		name_label.custom_minimum_size.x = 150.0
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(0, 12)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.draw.connect(_draw_bar.bind(bar))
		line.add_child(bar)
		_bars[title] = bar
	_header(self, _speech, 30, Color.WHITE)
	_speech.add_theme_constant_override("outline_size", 8)
	_speech.add_theme_color_override("font_outline_color", Color.BLACK)
	_speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speech.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_speech.offset_left = WIDTH + 80.0
	_speech.offset_right = -40.0
	_speech.offset_top = -110.0
	_speech.offset_bottom = -50.0
	_black.color = Color.BLACK
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)
	_tick.stream = preload("res://assets/audio/phone/tick.wav")
	_tick.volume_db = -12.0
	add_child(_tick)


func _label(parent: Node, size: int, color: Color) -> Label:
	var label := Label.new()
	_header(parent, label, size, color)
	return label


func _header(parent: Node, label: Label, size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
