class_name HeroBag
extends SkeletonModifier3D
## Сумка через плечо: висит вниз под своим весом и не проходит сквозь бёдра при беге и посадке.

@export var thigh_radius := 0.105  # бедро вместе с шортами, м
@export var drop := 0.18  # от крепления ремня до низа сумки
@export var half_width := 0.088
@export var half_depth := 0.032
@export var return_speed := 7.0
@export var belly := 0.155  # м, насколько самое большое пузо выталкивает сумку вперёд
@export var fat_thigh := 0.03  # м, насколько толще становится бедро

const MAX_ANGLE := 1.9
const STEPS := 12

var fat := 0.0  # от 0 до 1, задаёт HeroBody

var _angle := 0.0

@onready var _skeleton := get_skeleton()
@onready var _bag := _skeleton.find_bone("Bag")
@onready var _legs: Array[PackedInt32Array] = [
	PackedInt32Array([_skeleton.find_bone("DEF-thigh.L"), _skeleton.find_bone("DEF-shin.L")]),
	PackedInt32Array([_skeleton.find_bone("DEF-thigh.R"), _skeleton.find_bone("DEF-shin.R")]),
]


func _process_modification_with_delta(delta: float) -> void:
	var rest := _skeleton.get_bone_global_pose(_bag)
	rest.origin += rest.basis.z.normalized() * belly * fat
	var side := rest.basis.x.normalized()
	var down := -rest.basis.y.normalized()
	# при наклоне корпуса сумка отвисает вперёд, назад её держит живот
	var hang := clampf(down.signed_angle_to(Vector3.DOWN, -side) * 0.6, 0.0, 1.0)
	_angle = lerpf(_angle, hang, 1.0 - exp(-return_speed * delta))
	_angle = maxf(_angle, _clear_angle(rest, side))
	rest.basis = Basis(-side, _angle) * rest.basis
	_skeleton.set_bone_global_pose(_bag, rest)


## Наименьший угол, при котором задняя стенка не задевает бёдра.
func _clear_angle(rest: Transform3D, side: Vector3) -> float:
	for i in STEPS + 1:
		var angle := MAX_ANGLE * i / STEPS
		if not _touches(rest, Basis(-side, angle)):
			if i == 0:
				return 0.0
			var low := MAX_ANGLE * (i - 1) / STEPS
			for k in 5:
				var middle := (low + angle) * 0.5
				if _touches(rest, Basis(-side, middle)):
					low = middle
				else:
					angle = middle
			return angle
	return MAX_ANGLE


func _touches(rest: Transform3D, turn: Basis) -> bool:
	var basis := turn * rest.basis.orthonormalized()
	var radius := thigh_radius + fat_thigh * fat
	for leg in _legs:
		var hip := _skeleton.get_bone_global_pose(leg[0]).origin
		var knee := _skeleton.get_bone_global_pose(leg[1]).origin
		for x: float in [-half_width, 0.0, half_width]:
			for y: float in [-0.35, -0.7, -1.0]:
				var point := rest.origin + basis * Vector3(x, y * drop, -half_depth)
				var near := Geometry3D.get_closest_point_to_segment(point, hip, knee)
				if point.distance_squared_to(near) < radius * radius:
					return true
	return false
