extends RefCounted
# Bugs that were fixed once, so they don't come back (test "regressions").
# What concerns the bullets is played with BulletCore (when it's there) and in
# GDScript.

const PX := GameBoard.UNIT

var problems := PackedStringArray()

# Runs everything; the problems it found, none if it's all right
func run() -> PackedStringArray:
	for core in ([true, false] if BulletManager.HAS_CORE else [false]):
		look_changes_hitbox(core)
		big_bullets_hit(core)
		wrong_type_bounces(core)
		volleys_note_their_triggers(core)
		nothing_starts_too_far(core)
		reactions_know_their_groups(core)
		prepared_setups_change_nothing(core)
		waiting_volleys_are_seen(core)
		threads_start_clean(core)
	both_versions_agree()
	huge_laser_speeds()
	amounts_have_an_end()
	gone_bullets_disappear_again()
	curves_only_compute()
	missing_sections_are_refused()
	guarded_divisions_say_nothing()
	step_lists_are_shared()
	touching_counts_size()
	camera_carries_everything()
	hash_ignores_load_order()
	maps_go_with_their_scripts()
	levels_keep_their_things()
	levels_take_their_things()
	export_keeps_what_the_game_uses()
	script_folder_needs_nothing()
	return problems

func check(ok: bool, what: String) -> void:
	if not ok:
		problems.append(what)

func new_game(core := true) -> GameState:
	var game := GameState.new(1)
	game.bullets.use_core = core and BulletManager.HAS_CORE
	game.lasers.use_core = game.bullets.use_core
	return game

func name_of(core: bool) -> String:
	return "C++" if core else "GDScript"

# The setups prepared once (SetupBlock) give what their instructions give: the
# same script, with them and running each instruction every time
func prepared_setups_change_nothing(core: bool) -> void:
	var many_steps := "BSQ HOLD 1\n".repeat(BulletState.MAX_STEPS + 2)
	for setup in [
			"BST RICE $33\nBHB px(9)\nBSP $33",              # the hitbox after a look that changes, and before one
			"BHB $33\nBST ORB RED\nBGP $33",
			"BAC $33 5\nBAC 3 7\nBCV 2\nBCV $33 9",           # the last one counts
			"BSQ HOLD 5\nBSQ TURN $33 rand(0, 99)\nBSQ SPEED 9 $33\nBSQ FADE 3 9\nBGR $33 rand(0, 4000)",
			"BRN $33 rand(0, 99)\nBSZ $33 256 9\nBAL 99 $33 9\nBOF $33\nBDL $33\nBWL BOUNCE ALL $33",
			"BVL $33 2\nBSP 3\nBHP $33\nBNP $33\nBOR $33",
			many_steps, many_steps + "BSQ TURN $33 5"]:
		# A long setup, then this one: nothing of the first one stays
		var text := "$33 = 1\nREP 6\nBRS\nBST KNIFE BLUE\nBSP 9\nBSQ SPEED 1 2\nBSQ AIM 2 3\nBSQ TURN 3 4\nBSQ CURVE 4 5\nBTR gone 3\nSPR 3 $33 px(1)\n" \
				+ "BRS\n%s\nSPR 5 $33 px(1)\nSPA $X $Y 256 $33\n$33 = ($33 + 7)\nPAU 2\nEND\nPAU 1000\ngone:\nTEN" % setup
		var id := ECLParser.compile_file("regression", text)
		check(id != -1, "doesn't compile: " + text)
		if id == -1:
			continue
		var hashes := []
		for is_prepared in [true, false]:
			var game := new_game(core)
			game.enemies.set_ecl_script(game.enemies.spawn(Vector2i(192 * PX, 100 * PX), 1000, 0, 0, 0, true), id)
			for f in 15:
				if not is_prepared:
					ECLScripts.setups.clear()
				game.advance()
				hashes.append([f, game.state_hash()])
		check(hashes.slice(0, 15) == hashes.slice(15), "a prepared setup isn't what its instructions give (%s): %s" % [name_of(core), setup.left(60)])

