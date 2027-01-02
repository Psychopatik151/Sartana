class_name SmokePose
extends SkeletonModifier3D
## Правая рука героя повторяет движения из клипа жителей, остальное тело живёт как обычно.

const ARM := ["DEF-upper_arm.R", "DEF-forearm.R", "DEF-hand.R", "DEF-f_", "DEF-thumb"]

var time := 0.0
var _clip: Animation
var _tracks := {}  # кость: номер дорожки


func take(clip: Animation) -> void:
	_clip = clip
	for i in clip.get_track_count():
		var bone := String(clip.track_get_path(i).get_concatenated_subnames())
		if clip.track_get_type(i) == Animation.TYPE_ROTATION_3D and bone.ends_with(".R") \
				and ARM.any(func(part: String) -> bool: return bone.begins_with(part)):
			_tracks[bone] = i


func _process_modification_with_delta(delta: float) -> void:
	time = fmod(time + delta, _clip.length)
	var skeleton := get_skeleton()
	for bone: String in _tracks:
		skeleton.set_bone_pose_rotation(skeleton.find_bone(bone), _clip.rotation_track_interpolate(_tracks[bone], time))
