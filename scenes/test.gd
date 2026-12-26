extends Node2D

# Test scene: runs a stage script (STAGE_PATH: the background, the enemies)
# and/or one spell card (SCRIPT_PATH) on a boss. "" turns either off:
#   a whole stage:       STAGE_PATH = the stage,  SCRIPT_PATH = ""
#   a card to test:      SCRIPT_PATH = the card,  STAGE_PATH = "" (or a
#                        stage that only sets a background, like pillar_hall.ir5f)
# All the drawing is done by FieldRenderer, the same as in stage_player.gd.

const SCRIPT_PATH := ""   # e.g. "res://ecl/cards/my_card.ir5f"
const STAGE_PATH := ""     # e.g. "res://ecl/stages/my_stage.ir5f"

var game: GameState               # the whole simulation (see game_state.gd)
var player: PlayerState            # shortcuts into it
var bullet_manager: BulletManager
var enemy_manager: EnemyManager
var field: FieldRenderer
var screen: GameScreen             # the frame, the field and the side panel
var hud: Label
var sfx: SoundPlayer
var music_player: MusicPlayer
var prefix := "p1_"

var paused := false   # toggled by the pause action (p1_pause)

# Starts the test scene
func _ready() -> void:
	Options.start()
	game = GameState.new()
	player = game.player
	bullet_manager = game.bullets
	enemy_manager = game.enemies
	player.x_pos = 192 * GameBoard.UNIT
	player.y_pos = 400 * GameBoard.UNIT

	# The playing field (background, lasers, enemies, bullets, player, items,
	# screen effects) inside the screen frame, with the score panel
	field = FieldRenderer.for_game(game)
	screen = GameScreen.new(game, field)
	add_child(screen)

	# Plays the sounds the scripts ask for (SFX)
	sfx = SoundPlayer.new()
	add_child(sfx)
	music_player = MusicPlayer.new()
	add_child(music_player)

	# In the panel's logo box: bullet count, spell card name and timer
	var box := ScreenLayout.info_box()
	var shade := ColorRect.new()   # dark backing, so the text reads over the screen art
	shade.color = GameScreen.PANEL_SHADE
	shade.position = Vector2(box.position)
	shade.size = Vector2(box.size)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	# Small debug text: everything fits in the box
	hud = Label.new()
	hud.position = Vector2(box.position) + Vector2(6, 6)
	hud.scale = Vector2.ONE * GameScreen.DEBUG_TEXT_SCALE
	hud.size = (Vector2(box.size) - Vector2(12, 12)) / GameScreen.DEBUG_TEXT_SCALE
	hud.clip_text = true
	hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # the info box is narrow
	hud.add_theme_font_override("font", UiFont.font())
	hud.add_theme_font_size_override("font_size", UiFont.SMALL)
	# Black border around the letters, so they stay readable over bullets
	hud.add_theme_constant_override("outline_size", 4)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(hud)

	if STAGE_PATH != "" and not enemy_manager.start_stage(STAGE_PATH):
		push_error("Could not load %s" % STAGE_PATH)

	if SCRIPT_PATH == "":
		return
	var script_id := ECLParser.load_ecl(SCRIPT_PATH)
	if script_id == -1:
		push_error("Could not load %s" % SCRIPT_PATH)
		return
	var boss := enemy_manager.spawn(Vector2i(192 * GameBoard.UNIT, -32 * GameBoard.UNIT), 500, Math.DOWN, 10 * GameBoard.UNIT, 0, true)
	enemy_manager.set_ecl_script(boss, script_id)

# Handles the keys
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(prefix + "pause"):
		paused = not paused
		sfx.set_paused(paused)
		music_player.set_paused(paused)
		update_hud()
	elif event.is_action_pressed(prefix + "render"):
		# Switches the new look (antialiasing + merged cores) on or off, for
		# bullets and lasers
		RenderSettings.shared.set_new_look(not RenderSettings.shared.is_new_look())
		update_hud()

# Simulates and draws one frame
func _physics_process(_delta: float) -> void:
	if paused:
		return
	game.step(PlayerInput.read(prefix))
	sfx.play(enemy_manager.sounds, enemy_manager.sound_settings)
	music_player.follow(enemy_manager)
	screen.refresh()
	update_hud()

# Updates the HUD
func update_hud() -> void:
	var e := enemy_manager
	var stats := "%d bullets" % bullet_manager.is_used.count(1)   # FPS: GameScreen, bottom right
	if paused:
		stats = "PAUSED   %d bullets" % bullet_manager.is_used.count(1)
	stats += "\nrender: %s" % ("new" if RenderSettings.shared.is_new_look() else "old")
	for c in EnemyState.MAX_CARDS:
		if e.spell_active[c]:
			stats += "\n" + e.spell_name[c] + ("\n%.2f" % (e.spell_timer[c] / 60.0) if e.spell_frames[c] > 0 else "")
	hud.text = stats
