extends GameState
# A test game: one card on a boss (spawned above the field), and a player that
# moves left and right on its own (integer math only, so it plays the same on
# every machine). play() = one frame.
# play() places the player and never lets it play (the card tests); with
# play_player() it plays by the rules instead, with scripted buttons:
# moving, shooting, focusing, bombing (the player test).

# A test game running a card
static func create(card_path: String, use_core: bool = true) -> GameState:
	var id := ECLParser.load_ecl(card_path)
	if id == -1:
		return null
	var game: GameState = load("res://tests/scenario.gd").new(12345)
	game.bullets.use_core = use_core
	game.lasers.use_core = use_core
	var boss: int = game.enemies.spawn(Vector2i(192 * 256, -32 * 256), 1000, 0, 32 * 256, 0, true)
	game.enemies.set_ecl_script(boss, id)
	return game

# Moves the test player
func move_player() -> void:
	var t := frame % 320
	var x := 112 + (t if t < 160 else 320 - t)
	player.x_pos = x * GameBoard.UNIT
	player.y_pos = 400 * GameBoard.UNIT

# Simulates one frame without the player
func play() -> void:
	move_player()
	advance()

# Simulates one frame with the player
func play_player() -> void:
	step(scripted_input(frame))

# Scripted buttons for a frame
static func scripted_input(f: int) -> int:
	var input := PlayerState.IN_SHOT
	input |= PlayerState.IN_LEFT if (f / 90) % 2 == 0 else PlayerState.IN_RIGHT
	if f % 140 < 20:
		input |= PlayerState.IN_UP if (f / 140) % 2 == 0 else PlayerState.IN_DOWN
	if f % 300 >= 120:
		input |= PlayerState.IN_FOCUS
	if f % 500 == 250:
		input |= PlayerState.IN_BOMB
	return input

# A test game running a stage
static func create_stage(stage_path: String) -> GameState:
	var game: GameState = load("res://tests/scenario.gd").new(12345)
	if not game.enemies.start_stage(stage_path):
		return null
	return game