# The volleys that wait (WaitingVolleys) are there for the next instruction
func waiting_volleys_are_seen(core: bool) -> void:
	var game := play_script("BRS\nBST RICE RED\nBGP 3\nSPR 8 0 px(1)\n$0 = count_bullets($X, $Y, px(20))\nSPR 8 0 px(1)\nXFZ 3 50\nSPR 8 0 px(1)\nXCL 3\nSPR 5 0 px(1)\nPAU 1000", 1, core)
	var seen := game.enemies.variables[game.enemies.is_boss.find(1) * EnemyState.SHARED_VARS]
	check(seen == 8, "count_bullets sees %d of the 8 bullets just fired (%s)" % [seen, name_of(core)])
	check(game.bullets.is_used.count(1) == 5, "%d bullets after a group is removed, not 5 (%s)" % [game.bullets.is_used.count(1), name_of(core)])

# A thread takes nothing from the one that ran in its place, and the other bullet
# of a touch is gone once a new one took its slot, even one that waits
func threads_start_clean(core: bool) -> void:
	var game := play_script("PAU 1000", 1, core)
	var e := game.enemies
	var enemy := e.is_boss.find(1)
	var thread := enemy * EnemyState.MAX_THREADS + 1
	e.t_curve[thread * EnemyState.CURVE_SIZE + 5] = 7
	e.bullet_cfg[thread * EnemyState.CFG + BulletState.CFG_NEAR] = 7
	check(e.start_thread(enemy, 0) == thread, "start_thread takes another place (%s)" % name_of(core))
	check(e.t_curve[thread * EnemyState.CURVE_SIZE + 5] == 0, "a thread keeps the curve of the one before (%s)" % name_of(core))
	check(e.bullet_cfg.slice(thread * EnemyState.CFG, (thread + 1) * EnemyState.CFG) == BulletState.DEFAULT_CFG, "a thread keeps the setup of the one before (%s)" % name_of(core))
	var b := game.bullets
	var other := b.spawn(Vector2i(50 * PX, 60 * PX), 0, 0)
	e.cur = thread
	e.t_other[thread] = other
	e.t_other_gen[thread] = b.generation[other]
	check(e.other_value(0) == 50 * PX, "other_value reads %d (%s)" % [e.other_value(0), name_of(core)])
	b.is_used[other] = 0
	b.open_waiting()
	b.fire_volley(Vector2i.ZERO, PackedInt32Array([0]), PackedInt32Array([0]), BulletState.DEFAULT_CFG, 0, -1, 0, -1, 0)
	check(e.other_value(0) == 0, "other_value reads a bullet whose slot was taken (%s)" % name_of(core))
	b.close_waiting()

# What C++ could do differently from GDScript
func both_versions_agree() -> void:
	if not BulletManager.HAS_CORE:
		return
	var found := {}   # what each version did: they must be the same
	for core in [true, false]:
		# More bullets removed at once than there's room for in the fades
		var game := new_game(core)
		var b := game.bullets
		b.fades.cursor = 1000
		b.fades.is_used[1002] = 1
		for k in BulletFades.MAX_FADES + 500:
			b.spawn(Vector2i(k, 100 * PX), k, 0)
		b.group_cancel(-1, BulletFades.DESPAWN_SLOW)
		found[core] = [game.state_hash()]
		check(b.fades.is_used.count(1) == BulletFades.MAX_FADES, "the fades aren't full (%s)" % name_of(core))
		# A fall so long that its speed goes over 32 bits: it wraps the same
		game = new_game(core)
		b = game.bullets
		for way in [1, -1]:
			var i := b.spawn(Vector2i(100 * PX, 100 * PX), 0, 0)
			b.gx[i] = way * 1000
			b.gvx[i] = way * 0x7FFFFFF0
			b.orbit_mode[i] = 0
		b.step()
		found[core].append(Array(b.gvx.slice(0, 2)))
		# Counting them
		game = new_game(core)
		for k in 50:
			game.bullets.spawn(Vector2i(k * PX, 0), 0, 0)
		found[core].append([game.bullets.count_in_circle(0, 0, 10 * PX), game.bullets.count_in_circle(20 * PX, 0, 3 * PX), game.bullets.count_in_circle(0, 900 * PX, PX)])
		check(found[core][2] == [11, 7, 0], "count_bullets counts %s (%s)" % [found[core][2], name_of(core)])
	check(found[true] == found[false], "C++ and GDScript differ: %s and %s" % [found[true], found[false]])

