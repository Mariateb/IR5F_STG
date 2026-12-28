extends RefCounted
# A file of tests: tests/run_tests.gd makes one and calls its test_ methods,
# with the cards to test.

const STG_DIR := "res://tests/stg"

var Scenario = load("res://tests/scenario.gd")
var runner: SceneTree   # run_tests.gd
var cards_dir := ""
var stages_dir := ""
const TEST_STAGES := "res://tests/stages"   # bigger ones, only to test with

# Every stage to test: the ones of the game (or of --stages), and those
func stage_files() -> PackedStringArray:
	var found := PackedStringArray()
	for folder: String in [stages_dir, TEST_STAGES]:
		if DirAccess.dir_exists_absolute(folder):
			for f in DirAccess.get_files_at(folder):
				if ECLParser.is_script_file(f):
					found.append(folder + "/" + f)
	return found

func _init(p_runner: SceneTree) -> void:
	runner = p_runner
	cards_dir = runner.cards_dir
	stages_dir = runner.stages_dir

# Records a failure
func fail(message: String) -> void:
	runner.fail(message)

# Number of frames (less with --quick)
func frames(full: int) -> int:
	return runner.frames(full)
