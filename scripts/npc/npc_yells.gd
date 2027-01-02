class_name NpcYells
extends RefCounted
## Что кричат прохожие, когда их сбила или чуть не сбила машина. Фразы и записи лежат в assets/audio/yells,
## список в yells.json. Собирает их tools/audio/build_crash.py.

const FOLDER := "res://assets/audio/yells/"

static var _table := {}
static var _last := {}


## Случайная фраза: text и stream. kind: scream, hit или near. Подряд одна и та же не повторяется.
static func pick(kind: String, female: bool) -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "yells.json"))
	var who := "woman" if female else "man"
	var key := who if kind == "hit" else kind + "_" + who
	var rows: Array = _table[key]
	var i := randi() % rows.size()
	if rows.size() > 1 and i == _last.get(key, -1):
		i = (i + 1) % rows.size()
	_last[key] = i
	return {"text": rows[i].text, "stream": load(FOLDER + rows[i].file)}
