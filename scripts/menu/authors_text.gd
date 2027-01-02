class_name AuthorsText
extends RichTextLabel
## Показывает CREDITS.md: новые авторы из этого файла появляются на экране сами.

const PATH := "res://CREDITS.md"


func _ready() -> void:
	# при сборке игры добавьте *.md в фильтр экспорта, иначе файла внутри не будет
	text = _plain(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) \
			else "Список авторов лежит в файле CREDITS.md проекта."


## Превращает таблицы и ссылки Markdown в обычный текст.
func _plain(source: String) -> String:
	var link := RegEx.create_from_string("\\[([^\\]]+)\\]\\((https?://[^)]+)\\)")
	var local := RegEx.create_from_string("\\[([^\\]]+)\\]\\([^)]+\\)")
	var rows := PackedStringArray()
	for line in source.split("\n"):
		if line.begins_with("| ---") or line.begins_with("|---"):
			continue
		line = local.sub(link.sub(line, "$1 <$2>", true), "$1", true).replace("`", "").replace("**", "")
		if line.begins_with("|"):
			var cells := Array(line.trim_prefix("|").trim_suffix("|").split("|")) \
					.map(func(cell: String) -> String: return cell.strip_edges()) \
					.filter(func(cell: String) -> bool: return cell != "")
			line = "\n" + ". ".join(PackedStringArray(cells))
		rows.append(line.lstrip("# "))
	return "\n".join(rows).strip_edges()
