extends Node2D
class_name StagePlayer

# Plays a stage: loads the stage script, runs the game, draws it in the game
# screen (frame, field, score panel). Attach to a Node2D in a scene (e.g.
# stage_player.tscn) and set the stage in the inspector; one chosen in the menu
# (chosen_stage, chosen_start) is played instead, from its beginning. test.gd still works
# for testing a single spell card.
# Pause: Esc, F8 or the pause action (p1_pause) opens and closes it. The game
# and its sounds stop, a dim veil goes over the field, with PAUSED and a list:
# go on, play the stage again (with the edits made to its files), save a replay
# (Replay), change the options (OptionsPage), go back to the menu. R, S and Q play
# again, save and quit too, while paused or once it's over (not if the player
# moved an action there).
# The end (game over, stage clear, the end of a replay, or it couldn't be
# loaded): EndScreen, with what the player did (RunRecord) and the same list.
# After a game over, Continue goes on from there (PlayerRules.use_continue): the
# game waits while the list is open, and its score doesn't count anymore.
# Scores keeps the best score and the cards, if the stage is played as usual.
# With a replay chosen in the menu (chosen_replay), it's played instead, a
# stage or a card: focus held = faster. It stops if the game isn't the one that
# was recorded anymore.
# Music: the scripts choose it (play_music), or set `music` in the inspector to
# have one from the start. Looped, paused with the game.

const MENU := "res://scenes/menu.tscn"
const ASKING_CHOICES := "{shoot}: watch anyway    Q: menu"
const PAUSED_Y := 120.0     # px, the word
const PAUSE_ROW_Y := 190.0  # px, the first row under it
const NOTE_Y := 300.0      # px, what a replay has to say
const PAUSE_NOTE_Y := 330.0   # the same, under the pause menu's list
const END_NOTE_Y := 378.0  # the same, under the end screen's list
const END_WAIT := 60       # frames before the end screen's list: whoever is still shooting doesn't choose
const CHANGES := 8          # how many of what has changed are shown
const NEW_BEST := "NEW BEST"
const PRACTICE_LETTERS := 40   # a section's name is cut to this many
const MARK_Y := 428.0      # px, REPLAY
const FAST := 4            # frames of a replay in one, focus held
const KEPT_AFTER := 180    # frames still recorded once it's over
const CHOICES_Y := 250.0   # px from the field's top, ASKING_CHOICES

enum Row { RESUME, CONTINUE, RESTART, SAVE, OPTIONS, QUIT }   # of the pause menu and the end screen
const ROW_NAMES := { Row.RESUME: "Resume", Row.CONTINUE: "Continue", Row.RESTART: "Restart", Row.SAVE: "Save replay", Row.OPTIONS: "Options", Row.QUIT: "Quit to menu" }
const WATCH_AGAIN := "Watch again"         # Restart, for a replay
const RETRY := "Retry"                     # Restart, at the end

# Stage settings
@export_file("*.ir5f", "*.txt") var stage_path := "res://ecl/stages/misty_lake.ir5f"   # e.g. "res://ecl/stages/my_stage.txt"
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
var prefix := "p1_"
var finished := false
var failed := false
var paused := false
var pause_veil: ColorRect   # over the field while paused, with PAUSED and the list on it
var pause_list := MenuList.new()
var options := OptionsPage.new()   # over the list
var rows: Array[Row] = []   # of the list that's open
var end_screen := EndScreen.new()
var record := RunRecord.new()
var version := ""           # the stage's files, for the scores
var best_before := 0        # the best score when it started
var is_kept := false        # the scores were written
var is_best_kept := false   # the best score was, when the game stopped on a game over
var will_continue := false  # Continue was chosen: the next frame does it
var continues := 0          # the ones the game has used, as far as this scene has seen
var ignored := 0            # buttons (IN_*) that chose something in a menu: not for the game until they're released
var music_player: MusicPlayer
var choices: Label         # what the keys do while it asks
var replay := Replay.new() # the one being recorded, or watched
var is_watching := false
var is_asking := false     # the replay may not play the same: watch it anyway?
var note: Label            # what a replay has to say
var mark: Label            # REPLAY
var over_frames := 0       # since it ended