# A bullet that turns into another one takes its hitbox (set_look, Knife.all.set_look)
func look_changes_hitbox(core: bool) -> void:
	var game := new_game(core)
	var huge := ECLNames.BulletTypes.HUGE_ORB
	var spec := BulletSpec.new()
	spec.type = ECLNames.BulletTypes.RICE
	spec.add_step(ECLNames.Steps.LOOK, 0, huge, 0)
	var b := game.bullets
	var by_step := b.spawn(Vector2i(100 * PX, 100 * PX), 0, 0, spec.to_row())
	b.step()
	check(b.radius[by_step] == BulletCatalog.HITBOX[huge], "set_look as a step keeps the old hitbox (%s)" % name_of(core))
	var by_group := b.spawn(Vector2i(200 * PX, 100 * PX), 0, 0)
	b.group_step(-1, ECLNames.Steps.LOOK, 0, huge, 0)
	check(b.radius[by_group] == BulletCatalog.HITBOX[huge], "set_look on a group keeps the old hitbox (%s)" % name_of(core))
	b.group_step(-1, ECLNames.Steps.LOOK, 0, 999, 0)
	check(b.radius[by_group] == BulletState.DEFAULT_RADIUS, "set_look to a type that doesn't exist (%s)" % name_of(core))

# A volley with a bounce event notes it like a single bullet, even with a
# distance to the player that makes no sense
func volleys_note_their_triggers(core: bool) -> void:
	var cfg := BulletState.DEFAULT_CFG.duplicate()
	cfg[BulletState.CFG_BOUNCE_EVENT] = 1
	cfg[BulletState.CFG_NEAR] = -5
	var angles := PackedInt32Array()
	angles.resize(BulletManager.SPAWN_MANY_CORE_FROM)
	var game := new_game(core)
	game.bullets.spawn_many(Vector2i.ZERO, angles, angles, cfg)
	check(game.bullets.triggers_used, "a volley doesn't note its bounce event (%s)" % name_of(core))

# A script played by an enemy in the middle of the field, for some frames
func play_script(text: String, frame_count: int, core := true) -> GameState:
	var id := ECLParser.compile_file("regression", text)
	var game := new_game(core)
	if id == -1:
		problems.append("doesn't compile: " + text)
		return game
	game.enemies.set_ecl_script(game.enemies.spawn(Vector2i(192 * PX, 100 * PX), 1000, 0, 0, 0, true), id)
	for f in frame_count:
		game.advance()
	return game

# A bullet that reacts to a group that doesn't exist (BRC): it crashed the game
func reactions_know_their_groups(core: bool) -> void:
	for group in [64, 1 << 20]:
		var game := play_script("BST RICE RED\nBRC BULLETS %d BURST 1\nSPR 8 0 px(1)\nPAU 1000" % group, 5, core)
		check(game.bullets.is_used.count(1) == 8, "BRC with group %d (%s)" % [group, name_of(core)])

# Numbers that make no sense don't stop the game: there's only room for so many
# bullets and items, and a map is only as big as it is
func amounts_have_an_end() -> void:
	const HUGE := 2147483647
	for shot in ["SPR %d 0 px(1)", "SPF %d 1024 deg(90) px(1)", "SPL 3 %d 0 px(1) px(2)", "SPG 3 %d 0 px(1)", "SPG %d 3 0 px(1)", "SPW %d 1024 px(300) px(1)",
			"BEZ 0 0 0 0 0 0 px(50) 0\nSPC %d px(1) 0"]:
		var game := play_script("BST RICE RED\n" + shot % HUGE + "\nPAU 1000", 1)
		check(game.bullets.is_used.count(1) > GameBoard.MAX_BULLETS / 2, "%s fires %d bullets" % [shot % HUGE, game.bullets.is_used.count(1)])
	var game := new_game()
	game.items.drop(0, HUGE, 100 * PX, 100 * PX)
	check(game.items.is_used.count(1) == Items.MAX_ITEMS, "a huge drop doesn't fill the items")
	game.bullets.spawn(Vector2i(100 * PX, 100 * PX), 0, 0)
	game.bullets.spawn(Vector2i(300 * PX, 400 * PX), 0, 0)
	game.rules.clear_circles(PackedInt32Array([0]), PackedInt32Array([0]), PackedInt32Array([400 * PX]))
	check(game.bullets.is_used.count(1) == 1, "a circle clears what it doesn't reach")
	game.rules.clear_circles(PackedInt32Array([0]), PackedInt32Array([0]), PackedInt32Array([99999 * PX]))
	check(game.bullets.is_used.count(1) == 0, "a very wide circle doesn't clear everything")
	game = play_script("TMP px(16) 0 0 0 | A.A/.A.\nTLW 0 0\nPAU 1000", 1)
	var solid := game.enemies.terrain.solid_near(-HUGE, -HUGE, HUGE, HUGE, game.enemies)
	check(solid.size() == 3 * TerrainState.SOLID_SIZE, "a box over a whole map finds %d values" % solid.size())

