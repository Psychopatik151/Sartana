class_name PlanarReflection
extends SubViewport
## Зеркало для мокрой дороги: вторая камера под землёй снимает дома, небо и огни в четверть разрешения.
## Включается только в дождь. В зеркало не попадают дороги, тени и мелочи вдали.

const NOT_IN_MIRROR := 1 << 9  # слой того, чего в зеркале быть не должно
const IN_MIRROR := 1 << 11  # что в зеркале видно
const SCALE := 0.4  # доля ширины экрана
const REACH := 170.0

var world_environment: WorldEnvironment
var terrain: Node
var active := false:
	set(value):
		active = value
		render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED

var _camera := Camera3D.new()
var _level := 0.0
var _wait := 0.0


func _ready() -> void:
	process_priority = 100
	own_world_3d = false
	use_hdr_2d = true
	positional_shadow_atlas_size = 0
	mesh_lod_threshold = 12.0
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera.cull_mask = IN_MIRROR
	_camera.far = REACH
	add_child(_camera)
	_camera.make_current()


func _process(delta: float) -> void:
	var main := get_tree().root.get_camera_3d()
	if not active or not main:
		return
	var wanted := Vector2i(Vector2(get_tree().root.size) * SCALE)
	if size != wanted:
		size = wanted
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.5
		_copy_sky()
	# высота воды там, куда смотрит игрок: дорога идёт под уклон
	var ahead := main.global_position - main.global_basis.z * 9.0
	var ground: float = terrain.data.get_height(ahead)
	if is_finite(ground):
		_level = lerpf(_level, ground + 0.06, 1.0 - exp(-4.0 * delta)) if absf(_level - ground) < 3.0 else ground + 0.06
	var b := main.global_basis
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	var at := main.global_position
	_camera.global_transform = Transform3D(Basis(-flip.call(b.x), flip.call(b.y), flip.call(b.z)), Vector3(at.x, 2.0 * _level - at.y, at.z))
	_camera.fov = main.fov
	_camera.near = 0.3


## Небо и свет как у игрока, но без цветокоррекции: она ляжет на готовый кадр.
func _copy_sky() -> void:
	var env := world_environment.environment.duplicate() as Environment
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.glow_enabled = false
	env.ssao_enabled = false
	env.adjustment_enabled = false
	_camera.environment = env
