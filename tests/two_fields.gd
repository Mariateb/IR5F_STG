extends Node2D
# (FOR TESTING) How fast two games at once run, side by side, as in a versus
# match. Open tests/two_fields.tscn and press F6: it plays the same moment of a
# stage in each setup below, as fast as it can (no vsync), then shows the times.
# Esc closes it. Without a window (only the scripts' times mean something):
#
#   godot --headless res://tests/two_fields.tscn
#
# "Going back" is the worst of rollback netplay: every frame, each game goes
# back that many frames and plays them again.

const STAGE := "res://ecl/stages/night_storm.ir5f"
const SECTION := "squall"
const WARM_UP := 90      # frames played before measuring, in each setup
const FRAMES := 400      # frames measured
const SCREEN := Vector2i(816, 480)
const FIELD_X := [16, 416]
const FRAME_TIME := 1000.0 / 60.0

# name, fields, frames gone back, all of the effects
const SETUPS := [
	["One field", 1, 0, true],
	["Two fields", 2, 0, true],
	["Two fields, no effects", 2, 0, false],
	["Two fields, going back 3", 2, 3, true],
	["Two fields, going back 7", 2, 7, true],
	["Going back 7, no effects", 2, 7, false],
]

var games: Array[GameState] = []
var views: Array[FieldView] = []
var starts := []             # each game at the start of the moment
var kept := [[], []]         # each game's last states, the oldest first
var text := Label.new()
var lines := PackedStringArray()
var ended := 0               # hash of the first game after a setup: the same after each
var modes := {}              # viewports of the hidden field -> how they were updated
var measured := []           # viewports whose time on the graphics card is measured

func _ready() -> void:
	get_window().content_scale_size = SCREEN
	get_window().size = SCREEN * 3 / 2
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for k in 2:
		var game := GameState.new(k + 1)
		game.enemies.start_stage(STAGE)
		game.skip_to(SECTION)
		game.player.never_hit = true
		game.player.power = PlayerState.MAX_POWER
		games.append(game)
		starts.append(game.snapshot())
		var view := FieldView.new(FieldRenderer.for_game(game))
		view.position = Vector2(FIELD_X[k], 16)
		views.append(view)
		add_child(view)
	text.add_theme_font_override("font", UiFont.font())
	text.add_theme_font_size_override("font_size", UiFont.SMALL)
	text.add_theme_constant_override("outline_size", 4)
	text.add_theme_color_override("font_outline_color", Color.BLACK)
	text.position = Vector2(24, 24)
	add_child(text)
	measured = [get_viewport().get_viewport_rid()]
	for viewport in find_children("*", "SubViewport", true, false):
		measured.append(viewport.get_viewport_rid())
	for id: RID in measured:
		RenderingServer.viewport_set_measure_render_time(id, true)
	write("%s, BulletCore version %d" % [RenderingServer.get_video_adapter_name(), BulletManager.CORE_VERSION])
	write("%-26s %5s %7s %7s | %6s %6s %6s" % ["ms a frame", "fps", "middle", "slow 1%", "games", "draw", "card"])
	for setup: Array in SETUPS:
		await measure(setup)
	RenderSettings.shared.set_effects(RenderSettings.Effects.ALL)
	write("middle, slow 1%%: whole frames, 60 fps needs %.1f. games, draw: scripts. card: graphics card" % FRAME_TIME)
	if DisplayServer.get_name() == "headless":
		get_tree().quit()
	else:
		write("Esc: close")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()

func write(line: String) -> void:
	print(line)
	lines.append(line)
	text.text = "\n".join(lines)

# Plays the moment in one setup, and writes its line
func measure(setup: Array) -> void:
	var fields: int = setup[1]
	RenderSettings.shared.set_effects(RenderSettings.Effects.ALL if setup[3] else RenderSettings.Effects.NONE)
	for k in 2:
		games[k].restore(starts[k])
		kept[k].clear()
		show_field(k, k < fields)
	var whole := PackedFloat32Array()
	var playing := 0
	var drawing := 0
	var card := 0.0
	var last := Time.get_ticks_usec()
	for f in WARM_UP + FRAMES:
		var a := Time.get_ticks_usec()
		for k in fields:
			play(k, f, setup[2])
		var b := Time.get_ticks_usec()
		for k in fields:
			views[k].field.refresh()
		var c := Time.get_ticks_usec()
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if f >= WARM_UP:
			whole.append((now - last) / 1000.0)
			playing += b - a
			drawing += c - b
			for id: RID in measured:
				card += RenderingServer.viewport_get_measured_render_time_gpu(id)
		last = now
	whole.sort()
	var hash_now := games[0].state_hash()
	if ended != 0 and hash_now != ended:
		write("WRONG: the game didn't end like in the setup before")
	ended = hash_now
	@warning_ignore("integer_division")
	var middle := whole[FRAMES / 2]
	write("%-26s %5d %7.1f %7.1f | %6.1f %6.1f %6.1f" % [setup[0], roundi(1000.0 / middle), middle, whole[int(FRAMES * 0.99)],
			playing / 1000.0 / FRAMES, drawing / 1000.0 / FRAMES, card / FRAMES])

# A hidden field isn't drawn at all: its images stop too
func show_field(k: int, is_shown: bool) -> void:
	views[k].visible = is_shown
	for viewport: SubViewport in views[k].find_children("*", "SubViewport", true, false):
		if not is_shown and not modes.has(viewport):
			modes[viewport] = viewport.render_target_update_mode
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		elif is_shown and modes.has(viewport):
			viewport.render_target_update_mode = modes[viewport]
			modes.erase(viewport)

# One frame of a game; before it, goes back and plays `back` frames again
func play(k: int, f: int, back: int) -> void:
	var game := games[k]
	if back > 0 and kept[k].size() == back:
		game.restore(kept[k].pop_front())
		kept[k].clear()
		for again in range(back, 0, -1):
			kept[k].append(game.snapshot())
			game.step(input_at(k, f - again))
		kept[k].pop_front()
	if back > 0:
		kept[k].append(game.snapshot())
	game.step(input_at(k, f))

@warning_ignore("integer_division")
# They shoot, and go left and right, not together
func input_at(k: int, f: int) -> int:
	return PlayerState.IN_SHOT | (PlayerState.IN_LEFT if (f / 40 + k) % 2 == 0 else PlayerState.IN_RIGHT)
