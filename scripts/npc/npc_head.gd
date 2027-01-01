class_name NpcHead
extends SkeletonModifier3D
## Поворачивает голову и немного шею к точке target. Дальше, чем может человек, голова не крутится.

const MAX_YAW := 1.1
const MAX_PITCH := 0.45
const GIVE_UP := 2.1  # если цель сбоку-сзади, смотрит прямо
const EASE := 5.0
const NECK := 0.35  # доля поворота, которую берёт шея

var target := Vector3.INF

var _yaw := 0.0
var _pitch := 0.0

@onready var _skeleton := get_skeleton()
@onready var _neck := _skeleton.find_bone("DEF-neck")
@onready var _bone := _skeleton.find_bone("DEF-head")


func _process_modification_with_delta(delta: float) -> void:
	var yaw := 0.0
	var pitch := 0.0
	if target != Vector3.INF:
		var to := _skeleton.to_local(target) - _skeleton.get_bone_global_pose(_bone).origin
		yaw = atan2(to.x, to.z)
		if absf(yaw) > GIVE_UP:
			yaw = 0.0
		else:
			pitch = clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -MAX_PITCH, MAX_PITCH)
			yaw = clampf(yaw, -MAX_YAW, MAX_YAW)
	var ease_out := 1.0 - exp(-EASE * delta)
	_yaw = lerpf(_yaw, yaw, ease_out)
	_pitch = lerpf(_pitch, pitch, ease_out)
	if absf(_yaw) + absf(_pitch) < 0.005:
		return
	_bend(_neck, NECK)
	_bend(_bone, 1.0 - NECK)


func _bend(bone: int, part: float) -> void:
	var pose := _skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.UP, _yaw * part) * Basis(Vector3.RIGHT, _pitch * part) * pose.basis
	_skeleton.set_bone_global_pose(bone, pose)
