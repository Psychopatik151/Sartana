class_name SocialPhotographer
extends Node
## Делает снимки сцены второй маленькой камерой: один кадр за раз, только когда просят.
## Картинка забирается с видеокарты в фоне, чтобы игра не ждала и не дёргалась.

const SIZE := Vector2i(640, 480)
const CROWD_LAYERS := 0xFFFFF & ~(1 << 1)  # без второго слоя: на нём реплики над головами
const EYE := 1.55
const TRIES := 10

var _view := SubViewport.new()
var _camera := Camera3D.new()
var _queue: Array[Callable] = []
var _busy := false


func _ready() -> void:
	_view.size = SIZE
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_view.mesh_lod_threshold = 3.0
	_view.positional_shadow_atlas_size = 1024
	_view.gui_disable_input = true
	add_child(_view)
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.near = 0.08
	_camera.far = 1200.0
	_view.add_child(_camera)


func is_busy() -> bool:
	return _busy


## Снимает с места at и отдаёт текстуру в done. При отказе видеокарты отдаёт null.
func shoot(at: Transform3D, fov: float, done: Callable, layers := CROWD_LAYERS) -> void:
	if _busy:
		_queue.append(shoot.bind(at, fov, done, layers))
		return
	if DisplayServer.get_name() == "headless":  # проверка без экрана: рисовать нечем
		done.call_deferred(null)
		return
	_busy = true
	_camera.global_transform = at
	_camera.fov = fov
	_camera.cull_mask = layers
	_camera.make_current()
	var hidden := _show_driver()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if hidden:
		hidden.visible = false
	var device := RenderingServer.get_rendering_device()
	if not device:  # режим совместимости
		_finish(_view.get_texture().get_image(), done)
		return
	var texture := RenderingServer.texture_get_rd_texture(_view.get_texture().get_rid())
	var error := device.texture_get_data_async(texture, 0, func(data: PackedByteArray) -> void:
		_from_bytes.call_deferred(data, done))
	if error != OK:
		_finish(_view.get_texture().get_image(), done)


func _from_bytes(data: PackedByteArray, done: Callable) -> void:
	var complete := data.size() == SIZE.x * SIZE.y * 4
	_finish(Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8, data) if complete else null, done)


func _finish(image: Image, done: Callable) -> void:
	var texture: Texture2D
	if image and not image.is_empty():
		image.convert(Image.FORMAT_RGB8)
		texture = pack(image)
	_busy = false
	if done.is_valid():
		done.call(texture)
	if not _queue.is_empty():
		_queue.pop_front().call()


## Текстура со сжатой копией снимка для сохранения игры. Копию готовит фоновый поток.
static func pack(image: Image, code := "") -> Texture2D:
	var copy: Image = image.duplicate() if code.is_empty() else null
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	texture.set_meta(&"code", code)
	if copy:
		WorkerThreadPool.add_task(func() -> void:
			var text := Marshalls.raw_to_base64(copy.save_jpg_to_buffer(0.75))
			texture.set_meta.call_deferred(&"code", text))
	return texture


static func code_of(texture: Texture2D) -> String:
	return texture.get_meta(&"code", "") if texture else ""


static func from_code(code: String) -> Texture2D:
	if code.is_empty():
		return null
	var image := Image.new()
	return pack(image, code) if image.load_jpg_from_buffer(Marshalls.base64_to_raw(code)) == OK else null


## В виде из салона водителя не видно, а на чужом снимке машина без водителя выглядит странно.
func _show_driver() -> Node3D:
	for car in get_tree().root.find_children("*", "VehicleBody3D", true, false):
		if car is Car and car.occupied:
			var driver: Node3D = car.get_node("Driver")
			if not driver.visible:
				driver.visible = true
				return driver
	return null


## Откуда очевидец мог бы снять происшествие: сначала глазами живого свидетеля, потом с обочины.
## Возвращает пустой словарь, если всё закрыто заборами.
func find_view(focus: Vector3, size: float, witness: Node3D, skip: Array[RID]) -> Dictionary:
	var places: Array[Vector3] = []
	if witness:
		var eye := witness.global_position + Vector3.UP * EYE
		places.append(eye + (focus - eye).normalized() * 0.5)
	var turn := randf() * TAU
	for i in TRIES:
		var away := Vector3.BACK.rotated(Vector3.UP, turn + TAU * i / TRIES)
		places.append(focus + away * (size + randf_range(3.0, 5.5)) + Vector3.UP * randf_range(0.7, 1.3))
	var space := _camera.get_world_3d().direct_space_state
	for place in places:
		var ray := PhysicsRayQueryParameters3D.create(focus + Vector3.UP * 0.5, place, 1, skip)
		if not space.intersect_ray(ray).is_empty():
			continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(place, place + Vector3.DOWN * 0.5, 1)).is_empty():
			continue  # слишком низко, это склон или крыша машины
		return {"at": look(place, focus), "fov": fit(place.distance_to(focus), size)}
	return {}


## Чуть кривой кадр, как у человека, который торопился.
func look(from: Vector3, to: Vector3) -> Transform3D:
	var at := Transform3D(Basis.IDENTITY, from).looking_at(to)
	return at.rotated_local(Vector3.BACK, deg_to_rad(randf_range(-5.0, 5.0)))


func fit(distance: float, size: float) -> float:
	return clampf(rad_to_deg(2.0 * atan(size / maxf(distance, 0.5))), 18.0, 75.0)