# this.disappear() twice in an event: the second one read half of itself, and
# the script went on in the middle of an instruction
func gone_bullets_disappear_again() -> void:
	var game := play_script("BST RICE RED\nBEV burst\nBSQ POP 2 0\nSPR 1 0 px(1)\nPAU 1000\nburst:\nBVA 0 16\nBVA 0 16\n$0 = 5\nTEN", 10)
	check(game.enemies.variables[0] == 5, "an event stops when its bullet is already gone")

# The label of a CRV that shoots: it wrote outside of the setups of the tasks
func curves_only_compute() -> void:
	var game := play_script("BST RICE RED\nCRV shape 0 100\nSPC 4 px(1) 0\n$0 = 5\nPAU 1000\nshape:\nBGP 3\nSPR 8 0 px(1)\nRET $32 0", 2)
	check(game.enemies.variables[0] == 5 and game.bullets.is_used.count(1) == 4, "a curve that shoots: %d bullets" % game.bullets.is_used.count(1))

# The game looked for a section that isn't there for half an hour of the stage
func missing_sections_are_refused() -> void:
	var game := new_game()
	game.enemies.start_stage_script(ECLParser.compile_file("regression", "SEC start\nREP\nPAU 1\nEND") * ECLScripts.SCRIPT_SHIFT)
	var before := game.enemies.music_time
	check(not game.skip_to("nowhere") and game.enemies.music_time == before, "skip_to plays the stage to find a section it doesn't have")
	check(game.skip_to("start"), "skip_to doesn't find a section")

# n != 0 && 10 / n > 1 reported a division by zero, even in wait_until, a loop
# or a setting of a bullet
func guarded_divisions_say_nothing() -> void:
	var listener: Logger = load("res://tests/damage_tests.gd").Listener.new()
	OS.add_logger(listener)
	var path := "user://regression_division_%d.ir5f" % OS.get_process_id()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("""class Rice : Bullet { shape = Shape.RICE; color = Color.RED; }
class Level : Stage {
	int n = 0;
	int half(int by) { return by == 0 ? 0 : 10 / by; }
	void main() {
		while (This.n == 0 || 10 / This.n > 5) { This.n++; }
		This.n = 0;
		start(This.later());
		wait_until(This.n != 0 && 10 % This.n == 0);
		This.n = 0;
		Rice.fire(0deg, speed=This.n == 0 ? 1px : 10px / This.n);
		if (!(This.n != 0 && 10 / This.n > 1) && This.half(This.n) == 0) { print('fine', This.half(5)); }
		wait(100f);
	}
	void later() { wait(3f); This.n = 5; }
}""")
	file.close()
	var game := new_game()
	var is_right := game.enemies.start_stage(path)
	DirAccess.remove_absolute(path)
	var printed := []
	for n in 10:
		game.step(0)
		printed.append_array(game.enemies.prints.map(func(p): return p[1]))
	OS.remove_logger(listener)
	check(is_right and printed == ["fine 2"] and listener.ours.is_empty(), "a division that isn't reached: it prints %s, and reports %s" % [printed, listener.ours])