# Starts the stage
func _ready() -> void:
	Options.start()
	if chosen_stage != "":
		stage_path = chosen_stage
		start_section = ""   # it's one of the inspector's stage, and SetupPage chooses another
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
	ignored = PlayerInput.read(prefix) & (PlayerState.IN_SHOT | PlayerState.IN_BOMB)
	game = replay.make_game()   # compiles again: R picks up edits to the files
	if not is_watching:
		version = Scores.load_version(stage_path)
		best_before = Scores.load_file().best_score(stage_path, level, replay.character, shot_type)
	screen = GameScreen.new(game, FieldRenderer.for_game(game))
	add_child(screen)
	screen.shows_game_over = false   # EndScreen
	screen.hi_score = best_before
	sfx = SoundPlayer.new()
	add_child(sfx)

	screen.field_overlay.add_child(end_screen)
	pause_veil = ColorRect.new()
	pause_veil.color = Color(0, 0, 0, 0.45)
	pause_veil.size = Vector2(ScreenLayout.FIELD_SIZE)
	pause_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pause_text := Label.new()
	pause_text.text = "PAUSED"
	pause_text.position.y = PAUSED_Y
	pause_text.size.x = pause_veil.size.x
	pause_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_text.add_theme_font_override("font", UiFont.font())
	pause_text.add_theme_font_size_override("font_size", UiFont.LARGE)
	pause_text.add_theme_constant_override("outline_size", 6)
	pause_text.add_theme_color_override("font_outline_color", Color.BLACK)
	pause_veil.add_child(pause_text)
	pause_list.top = PAUSE_ROW_Y
	pause_veil.add_child(pause_list)
	options.visible = false
	pause_veil.add_child(options)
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
		show_line(note, "This replay can't be played:\n" + replay.error, END_NOTE_Y)
	elif not replay.start_script(game):
		failed = true
		# An exported game hides push_error: say it on screen instead of an empty field
		if not is_watching and game.enemies.stage_script == -1:
			push_error("Could not load the stage %s (see the errors above)" % stage_path)
			if not OS.has_feature("editor"):
				OS.alert("Could not load the stage %s.\nIf this is an exported game, check that ecl/stages/*.txt and *.ir5f are in the export preset's include_filter." % stage_path, "Stage missing")
		if is_watching:
			show_line(note, "This replay can't be played:\nits script has mistakes, or it changed", END_NOTE_Y)
	elif is_watching:
		var changes := replay.list_changes()
		is_asking = not changes.is_empty()
		if is_asking:
			if changes.size() > CHANGES:
				changes = changes.slice(0, CHANGES) + PackedStringArray(["...and %d more" % (changes.size() - CHANGES)])
			show_line(note, "This replay may not play the same:\n" + "\n".join(changes), NOTE_Y)
			show_line(choices, Options.with_keys(ASKING_CHOICES), CHOICES_Y)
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
	if options.visible:
		return
	if is_asking:
		if event.is_action_pressed(prefix + "shoot") or event.is_action_pressed("ui_accept"):
			is_asking = false
			show_line(note, "", NOTE_Y)
			show_line(choices, "", CHOICES_Y)
		elif event is InputEventKey and event.pressed and event.keycode == KEY_Q:
			get_tree().change_scene_to_file(MENU)
		return
	var pause_key: bool = event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.keycode == KEY_F8)
	if pause_key or (InputMap.has_action(prefix + "pause") and event.is_action_pressed(prefix + "pause")):
		if not has_ended():
			toggle_pause()
		get_viewport().set_input_as_handled()
	elif (paused or has_ended()) and event is InputEventKey and event.pressed and not event.echo and not Options.is_game_key(event):
		match event.keycode:
			KEY_R: do_row(Row.RESTART)
			KEY_S: do_row(Row.SAVE)
			KEY_Q: do_row(Row.QUIT)

