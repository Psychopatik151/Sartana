class_name HeroArms
extends SkeletonModifier3D
## Отводит опущенные руки от боков, чтобы они не проходили сквозь пузо и широкую спину.

@export var fat_angle := 0.2  # рад, при самом большом пузе
@export var muscle_angle := 0.16
@export var elbow := 0.6  # доля угла, на которую предплечье возвращается внутрь

var fat := 0.0
var muscle := 0.0

@onready var _skeleton := get_skeleton()
@onready var _arms := {
	"DEF-upper_arm.L": 1.0,
	"DEF-upper_arm.R": -1.0,
}


func _process_modification_with_delta(_delta: float) -> void:
	var angle := fat * fat_angle + muscle * muscle_angle
	if angle < 0.005:
		return
	for title: String in _arms:
		var upper := _skeleton.find_bone(title)
		var lower := _skeleton.find_bone(title.replace("upper_arm", "forearm"))
		var pose := _skeleton.get_bone_global_pose(upper)
		var down := clampf(-pose.basis.y.normalized().y, 0.0, 1.0)  # поднятую руку не трогаем
		var turn: float = angle * down * _arms[title]
		pose.basis = Basis(Vector3.BACK, turn) * pose.basis
		_skeleton.set_bone_global_pose(upper, pose)
		var fore := _skeleton.get_bone_global_pose(lower)
		fore.basis = Basis(Vector3.BACK, -turn * elbow) * fore.basis
		_skeleton.set_bone_global_pose(lower, fore)
