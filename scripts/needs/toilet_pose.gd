class_name ToiletPose
extends SkeletonModifier3D
## Поза героя у кустов: обе руки перед поясом. Видно со спины, одежда на месте.

const HANDS := Vector3(0.05, -0.02, 0.2)  # кисти относительно таза: в сторону, вверх, вперёд


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	var hips := skeleton.get_bone_global_pose(skeleton.find_bone("DEF-hips")).origin
	for side: String in ["L", "R"]:
		var sign_x := 1.0 if side == "L" else -1.0  # модель смотрит по +Z, левая рука в +X
		_reach(skeleton, side, hips + Vector3(HANDS.x * sign_x, HANDS.y, HANDS.z), Vector3(sign_x, -0.3, -0.6))


## Сгибает руку так, чтобы кисть встала в точку target, а локоть смотрел в сторону elbow.
func _reach(skeleton: Skeleton3D, side: String, target: Vector3, elbow: Vector3) -> void:
	var a := skeleton.find_bone("DEF-upper_arm." + side)
	var b := skeleton.find_bone("DEF-forearm." + side)
	var c := skeleton.find_bone("DEF-hand." + side)
	var pose_a := skeleton.get_bone_global_pose(a)
	var pose_b := skeleton.get_bone_global_pose(b)
	var pose_c := skeleton.get_bone_global_pose(c)
	var long_a := pose_a.origin.distance_to(pose_b.origin)
	var long_b := pose_b.origin.distance_to(pose_c.origin)
	var line := target - pose_a.origin
	var reach := clampf(line.length(), 0.05, (long_a + long_b) * 0.99)
	var ahead := line.normalized()
	var bend := (elbow - ahead * elbow.dot(ahead)).normalized()
	var along := (long_a * long_a - long_b * long_b + reach * reach) / (2.0 * reach)
	var joint := pose_a.origin + ahead * along + bend * sqrt(maxf(long_a * long_a - along * along, 0.0))
	var tip := pose_a.origin + ahead * reach
	var turn_a := Basis(Quaternion((pose_b.origin - pose_a.origin).normalized(), (joint - pose_a.origin).normalized()))
	var turn_b := Basis(Quaternion((pose_c.origin - pose_b.origin).normalized(), (tip - joint).normalized()))
	skeleton.set_bone_global_pose(a, Transform3D(turn_a * pose_a.basis, pose_a.origin))
	skeleton.set_bone_global_pose(b, Transform3D(turn_b * pose_b.basis, joint))
	skeleton.set_bone_global_pose(c, Transform3D(turn_b * pose_c.basis, tip))
