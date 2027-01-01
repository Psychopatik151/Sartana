class_name SchoolGate
extends Node3D
## Ворота, которые днём открыты, а ночью закрыты. Створки открываются внутрь двора, в сторону +Z.
## Никого не толкают: если на пути створки кто-то стоит, она ждёт. Машину, которая осталась во дворе
## на ночь, выпускают, когда она подъезжает изнутри: для неё створки открываются на улицу, чтобы она им не мешала.

@export var time: DayCycle
@export_range(0.0, 24.0) var opens_at := 6.0
@export_range(0.0, 24.0) var closes_at := 21.0
@export var open_angle := 86.0  # градусы
@export var swing_time := 5.0  # с, за сколько створка проходит весь путь
@export var left: AnimatableBody3D
@export var right: AnimatableBody3D

const EXIT_NEAR := 8.0  # м до ворот, с которых выпускают машину
const EXIT_HALF := 4.0  # м в стороны от середины проёма
const EXIT_PAST := 5.0  # м снаружи, после которых за машиной закрывают
const MARGIN := 0.12  # м, ближе этого створка к людям и машинам не подходит

var _angles := PackedFloat32Array([0.0, 0.0])  # на сколько градусов открыты левая и правая, меньше нуля на улицу
var _letting_out := false
var _query := PhysicsShapeQueryParameters3D.new()
var _shape_places: Array[Transform3D] = []

@onready var _leaves: Array[AnimatableBody3D] = [left, right]
@onready var _cars: Array[Node] = owner.find_children("*", "VehicleBody3D", true, false) if owner else []


func _ready() -> void:
	var box := BoxShape3D.new()
	for leaf in _leaves:
		var shape: CollisionShape3D = leaf.find_children("*", "CollisionShape3D", false)[0]
		_shape_places.append(shape.transform)
		box.size = (shape.shape as BoxShape3D).size * Vector3(1.0, 1.0, 0.5) + Vector3(0.0, 0.0, MARGIN)
	_query.shape = box
	_query.exclude = [left.get_rid(), right.get_rid()]
	var angle := _wanted_angle()
	for i in 2:
		_angles[i] = angle
		_leaves[i].transform = _place(i, angle)
		_leaves[i].reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	var wanted := _wanted_angle()
	for i in 2:
		if is_equal_approx(_angles[i], wanted):
			continue
		var next := move_toward(_angles[i], wanted, open_angle / swing_time * delta)
		if _is_blocked(i, next):
			continue
		_angles[i] = next
		_leaves[i].transform = _place(i, next)


func _wanted_angle() -> float:
	if time.is_between(opens_at, closes_at):
		_letting_out = false
		return open_angle
	_letting_out = _cars.any(_wants_out)
	return -open_angle if _letting_out else 0.0


## Машина с водителем подъехала изнутри или уже проезжает ворота.
func _wants_out(car: Node) -> bool:
	if not is_instance_valid(car) or not car.get("occupied"):
		return false
	var at := to_local((car as Node3D).global_position)
	return absf(at.x) < EXIT_HALF and at.z < EXIT_NEAR and at.z > (-EXIT_PAST if _letting_out else 0.0)


func _place(i: int, angle: float) -> Transform3D:
	var turn := -deg_to_rad(angle) if i == 0 else PI + deg_to_rad(angle)
	return Transform3D(Basis(Vector3.UP, turn), _leaves[i].position)


## Занято ли место перед створкой с той стороны, куда она движется.
func _is_blocked(i: int, angle: float) -> bool:
	var ahead := signf(angle - _angles[i]) * (1.0 if i == 0 else -1.0)
	var box := _query.shape as BoxShape3D
	_query.transform = global_transform * _place(i, angle) * _shape_places[i] \
			* Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, ahead * box.size.z * 0.5))
	for hit in get_world_3d().direct_space_state.intersect_shape(_query, 16):
		var body: Object = hit.collider
		if body is CharacterBody3D or body is RigidBody3D or body is VehicleBody3D or body is Npc:
			return true
	return false
