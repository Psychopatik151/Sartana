class_name NpcDialogue
extends Resource
## Что говорит житель. Одна строка это одна реплика: первая приветствие, последняя прощание.
## Румейские слова пишутся в фигурных скобках с переводом: {Ти кансь?|Как дела?}

const MIDDLE := 3  # сколько реплик между приветствием и прощанием за один разговор

@export var title := ""  # как подписан в игре
@export_multiline var text := ""

static var _pattern := RegEx.create_from_string("\\{([^|}]*)\\|([^}]*)\\}")

var _next := 0


## Реплики на один разговор. Следующий разговор продолжится с того же места.
func take() -> PackedStringArray:
	var all := split(text)
	if all.size() <= MIDDLE + 2:
		return all
	var middle := all.slice(1, -1)
	var out := PackedStringArray([all[0]])
	for i in MIDDLE:
		out.append(middle[_next % middle.size()])
		_next += 1
	out.append(all[-1])
	return out


static func split(lines: String) -> PackedStringArray:
	var out := PackedStringArray()
	for line in lines.split("\n"):
		if not line.strip_edges().is_empty():
			out.append(line.strip_edges())
	return out


## Реплика без скобок и перевод румейских слов. У русских реплик перевод пустой.
static func phrase(line: String) -> PackedStringArray:
	var shown := line
	var found := PackedStringArray()
	var meaning := ""
	for hit in _pattern.search_all(line):
		shown = shown.replace(hit.get_string(), hit.get_string(1))
		meaning = hit.get_string(2)
		found.append("%s (%s)" % [hit.get_string(1), meaning])
	if found.size() == 1 and line.begins_with("{") and line.ends_with("}"):
		return PackedStringArray([shown, meaning])  # вся реплика румейская
	return PackedStringArray([shown, ", ".join(found)])