# Uses the pause menu, or the end screen's list
func _process(_delta: float) -> void:
	if end_screen.list.visible and end_screen.list.read_keys() == MenuList.Pressed.PICK:
		do_row(rows[end_screen.list.chosen])
	if not paused:
		return
	if options.visible:
		options.read_keys()
		pause_list.visible = not options.visible
		return
	match pause_list.read_keys():
		MenuList.Pressed.PICK:
			do_row(rows[pause_list.chosen], PlayerState.IN_SHOT)
		MenuList.Pressed.BACK:
			if Input.is_action_just_pressed(prefix + "bomb"):   # Esc: _unhandled_input did it
				do_row(Row.RESUME, PlayerState.IN_BOMB)

# Does what a row says. button: what chose it (IN_*), the game won't see it
func do_row(row: Row, button := 0) -> void:
	match row:
		Row.RESUME:
			ignored |= button
			toggle_pause()
		Row.CONTINUE:
			will_continue = can_continue()
		Row.RESTART:
			get_tree().reload_current_scene()
		Row.SAVE:
			if can_save():
				save_replay()
		Row.OPTIONS:
			options.open()
			pause_list.visible = false
		Row.QUIT:
			get_tree().change_scene_to_file(MENU)

# Test for a stage that doesn't start at its beginning
func is_practice() -> bool:
	return replay.section != ""

# Test for a game that counts for the scores: the whole stage, started as usual
func is_counted() -> bool:
	return not is_watching and not failed and not is_practice() and replay.power == -1

# Test for a game over the player can come back from
func can_continue() -> bool:
	return not is_watching and not failed and not finished and game.player.can_continue()

# Writes the best score, once: with a continue it starts again from 0
func keep_best() -> void:
	if is_best_kept or is_kept or not is_counted():
		return
	is_best_kept = true
	var played := RunRecord.new()
	played.score = record.score
	Scores.add_stage(replay, played, version, true)

# After a continue: back to the game
func leave_end() -> void:
	continues = game.player.continues
	over_frames = 0
	end_screen.visible = false
	end_screen.list.visible = false
	ignored = PlayerInput.read(prefix) & (PlayerState.IN_SHOT | PlayerState.IN_BOMB) if not is_watching else 0
	show_line(note, "", NOTE_Y)
	record.resume(game)

# Writes the scores, once
func keep_scores() -> void:
	if is_kept or not is_counted():
		return
	is_kept = true
	var is_whole := has_ended() and not is_best_kept   # not one that's left before its end
	record.leave(game)
	Scores.add_stage(replay, record, version, is_whole)

func _exit_tree() -> void:
	keep_scores()

# Test for something to save
func can_save() -> bool:
	return not is_watching and not failed

# Opens a list on the rows there are
func show_rows(list: MenuList) -> void:
	rows = [Row.RESTART]
	if paused:
		rows.push_front(Row.RESUME)
	elif can_continue():
		rows.push_front(Row.CONTINUE)
	if can_save():
		rows.append(Row.SAVE)
	if paused:
		rows.append(Row.OPTIONS)
	rows.append(Row.QUIT)
	list.show_rows(rows.size(), row_text)

# One of them, as the list shows it
func row_text(k: int) -> Array:
	if rows[k] == Row.RESTART and (is_watching or not paused):
		return [WATCH_AGAIN if is_watching else RETRY, ""]
	if rows[k] == Row.CONTINUE:
		return [ROW_NAMES[Row.CONTINUE], "%d left" % (PlayerState.MAX_CONTINUES - game.player.continues)]
	return [ROW_NAMES[rows[k]], ""]

