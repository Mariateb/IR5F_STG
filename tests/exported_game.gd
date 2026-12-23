extends Node
# The first scene of the game that tests/check_export.py exports: plays every
# stage and card that an exported game finds, then opens the scenes. It says
# what it did in the log.

const FRAMES := 120        # of each script
const SCENE_FRAMES := 20
const SCENES := ["res://scenes/menu.tscn", "res://scenes/spell_test.tscn", "res://scenes/stage_player.tscn"]

# Counts every error, wherever it comes from
class Listener extends Logger:
	var errors := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _traces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			errors += 1

var listener := Listener.new()

func _ready() -> void:
	OS.add_logger(listener)
	print("CHECK core ", BulletManager.CORE_VERSION)
	print("CHECK folder ", "outside" if ScriptFolder.root != ScriptFolder.BUILT_IN else "inside")
	var menu: GDScript = load("res://scenes/menu.gd")
	for path in menu.list_stages():
		play(path, false)
	for path in SpellTest.list_cards():
		play(path, true)
	open_scenes.call_deferred()

func play(path: String, is_card: bool) -> void:
	var before := listener.errors
	var replay := Replay.new()
	replay.script_path = path
	replay.is_card = is_card
	var game := replay.make_game()
	var is_fine := replay.start_script(game)
	for n in FRAMES:
		game.step(PlayerState.IN_SHOT)
	print("CHECK %s %s" % ["played" if is_fine and listener.errors == before else "WRONG", ScriptFolder.built_in(path)])

func open_scenes() -> void:
	var tree := get_tree()
	reparent(tree.root)         # it stays while the scenes change
	tree.current_scene = null
	for scene in SCENES:
		var before := listener.errors
		tree.change_scene_to_file(scene)
		for n in SCENE_FRAMES:
			await tree.physics_frame
		var opened := tree.current_scene
		var is_open: bool = opened != null and opened.scene_file_path == scene
		print("CHECK %s %s" % ["opened" if is_open and listener.errors == before else "WRONG", scene])
	print("CHECK end, %d errors" % listener.errors)
	tree.quit(0 if listener.errors == 0 else 1)
