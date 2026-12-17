@tool
extends EditorSyntaxHighlighter

# ---------------------------------------------------------------------------
# The colors of .ir5f scripts in Godot's script editor. They follow the
# editor's own theme (Editor Settings > Text Editor > Theme > Highlighting).
# The words are in words.json, written by tools/write_syntax.gd.
# ---------------------------------------------------------------------------

const Scanner := preload("scanner.gd")

# What a piece of text is -> the editor's color for it
const COLORS := {
	Scanner.Kind.TEXT: "text_color", Scanner.Kind.SYMBOL: "symbol_color",
	Scanner.Kind.COMMENT: "comment_color", Scanner.Kind.STRING: "string_color",
	Scanner.Kind.NUMBER: "number_color", Scanner.Kind.KEYWORD: "keyword_color",
	Scanner.Kind.CONTROL: "control_flow_keyword_color", Scanner.Kind.TYPE: "base_type_color",
	Scanner.Kind.CLASS: "engine_type_color", Scanner.Kind.USER_CLASS: "user_type_color",
	Scanner.Kind.CONSTANT: "member_variable_color", Scanner.Kind.FUNCTION: "function_color",
}

var scanner := Scanner.new()

func _get_name() -> String:
	return "IR5F"

# Used by itself for the files with this extension
func _get_supported_languages() -> PackedStringArray:
	return ["ir5f"]

func _create() -> EditorSyntaxHighlighter:
	return get_script().new()

# The colors of a line: { column: { "color": ... } }
func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var edit := get_text_edit()
	var settings := EditorInterface.get_editor_settings()
	var above := func(n: int) -> String: return edit.get_line(n)
	var result := {}
	for span in scanner.scan(edit.get_line(line), Scanner.starts_in_comment(above, line)):
		result[span[0]] = { "color": settings.get_setting("text_editor/theme/highlighting/" + COLORS[span[1]]) }
	return result