# Things fired from absurdly far, or lasers absurdly long, stop at a limit:
# near 32 bits, a position comes around to the other side
func nothing_starts_too_far(core: bool) -> void:
	var game := new_game(core)
	var far := Vector2i(2147483647, -2147483648)
	var angles := PackedInt32Array()
	angles.resize(BulletManager.SPAWN_MANY_CORE_FROM)
	var one := game.bullets.spawn(far, 0, 0)
	game.bullets.spawn_many(far, angles, angles)
	for i in [one, one + 1]:
		check(game.bullets.x_pos[i] == GameBoard.FARTHEST.x and game.bullets.y_pos[i] == -GameBoard.FARTHEST.y, "a bullet starts too far (%s)" % name_of(core))
	var beam := game.lasers.spawn_fixed(far, 0, 2147483647, PX, 0, 60, 0, PackedInt32Array(), 0)
	check(game.lasers.x_pos[beam] == GameBoard.FARTHEST.x and game.lasers.length[beam] == GameBoard.LONGEST_LASER, "a laser starts too far, or is too long (%s)" % name_of(core))

# A laser so fast that its position comes around: C++ and GDScript bounce it
# alike (a Vector2i difference only holds 32 bits)
func huge_laser_speeds() -> void:
	if not BulletManager.HAS_CORE:
		return
	var cfg := BulletState.DEFAULT_CFG.duplicate()
	cfg[BulletState.CFG_WALL_MODE] = BulletState.WallMode.BOUNCE
	cfg[BulletState.CFG_WALLS] = ECLNames.Walls.ALL
	cfg[BulletState.CFG_WALL_COUNT] = 3
	var found := []
	for core in [true, false]:
		var game := new_game(core)
		game.lasers.spawn_shot(Vector2i(200 * PX, 100 * PX), 0, 2147483647, 50 * PX, 6 * PX, cfg, 0)
		for f in 3:
			game.lasers.step()
		found.append(GameState.object_values(game.lasers))
	check(found[0] == found[1], "a laser too fast to be true isn't the same in C++ and GDScript")

# However big a bullet is, all of it hits, and it grazes around
func big_bullets_hit(core: bool) -> void:
	var spec := BulletSpec.new()
	spec.type = ECLNames.BulletTypes.HUGE_ORB
	spec.scale = 8 * BulletState.NORMAL_SCALE   # 160 px
	for far in [150, 170]:
		var game := new_game(core)
		game.bullets.spawn(Vector2i(game.player.x_pos, game.player.y_pos - far * PX), 0, 0, spec.to_row())
		var is_hit := game.rules.graze_and_hit()
		check(is_hit == (far == 150) and game.player.graze == int(far == 170), "a bullet of 160 px, %d px away: hit %s, graze %d (%s)" % [far, is_hit, game.player.graze, name_of(core)])

# A type that doesn't exist (from an expression) still bounces with its edge
func wrong_type_bounces(core: bool) -> void:
	var game := new_game(core)
	var b := game.bullets
	var cfg := BulletSpec.new().to_row()
	cfg[BulletState.CFG_TYPE] = 999
	cfg[BulletState.CFG_WALL_MODE] = BulletState.WallMode.BOUNCE_EDGE
	cfg[BulletState.CFG_WALLS] = ECLNames.Walls.ALL
	cfg[BulletState.CFG_WALL_COUNT] = 1
	var slot := b.spawn(Vector2i(40 * PX, 100 * PX), Math.LEFT, 4 * PX, cfg)
	for n in 20:
		b.step()
	check(b.wall_count[slot] == 0 and b.x_pos[slot] > 0, "a bullet of a wrong type doesn't bounce (%s)" % name_of(core))

# Bullets with the same steps share them; the lists nobody has are dropped
func step_lists_are_shared() -> void:
	var b := new_game().bullets
	var fire := func(value: int) -> int:
		var spec := BulletSpec.new()
		spec.add_step(ECLNames.Steps.HOLD, 1000, 0, 0)
		spec.add_step(ECLNames.Steps.SPEED, 0, value, 0)
		return b.spawn(Vector2i(100 * PX, 100 * PX), 0, 0, spec.to_row())
	var first: int = fire.call(1)
	var second: int = fire.call(1)
	check(b.step_list[first] == b.step_list[second] and b.step_list_numbers.size() == 1, "two bullets with the same steps don't share them")
	b.is_used[second] = 0
	for n in range(2, 5 * BulletState.STEP_LISTS):
		b.is_used[fire.call(n)] = 0
	var last: int = fire.call(7777)
	check(b.step_list_numbers.size() <= BulletState.STEP_LISTS, "the step lists nobody has stay")
	var value_of := func(slot: int) -> int: return b.step_lists[(b.step_list[slot] * BulletState.MAX_STEPS + 1) * BulletState.STEP_SIZE + 2]
	check(value_of.call(first) == 1 and value_of.call(last) == 7777, "a bullet lost its steps when others were dropped")

