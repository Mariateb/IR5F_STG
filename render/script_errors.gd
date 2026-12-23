extends Label
class_name ScriptErrors

# ---------------------------------------------------------------------------
# Shows the errors and warnings of the scripts over the game, for whoever is writing one
# without looking at Godot's Output panel (or plays an exported game, which
# has none): the compiler's and the ones found while playing.
#
# Errors are red. Warnings are yellow, and only there when nothing is wrong.
#
#   add_child(ScriptErrors.new())     # then it looks after itself
#   errors.clear_errors()             # before loading a script again
#
# The engine reports them all with push_error and push_warning, starting with
# STG or ECL. The ones found while playing come once, and ScriptReport counts them.
# ---------------------------------------------------------------------------

const SHOWN := 8             # the last ones
const COLOR := Color("ff8080")
const WARNING_COLOR := Color("ffd860")
const BACK := Color(0, 0, 0, 0.75)
const PREFIXES := ["STG ", "ECL: ", "ECL "]

# Catches what push_error and push_warning say
class Catcher extends Logger:
	var mutex := Mutex.new()
	var caught := PackedStringArray()
	var caught_warnings := PackedStringArray()

	# Called by Godot for each error, from any thread
	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var message := rationale if rationale != "" else code
		for prefix in PREFIXES:
			if message.begins_with(prefix):
				mutex.lock()
				if error_type == ERROR_TYPE_WARNING:
					caught_warnings.append(message)
				else:
					caught.append(message)
				mutex.unlock()
				return

var catcher := Catcher.new()
var messages := {}           # error -> how many times
var warnings := {}           # the same for the warnings
var total_seen := 0          # ScriptReport.total, last time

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
	if catcher.caught.is_empty() and catcher.caught_warnings.is_empty() and (total_seen == ScriptReport.total or messages.is_empty()):
		return
	total_seen = ScriptReport.total
	catcher.mutex.lock()
	var new := catcher.caught
	var new_warnings := catcher.caught_warnings
	catcher.caught = PackedStringArray()
	catcher.caught_warnings = PackedStringArray()
	catcher.mutex.unlock()
	for message in new:
		messages[message] = messages.get(message, 0) + 1
	for message in new_warnings:
		warnings[message] = warnings.get(message, 0) + 1
	var shown := messages if not messages.is_empty() else warnings
	add_theme_color_override("font_color", COLOR if not messages.is_empty() else WARNING_COLOR)
	var lines := PackedStringArray()
	for message in shown.keys().slice(-SHOWN):
		var times: int = maxi(shown[message], ScriptReport.counts.get(message, 0))
		for prefix in PREFIXES:
			if message.begins_with(prefix):
				lines.append(message.trim_prefix(prefix) + (" (x%d)" % times if times > 1 else ""))
				break
	if shown.size() > SHOWN:
		lines.append("...and %d more" % (shown.size() - SHOWN))
	text = "\n".join(lines)
	reset_size()
	visible = true

# Forgets them
func clear_errors() -> void:
	messages.clear()
	warnings.clear()
	ScriptReport.clear()
	visible = false
