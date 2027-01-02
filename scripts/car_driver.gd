class_name CarDriver
extends Node3D
## Водитель в машине: сидячая поза, руки держатся за обод руля, ступни стоят у педалей.

@export var steering_wheel: Node3D
@export var hip := Vector3(0.0, 0.47, 0.03)  # таз относительно этого узла без масштаба
@export var pedal := Vector3(0.1, 0.32, 0.6)  # щиколотка правой и левой ноги
@export var rim_radius := 0.215
@export var palm := 0.075  # от запястья до середины ладони

const BELLY_ROOM := 0.85  # большее пузо упёрлось бы в руль
const ANIMATIONS := "res://assets/models/mannequin/mannequin.glb"  # отсюда поза водителя
const MAX_HAND_TURN := 0.9  # дальше руль проскальзывает в ладонях

var turn := 0.0  # поворот руля, рад

var _pose: Array[Transform3D] = []
var _skeleton: Skeleton3D
var _wheel_rest := Transform3D.IDENTITY


## Сажает за руль копию модели героя или жителя. Скелет у них один, но у жителей нет своих анимаций.
func seat(model_scene: PackedScene) -> void:
	var model := model_scene.instantiate()
	if model is HeroBody:
		model.belly_room = BELLY_ROOM
	add_child(model)
	_skeleton = find_children("*", "Skeleton3D", true, false)[0]
	var players := find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		var borrowed: Node = load(ANIMATIONS).instantiate()
		var source: AnimationPlayer = borrowed.find_children("*", "AnimationPlayer", true, false)[0]
		var copy := AnimationPlayer.new()
		model.add_child(copy)
		copy.add_animation_library(&"", source.get_animation_library(&""))
		players.append(copy)
		borrowed.free()
	var animation: AnimationPlayer = players[0]
	animation.play("Driving")
	animation.advance(0.0)
	animation.pause()
	_wheel_rest = steering_wheel.transform
	var root := _skeleton.find_bone("DEF-hips")
	var shift := _to_bones(hip) - _skeleton.get_bone_global_pose(root).origin
	var pose := _skeleton.get_bone_global_pose(root)
	pose.origin += shift
	_skeleton.set_bone_global_pose(root, pose)
	for side: String in ["L", "R"]:
		var target := Vector3(pedal.x if side == "L" else -pedal.x, pedal.y, pedal.z)
		_reach("DEF-thigh." + side, "DEF-shin." + side, "DEF-foot." + side, _to_bones(target), Basis.IDENTITY)
	for i in _skeleton.get_bone_count():
		_pose.append(_skeleton.get_bone_pose(i))


func _process(_delta: float) -> void:
	if not visible or _pose.is_empty():
		return
	var angle := clampf(turn, -MAX_HAND_TURN, MAX_HAND_TURN)
	var axis := _wheel_rest.basis.y.normalized()
	for side: String in ["L", "R"]:
		for bone: String in ["DEF-upper_arm.", "DEF-forearm.", "DEF-hand."]:
			var i := _skeleton.find_bone(bone + side)
			_skeleton.set_bone_pose(i, _pose[i])
		var spin := Basis(axis, angle)
		var rim := spin * (_wheel_rest.basis.x.normalized() * rim_radius * (1.0 if side == "L" else -1.0))
		var wrist := _wheel_rest.origin + rim - spin * Vector3(0, 0, palm)
		_reach("DEF-upper_arm." + side, "DEF-forearm." + side, "DEF-hand." + side,
				_to_bones(wrist - position), spin)


## Из координат узла без масштаба в координаты скелета.
func _to_bones(point: Vector3) -> Vector3:
	var local := transform.affine_inverse() * (position + point)
	return (global_transform.affine_inverse() * _skeleton.global_transform).affine_inverse() * local


## Сгибает руку или ногу так, чтобы кисть или ступня встала в точку target. Колено и локоть
## остаются в той же плоскости, что в исходной позе.
func _reach(upper: String, lower: String, end: String, target: Vector3, spin: Basis) -> void:
	var a := _skeleton.find_bone(upper)
	var b := _skeleton.find_bone(lower)
	var c := _skeleton.find_bone(end)
	var pose_a := _skeleton.get_bone_global_pose(a)
	var pose_b := _skeleton.get_bone_global_pose(b)
	var pose_c := _skeleton.get_bone_global_pose(c)
	var long_a := pose_a.origin.distance_to(pose_b.origin)
	var long_b := pose_b.origin.distance_to(pose_c.origin)
	var line := target - pose_a.origin
	var reach := clampf(line.length(), 0.05, (long_a + long_b) * 0.995)
	var ahead := line.normalized()
	var bend := pose_b.origin - pose_a.origin
	bend = (bend - ahead * bend.dot(ahead)).normalized()
	var along := (long_a * long_a - long_b * long_b + reach * reach) / (2.0 * reach)
	var joint := pose_a.origin + ahead * along + bend * sqrt(maxf(long_a * long_a - along * along, 0.0))
	var tip := pose_a.origin + ahead * reach
	var turn_a := Basis(Quaternion((pose_b.origin - pose_a.origin).normalized(), (joint - pose_a.origin).normalized()))
	var turn_b := Basis(Quaternion((pose_c.origin - pose_b.origin).normalized(), (tip - joint).normalized()))
	_skeleton.set_bone_global_pose(a, Transform3D(turn_a * pose_a.basis, pose_a.origin))
	_skeleton.set_bone_global_pose(b, Transform3D(turn_b * pose_b.basis, joint))
	var to_bones := (global_transform.affine_inverse() * _skeleton.global_transform).basis.orthonormalized()
	_skeleton.set_bone_global_pose(c, Transform3D(to_bones.inverse() * spin * to_bones * pose_c.basis, tip))
