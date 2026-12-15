extends Label
class_name ScriptErrors

# ---------------------------------------------------------------------------
# Shows the errors of the scripts over the game, for whoever is writing one
# without looking at Godot's Output panel (or plays an exported game, which
# has none): the compiler's and the ones found while playing.
#
#   add_child(ScriptErrors.new())     # then it looks after itself
#   errors.clear_errors()             # before loading a script again
#
# The engine reports them all with push_error, starting with STG or ECL.
# ---------------------------------------------------------------------------

const SHOWN := 8             # the last ones
const COLOR := Color("ff8080")
const BACK := Color(0, 0, 0, 0.75)
const PREFIXES := ["STG ", "ECL: ", "ECL "]

# Catches what push_error says
class Catcher extends Logger:
	var mutex := Mutex.new()
	var caught := PackedStringArray()

	# Called by Godot for each error, from any thread
	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var message := rationale if rationale != "" else code
		for prefix in PREFIXES:
			if message.begins_with(prefix):
				mutex.lock()
				caught.append(message.trim_prefix(prefix))
				mutex.unlock()
				return

var catcher := Catcher.new()
var messages := {}           # error -> how many times

# Starts listening
func _init() -> void:
	OS.add_logger(catcher)
	add_theme_font_override("font", UiFont.font())
	add_theme_font_size_override("font_size", UiFont.SMALL)
	add_theme_color_override("font_color", COLOR)
	var box := StyleBoxFlat.new()
	box.bg_color = BACK
	box.set_content_margin_all(6)
	add_theme_stylebox_override("normal", box)
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	position = Vector2(ScreenLayout.FIELD_SIZE.x * 0.02, ScreenLayout.FIELD_SIZE.y * 0.5)
	custom_minimum_size.x = ScreenLayout.FIELD_SIZE.x * 0.96
	size.x = custom_minimum_size.x
	visible = false

# Stops listening
func _exit_tree() -> void:
	OS.remove_logger(catcher)

# Shows the new ones
func _process(_delta: float) -> void:
	if catcher.caught.is_empty():
		return
	catcher.mutex.lock()
	var new := catcher.caught
	catcher.caught = PackedStringArray()
	catcher.mutex.unlock()
	for message in new:
		messages[message] = messages.get(message, 0) + 1
	var lines := PackedStringArray()
	for message in messages.keys().slice(-SHOWN):
		lines.append(message + (" (x%d)" % messages[message] if messages[message] > 1 else ""))
	if messages.size() > SHOWN:
		lines.append("...and %d more" % (messages.size() - SHOWN))
	text = "\n".join(lines)
	reset_size()
	visible = true

# Forgets them
func clear_errors() -> void:
	messages.clear()
	visible = false
