class_name Phone
extends CanvasLayer
## Телефон героя: T достать и убрать. Выезжает справа снизу, игра при этом идёт дальше.
## Колесо или стрелки выбирают, левая кнопка или Enter открывает, правая или Backspace возвращает назад.

const MARGIN := Vector2(34, 26)
const BEZEL := 12.0
const SLIDE := 0.35
const KEYS: Array[Key] = [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER, KEY_BACKSPACE, KEY_ESCAPE, KEY_C]
const HELP := {
	"": "Колесо или стрелки: выбрать\nЛевая кнопка или Enter: открыть\nT или Esc: убрать телефон",
	"fence": "Колесо или стрелки: листать\nЛевая кнопка или Enter: лайк\nПравая кнопка или Backspace: назад",
	"contacts": "Правая кнопка или Backspace: назад",
	"photos": "Колесо или стрелки: выбрать\nПравая кнопка или Backspace: назад",
}
const CAMERA_HELP := "Левая кнопка: снять     C: снять себя     Колесо: приблизить     Правая кнопка: назад"

@export var network: SocialNetwork
@export var tone: AudioStream
@export var shutter: AudioStream
@export var tick: AudioStream

var is_open := false

var _player: Player
var _body := Control.new()
var _screen := PhoneScreen.new()
var _camera := PhoneCamera.new()
var _help := PhoneScreen.label("", 17, Color.WHITE)
var _toast := PanelContainer.new()
var _toast_title := PhoneScreen.label("", 17, Color(0.1, 0.1, 0.13))
var _toast_text := PhoneScreen.label("", 15, Color(0.35, 0.35, 0.4), 290.0)
var _slide: Tween
var _toast_slide: Tween
var _clock_left := 0.0
var _sound := AudioStreamPlayer.new()


func _ready() -> void:
	_player = get_tree().get_first_node_in_group(&"player")
	_camera.setup(_player, network.photographer)
	_camera.shot.connect(network.keep_photo)
	add_child(_camera)
	_build_body()
	_build_toast()
	_help.add_theme_constant_override("outline_size", 7)
	_help.add_theme_color_override("font_outline_color", Color.BLACK)
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_help)
	_help.visible = false
	add_child(_sound)
	network.posted.connect(_on_posted)


func _build_body() -> void:
	_body.size = PhoneScreen.SIZE + Vector2.ONE * BEZEL * 2.0
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.visible = false
	add_child(_body)
	_screen.position = Vector2.ONE * BEZEL
	_body.add_child(_screen)
	_screen.setup(network)
	# рамка лежит поверх экрана и закрывает его углы
	var frame := Panel.new()
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = Color(0.05, 0.05, 0.06)
	style.set_border_width_all(int(BEZEL) + 1)
	style.set_corner_radius_all(40)
	style.corner_detail = 14
	frame.add_theme_stylebox_override("panel", style)
	frame.size = _body.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(frame)
	var edge := Panel.new()
	var thin := style.duplicate() as StyleBoxFlat
	thin.border_color = Color(0.42, 0.44, 0.5)
	thin.set_border_width_all(2)
	edge.add_theme_stylebox_override("panel", thin)
	edge.size = _body.size
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(edge)


func _build_toast() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.97, 0.97, 0.98, 0.96)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(12)
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.shadow_size = 8
	_toast.add_theme_stylebox_override("panel", style)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_toast.add_child(row)
	row.add_child(PhoneIcon.make("fence", 46.0))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	row.add_child(rows)
	rows.add_child(_toast_title)
	rows.add_child(_toast_text)
	_toast_text.max_lines_visible = 2
	_toast_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_toast)


func _process(delta: float) -> void:
	if not is_open:
		return
	if _camera.is_lost():
		_leave_camera()
	_clock_left -= delta
	if _clock_left <= 0.0:
		_clock_left = 1.0
		_screen.refresh()


func toggle() -> void:
	if _camera.active:
		_leave_camera()
	is_open = not is_open
	Player.arrows = 0.0 if is_open else 1.0
	_play(tick)
	if is_open:
		_hide_toast()
		_screen.open("")
	_help.visible = is_open
	_show_help()
	_move_body(is_open)


func _exit_tree() -> void:
	Player.arrows = 1.0


# --- управление ---

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.physical_keycode == KEY_T:
			if event.pressed and not event.echo:
				toggle()
			get_viewport().set_input_as_handled()
		elif is_open and event.physical_keycode in KEYS:
			if event.physical_keycode == KEY_C and not _camera.active:
				return
			if event.pressed:
				_press(event.physical_keycode, event.echo)
			get_viewport().set_input_as_handled()
	elif is_open and event is InputEventMouseButton:
		_click(event)


func _press(key: Key, echo: bool) -> void:
	match key:
		KEY_UP: _step(Vector2i.UP)
		KEY_DOWN: _step(Vector2i.DOWN)
		KEY_LEFT: _step(Vector2i.LEFT)
		KEY_RIGHT: _step(Vector2i.RIGHT)
		KEY_ENTER, KEY_KP_ENTER:
			if not echo:
				_accept()
		KEY_ESCAPE:
			if not echo:
				if _camera.active:
					_leave_camera()
				else:
					toggle()
		KEY_BACKSPACE:
			if not echo:
				_back()
		KEY_C:
			if not echo:
				_camera.selfie = not _camera.selfie


