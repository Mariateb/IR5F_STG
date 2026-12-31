extends RefCounted
class_name GameState

# ---------------------------------------------------------------------------
# The whole simulation of one game, in one object: the player (its shots, the
# items, lives and score), the enemies and their scripts, the bullets, the
# lasers and the stage background. Everything that decides what
# happens next is in here, and nothing else is: rendering only reads it.
#
#   var game := GameState.new(seed)   # the default character, or:
#   var game := GameState.new(seed, PlayerState.new(Character.load_id("reimu", 1)))
#   game.enemies.start_stage("res://ecl/stages/my_stage.txt")
#   ...every frame:
#   game.step(input)            # one frame of the game (input: PlayerState.IN_* bits)
#
#   var saved := game.snapshot()   # the complete state, as data
#   game.restore(saved)            # back to exactly that frame
#   game.state_hash()              # one number for the whole state (desync checks)
#
# That is what rollback netplay and replays are built on:
#   - replay: the seed, the character and shot type, and the input of every frame; play
#     them back with step() (Replay does it, and keeps it in a file)
#   - rollback: when a late input arrives, restore() the frame it belongs to,
#     then step() again up to now with the corrected inputs
#   - desync check: both players compare state_hash() now and then
#
# A snapshot only works in the run of the game that made it: it holds the
# numbers of the scripts, which depend on the order they were loaded in. The
# hash doesn't.
#
# Saving has to be cheap: rollback does it every frame, and again for each frame
# it plays again. So the names of the variables are sorted by kind once
# (saved_names), and the arrays of the bullets are only saved up to the highest
# slot used so far. Every array is duplicated: compound assignments like
# `age[i] += 1` write straight into a packed array that isn't.
# ---------------------------------------------------------------------------

# Script variables that are NOT game state, in any part: settings, caches,
# per-frame output. A new variable of a part is game state unless named here
# (it then changes every state hash: re-record the golden files)
const NOT_STATE := ["use_core", "deferred", "group_members", "sounds", "sound_settings", "prints", "drawings", "kills", "cards_ended", "spawn_effects_used", "actions", "cur_code", "shape_samples", "fired", "fired_from", "cleared", "explosions", "bursts", "bullet_hits", "is_between", "slots_used"]

# Left out of the hash as long as they're all 0, so a game without them has the
# hash it always had
const HASHED_IF_USED := ["ghost"]

var player: PlayerState
var bullets: BulletManager
var enemies: EnemyManager
var lasers: LaserManager
var scenery: SceneryState   # the stage background (G instructions)
var shots: PlayerShots      # the player's shots
var items: Items
var rules: PlayerRules      # shooting, getting hit, bombs, items, score
var speed: GameSpeed        # slow motion
var frame := 0

# Builds the game state. Same seed (and inputs) = same game; p_player: an
# existing PlayerState to use (default: a new one)
func _init(p_seed: int = 1, p_player: PlayerState = null) -> void:
	player = p_player if p_player != null else PlayerState.new()
	bullets = BulletManager.new(player)
	enemies = EnemyManager.new(bullets, player, p_seed)
	lasers = enemies.lasers
	scenery = SceneryState.new()
	enemies.scenery = scenery
	shots = PlayerShots.new()
	items = Items.new()
	rules = PlayerRules.new(player, shots, items, enemies)
	speed = GameSpeed.new()
	enemies.game_speed = speed

# Simulates one frame of the game
func step(input: int) -> void:
	if input & PlayerState.IN_CONTINUE:
		rules.use_continue()
		input &= ~PlayerState.IN_CONTINUE
	if not speed.is_normal():
		if enemies.is_used[speed.owner] == 0 or enemies.generation[speed.owner] != speed.owner_gen:
			speed.reset()
		elif enemies.dialogue.stops_game():   # they talk at normal speed
			speed.wait_for_dialogue(input)
		elif not speed.next_frame(input):
			step_between(input)
			return
		elif not speed.spares_player:   # keys pressed on a skipped frame count now
			player.input &= ~speed.pressed
			input |= speed.pressed
	if enemies.is_player_stopped():
		player.read_input(input)   # only notes the buttons
		shots.fired = 0
	else:
		player.step(input)
		enemies.move_player()
		enemies.terrain.step(self)
		rules.before()
	advance()
	rules.after()
	speed.pressed = 0
	if enemies.next_stage != -1:
		change_stage(enemies.next_stage, enemies.next_section)

