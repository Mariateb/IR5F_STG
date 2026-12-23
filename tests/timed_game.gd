extends "res://tests/scenario.gd"
# (FOR MEASURING) A game with a clock around each part of its frame, for
# tests/benchmark.gd. step() and advance() must do what GameState's do

var times := {}   # part -> microseconds

func _init(p_seed: int = 1, p_player: PlayerState = null) -> void:
	super(p_seed, p_player)
	enemies = TimedEnemies.new(bullets, player, p_seed)
	enemies.times = times
	lasers = enemies.lasers
	enemies.scenery = scenery
	rules = PlayerRules.new(player, shots, items, enemies)

func clock(name: String, part: Callable) -> void:
	var before := Time.get_ticks_usec()
	part.call()
	times[name] = times.get(name, 0) + Time.get_ticks_usec() - before

func step(input: int) -> void:
	if enemies.is_player_stopped():
		player.read_input(input)
		shots.fired = 0
	else:
		player.step(input)
		enemies.move_player()
		clock("terrain", enemies.terrain.step.bind(self))
		clock("player", rules.before)
	advance()
	clock("hits", rules.after)
	if enemies.next_stage != -1:
		change_stage(enemies.next_stage, enemies.next_section)

func advance() -> void:
	enemies.step()
	if enemies.is_time_stopped():
		clock("show_new", bullets.show_new)
	else:
		clock("scenery", scenery.step)
		clock("areas", enemies.areas.step.bind(bullets, enemies))
		clock("bullets", bullets.step)
		clock("touches", bullets.find_touches)
		clock("lasers", lasers.step)
		if enemies.terrain.has_solid(enemies):
			clock("terrain", enemies.terrain.stop_bullets.bind(bullets, enemies))
	clock("fades", bullets.fades.step)
	enemies.dialogue.step(player, enemies)
	enemies.run_drawings()
	frame += 1

class TimedEnemies extends EnemyManager:
	var with_opcodes := false
	var times: Dictionary
	var opcode_times := {}

	func step_scripts(enemy: int) -> void:
		var before := Time.get_ticks_usec()
		super(enemy)
		times["scripts"] = times.get("scripts", 0) + Time.get_ticks_usec() - before

	func run_events() -> void:
		var before := Time.get_ticks_usec()
		super()
		times["events"] = times.get("events", 0) + Time.get_ticks_usec() - before

	func update_movement(enemy: int) -> void:
		var before := Time.get_ticks_usec()
		super(enemy)
		times["moves"] = times.get("moves", 0) + Time.get_ticks_usec() - before

	func run_action(enemy: int, opcode: int, mask: int) -> bool:
		if not with_opcodes:
			return super(enemy, opcode, mask)
		var before := Time.get_ticks_usec()
		var goes_on := super(enemy, opcode, mask)
		var name: String = EclActions.OPCODE_NAMES[opcode]
		opcode_times[name] = opcode_times.get(name, 0) + Time.get_ticks_usec() - before
		return goes_on
