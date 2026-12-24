extends Node2D
class_name StagePlayer

# Plays a stage: loads the stage script, runs the game, draws it in the game
# screen (frame, field, score panel). Attach to a Node2D in a scene (e.g.
# stage_player.tscn) and set the stage in the inspector; one chosen in the menu
# (chosen_stage, chosen_start) is played instead, from its beginning. test.gd still works
# for testing a single spell card.
# Pause: Esc, F8 or the pause action (p1_pause). It only pauses: the game
# and its sounds stop, a dim veil and PAUSED go over the field.
# While paused, or once it's over (game over, stage clear, or it couldn't be
# loaded): R plays the stage again, with the edits made to its files, Q goes
# back to the menu, S saves a replay (Replay).
# With a replay chosen in the menu (chosen_replay), it's played instead, a
# stage or a card: focus held = faster. It stops if the game isn't the one that
# was recorded anymore.
# Music: the scripts choose it (play_music), or set `music` in the inspector to
# have one from the start. Looped, paused with the game.

const MENU := "res://scenes/menu.tscn"
const CHOICES := "R: play again    S: save replay    Q: menu"
const FAILED_CHOICES := "R: play again    Q: menu"
const WATCHING_CHOICES := "R: watch again    Q: menu"
const ASKING_CHOICES := "Z: watch anyway    Q: menu"
const NOTE_Y := 300.0      # px, what a replay has to say
const CHANGES := 8          # how many of what has changed are shown
const MARK_Y := 428.0      # px, REPLAY
const FAST := 4            # frames of a replay in one, focus held
const KEPT_AFTER := 180    # frames still recorded once it's over
const CHOICES_Y := 250.0   # px from the field's top, under PAUSED and GAME OVER

# Stage settings
@export_file("*.ir5f", "*.txt") var stage_path := "res://ecl/stages/feature_demo.ir5f"   # e.g. "res://ecl/stages/my_stage.txt"
@export_range(0, 3) var level := 1          # difficulty, $LVL in scripts
@export var random_seed := 12345
@export var character := Character.DEFAULT_ID   # the character's file in res://character/, without .json
@export var shot_type := 0                       # which of its shot_types, from 0
@export var start_section := ""              # start at this section("...") of the stage, "" = its beginning
@export var full_power := false              # start at full power (the boss fight tests)
@export var music: AudioStream               # played from the start, until the script plays another
@export_range(-40.0, 6.0) var music_volume_db := -8.0

static var chosen_stage := ""   # the stage chosen in the menu, "" = stage_path
static var chosen_start := {}   # how to play it (SetupPage): values for the settings above, {} = the inspector's
static var chosen_replay := ""  # the replay chosen in the menu, "" = none

var game: GameState
var screen: GameScreen
var sfx: SoundPlayer
var hud: Label
var prefix := "p1_"
var finished := false
var failed := false
var paused := false
var pause_veil: ColorRect   # over the field while paused, with PAUSED on it
var music_player: MusicPlayer
var choices: Label         # what the keys do while paused, or once it's over
var replay := Replay.new() # the one being recorded, or watched
var is_watching := false
var is_asking := false     # the replay may not play the same: watch it anyway?
var note: Label            # what a replay has to say
var mark: Label            # REPLAY
var over_frames := 0       # since it's over

# Starts the stage
func _ready() -> void:
	if chosen_stage != "":
		stage_path = chosen_stage
		start_section = ""   # it's one of the inspector's stage
		for setting: String in chosen_start:
			set(setting, chosen_start[setting])
	is_watching = chosen_replay != ""
	if is_watching:
		replay = Replay.load_file(chosen_replay)
	else:
		replay.script_path = stage_path
		replay.section = start_section
		replay.random_seed = random_seed
		replay.level = level
		replay.character = character
		replay.shot_type = shot_type
		replay.power = PlayerState.MAX_POWER if full_power else -1
	game = replay.make_game()   # compiles again: R picks up edits to the files
	screen = GameScreen.new(game, FieldRenderer.for_game(game))
	add_child(screen)
	sfx = SoundPlayer.new()
	add_child(sfx)

	# Over the field (and its darkness): STAGE CLEAR or a load error
	hud = Label.new()
	hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.size = Vector2(GameBoard.FIELD_WIDTH / float(GameBoard.UNIT) - 8, 40)
	hud.position = Vector2(0, 12)
	hud.add_theme_font_override("font", UiFont.font())
	hud.add_theme_font_size_override("font_size", UiFont.SMALL)
	hud.add_theme_constant_override("outline_size", 4)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	screen.field_overlay.add_child(hud)

	pause_veil = ColorRect.new()
	pause_veil.color = Color(0, 0, 0, 0.45)
	pause_veil.size = Vector2(ScreenLayout.FIELD_SIZE)
	pause_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pause_text := Label.new()
	pause_text.text = "PAUSED"
	pause_text.size = pause_veil.size
	pause_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pause_text.add_theme_font_override("font", UiFont.font())
	pause_text.add_theme_font_size_override("font_size", UiFont.LARGE)
	pause_text.add_theme_constant_override("outline_size", 6)
	pause_text.add_theme_color_override("font_outline_color", Color.BLACK)
	pause_veil.add_child(pause_text)
	pause_veil.visible = false
	screen.field_overlay.add_child(pause_veil)

	choices = make_line()
	note = make_line()
	mark = make_line()

	music_player = MusicPlayer.new()
	music_player.volume_db = music_volume_db
	add_child(music_player)
	if music != null and not is_watching:
		music_player.play_stream(music)

	screen.field_overlay.add_child(ScriptErrors.new())
	if replay.error != "":   # its file was fine in the menu
		failed = true
		show_line(note, "This replay can't be played:\n" + replay.error, NOTE_Y)
	elif not replay.start_script(game):
		failed = true
		# An exported game hides push_error: say it on screen instead of an empty field
		if not is_watching and game.enemies.stage_script == -1:
			push_error("Could not load the stage %s (see the errors above)" % stage_path)
			if not OS.has_feature("editor"):
				OS.alert("Could not load the stage %s.\nIf this is an exported game, check that ecl/stages/*.txt and *.ir5f are in the export preset's include_filter." % stage_path, "Stage missing")
		if is_watching:
			show_line(note, "This replay can't be played:\nits script has mistakes, or it changed", NOTE_Y)
	elif is_watching:
		var changes := replay.list_changes()
		is_asking = not changes.is_empty()
		if is_asking:
			if changes.size() > CHANGES:
				changes = changes.slice(0, CHANGES) + PackedStringArray(["...and %d more" % (changes.size() - CHANGES)])
			show_line(note, "This replay may not play the same:\n" + "\n".join(changes), NOTE_Y)
			show_line(choices, ASKING_CHOICES, CHOICES_Y)
	show_line(mark, "REPLAY" if is_watching else "", MARK_Y)

