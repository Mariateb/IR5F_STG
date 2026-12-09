extends SceneTree
# Writes ecl/opcodes.md, the instruction reference, from ECLInstructions
# (run after changing an instruction):
#   godot --headless --path . -s tools/write_opcodes.gd [-- res://path/to/file.md]
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() > 0 else "res://ecl/opcodes.md"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("write_opcodes: cannot write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		quit(1)
		return
	file.store_string(ECLInstructions.reference_text())
	file.close()
	print("wrote ", path)
	quit()
