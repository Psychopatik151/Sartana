extends SceneTree
## Собирает assets/models/npc/npc_anims.res из JSON, который пишет build_anims.py.

const OUT := "res://assets/models/npc/npc_anims.res"


func _initialize() -> void:
	var clips: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var library := AnimationLibrary.new()
	for title: String in clips:
		var clip: Dictionary = clips[title]
		var animation := Animation.new()
		animation.length = clip.length
		animation.loop_mode = Animation.LOOP_LINEAR if clip.loop else Animation.LOOP_NONE
		for bone: String in clip.rot:
			var track := animation.add_track(Animation.TYPE_ROTATION_3D)
			animation.track_set_path(track, "Rig/Skeleton3D:" + bone)
			var keys: Array = clip.rot[bone]
			for i in keys.size():
				var q: Array = keys[i]
				animation.rotation_track_insert_key(track, clip.length * i / (keys.size() - 1), Quaternion(q[0], q[1], q[2], q[3]).normalized())
		var hips := animation.add_track(Animation.TYPE_POSITION_3D)
		animation.track_set_path(hips, "Rig/Skeleton3D:DEF-hips")
		for i in clip.hips.size():
			var p: Array = clip.hips[i]
			animation.position_track_insert_key(hips, clip.length * i / (clip.hips.size() - 1), Vector3(p[0], p[1], p[2]))
		animation.optimize(0.002, 0.002, 4)
		library.add_animation(title, animation)
	print("npc_anims.res: ", error_string(ResourceSaver.save(library, OUT, ResourceSaver.FLAG_COMPRESS)))
	quit()