# Bullets touch each other with the size they have
func touching_counts_size() -> void:
	var b := new_game().bullets
	var orb := BulletCatalog.HITBOX[ECLNames.BulletTypes.ORB]
	for size in [1, 4]:
		b.group_clear(-1)
		var spec := BulletSpec.new()
		spec.type = ECLNames.BulletTypes.ORB
		spec.scale = size * BulletState.NORMAL_SCALE
		var cfg := spec.to_row()
		cfg[BulletState.CFG_TOUCH_GROUPS] = 1
		cfg[BulletState.CFG_TOUCH_EVENT] = 1
		var mover := b.spawn(Vector2i(100 * PX, 100 * PX), 0, 0, cfg)
		var other := b.spawn(Vector2i(100 * PX + 2 * orb * size, 100 * PX), 0, 0, spec.to_row())
		b.find_touches()
		check(b.touching[mover] == other, "bullets of size %d don't touch at their edge" % size)
		b.touching[mover] = -1
		b.x_pos[other] += 1
		b.find_touches()
		check(b.touching[mover] == -1, "bullets of size %d touch past their edge" % size)

# Camera.follow_player: what's placed on the field goes with the level
func camera_carries_everything() -> void:
	var game := new_game()
	var e := game.enemies
	var enemy := e.spawn(Vector2i(100 * PX, 100 * PX), 10, 0, PX, 0)
	var row := PackedInt32Array()
	row.resize(BulletAreas.Param.COUNT)
	row[BulletAreas.Param.X] = 50 * PX
	row[BulletAreas.Param.Y] = 60 * PX
	var area := e.areas.add(row, 0, 0, true, enemy, e.generation[enemy], false)
	var bullet := game.bullets.spawn(Vector2i(50 * PX, 60 * PX), 0, 0)
	game.bullets.remove(bullet, 30)
	var fade := game.bullets.fades.is_used.find(1)
	game.player.pull_x = 50 * PX
	game.player.pull_y = 60 * PX
	game.player.start_effect(PlayerState.Effect.PULL, 0, enemy, e.generation[enemy])
	var thread := enemy * EnemyState.MAX_THREADS
	e.t_active[thread] = 1
	e.t_has_origin[thread] = 1
	e.t_origin_x[thread] = 50 * PX
	e.t_origin_y[thread] = 60 * PX
	e.terrain.follow(0, 0)
	e.terrain.carry(game, Vector2i(10 * PX, 20 * PX))
	var there := Vector2i(40 * PX, 40 * PX)
	var at := area * BulletAreas.Param.COUNT
	check(Vector2i(e.areas.params[at + BulletAreas.Param.X], e.areas.params[at + BulletAreas.Param.Y]) == there, "the camera doesn't carry the zones and warnings")
	check(Vector2i(game.bullets.fades.x_pos[fade], game.bullets.fades.y_pos[fade]) == there, "the camera doesn't carry the bullets fading out")
	check(Vector2i(game.player.pull_x, game.player.pull_y) == there, "the camera doesn't carry the point that pulls the player")
	check(Vector2i(e.t_origin_x[thread], e.t_origin_y[thread]) == there, "the camera doesn't carry where a bullet's event happened")

const LEVEL := """class Fairy : Enemy { hp = 5; void main() { wait(1000f); } }
class Hill : Map { tile = 32px; rows = ["#..", "..F"]; wall = Surface.BRICK_WALL; F = Fairy; }
class Level : Stage { void main() { load_map(Hill); spawn(Fairy, at=Field.center); wait(1000f); } }"""