# A frame of slow motion the world skips: only the player goes on, if it's spared
func step_between(input: int) -> void:
	enemies.start_frame()
	if speed.spares_player and not enemies.is_player_stopped():
		player.step(input)
		enemies.terrain.follow_player(self)
		rules.before()
		rules.after()
	else:
		rules.clear_output()
	frame += 1

# Another stage starts, or this one again from one of its sections: everything
# is as in a new game, but the player, the kept values and the random numbers
func change_stage(script: int, section: String) -> void:
	var new_game := GameState.new()
	var stays := { "level": enemies.level, "kept": enemies.kept, "rng_state": enemies.rng_state }
	var music_serial := enemies.music_serial
	var new_parts := new_game.parts()
	var all := parts()
	for k in all.size():
		if all[k] != player:
			load_object(all[k], save_object(new_parts[k]))
	for name in stays:
		enemies.set(name, stays[name])
	if music_serial > 0:
		enemies.music_serial = music_serial + 1   # the music stops, until the stage plays some
	player.forget_stage()
	enemies.start_stage_script(script)
	if section != "":
		skip_to(section)

# Plays the stage in fast forward up to one of its sections (section("boss")):
# what the stage does is done (background, music, variables), but nobody comes
# in and nothing is fired. Right after start_stage. False if it isn't reached
const SKIP_LIMIT := 60 * 60 * 30   # frames
@warning_ignore("integer_division")
func skip_to(section: String) -> bool:
	if enemies.stage_script == -1:
		push_error("ECL: skip_to: no stage was started")
		return false
	if not section in ECLScripts.script_sections[enemies.stage_script / ECLScripts.SCRIPT_SHIFT]:
		ScriptReport.error_at(enemies.stage_script / ECLScripts.SCRIPT_SHIFT, 0, "the stage has no section \"%s\"" % section)
		return false
	enemies.start_skipping(section)
	for k in SKIP_LIMIT:
		if enemies.stage_finished():
			break
		enemies.skip_frame()
		scenery.step()
		if enemies.skip_to == "":
			return true
	enemies.stop_skipping()
	ScriptReport.error_at(enemies.stage_script / ECLScripts.SCRIPT_SHIFT, 0, "the stage never reaches the section \"%s\"" % section)
	return false

# (FOR TESTING) Simulates one frame of the game without the player (scripts and bullets)
func advance() -> void:
	enemies.step()
	if enemies.is_time_stopped():
		bullets.show_new()
	else:
		scenery.step()
		enemies.areas.step(bullets, enemies)
		bullets.step()
		bullets.find_touches()
		lasers.step()
		if enemies.terrain.has_solid(enemies):
			enemies.terrain.stop_bullets(bullets, enemies)
	bullets.fades.step()
	enemies.dialogue.step(player, enemies)
	enemies.run_drawings()
	frame += 1

# ---------------------------------------------------------------------------
# Snapshots
# ---------------------------------------------------------------------------

# All objects that make up the game
func parts() -> Array:
	return [player, bullets, bullets.fades, enemies, enemies.areas, enemies.terrain, enemies.dialogue, lasers, scenery, scenery.planes, scenery.objects, scenery.weather, shots, items, rules, speed]

# Saves the game state as a Dictionary (deep copies)
func snapshot() -> Dictionary:
	var parts_state := []
	for part in parts():
		parts_state.append(save_object(part))
	return { "frame": frame, "parts": parts_state }

# Restores a snapshot
func restore(saved: Dictionary) -> void:
	frame = saved.frame
	var all := parts()
	for k in all.size():
		load_object(all[k], saved.parts[k])

