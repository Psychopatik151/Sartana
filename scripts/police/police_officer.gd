class_name PoliceOfficer
extends CharacterBody3D
## Полицейский: подходит к точке, обходит препятствия, стоит, говорит, возвращается к машине.
## Сам ничего не решает, им управляет Police. Форма это модель в сцене, надписи это узлы Label3D.

@export var title := "Патрульный"  # как подписан в разговоре
@export var walk_speed := 1.7
@export var run_speed := 5.4  # быстрее бега героя (4.0), медленнее его спринта (7.5)
@export var walk_stride := 1.6  # метров за цикл шага, как у прохожих
@export var run_stride := 3.9

const CATCH_SPEED := 9.0  # м/с, быстрее героя уже не остановить: он на колёсах
const FEELER := 1.4  # м, на столько вперёд проверяет дорогу
const LOOK_STEP := 0.15  # с между проверками
const TURNS: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.1, -2.1]

var terrain: Terrain3D

var _goal := Vector3.INF
var _near := 0.3
var _running := false
var _watched := Vector3.INF
var _way := Vector3.ZERO
var _look_left := 0.0
var _side := 1.0  # с какой стороны обходит препятствие
var _clip := &""
var _head: NpcHead

@onready var _model: Node3D = $Model
@onready var _animation: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	_animation.root_node = _animation.get_path_to(_model)
	var skeleton: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	_head = NpcHead.new()
	skeleton.add_child(_head)
	for node in $Labels.get_children():  # надписи держатся за спину и кепку
		var place := BoneAttachment3D.new()
		place.bone_name = node.get_meta(&"bone")
		skeleton.add_child(place)
		var at: Transform3D = (node as Node3D).transform
		node.reparent(place, false)
		(node as Node3D).transform = skeleton.get_bone_global_rest(skeleton.find_bone(place.bone_name)).affine_inverse() * at
	stand()


## Идёт к точке и останавливается в near метрах от неё. Точку можно менять каждый кадр.
func go(goal: Vector3, near := 0.3, running := false) -> void:
	_goal = goal
	_near = near
	_running = running


func stand(talking := false) -> void:
	_goal = Vector3.INF
	velocity = Vector3.ZERO
	_play(&"Talk" if talking else &"Stand")


## Смотрит на точку и поворачивается к ней, когда стоит.
func watch(at: Vector3) -> void:
	_watched = at
	_head.target = at


func is_there() -> bool:
	return _goal == Vector3.INF or _flat(_goal - global_position).length() <= _near


func _physics_process(delta: float) -> void:
	var to := Vector3.ZERO if _goal == Vector3.INF else _flat(_goal - global_position)
	if to.length() <= _near:
		velocity = Vector3.ZERO
		if _clip == &"Walk" or _clip == &"police/Run":
			_play(&"Stand")
		if _watched != Vector3.INF:
			_turn(_flat(_watched - global_position), delta)
	else:
		_look_left -= delta
		if _look_left <= 0.0:
			_look_left = LOOK_STEP
			_way = _free_way(to.normalized(), minf(FEELER, to.length()))
		var speed := run_speed if _running else walk_speed
		velocity = _way * speed
		_play(&"police/Run" if _running else &"Walk")
		_animation.speed_scale = speed / (run_stride if _running else walk_stride) * _animation.get_animation(_clip).length
		_turn(_way, delta)
		move_and_slide()
	_keep_on_ground(delta)


## Ближайшее к цели свободное направление. Начатый обход продолжает с той же стороны.
func _free_way(ahead: Vector3, length: float) -> Vector3:
	for turn in TURNS:
		var way := ahead.rotated(Vector3.UP, turn * _side)
		if not test_move(global_transform, way * length):
			if turn != 0.0:
				_side *= signf(turn)
			return way
	return ahead


## Капсула не достаёт до земли, поэтому бордюры не мешают, а высоту даёт луч.
func _keep_on_ground(delta: float) -> void:
	var ray := PhysicsRayQueryParameters3D.create(
			global_position + Vector3.UP * 0.7, global_position + Vector3.DOWN * 1.5, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var ground := terrain.data.get_height(global_position) if terrain else NAN
	if not hit.is_empty() and not hit.collider is RigidBody3D:
		ground = hit.position.y
	if not is_nan(ground):
		global_position.y = move_toward(global_position.y, ground, maxf(3.0, velocity.length()) * delta)


func _turn(to: Vector3, delta: float) -> void:
	if to.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 1.0 - exp(-6.0 * delta))


func _flat(at: Vector3) -> Vector3:
	return Vector3(at.x, 0.0, at.z)


func _play(clip: StringName) -> void:
	if clip == _clip:
		return
	_clip = clip
	_animation.speed_scale = 1.0
	_animation.play(clip, 0.25)
