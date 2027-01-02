class_name FightHud
extends CanvasLayer
## Полоски здоровья вверху экрана, слова над ударами, знак перед ударом жителя и звёздочки над упавшим.

const SIZE := Vector2(330.0, 20.0)
const GOOD := Color(0.45, 0.8, 0.35)
const BAD := Color(0.9, 0.35, 0.25)
const YELLOW := Color(1.0, 0.85, 0.2)
const STAR_TIME := 3.0

static var _star: ArrayMesh

var _row := HBoxContainer.new()
var _hero := ProgressBar.new()
var _rival := ProgressBar.new()
var _rival_side := VBoxContainer.new()
var _title := Label.new()
var _hint := Label.new()
var _hint_left := 0.0


func _ready() -> void:
	_row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_row.offset_top = 150.0  # ниже строк с подсказками
	_row.add_theme_constant_override("separation", 40)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	var mine := Label.new()
	mine.text = "Ты"
	_add_side(VBoxContainer.new(), mine, _hero)
	_add_side(_rival_side, _title, _rival)
	_hero.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	mine.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style(_hint, 30)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -210.0
	_hint.offset_bottom = -165.0
	_hint.hide()
	add_child(_hint)
	_row.hide()


func _process(delta: float) -> void:
	if _hint.visible:
		_hint_left -= delta
		_hint.visible = _hint_left > 0.0


func show_health(hero: float, rival: Npc, on: bool) -> void:
	_row.visible = on
	if not on:
		return
	_set_bar(_hero, hero)
	_rival_side.visible = rival != null
	if rival:
		_title.text = rival.dialogue.title if rival.dialogue else "Прохожий"
		_set_bar(_rival, rival.brawl.health / NpcBrawl.HEALTH)


func say(text: String) -> void:
	_hint.text = text
	_hint.show()
	_hint_left = 2.0


## Слово из комикса в точке удара.
func pop(place: Vector3, word: String) -> void:
	var label := _make_label(word, 120)
	get_parent().get_parent().get_parent().add_child(label)
	label.global_position = place + Vector3(randf_range(-0.2, 0.2), 0.25, 0.0)
	label.rotation.z = randf_range(-0.2, 0.2)
	label.scale = Vector3.ONE * 0.4
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "global_position:y", label.global_position.y + 0.35, 0.55)
	tween.tween_property(label, "modulate:a", 0.0, 0.15)
	tween.parallel().tween_property(label, "outline_modulate:a", 0.0, 0.15)
	tween.tween_callback(label.queue_free)


func warn(npc: Npc) -> void:
	var label := _make_label("!", 170)
	label.modulate = BAD
	npc.add_child(label)
	label.position.y = npc.height + 0.65
	var tween := label.create_tween()
	tween.tween_interval(NpcBrawl.WINDUP)
	tween.tween_callback(label.queue_free)


## Звёздочки кружат над головой, пока упавший лежит.
func stars(body: Node3D, skeleton: Skeleton3D) -> void:
	if not _star:
		_star = _make_star()
	var ring := Node3D.new()
	ring.top_level = true
	ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	body.add_child(ring)
	for i in 4:
		var star := MeshInstance3D.new()
		star.mesh = _star
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		star.position = Vector3(0.24, 0.0, 0.0).rotated(Vector3.UP, TAU * i / 4.0)
		ring.add_child(star)
	var bone := skeleton.find_bone("DEF-head")
	var tween := ring.create_tween()
	tween.tween_method(func(t: float) -> void:
		var head := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
		ring.global_position = head + Vector3.UP * 0.32
		ring.rotation.y = t * 5.0, 0.0, STAR_TIME, STAR_TIME)
	tween.tween_callback(ring.queue_free)


func _add_side(side: VBoxContainer, label: Label, bar: ProgressBar) -> void:
	_style(label, 24)
	bar.custom_minimum_size = SIZE
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.07, 0.08, 0.1, 0.75)
	back.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", back)
	var fill := StyleBoxFlat.new()
	fill.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("fill", fill)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(label)
	side.add_child(bar)
	_row.add_child(side)


func _set_bar(bar: ProgressBar, part: float) -> void:
	bar.value = clampf(part, 0.0, 1.0)
	(bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = BAD.lerp(GOOD, smoothstep(0.2, 0.6, part))


func _style(label: Label, font_size: int) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _make_label(text: String, font_size: int) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = font_size
	label.outline_size = 30
	label.pixel_size = 0.0019
	label.modulate = YELLOW
	label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return label


static func _make_star() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		for k: int in [-1, i, i + 1]:
			var r := 0.0 if k < 0 else (0.065 if k % 2 == 0 else 0.027)
			tool.add_vertex(Vector3(sin(TAU * k / 10.0), cos(TAU * k / 10.0), 0.0) * r)
	var material := StandardMaterial3D.new()
	material.albedo_color = YELLOW
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	tool.set_material(material)
	return tool.commit()
