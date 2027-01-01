class_name BikeRider
extends CarDriver
## Седок: руки на руле, ноги крутят педали, на остановке левая нога стоит на земле.

const ANKLE := Vector3(0.0, 0.085, -0.09)  # щиколотка относительно середины педали
const GRIP := Vector3(0.0, 0.035, -0.075)  # запястье относительно ручки руля
const FOOT_DOWN := Vector3(0.27, 0.10, -0.06)

var bike: Bike
var lean_forward := 0.62  # рад, наклон туловища к рулю


func seat(model_scene: PackedScene) -> void:
	add_child(model_scene.instantiate())
	_skeleton = find_children("*", "Skeleton3D", true, false)[0]
	var animation: AnimationPlayer = find_children("*", "AnimationPlayer", true, false)[0]
	animation.play("Driving")
	animation.advance(0.0)
	animation.pause()
	for i in _skeleton.get_bone_count():
		_pose.append(_skeleton.get_bone_pose(i))


func _process(_delta: float) -> void:
	if _pose.is_empty() or not bike:
		return
	for i in _pose.size():
		_skeleton.set_bone_pose(i, _pose[i])
	# туловище целиком наклоняется в тазу, голова остаётся прямо
	_tilt("DEF-hips", lean_forward + 0.1 * bike.effort, _to_bones(hip))
	_tilt("DEF-neck", -lean_forward * 0.8 - 0.1 * bike.effort)
	for side: String in ["L", "R"]:
		var left := side == "L"
		var ankle := bike.pedal_place(left) + ANKLE
		if left:
			ankle = ankle.lerp(FOOT_DOWN, bike.foot_down)
		_reach("DEF-thigh." + side, "DEF-shin." + side, "DEF-foot." + side, _to_bones(ankle - position), Basis.IDENTITY)
		var wrist := bike.grip_place(left) + GRIP
		_reach("DEF-upper_arm." + side, "DEF-forearm." + side, "DEF-hand." + side,
				_to_bones(wrist - position), Basis(Vector3.UP, bike.steer))


## Поворачивает кость вокруг поперечной оси велосипеда, при желании ставит её в точку at.
func _tilt(title: String, angle: float, at := Vector3.INF) -> void:
	var bone := _skeleton.find_bone(title)
	var pose := _skeleton.get_bone_global_pose(bone)
	var to_bones := (global_transform.affine_inverse() * _skeleton.global_transform).basis.orthonormalized().inverse()
	pose.basis = Basis((to_bones * Vector3.RIGHT).normalized(), angle) * pose.basis
	if at != Vector3.INF:
		pose.origin = at
	_skeleton.set_bone_global_pose(bone, pose)
