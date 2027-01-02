extends SceneTree
## Собирает assets/models/npc/fight_anims.res: стойка, удары, блок, пропущенный удар, бег и нокаут.
## Удары и бег взяты из hero.glb (CC0), блок, стойка и пропущенный удар поставлены здесь.
## godot --headless --path . -s res://tools/models/npc/build_fight_anims.gd

const OUT := "res://assets/models/npc/fight_anims.res"
const FPS := 30.0
const SPINE: Array[StringName] = [&"DEF-spine.001", &"DEF-spine.002", &"DEF-spine.003"]
const LIE := 1.6  # с, сколько герой лежит

var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _out := AnimationLibrary.new()


func _initialize() -> void:
	var hero: Node = load("res://assets/models/hero/hero.glb").instantiate()
	root.add_child(hero)
	_skeleton = hero.find_children("*", "Skeleton3D", true, false)[0]
	_player = hero.find_children("*", "AnimationPlayer", true, false)[0]
	_player.add_animation_library(&"npc", load("res://assets/models/npc/npc_anims.res"))
	await process_frame
	_bake(&"Guard", 1.2, true, func(t: float) -> void:
		_pose(&"Punch_Enter", 0.83)
		_lean(2.0 * sin(t / 1.2 * TAU), 0.0)
		_sink(0.012 * (1.0 - cos(t / 1.2 * TAU * 2.0))))
	_bake(&"Block", 1.2, true, func(t: float) -> void:
		_pose(&"Punch_Enter", 0.83)
		_lean(9.0 + sin(t / 1.2 * TAU), 0.0)
		_raise_hands())
	_bake(&"Jab", 0.83, false, func(t: float) -> void: _pose(&"Punch_Jab", t))
	_bake(&"Cross", 1.0, false, func(t: float) -> void: _pose(&"Punch_Cross", t))
	# замах жителя виден заранее: корпус отводится назад, потом удар. Касание на 0.55 с, как WINDUP в npc_brawl.gd
	_bake(&"Swing", 1.3, false, func(t: float) -> void:
		_pose(&"Punch_Cross", maxf(t - 0.28, 0.0))
		var back := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.42, 0.52, t))
		_lean(-7.0 * back, -34.0 * back))
	_bake(&"Hurt_Head", 0.55, false, func(t: float) -> void:
		_pose(&"Punch_Enter", 0.83)
		var k := _jolt(t)
		_lean(-30.0 * k, 22.0 * k)
		_turn(&"DEF-head", Basis(Vector3.RIGHT, deg_to_rad(-22.0 * k)) * Basis(Vector3.UP, deg_to_rad(30.0 * k))))
	_bake(&"Hurt_Body", 0.55, false, func(t: float) -> void:
		_pose(&"Punch_Enter", 0.83)
		var k := _jolt(t)
		_lean(38.0 * k, -10.0 * k)
		_sink(0.05 * k))
	_bake(&"Run", _player.get_animation(&"Sprint").length, true, func(t: float) -> void: _pose(&"Sprint", t))
	var fall := _player.get_animation(&"npc/Fall").length
	var rise := _player.get_animation(&"npc/GetUp").length
	_bake(&"Knockout", fall + LIE + rise, false, func(t: float) -> void:
		if t < fall + LIE:
			_pose(&"npc/Fall", minf(t, fall))
		else:
			_pose(&"npc/GetUp", t - fall - LIE))
	print("fight_anims.res: ", error_string(ResourceSaver.save(_out, OUT, ResourceSaver.FLAG_COMPRESS)))
	quit()


func _bake(title: StringName, length: float, loop: bool, pose: Callable) -> void:
	var clip := Animation.new()
	clip.length = length
	clip.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var hips := _skeleton.find_bone(&"DEF-hips")
	var tracks := {}
	for bone in _skeleton.get_bone_count():
		if _skeleton.get_bone_name(bone).begins_with("DEF-"):
			tracks[bone] = clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(tracks[bone], "Rig/Skeleton3D:" + _skeleton.get_bone_name(bone))
	var place := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(place, "Rig/Skeleton3D:DEF-hips")
	var count := ceili(length * FPS)
	for i in count + 1:
		var t := length * i / count
		pose.call(0.0 if loop and i == count else t)
		for bone: int in tracks:
			clip.rotation_track_insert_key(tracks[bone], t, _skeleton.get_bone_pose_rotation(bone))
		clip.position_track_insert_key(place, t, _skeleton.get_bone_pose_position(hips))
	clip.optimize(0.002, 0.002, 4)
	_out.add_animation(title, clip)


