class_name RadioStation
extends Resource
## Одна радиостанция. Файлы станций лежат в assets/radio, их можно править в инспекторе.

@export var title := ""
@export var wave := ""  # частота, как на шкале приёмника
@export var slogan := ""
@export var color := Color.WHITE
@export var jingle: AudioStream  # позывные между песнями
## Строка это одна песня: «файл | исполнитель | название». Файлы лежат в assets/audio/radio.
## Сами записи сюда не кладите: в памяти должна быть только та песня, которая играет.
@export var songs: PackedStringArray
@export var lines: PackedStringArray  # что говорит ведущий, показывается текстом
