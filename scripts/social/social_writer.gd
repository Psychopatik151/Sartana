class_name SocialWriter
extends RefCounted
## Складывает тексты «Сартаграма» из заготовок SocialPhrases. Строка не повторится, пока не пройдут все остальные
## из того же списка, а слова внутри каждый раз другие.

const LATIN := {
	"а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "yo", "ж": "zh", "з": "z", "и": "i", "й": "y",
	"к": "k", "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u", "ф": "f",
	"х": "h", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "sch", "ъ": "", "ы": "y", "ь": "", "э": "e", "ю": "yu", "я": "ya", " ": "_",
}
const BIG := "_с_большой"

static var _slot := RegEx.create_from_string("\\{([^{}]+)\\}")
static var _by_author := RegEx.create_from_string("\\[([^\\[\\]|]*)\\|([^\\[\\]|]*)\\]")
static var _by_victim := RegEx.create_from_string("<([^<>|]*)\\|([^<>|]*)>")

var _bags := {}  # список заготовок: какие строки ещё не звучали


## Готовый текст. facts это слова о событии, например {"жертва": "Костя", "род": "м"}.
func write(lines: Array, gender: String, facts := {}) -> String:
	return fill(take(lines), gender, facts)


func fill(line: String, gender: String, facts := {}) -> String:
	for step in 4:  # внутри подставленного могут быть свои пометки
		var hit := _slot.search(line)
		while hit:
			line = line.substr(0, hit.get_start()) + _word(hit.get_string(1), facts) + line.substr(hit.get_end())
			hit = _slot.search(line)
	line = _choose(line, _by_author, gender)
	line = _choose(line, _by_victim, facts.get("род", "м"))
	return _tidy(line)


## Случайная строка, которая давно не попадалась.
func take(lines: Array) -> String:
	var bag: Array = _bags.get(lines, [])
	if bag.is_empty():
		bag = lines.duplicate()
		bag.shuffle()
		_bags[lines] = bag
	return bag.pop_back()


static func handle(title: String) -> String:
	var out := ""
	for letter in title.to_lower():
		out += LATIN.get(letter, letter)
	return out


static func capital(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


func _word(key: String, facts: Dictionary) -> String:
	if key.ends_with(BIG):
		return capital(_word(key.trim_suffix(BIG), facts))
	if facts.has(key):
		return str(facts[key])
	if SocialPhrases.SLOTS.has(key):
		return take(SocialPhrases.SLOTS[key])
	if SocialPhrases.FORMS.has(key):
		return take(SocialPhrases.FORMS[key])
	push_warning("Сартаграм: нет слова {%s}" % key)
	return ""


func _choose(line: String, pattern: RegEx, gender: String) -> String:
	return pattern.sub(line, "$2" if gender == "ж" else "$1", true)


## Предложение начинается с большой буквы, даже если началось с подставленного слова.
func _tidy(line: String) -> String:
	var out := ""
	var start := true
	for letter in line.strip_edges():
		out += letter.to_upper() if start else letter
		if letter in ".!?":
			start = true
		elif letter not in " «\"":
			start = false
	return out
