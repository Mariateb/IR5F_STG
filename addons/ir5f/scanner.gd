@tool
extends RefCounted

# ---------------------------------------------------------------------------
# Cuts a line of an .ir5f script into pieces, each with its kind (a keyword, a
# number...), for the colors of the editor. It only looks at words: whether
# the script is right is StgCompiler's job.
# ---------------------------------------------------------------------------

enum Kind { TEXT, SYMBOL, COMMENT, STRING, NUMBER, KEYWORD, CONTROL, TYPE, CLASS, USER_CLASS, CONSTANT, FUNCTION }

const WORDS := "res://addons/ir5f/words.json"

# Comment, string, number with its unit, word, or anything else
var pieces := RegEx.create_from_string("(//.*|/\\*.*?(?:\\*/|$))|(\"[^\"]*\"?|'[^']*'?)|(\\d+(?:\\.\\d+)?(?:px|deg|f|s|x|beats?)?\\b)|([A-Za-z_]\\w*)|(\\S)")
var kinds := {}   # known word -> Kind

func _init() -> void:
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WORDS))
	var groups := { "keywords": Kind.KEYWORD, "control": Kind.CONTROL, "types": Kind.TYPE, "classes": Kind.CLASS }
	for group in groups:
		for word in words[group]:
			kinds[word] = groups[group]

# The pieces of a line, in order: [column, Kind]
func scan(text: String, in_comment := false) -> Array:
	var spans := []
	var from := 0
	if in_comment:
		spans.append([0, Kind.COMMENT])
		from = text.find("*/") + 2
		if from == 1:
			return spans
	for found in pieces.search_all(text, from):
		var kind := Kind.SYMBOL
		if found.get_start(1) != -1:
			kind = Kind.COMMENT
		elif found.get_start(2) != -1:
			kind = Kind.STRING
		elif found.get_start(3) != -1:
			kind = Kind.NUMBER
		elif found.get_start(4) != -1:
			kind = kind_of_word(found.get_string(), text, found.get_end())
		spans.append([found.get_start(), kind])
	return spans

# The kind of a word: one of the language's, or from how it's written
func kind_of_word(word: String, text: String, end: int) -> Kind:
	if kinds.has(word):
		return kinds[word]
	if word.length() > 1 and word == word.to_upper():
		return Kind.CONSTANT
	if word[0] != word[0].to_lower():
		return Kind.USER_CLASS
	return Kind.FUNCTION if text.substr(end).strip_edges(true, false).begins_with("(") else Kind.TEXT

# Test for a line that starts inside a /* comment */. above: gives the text of a line
static func starts_in_comment(above: Callable, line: int) -> bool:
	for n in range(line - 1, -1, -1):
		var text: String = above.call(n)
		var opened := text.rfind("/*")
		var closed := text.rfind("*/")
		if opened != -1 and text.left(opened).contains("//"):
			opened = -1
		if opened > closed:
			return true
		if closed != -1:
			return false
	return false
