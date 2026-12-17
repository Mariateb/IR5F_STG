@tool
extends EditorPlugin

# ---------------------------------------------------------------------------
# Lets Godot's script editor open .ir5f files, with colors, and says what a
# word means when the mouse is over it. Turn it on or off
# in Project > Project Settings > Plugins. Only for the editor: the game
# doesn't use it.
# ---------------------------------------------------------------------------

const EXTENSIONS := "docks/filesystem/textfile_extensions"   # Godot's list of text files

var highlighter: EditorSyntaxHighlighter
var hover := preload("hover.gd").new()
var scanner := preload("scanner.gd").new()
var tabs: TabContainer   # the script editor's open files

func _enter_tree() -> void:
	highlighter = preload("highlighter.gd").new()
	EditorInterface.get_script_editor().register_syntax_highlighter(highlighter)
	add_extension()
	var found := EditorInterface.get_script_editor().find_children("*", "TabContainer", true, false)
	if not found.is_empty():
		tabs = found[0]
		tabs.child_entered_tree.connect(color_later)
		tabs.tab_changed.connect(color_later)
	color_later()

func _exit_tree() -> void:
	if tabs != null:
		tabs.child_entered_tree.disconnect(color_later)
		tabs.tab_changed.disconnect(color_later)
	EditorInterface.get_script_editor().unregister_syntax_highlighter(highlighter)

# Once the file is open and Godot has put back how it was
func color_later(_which: Variant = null) -> void:
	color_open_files.call_deferred()

# Colors the open .ir5f files. Godot picks the highlighter by itself for a new
# file, but not for one it remembers as plain text, or opened before this
# plugin. Once per tab: the Syntax Highlighter menu can still change it
func color_open_files() -> void:
	for editor in EditorInterface.get_script_editor().get_open_script_editors():
		# A tab has no path, but it's named after its file: 07_groups_and_time_ir5f
		if "_ir5f" in editor.name and not editor.has_meta("ir5f_colored"):
			editor.set_meta("ir5f_colored", true)
			var edit: CodeEdit = editor.get_base_editor()
			edit.syntax_highlighter = highlighter._create()
			edit.set_tooltip_request_func(func(_word: String) -> String:
				var place := edit.get_line_column_at_pos(edit.get_local_mouse_pos())
				return describe(edit, place.y, place.x))

# The tooltip of a place of a script: nothing in comments and texts
func describe(edit: CodeEdit, line: int, column: int) -> String:
	var lines := edit.text.split("\n")
	var kind := scanner.Kind.TEXT
	for span in scanner.scan(lines[line], scanner.starts_in_comment(func(n): return lines[n], line)):
		if span[0] <= column:
			kind = span[1]
	return "" if kind in [scanner.Kind.COMMENT, scanner.Kind.STRING] else hover.find(lines, line, column)

# Adds ir5f to the files Godot opens as text (an editor setting, once)
func add_extension() -> void:
	var settings := EditorInterface.get_editor_settings()
	if DisplayServer.get_name() == "headless" or not settings.has_setting(EXTENSIONS):
		return
	var list: String = settings.get_setting(EXTENSIONS)
	if not "ir5f" in list.split(","):
		settings.set_setting(EXTENSIONS, list + ",ir5f")
		EditorInterface.get_resource_filesystem().scan()
