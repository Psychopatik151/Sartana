class_name HeroSmoking
extends CanvasLayer
## Сигареты героя. Их дают жители, X закуривает и бросает. Позу руки берёт из клипа жителей Smoke.
## Польза от курения одна: можно постоять. Силы на бег после сигареты падают.

const LIBRARY := "res://assets/models/npc/npc_anims.res"
const CIGARETTE := preload("res://scenes/npc/cigarette.tscn")
const IN_HAND := Vector3(-0.0298, 0.1706, 0.0169)  # как у жителей
const TIME := 42.0  # с, столько горит сигарета, это три круга клипа
const SIZE := 5  # сколько помещается в кармане
const TIRED := 0.4  # какая доля сил остаётся
const NOTE_TIME := 4.0
const SCOLD := 7.0  # м, отсюда замечают
const SCOLDS := ["Курить у школы нельзя!", "Фу, дымишь! Дети же кругом.", "Бросай ты эту гадость.", "Мать знает, что ты куришь?"]

var cigarettes := 0
var smoking := false

var _left := 0.0
var _note_left := 0.0
var _scold_left := 0.0
var _pose: SmokePose
var _cigarette: Node3D
var _note := Label.new()

@onready var _needs: HeroNeeds = get_parent()


func _enter_tree() -> void:
	add_to_group(&"smoking")
	add_to_group(&"saved")


func _ready() -> void:
	_note.add_theme_font_size_override("font_size", 24)
	_note.add_theme_constant_override("outline_size", 7)
	_note.add_theme_color_override("font_outline_color", Color.BLACK)
	_note.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_note.offset_top = 170.0
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.hide()
	add_child(_note)


func save_key() -> String:
	return "smoking"


func save_state() -> Dictionary:
	return {"cigarettes": cigarettes}


func load_state(state: Dictionary) -> void:
	cigarettes = state.get("cigarettes", cigarettes)


func add(count: int) -> void:
	cigarettes = clampi(cigarettes + count, 0, SIZE)
	_tell("Сигареты в кармане: %d     X  закурить" % cigarettes if cigarettes > 0 else "Сигареты кончились")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_X):
		return
	if not _can_smoke():
		return
	get_viewport().set_input_as_handled()
	if smoking:
		_stop()
	elif cigarettes == 0:
		_tell("Сигарет нет. Можно попросить у жителей: F, потом «Сигареты не найдётся?»")
	else:
		cigarettes -= 1
		_start()


func _can_smoke() -> bool:
	var fists := get_tree().get_first_node_in_group(&"fists") as HeroFists
	return _needs.player.active and not _needs.toilet.busy and not (fists and fists.is_busy())


func _start() -> void:
	if not _pose:
		var skeleton: Skeleton3D = _needs.player.find_children("*", "Skeleton3D", true, false)[0]
		_pose = SmokePose.new()
		_pose.take((load(LIBRARY) as AnimationLibrary).get_animation(&"Smoke"))
		skeleton.add_child(_pose)
		var hand := BoneAttachment3D.new()
		hand.bone_name = "DEF-hand.R"
		skeleton.add_child(hand)
		_cigarette = CIGARETTE.instantiate()
		_cigarette.position = IN_HAND
		hand.add_child(_cigarette)
	smoking = true
	_left = TIME
	_scold_left = 4.0
	_pose.time = 0.0
	_pose.influence = 0.0
	_pose.active = true
	_cigarette.show()
	create_tween().tween_property(_pose, "influence", 1.0, 0.4)


func _stop() -> void:
	smoking = false
	_cigarette.hide()
	create_tween().tween_property(_pose, "influence", 0.0, 0.4)


func _process(delta: float) -> void:
	if _note_left > 0.0:
		_note_left -= delta
		_note.modulate.a = clampf(_note_left * 2.0, 0.0, 1.0)
		_note.visible = _note_left > 0.0
	if not smoking:
		if _pose and _pose.influence <= 0.0:
			_pose.active = false
		return
	if not _can_smoke():  # сел за руль, упал или подрался
		_stop()
		return
	_left -= delta
	_scold_left -= delta
	if _scold_left <= 0.0:
		_scold_left = 5.0
		_be_scolded()
	if _left <= 0.0:
		_stop()
		_needs.stamina *= TIRED
		_needs.voice.say(&"smoked", true)


## Некурящий взрослый рядом делает замечание, раз за сигарету.
func _be_scolded() -> void:
	for crowd: NpcCrowd in get_tree().get_nodes_in_group(&"crowd"):
		for npc in crowd.people:
			if npc.is_adult() and npc.can_react() and not npc is NpcCleaner and not NpcAnswers.smokes(npc.dialogue.title if npc.dialogue else "") \
					and npc.global_position.distance_to(_needs.player.global_position) < SCOLD and npc.sees(crowd.player_head):
				npc.react(SCOLDS.pick_random(), 3.0)
				_scold_left = INF
				return


func _tell(text: String) -> void:
	_note.text = text
	_note_left = NOTE_TIME