func _click(event: InputEventMouseButton) -> void:
	var free := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	var at := (event.position - _body.position - _screen.position)
	if free and not _camera.active and not Rect2(Vector2.ZERO, PhoneScreen.SIZE).has_point(at):
		return  # щелчок мимо телефона возвращает мышь игре
	get_viewport().set_input_as_handled()
	if not event.pressed:
		return
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP: _step(Vector2i.LEFT if _screen.app in ["", "photos"] else Vector2i.UP)
		MOUSE_BUTTON_WHEEL_DOWN: _step(Vector2i.RIGHT if _screen.app in ["", "photos"] else Vector2i.DOWN)
		MOUSE_BUTTON_RIGHT: _back()
		MOUSE_BUTTON_LEFT:
			if free and not _camera.active:
				if at.y > PhoneScreen.SIZE.y - 22.0:
					_back()
				elif _screen.pick(at):
					_accept()
			else:
				_accept()


func _step(way: Vector2i) -> void:
	if _camera.active:
		_camera.zoom(1.0 if way.x + way.y < 0 else -1.0)
	else:
		_screen.move(way)
		_play(tick, -14.0)


func _accept() -> void:
	if _camera.active:
		_camera.take()
		_play(shutter)
		return
	match _screen.app:
		"":
			var app: String = PhoneScreen.APPS[_screen.selected][0]
			if app == "camera":
				_enter_camera()
			else:
				_screen.open(app)
		"fence":
			_screen.feed.like()
		"photos":
			if _screen.photo < network.album.size():
				var photo := network.album[_screen.photo]
				_screen.open("fence")
				network.publish_mine(photo)
				_screen.feed.to_top()
	_show_help()


func _back() -> void:
	if _camera.active:
		_leave_camera()
	elif _screen.app == "":
		toggle()
	else:
		_screen.open("")
	_show_help()


func _enter_camera() -> void:
	if not _player.active:
		_say("За рулём не снимают", "Остановитесь и выйдите, тогда камера включится.")
		return
	_camera.start()
	_move_body(false)


func _leave_camera() -> void:
	_camera.stop()
	_move_body(true)
	_show_help()


func _show_help() -> void:
	_help.text = CAMERA_HELP if _camera.active else HELP.get(_screen.app, "")
	_help.reset_size()
	var area := get_viewport().get_visible_rect().size
	if _camera.active:
		_help.position = Vector2((area.x - _help.size.x) * 0.5, area.y - 92)
	else:
		_help.position = Vector2(area.x - MARGIN.x - _body.size.x - _help.size.x - 22, area.y - MARGIN.y - _help.size.y - 12)


# --- движение и звук ---

func _move_body(out: bool) -> void:
	var area := get_viewport().get_visible_rect().size
	var x := area.x - MARGIN.x - _body.size.x
	if not _body.visible:
		_body.position = Vector2(x, area.y + 20)
		_body.rotation = 0.12
	_body.visible = true
	if _slide:
		_slide.kill()
	_slide = create_tween().set_parallel().set_trans(Tween.TRANS_BACK if out else Tween.TRANS_CUBIC)
	_slide.set_ease(Tween.EASE_OUT if out else Tween.EASE_IN)
	_slide.tween_property(_body, "position", Vector2(x, area.y - MARGIN.y - _body.size.y if out else area.y + 20), SLIDE)
	_slide.tween_property(_body, "rotation", 0.0 if out else 0.12, SLIDE)
	if not out:
		_slide.chain().tween_callback(_body.hide)


func _on_posted(post: SocialPost) -> void:
	if not post.news:
		return
	_play(tone)
	if not is_open:
		_say("Сартаграм: " + post.author, post.text)


func _say(title: String, text: String) -> void:
	_toast_title.text = title
	_toast_text.text = text
	_toast.reset_size()
	var area := get_viewport().get_visible_rect().size
	var goal := Vector2(area.x - _toast.size.x - MARGIN.x, area.y - _toast.size.y - 40)
	if is_open:
		goal.x -= _body.size.x + 22
	_toast.visible = true
	_toast.position = Vector2(goal.x, area.y + 10)
	if _toast_slide:
		_toast_slide.kill()
	_toast_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_toast_slide.tween_property(_toast, "position", goal, 0.35)
	_toast_slide.tween_interval(5.0)
	_toast_slide.tween_property(_toast, "position", Vector2(goal.x, area.y + 10), 0.3)
	_toast_slide.tween_callback(_toast.hide)


func _hide_toast() -> void:
	if _toast_slide:
		_toast_slide.kill()
	_toast.hide()


func _play(sound: AudioStream, volume := -6.0) -> void:
	_sound.stream = sound
	_sound.volume_db = volume
	_sound.play()
