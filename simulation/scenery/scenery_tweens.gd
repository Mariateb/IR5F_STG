extends RefCounted
class_name SceneryTweens

# ---------------------------------------------------------------------------
# Things of the background with settings that change little by little: the
# planes (SceneryPlanes) and the objects (SceneryObjects). Each thing has
# `stride` values in a row in `value`. Integers only: it's game state.
# ---------------------------------------------------------------------------

var stride := 0                         # values per thing
var value := PackedInt32Array()
var tween_from := PackedInt32Array()
var tween_to := PackedInt32Array()
var tween_elapsed := PackedInt32Array()
var tween_total := PackedInt32Array()
var tween_ease := PackedInt32Array()
var is_changing := PackedByteArray()

# Makes room for the values
func make_values(things: int, per_thing: int) -> void:
	stride = per_thing
	for a in [value, tween_from, tween_to, tween_elapsed, tween_total, tween_ease, is_changing]:
		a.resize(things * per_thing)

# Gives a thing its first values: nothing is changing
func reset_values(i: int, first: Array) -> void:
	for p in stride:
		value[i * stride + p] = first[p]
		is_changing[i * stride + p] = 0

# Changes a value over some frames (0: at once)
func change_value(i: int, p: int, target: int, frames: int, easing: int) -> void:
	var at := i * stride + p
	if frames <= 0:
		is_changing[at] = 0
		value[at] = target
		finish(i, p)
		return
	tween_from[at] = value[at]
	tween_to[at] = target
	tween_elapsed[at] = 0
	tween_total[at] = frames
	tween_ease[at] = easing
	is_changing[at] = 1

# Stops every change of a thing that's gone
func stop_changes(i: int) -> void:
	for p in stride:
		is_changing[i * stride + p] = 0

@warning_ignore("integer_division")
# Moves every change on by one frame
func step_values() -> void:
	var at := is_changing.find(1)
	while at != -1:
		tween_elapsed[at] += 1
		if tween_elapsed[at] >= tween_total[at]:
			value[at] = tween_to[at]
			is_changing[at] = 0
			finish(at / stride, at % stride)
		else:
			var progress := Math.easing(tween_elapsed[at], tween_total[at], tween_ease[at])
			value[at] = tween_from[at] + (tween_to[at] - tween_from[at]) * progress / GameBoard.TRIG_SCALE
		at = is_changing.find(1, at + 1)

# End of a change
func finish(_i: int, _p: int) -> void:
	pass
