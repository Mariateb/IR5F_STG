extends SceneTree
# Prints what an .ir5f script is translated to, with the script's line
# numbers: ECL, or for a shot type its PlayerScript and its bomb's (DEBUG):
#   godot --headless --path . -s tools/stg_to_ecl.gd -- res://ecl/cards/my_card.ir5f
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: -s tools/stg_to_ecl.gd -- res://path/to/script.ir5f")
		quit(1)
		return
	var compiler := StgCompiler.new()
	var text := FileAccess.get_file_as_string(args[0])
	if text.contains(": ShotType"):
		var player := compiler.compile_player(args[0], text)
		if not player.is_empty():
			print("%s\n\n# Bomb: %d frames, %d invincible\n%s" % [player.shot, player.duration, player.invincibility, player.bomb])
		quit(0 if not player.is_empty() else 1)
		return
	if not compiler.compile(args[0], text):
		quit(1)
		return
	for i in compiler.out.size():
		print("%4d  %s" % [compiler.ecl_lines[i], compiler.out[i]])
	quit()