# What's held, for the game. Nothing once the end screen's list is there
func read_input() -> int:
	if end_screen.list.visible:
		return 0
	var held := PlayerInput.read(prefix)
	ignored &= held
	return held & ~ignored

# Saves what was played up to now
func save_replay() -> void:
	var path := replay.save(game)
	show_line(note, "Saved: " + path.get_file().get_basename() if path != "" else "Not saved: " + replay.error, END_NOTE_Y if has_ended() else PAUSE_NOTE_Y)

# Test for a game that ended. A replay goes on a little after that
func has_ended() -> bool:
	return is_over() or not game.player.is_playing() or game.enemies.stage_finished()

# Test for a game with nothing left to play
func is_over() -> bool:
	if failed or finished:
		return true
	return replay.is_over() if is_watching else not game.player.is_playing()

# Pauses
func toggle_pause() -> void:
	paused = not paused
	pause_veil.visible = paused
	if paused:
		show_rows(pause_list)
	if not paused and not is_watching:
		show_line(note, "", NOTE_Y)
	sfx.set_paused(paused)
	music_player.set_paused(paused)

# Simulates and draws one frame
func _physics_process(_delta: float) -> void:
	if paused or is_asking:
		return
	if is_watching:
		watch_frames(FAST if PlayerInput.read(prefix) & PlayerState.IN_FOCUS else 1)
	else:
		if end_screen.list.visible and can_continue() and not will_continue:   # it waits for a choice
			keep_best()
			screen.refresh()
			return
		var input := PlayerState.IN_CONTINUE if will_continue else read_input()
		will_continue = false
		play_frame(input)
		if not failed:
			finished = finished or game.enemies.stage_finished()
			replay.add(input, game)
			if over_frames == KEPT_AFTER:
				replay.close(game)
				keep_scores()
	screen.refresh()
	if has_ended():
		show_end()

# Simulates one frame
func play_frame(input: int) -> void:
	game.step(input)
	if game.player.continues > continues:
		leave_end()
	sfx.play(game.enemies.sounds, game.enemies.sound_settings)
	music_player.follow(game.enemies)
	if over_frames < KEPT_AFTER:
		record.follow(game)
	over_frames += int(has_ended())

# Plays the next frames of the replay, until it ends or it isn't the same game
func watch_frames(count: int) -> void:
	for k in count:
		if is_over():
			over_frames += 1
			return
		play_frame(replay.next_input())
		if not replay.check(game):
			finished = true
			show_line(note, "It stops here, at %s:\nthis isn't the game that was recorded" % time_text(replay.watched), END_NOTE_Y)
			return
		if k < count - 1:
			screen.field.effects.update()   # it looks at each frame

# 3700 frames -> "1:01"
@warning_ignore("integer_division")
static func time_text(frames: int) -> String:
	return "%d:%02d" % [frames / 3600, frames / 60 % 60]

# Shows how it ended, then the list
func show_end() -> void:
	if not end_screen.visible:
		record.close()
		var about := "PRACTICE: " + MenuList.cut(replay.section, PRACTICE_LETTERS) if is_practice() else ""
		if failed:
			end_screen.open("CAN'T PLAY", EndScreen.LOST, null, about)
		elif not game.player.is_playing():
			end_screen.open("GAME OVER", EndScreen.LOST, record, about)
		elif game.enemies.stage_finished():
			end_screen.open("STAGE CLEAR", EndScreen.CLEAR, record, about)
		else:
			end_screen.open("REPLAY OVER", MenuList.TEXT, record, about)
	if over_frames <= KEPT_AFTER:   # the score still goes up
		if is_counted() and continues == 0 and record.score > best_before:
			end_screen.about = NEW_BEST
		end_screen.queue_redraw()
	if over_frames >= END_WAIT and is_over() and not end_screen.list.visible:
		end_screen.list.visible = true
		show_rows(end_screen.list)