# Things of a level wider than the screen: what the map brings in, what a script
# anchors to it, one that flies out of the level, one that isn't part of it
const WIDE := """class Goal : Entity { radius = 16px; void main() { wait(9999f); } }
class Guard : Enemy { hp = 50; void main() { wait(9999f); } }
class Flyer : Enemy { hp = 50; void main() { move(Direction.LEFT, 8px); wait(9999f); } }
class Door : Entity { void main() { set_anchored(true); wait(9999f); } }
class Free : Entity { void main() { wait(9999f); } }
class Hall : Map { tile = 32px; rows = [%s]; G = Goal; E = Guard; F = Flyer; }
class Level : Stage { void main() {
	load_map(Hall); %s
	spawn(Door, at=(100px, 100px)); spawn(Free, at=(100px, 200px)); wait(9999f); } }"""

# Walking away from what's in the level and back finds it where it was
func levels_keep_their_things() -> void:
	var rows := []
	for row in 14:
		rows.append('"%s"' % ".".repeat(60))
	rows[2] = '"..G..E.F%s"' % ".".repeat(52)
	var path := "user://wide_level.ir5f"
	write(path, WIDE % [", ".join(rows), "Camera.follow_player(margin_x=100px);"])
	var game := play_stage(path)
	if game != null:
		var e := game.enemies
		var things := func() -> int: return e.is_used.count(1) - 1   # all but the stage
		check(things.call() == 5, "wide level: %d things came in, not 5" % things.call())
		var places := e.x_pos.duplicate()
		walk(game, 10 * PX, 100)
		check(e.terrain.camera_x > 600 * PX, "wide level: the camera didn't follow")
		check(things.call() == 3, "wide level: %d things left far from the player, not the 3 that stay in the level" % things.call())
		var hp := e.hp.duplicate()
		game.rules.damage_around(10, 10, 0)
		check(e.hp == hp, "a bomb over the whole field hurts what's off the screen")
		walk(game, -10 * PX, 130)
		check(e.terrain.camera_x == 0, "wide level: the camera didn't come back")
		check(things.call() == 3, "wide level: something came in again")
		var back := 0
		for i in GameBoard.MAX_ENEMIES:
			back += int(e.is_used[i] == 1 and e.is_stage[i] == 0 and e.x_pos[i] + e.terrain.camera_x == places[i])
		check(back == 3, "wide level: only %d of 3 things are where they were" % back)
		e.terrain.stop_camera()
		e.terrain.scroll(0, 40 * PX)
		for n in 30:
			game.step(0)
		check(things.call() == 0, "a level that scrolls keeps what it passed")
	DirAccess.remove_absolute(path)

# Things of two levels: coins being picked up, one that ends its own level
const TWO_LEVELS := """class Switch : Entity { void main() { set_anchored(true); wait(9999f); } }
class Free : Entity { void main() { wait(9999f); } }
class Coin : Item { void on_collect() { wait(20f); This.stage.coins += 1; } }
class Exit : Entity { void main() { wait(10f); %s wait(5f); This.stage.exits += 1; wait(9999f); } }
class One : Map { tile = 32px; rows = ["S.S.C.......", "............"]; S = Switch; C = Coin; }
class Two : Map { tile = 32px; rows = ["S...........", "............"]; S = Switch; }
class Level : Stage { int coins = 0; int exits = 0; void main() {
	spawn(Switch, at=(300px, 100px)); wait(1f);
	load_map(One); spawn(Free, at=(100px, 200px)); %s wait(9999f); } }"""

# A level that ends takes away what belongs to it, and nothing else
func levels_take_their_things() -> void:
	var number := 0
	# how it ends, who does it, what's left (with the free one)
	for end in [["clear_map();", false, 1], ["load_map(Two);", false, 2], ["clear_map();", true, 2], ["load_map(Two);", true, 3]]:
		var by_thing: bool = end[1]
		number += 1
		var path := "user://two_levels%d.ir5f" % number   # a path is only read once
		write(path, TWO_LEVELS % ([end[0], "Exit exit = spawn(Exit, at=(50px, 300px)); exit.set_anchored(true);"] if by_thing else ["", "wait(10f); " + end[0]]))
		var game := play_stage(path)
		DirAccess.remove_absolute(path)
		if game == null:
			continue
		var e := game.enemies
		var what := "%s%s" % [end[0], " from something of the level" if by_thing else ""]
		check(e.is_used.count(1) - 1 == (6 if by_thing else 5), "%s %d things before it" % [what, e.is_used.count(1) - 1])
		var coin := e.role.find(EnemyState.Role.ITEM)
		e.pick_up(coin)
		for n in 60:
			game.step(0)
		check(e.is_used.count(1) - 1 == end[2], "%s leaves %d things, not %d" % [what, e.is_used.count(1) - 1, end[2]])
		var fields := e.variables.slice(0, EnemyState.SHARED_VARS)
		check(fields.count(1) == (2 if by_thing else 1), "%s stops a coin being picked up, or who calls it" % what)

