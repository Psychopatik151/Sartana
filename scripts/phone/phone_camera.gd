class_name PhoneCamera
extends Control
## Камера телефона. Телефон лежит боком посреди экрана, а на месте его экрана дыра: сквозь неё видно
## саму игру от первого лица. Поэтому видоискатель ничего не стоит видеокарте.

signal shot(photo: Texture2D)

const HOLE := Vector2(912, 684)
const FRAME := 26.0
const SIDE := 120.0  # полоса с кнопкой справа
const FOV := Vector2(16.0, 58.0)  # угол снимка: приближение и обычный
const ARM := 0.85  # м от лица при съёмке себя
const HERO_LAYER := 1 << 10  # на этом слое только герой: от первого лица он себе не мешает

var player: Player
var photographer: SocialPhotographer
var selfie := false
var active := false

var _eye := Camera3D.new()
var _before: Camera3D
var _fov := FOV.y
var _flash := ColorRect.new()
var _thumb := TextureRect.new()
var _zoom := PhoneScreen.label("", 20, Color.WHITE)


func setup(hero: Player, from: SocialPhotographer) -> void:
	player = hero
	photographer = from
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	visible = false
	_eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_eye.near = 0.05
	_eye.far = 4000.0
	add_child(_eye)
	for mesh: VisualInstance3D in player.get_node("Visual/Model").find_children("*", "VisualInstance3D", true, false):
		mesh.layers = HERO_LAYER
	_zoom.add_theme_constant_override("outline_size", 6)
	_zoom.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(_zoom)
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.size = Vector2(112, 84)
	_thumb.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_thumb)
	_flash.mouse_filter = MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	_flash.size = HOLE
	add_child(_flash)


func start() -> void:
	active = true
	selfie = false
	_fov = FOV.y
	_before = get_viewport().get_camera_3d()
	_thumb.texture = null
	_follow()
	_eye.make_current()
	visible = true


func stop() -> void:
	if not active:
		return
	active = false
	visible = false
	if _eye.current and is_instance_valid(_before):
		_before.make_current()


## Игра показала другую камеру: герой сел в машину или улетел осматривать карту.
func is_lost() -> bool:
	return active and not _eye.current


func zoom(step: float) -> void:
	_fov = clampf(_fov * pow(0.9, step), FOV.x, FOV.y)


func take() -> void:
	if photographer.is_busy():
		return
	_flash.color.a = 0.9
	create_tween().tween_property(_flash, "color:a", 0.0, 0.35)
	photographer.shoot(_eye.global_transform, _fov, func(photo: Texture2D) -> void:
		if photo:
			_thumb.texture = photo
			shot.emit(photo), _eye.cull_mask)


func _process(_delta: float) -> void:
	if not active:
		return
	_follow()
	_flash.position = _hole().position
	_thumb.position = _hole().position + Vector2(18, HOLE.y - 102)
	_zoom.text = "%.1fx" % (tan(deg_to_rad(FOV.y * 0.5)) / tan(deg_to_rad(_fov * 0.5)))
	_zoom.position = _hole().position + Vector2(HOLE.x * 0.5 - 20, HOLE.y - 44)
	queue_redraw()


func _hole() -> Rect2:
	return Rect2((size - HOLE) * 0.5, HOLE)


func _follow() -> void:
	var look := player.view()
	if selfie:
		# рука вытянута туда, куда герой смотрит
		var flat := Basis.from_euler(Vector3(clampf(look.basis.get_euler().x, -0.5, 0.5), look.basis.get_euler().y, 0))
		var face := look.origin + Vector3.UP * 0.06
		var at := face - flat.z * ARM
		var ray := PhysicsRayQueryParameters3D.create(face, at, 1, [player.get_rid()])
		var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			at = face.lerp(hit.position, 0.85)
		_eye.global_transform = Transform3D(Basis.IDENTITY, at).looking_at(face)
	else:
		_eye.global_transform = look.translated(Vector3.UP * 0.08)
	_eye.cull_mask = SocialPhotographer.CROWD_LAYERS if selfie else SocialPhotographer.CROWD_LAYERS & ~HERO_LAYER
	# в дыре должно быть видно ровно то, что попадёт на снимок
	_eye.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(_fov * 0.5)) * size.y / HOLE.y))
	player.face_view()


func _draw() -> void:
	var hole := _hole()
	var dim := Color(0, 0, 0, 0.45)
	draw_rect(Rect2(0, 0, size.x, hole.position.y), dim)
	draw_rect(Rect2(0, hole.end.y, size.x, size.y - hole.end.y), dim)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, HOLE.y), dim)
	draw_rect(Rect2(hole.end.x, hole.position.y, size.x - hole.end.x, HOLE.y), dim)
	var body := StyleBoxFlat.new()
	body.draw_center = false
	body.border_color = Color(0.05, 0.05, 0.06)
	body.set_corner_radius_all(54)
	body.border_width_left = int(FRAME) + 34
	body.border_width_right = int(SIDE)
	body.border_width_top = int(FRAME)
	body.border_width_bottom = int(FRAME)
	draw_style_box(body, hole.grow_individual(FRAME + 34, FRAME, SIDE, FRAME))
	var button := Vector2(hole.end.x + SIDE * 0.5, hole.get_center().y)
	draw_circle(button, 34.0, Color.WHITE, false, 5.0, true)
	draw_circle(button, 26.0, Color.WHITE, true, -1.0, true)
	draw_circle(Vector2(hole.position.x - 32, hole.get_center().y), 7.0, Color(0.13, 0.15, 0.2), true, -1.0, true)
	var line := Color(1, 1, 1, 0.22)
	for i: float in [1.0 / 3.0, 2.0 / 3.0]:
		draw_line(hole.position + Vector2(HOLE.x * i, 0), hole.position + Vector2(HOLE.x * i, HOLE.y), line, 1.0)
		draw_line(hole.position + Vector2(0, HOLE.y * i), hole.position + Vector2(HOLE.x, HOLE.y * i), line, 1.0)