# One number for the whole game state (desync checks, tests)
func state_hash() -> int:
	var values := []
	for part in parts():
		if part == speed and speed.is_normal():
			continue   # as if it wasn't there
		values.append(object_values(part))
	return hash(values)

# How a variable is copied
enum Kind { PLAIN, PACKED, PER_BULLET, OTHER }

# Saves an object's state variables: their values, in the order of saved_names
static func save_object(object: Object) -> Array:
	var names := saved_names(object)
	var saved := []
	for name in names[Kind.PLAIN]:
		saved.append(object.get(name))
	for name in names[Kind.PACKED]:
		saved.append(object.get(name).duplicate())
	if not names[Kind.PER_BULLET].is_empty():
		var used: int = object.count_used()
		for name in names[Kind.PER_BULLET]:
			saved.append(object.get(name).slice(0, used))
	for name in names[Kind.OTHER]:
		saved.append(copy(object.get(name)))
	return saved

# Loads what save_object gave back into an object of the same class
static func load_object(object: Object, saved: Array) -> void:
	var names := saved_names(object)
	var k := 0
	for name in names[Kind.PLAIN]:
		object.set(name, saved[k])
		k += 1
	for name in names[Kind.PACKED]:
		object.set(name, saved[k].duplicate())
		k += 1
	for name in names[Kind.PER_BULLET]:
		var array: Variant = saved[k].duplicate()
		array.resize(GameBoard.MAX_BULLETS)   # the slots above were never used: 0
		object.set(name, array)
		k += 1
	for name in names[Kind.OTHER]:
		object.set(name, copy(saved[k]))
		k += 1

static var known_kinds := {}   # script -> what saved_names sorted

# Names of an object's state variables, sorted by how they're copied (Kind)
static func saved_names(object: Object) -> Array[Array]:
	var script: Script = object.get_script()
	if known_kinds.has(script):
		return known_kinds[script]
	var types := {}   # as declared: a Variant can hold anything, so it's OTHER
	for p in object.get_property_list():
		types[p.name] = p.type
	var names: Array[Array] = [[], [], [], []]
	for name in state_names(object):
		var kind := Kind.PLAIN
		if types[name] >= TYPE_PACKED_BYTE_ARRAY:
			var is_per_bullet: bool = object.has_method("count_used") and object.get(name).size() == GameBoard.MAX_BULLETS
			kind = Kind.PER_BULLET if is_per_bullet else Kind.PACKED
		elif types[name] in [TYPE_NIL, TYPE_ARRAY, TYPE_DICTIONARY]:
			kind = Kind.OTHER
		names[kind].append(StringName(name))
	known_kinds[script] = names
	return names

# Deep copy
static func copy(value: Variant) -> Variant:
	match typeof(value):
		TYPE_ARRAY, TYPE_DICTIONARY:
			return value.duplicate(true)
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, \
				TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, \
				TYPE_PACKED_COLOR_ARRAY, TYPE_PACKED_VECTOR4_ARRAY:
			return value.duplicate()
	return value

static var known_names := {}   # script -> what state_names found: it's slow, and never changes

# Names of an object's state variables, sorted. The list is shared: only read it
static func state_names(object: Object) -> Array[String]:
	var script: Script = object.get_script()
	if known_names.has(script):
		return known_names[script]
	var names: Array[String] = []
	for p in object.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.type != TYPE_OBJECT and p.type != TYPE_CALLABLE and not p.name in NOT_STATE:
			names.append(p.name)
	names.sort()
	known_names[script] = names
	return names

# Values of an object's state variables, in order. A part with numbers that
# depend on what was loaded before (scripts, texts) gives something else for
# them, the same everywhere: hash_value(name, value)
static func object_values(object: Object) -> Array:
	var values := []
	var has_numbers := object.has_method("hash_value")
	for name in state_names(object):
		if name in HASHED_IF_USED and object.get(name).count(0) == object.get(name).size():
			continue
		values.append(name)
		values.append(object.hash_value(name, object.get(name)) if has_numbers else object.get(name))
	return values
