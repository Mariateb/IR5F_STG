extends RefCounted
# A file of tests: tests/run_tests.gd makes one and calls its test_ methods,
# with the cards to test.

const STG_DIR := "res://tests/stg"

var Scenario = load("res://tests/scenario.gd")
var runner: SceneTree   # run_tests.gd
var cards_dir := ""
var stages_dir := ""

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