# A line over the field, on dark: it reads over a bubble
func make_line() -> Label:
	var line := Label.new()
	line.add_theme_font_override("font", UiFont.font())
	line.add_theme_font_size_override("font_size", UiFont.SMALL)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var back := StyleBoxFlat.new()
	back.bg_color = ScriptErrors.BACK
	back.set_content_margin_all(6)
	line.add_theme_stylebox_override("normal", back)
	line.visible = false
	screen.field_overlay.add_child(line)
	return line

# Writes a line, centered. "" hides it
func show_line(line: Label, text: String, y: float) -> void:
	line.visible = text != ""
	if line.text != text:
		line.text = text
		line.reset_size()
		line.position = Vector2(roundf((pause_veil.size.x - line.size.x) / 2.0), y)

# Handles the pause keys
func _unhandled_input(event: InputEvent) -> void:
	if is_asking:
		if event.is_action_pressed(prefix + "shoot") or event.is_action_pressed("ui_accept"):
			is_asking = false
			show_line(note, "", NOTE_Y)
		elif event is InputEventKey and event.pressed and event.keycode == KEY_Q:
			get_tree().change_scene_to_file(MENU)
		return
	var pause_key: bool = event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.keycode == KEY_F8)
	if pause_key or (InputMap.has_action(prefix + "pause") and event.is_action_pressed(prefix + "pause")):
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif choices.visible and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			get_tree().reload_current_scene()
		elif event.keycode == KEY_S and not is_watching and not failed:
			save_replay()
		elif event.keycode == KEY_Q:
			get_tree().change_scene_to_file(MENU)

# Saves what was played up to now
func save_replay() -> void:
	var path := replay.save(game)
	show_line(note, "Saved: " + path.get_file().get_basename() if path != "" else "Not saved: " + replay.error, NOTE_Y)

# Test for a game with nothing left to play
func is_over() -> bool:
	if failed or finished:
		return true
	return replay.is_over() if is_watching else not game.player.is_playing()

# Pauses
func toggle_pause() -> void:
	paused = not paused
	pause_veil.visible = paused
	if not paused and not is_watching:
		show_line(note, "", NOTE_Y)
	update_hud()
	sfx.set_paused(paused)
	music_player.set_paused(paused)

# Simulates and draws one frame
func _physics_process(_delta: float) -> void:
	if paused or is_asking:
		return
	if is_watching:
		watch_frames(FAST if PlayerInput.read(prefix) & PlayerState.IN_FOCUS else 1)
	else:
		var input := PlayerInput.read(prefix)
		play_frame(input)
		if not failed:
			replay.add(input, game)
			finished = finished or game.enemies.stage_finished()
			over_frames += int(is_over())
			if over_frames == KEPT_AFTER:
				replay.close(game)
	screen.refresh()
	update_hud()

# Simulates one frame
func play_frame(input: int) -> void:
	game.step(input)
	sfx.play(game.enemies.sounds, game.enemies.sound_settings)
	music_player.follow(game.enemies)

# Plays the next frames of the replay, until it ends or it isn't the same game
func watch_frames(count: int) -> void:
	for k in count:
		if is_over():
			return
		play_frame(replay.next_input())
		if not replay.check(game):
			finished = true
			show_line(note, "It stops here, at %s:\nthis isn't the game that was recorded" % time_text(replay.watched), NOTE_Y)
			return
		if k < count - 1:
			screen.field.effects.update()   # it looks at each frame

# 3700 frames -> "1:01"
@warning_ignore("integer_division")
static func time_text(frames: int) -> String:
	return "%d:%02d" % [frames / 3600, frames / 60 % 60]

# Updates the overlay text
func update_hud() -> void:
	var keys := WATCHING_CHOICES if is_watching else (FAILED_CHOICES if failed else CHOICES)
	show_line(choices, keys if paused or is_over() else "", CHOICES_Y)
	if is_watching:
		hud.text = "REPLAY OVER" if is_over() else ""
	elif failed:
		hud.text = "Stage failed to load"
	elif finished:
		hud.text = "STAGE CLEAR"
	else:
		hud.text = ""   # the timer and the card's name: drawn by GameScreen
