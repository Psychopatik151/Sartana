class_name MopedSpecs
extends BikeSpecs
## Характеристики мопеда или мотоцикла. Файлы лежат в assets/mopeds, код у всех общий (moped.gd).
## Обычная скорость это cruise_speed, Shift здесь не нужен.

@export var hint := ""  # на что сесть: «Honda Dio», «Урал»
@export var thrust := 1.0  # запас мотора против сопротивления, больше: быстрее набирает ход
@export_group("Мотор")
@export var gears := 0  # 0 вариатор, обороты почти не меняются
@export var idle_rpm := 2000.0
@export var top_rpm := 6800.0
@export_range(0.0, 2.0) var smoke := 1.0  # сизый дым: у двухтактных много, у Урала чуть-чуть
@export_group("Звук")  # петли от холостых к высоким и обороты, на которых они записаны
@export var loops: Array[AudioStream] = []
@export var loop_rpm: PackedFloat32Array = []
@export var start_sound: AudioStream
@export var stop_sound: AudioStream
