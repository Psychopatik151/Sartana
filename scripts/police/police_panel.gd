class_name PolicePanel
extends NpcTalkPanel
## Разговор с полицией: то же окно, что у жителей, но с выбором ответа цифрами. Ещё сообщения и затемнение.

const SAY_TIME := 4.0
const FADE_TIME := 0.8

var _rows: Array[Label] = []
var _notice := Label.new()
var _dark := ColorRect.new()
var _say_left := 0.0
var _notice_left := 0.0


func _init() -> void:
	super()
	var parent := _hint.get_parent()
	for i in 4:
		var row := Label.new()
		_add_label(parent, row, 28, Color(0.86, 0.91, 1.0))
		row.custom_minimum_size.x = WIDTH - 2.0 * MARGIN
		_rows.append(row)
	_add_label(self, _notice, 30, Color.WHITE)
	_notice.add_theme_constant_override("outline_size", 8)
	_notice.add_theme_color_override("font_outline_color", Color.BLACK)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_notice.offset_top = 90.0
	_notice.modulate.a = 0.0
	_dark.color = Color.BLACK
	_dark.modulate.a = 0.0
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dark)
	move_child(_dark, 0)


## Вопрос с вариантами, номер варианта это цифра на клавиатуре.
func ask(title: String, line: String, choices: PackedStringArray) -> void:
	show_line(title, line, false)
	_hint.hide()
	_say_left = 0.0
	for i in _rows.size():
		_rows[i].visible = i < choices.size()
		if i < choices.size():
			_rows[i].text = "%d  %s" % [i + 1, choices[i]]
	_box.reset_size()


## Реплика без выбора, сама исчезает.
func say(title: String, line: String) -> void:
	ask(title, line, PackedStringArray())
	_say_left = SAY_TIME


func close() -> void:
	_box.hide()
	_say_left = 0.0


func notice(text: String) -> void:
	_notice.text = text
	_notice_left = SAY_TIME


func fade(to_dark: bool) -> void:
	var tween := create_tween()
	tween.tween_property(_dark, "modulate:a", 1.0 if to_dark else 0.0, FADE_TIME)
	await tween.finished


func _process(delta: float) -> void:
	if _say_left > 0.0:
		_say_left -= delta
		if _say_left <= 0.0:
			_box.hide()
	_notice_left = maxf(_notice_left - delta, 0.0)
	_notice.modulate.a = minf(_notice_left * 2.0, 1.0)