func _pose(clip: StringName, t: float) -> void:
	_player.stop()
	_skeleton.reset_bone_poses()  # в клипах есть не все кости, иначе наклоны копятся
	_player.play(clip)
	_player.seek(t, true)


## Резкий толчок и плавный возврат.
func _jolt(t: float) -> float:
	return smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.12, 0.55, t))


## Наклон вперёд и поворот корпуса в градусах.
func _lean(pitch: float, yaw: float) -> void:
	for bone in SPINE:
		_turn(bone, Basis(Vector3.UP, deg_to_rad(yaw / 3.0)) * Basis(Vector3.RIGHT, deg_to_rad(pitch / 3.0)))


func _sink(depth: float) -> void:
	# стопы остаются на месте: колени сгибаются обратной кинематикой
	var feet := {}
	for side: String in ["L", "R"]:
		feet[side] = _skeleton.get_bone_global_pose(_skeleton.find_bone("DEF-foot." + side))
	var hips := _skeleton.find_bone(&"DEF-hips")
	var pose := _skeleton.get_bone_global_pose(hips)
	pose.origin.y -= depth
	_skeleton.set_bone_global_pose(hips, pose)
	for side: String in feet:
		_reach("DEF-thigh." + side, "DEF-shin." + side, "DEF-foot." + side, feet[side], Vector3(0.0, 0.0, 1.0))


func _raise_hands() -> void:
	var head := _skeleton.get_bone_global_pose(_skeleton.find_bone(&"DEF-head")).origin
	for side: String in ["L", "R"]:
		var sign_x := 1.0 if side == "L" else -1.0
		var hand := _skeleton.get_bone_global_pose(_skeleton.find_bone("DEF-hand." + side))
		hand.origin = head + Vector3(sign_x * 0.085, 0.03, 0.2)
		# кулак смотрит вверх, предплечья закрывают лицо
		var y := Vector3(-sign_x * 0.12, 1.0, 0.05).normalized()
		var x := Vector3(0.0, 0.0, sign_x)
		x = (x - y * x.dot(y)).normalized()
		hand.basis = Basis(x, y, x.cross(y))
		_reach("DEF-upper_arm." + side, "DEF-forearm." + side, "DEF-hand." + side, hand, Vector3(sign_x * 0.5, -1.0, 0.1))


func _turn(bone: StringName, by: Basis) -> void:
	var i := _skeleton.find_bone(bone)
	var pose := _skeleton.get_bone_global_pose(i)
	pose.basis = by * pose.basis
	_skeleton.set_bone_global_pose(i, pose)


## Ставит конец цепочки из двух костей в цель, сустав смотрит в сторону pole.
func _reach(upper: String, lower: String, tip: String, goal: Transform3D, pole: Vector3) -> void:
	var a := _skeleton.find_bone(upper)
	var b := _skeleton.find_bone(lower)
	var c := _skeleton.find_bone(tip)
	var from := _skeleton.get_bone_global_pose(a).origin
	var joint := _skeleton.get_bone_global_pose(b).origin
	var end := _skeleton.get_bone_global_pose(c).origin
	var la := from.distance_to(joint)
	var lb := joint.distance_to(end)
	var to := goal.origin - from
	var d := clampf(to.length(), absf(la - lb) + 0.001, (la + lb) * 0.999)
	var n := to.normalized()
	var side := (pole - n * pole.dot(n)).normalized()
	var x := (la * la - lb * lb + d * d) / (2.0 * d)
	var knee := from + n * x + side * sqrt(maxf(la * la - x * x, 0.0))
	_turn(upper, Basis(Quaternion((joint - from).normalized(), (knee - from).normalized())))
	var bend := _skeleton.get_bone_global_pose(b).origin
	var now := _skeleton.get_bone_global_pose(c).origin
	_turn(lower, Basis(Quaternion((now - bend).normalized(), (from + n * d - bend).normalized())))
	goal.origin = _skeleton.get_bone_global_pose(c).origin
	_skeleton.set_bone_global_pose(c, goal)
