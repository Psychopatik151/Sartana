class_name NpcTalkPanel
extends CanvasLayer
## Окно разговора внизу экрана и подсказка, с кем можно поговорить.

const WIDTH := 1000.0
const MARGIN := 22.0
const MOST := 9  # вопросов, по цифре на каждый

var _box := PanelContainer.new()
var _name := Label.new()
var _phrase := Label.new()
var _translation := Label.new()
var _options := GridContainer.new()  # о чём можно спросить, с номерами
var _hint := Label.new()
var _prompt := Label.new()


func _init() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.82)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(MARGIN)
	_box.add_theme_stylebox_override("panel", style)
	_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.offset_bottom = -60.0
	_box.custom_minimum_size = Vector2(WIDTH, 0.0)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	_box.add_child(rows)
	_add_label(rows, _name, 24, Color(1.0, 0.8, 0.4))
	_add_label(rows, _phrase, 34, Color.WHITE)
	_add_label(rows, _translation, 26, Color(0.72, 0.8, 0.88))
	_options.columns = 2
	_options.add_theme_constant_override("h_separation", 20)
	rows.add_child(_options)
	for i in MOST:
		_add_label(_options, Label.new(), 24, Color(0.9, 0.93, 0.97))
	_add_label(rows, _hint, 20, Color(0.62, 0.64, 0.68))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for label: Label in _options.get_children():
		label.custom_minimum_size.x = WIDTH * 0.5 - MARGIN - 10.0
	for label: Label in [_name, _phrase, _translation, _hint]:
		label.custom_minimum_size.x = WIDTH - 2.0 * MARGIN  # иначе первая реплика переносится по буквам
	_add_label(self, _prompt, 28, Color.WHITE)
	_prompt.add_theme_constant_override("outline_size", 8)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt.offset_top = -150.0
	_prompt.offset_bottom = -100.0
	clear()


func clear() -> void:
	_box.hide()
	_prompt.hide()


func show_prompt(title: String) -> void:
	_box.hide()
	_prompt.text = "F  поговорить: " + title
	_prompt.show()


func show_line(title: String, line: String, options := PackedStringArray(), hint := "") -> void:
	var parts := NpcDialogue.phrase(line)
	_prompt.hide()
	_name.text = title
	_phrase.text = parts[0]
	_translation.text = parts[1]
	_translation.visible = not parts[1].is_empty()
	for i in MOST:
		var label: Label = _options.get_child(i)
		label.visible = i < options.size()
		if label.visible:
			label.text = "%d   %s" % [i + 1, options[i]]
	_options.visible = not options.is_empty()
	_hint.text = hint
	_box.show()
	_box.reset_size()


func _add_label(parent: Node, label: Label, font_size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