# Moves the player for some frames, faster than it walks
func walk(game: GameState, by: int, frame_count: int) -> void:
	for n in frame_count:
		game.player.x_pos += by
		game.step(0)

func write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func play_stage(path: String) -> GameState:
	var game := new_game()
	if not game.enemies.start_stage(path):
		problems.append("%s doesn't compile" % path)
		return null
	for n in 5:
		game.step(0)
	return game

# The same game has the same hash, whatever was loaded before it
func hash_ignores_load_order() -> void:
	var path := "user://load_order.ir5f"
	write(path, LEVEL)
	var first := play_stage(path)
	ECLScripts.loaded_paths.erase(ScriptFolder.find(path).simplify_path())   # as F4 does
	ECLParser.load_ecl("res://tests/stg/stage.ir5f")
	var again := play_stage(path)
	DirAccess.remove_absolute(path)
	if first != null and again != null:
		check(first.enemies.scripts != again.enemies.scripts, "load order: the script should have another number")
		check(first.state_hash() == again.state_hash(), "the state's hash depends on the scripts loaded before")
	# A game with no stage doesn't count the first script loaded as its stage
	ECLScripts.clear()
	var no_stage := []
	for script in ["res://tests/stg/stage.ir5f", "res://tests/stg/boss.ir5f"]:
		ECLScripts.clear()
		ECLParser.load_ecl(script)
		no_stage.append(GameState.new().state_hash())
	check(no_stage[0] == no_stage[1], "with no stage, the state's hash depends on the first script loaded")

# Forgetting the scripts forgets their maps
func maps_go_with_their_scripts() -> void:
	var saved := [ECLScripts.scripts, ECLScripts.strings]
	ECLScripts.clear()
	ECLScripts.strings.append("AB/CD")
	var before := TerrainState.read_map(0).columns
	ECLScripts.clear()
	ECLScripts.strings.append("ABCDE")
	check(before == 2 and TerrainState.read_map(0).columns == 5, "a script gets the map of one that was forgotten")
	ECLScripts.clear()
	saved.clear()

# What the README says an export can leave out has no class the game uses
func export_keeps_what_the_game_uses() -> void:
	var readme := FileAccess.get_file_as_string("res://README.md")
	var left_out := RegEx.create_from_string("(?m)^tests/\\*.*$").search(readme).get_string().split(",")
	var classes := {}
	for c in ProjectSettings.get_global_class_list():
		var path: String = c.path.trim_prefix("res://")
		for filter in left_out:
			if path.matchn(filter.strip_edges()):
				classes[String(c["class"])] = path
	for folder in ["res://scenes", "res://render", "res://simulation"]:
		read_folder(folder, classes)

func read_folder(folder: String, classes: Dictionary) -> void:
	for inner in DirAccess.get_directories_at(folder):
		read_folder(folder + "/" + inner, classes)
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() != "gd":
			continue
		for line in FileAccess.get_file_as_string(folder + "/" + file).split("\n"):
			for name in classes:
				if RegEx.create_from_string("\\b%s\\b" % name).search(line.get_slice("#", 0)) != null:
					check(false, "%s/%s uses %s, in %s: the README leaves it out of an exported game" % [folder, file, name, classes[name]])

# AssetList reads the packs' folder while the classes load: if ScriptFolder
# needs another class, it could still be empty then ("/packs")
func script_folder_needs_nothing() -> void:
	var code := FileAccess.get_file_as_string("res://simulation/script_folder.gd")
	for line in code.split("\n"):
		for entry in ProjectSettings.get_global_class_list():
			var word := RegEx.create_from_string("\\b%s\\b" % entry.class)
			check(entry.class == "ScriptFolder" or word.search(line.get_slice("#", 0)) == null, "script_folder.gd uses %s" % entry.class)
