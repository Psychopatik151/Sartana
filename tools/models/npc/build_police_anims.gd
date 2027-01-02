extends SceneTree
## Берёт бег из анимаций манекена для полицейских: в npc_anims.res бега нет.
## godot --headless --path . -s res://tools/models/npc/build_police_anims.gd

const FROM := "res://assets/models/mannequin/mannequin.glb"
const OUT := "res://assets/models/npc/police_anims.res"


func _initialize() -> void:
	var scene: Node = load(FROM).instantiate()
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var run: Animation = player.get_animation("Jog_Fwd").duplicate(true)
	for i in range(run.get_track_count() - 1, -1, -1):
		var bone := run.track_get_path(i).get_concatenated_subnames()
		if run.track_get_type(i) != Animation.TYPE_ROTATION_3D and bone != "DEF-hips":
			run.remove_track(i)
			continue
		run.track_set_path(i, "Rig/Skeleton3D:" + bone)
	run.loop_mode = Animation.LOOP_LINEAR
	var library := AnimationLibrary.new()
	library.add_animation(&"Run", run)
	print("police_anims.res: ", error_string(ResourceSaver.save(library, OUT, ResourceSaver.FLAG_COMPRESS)),
			", длина цикла ", run.length)
	scene.free()
	quit()
