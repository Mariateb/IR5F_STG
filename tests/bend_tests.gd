extends "res://tests/plane_tests.gd"
# The corridor's bends and slopes (Background.set_bend): their state, and what
# the shaders are given. No bend must be drawn as if bends didn't exist.

const B := SceneryState.Param

func test_bends(_cards: PackedStringArray) -> void:
	group = "bends"
	check_state()
	check_script()
	check_bend_rollback()
	check_bend_mistakes()
	check_straight()
	check_bent()
	check_sky()
	check_cost()

func bend_of(state: SceneryState) -> Array:
	return [state.value[B.BEND_X], state.value[B.BEND_Y]]

func check_state() -> void:
	var state := SceneryState.new()
	expect("straight at first", [bend_of(state), state.bend_turned], [[0, 0], 0])
	state.set_bend(5000 * 256, -5000 * 256, 0, 0)
	expect("up to 1000px", bend_of(state), [256000, -256000])
	state.set_bend(-5000 * 256, 5000 * 256, 0, 0)
	expect("the other way", bend_of(state), [-256000, 256000])
	state.set_bend(0, 0, 0, 0)
	state.set_param(B.SPEED, 512)
	state.set_bend(800, -1600, 8, ECLNames.Easing.LINEAR)
	var turned := 0
	for k in 8:
		state.step()
		turned += 512 * 100 * (k + 1)
		expect("frame %d" % (k + 1), bend_of(state), [100 * (k + 1), -200 * (k + 1)])
		expect("turned by frame %d" % (k + 1), state.bend_turned, turned)
	state.set_param(B.SPEED, -512)
	state.step()
	expect("going back turns back", state.bend_turned, turned - 512 * 800)

func check_script() -> void:
	var game := stage_of("""void main() {
		Background.set_bend((300px, -20px), over=20f);
		wait(40f);
		Background.set_bend((-2000px, 0px));
		wait(100f);
	}""")
	if game == null:
		return
	play(game, 10)
	expect("on its way", game.scenery.value[B.BEND_X] > 0 and game.scenery.value[B.BEND_X] < 300 * 256, true)
	play(game, 20)
	expect("there", bend_of(game.scenery), [300 * 256, -20 * 256])
	play(game, 20)
	expect("at once, not past the limit", bend_of(game.scenery), [-256000, 0])

func check_bend_rollback() -> void:
	var game := stage_of("void main() { Background.set_bend((300px, 100px), over=60f, ease=Easing.OUT); wait(300f); }")
	var straight := stage_of("void main() { Background.set_bend((0px, 0px), over=60f, ease=Easing.OUT); wait(300f); }")
	if game == null or straight == null:
		return
	play(game, 20)
	var saved := game.snapshot()
	var hashes := []
	for k in 80:
		game.step(0)
		hashes.append(game.state_hash())
	game.restore(saved)
	for k in 80:
		game.step(0)
		if game.state_hash() != hashes[k]:
			fail("bends: another state after a rollback, %d frames later" % (k + 1))
			return
	var before := game.state_hash()
	game.scenery.bend_turned += 1
	expect("in the hash", game.state_hash() != before, true)
	play(straight, 100)
	expect("only the background", [game.player.x_pos, game.player.y_pos, game.scenery.travel], [straight.player.x_pos, straight.player.y_pos, straight.scenery.travel])

func check_bend_mistakes() -> void:
	for case in [
		["Background.set_bend(300px);", "bend"],
		["Background.set_bend();", "needs bend"],
		["Background.set_bend((1px, 2px), 3s, Side.FLOOR);", "ase"],
	]:
		var compiler := StgCompiler.new()
		compiler.quiet = true
		compiler.compile("bends", "class S : Stage { void main() { %s wait(1f); } }" % case[0])
		if compiler.errors.is_empty() or not "\n".join(compiler.errors).contains(case[1]):
			fail("bends: '%s' should say '%s', says %s" % [case[0], case[1], compiler.errors])

# A background with everything in it
func full_background() -> Array:
	var state := SceneryState.new()
	state.planes.add(ECLNames.Surfaces.WATER, 0, -100 * 256, 0, 0, 80 * 256, 256, 0, false)
	state.add_object(ECLNames.Props.LANTERN, 0, 0, 256, 1000 * 256)
	state.add_box(ECLNames.Surfaces.BRICK_WALL, 0, 0, Vector3i(100, 100, 400) * 256, 1200 * 256)
	state.weather.add(ECLNames.Weather.MIST, 256, -200 * 256, 100 * 256, 0)
	state.weather.add(ECLNames.Weather.SNOW, 256, -200 * 256, 0, 0)
	var drawn := SceneryRenderer.new(state)
	runner.root.add_child(drawn)
	drawn.refresh()
	return [state, drawn]

# Every material in sight
func materials_of(drawn: SceneryRenderer) -> Array:
	var nodes: Array = drawn.planes + drawn.solids + drawn.weather.nodes.values()
	return nodes.filter(func(n): return n.visible).map(func(n): return n.material_override)

func check_straight() -> void:
	var made := full_background()
	var drawn: SceneryRenderer = made[1]
	expect("everything is in sight", materials_of(drawn).size(), 9)
	expect("no bend given", materials_of(drawn).all(func(m): return m.get_shader_parameter("bend") == Vector2.ZERO), true)
	expect("the planes in one piece", drawn.planes.all(func(m): return m.mesh == drawn.plane_mesh), true)
	expect("the objects as they were", drawn.solids.map(func(m): return [m.mesh, m.extra_cull_margin]), [[drawn.flat_mesh, 0.0], [drawn.box_mesh, 0.0]])
	drawn.free()

func check_bent() -> void:
	var made := full_background()
	var state: SceneryState = made[0]
	var drawn: SceneryRenderer = made[1]
	state.set_bend(300 * 256, -100 * 256, 0, 0)
	drawn.refresh()
	expect("everything bends", materials_of(drawn).all(func(m): return m.get_shader_parameter("bend") == Vector2(300, -100)), true)
	expect("the shaders use it, once after its definition", materials_of(drawn).all(func(m): return m.shader.code.count("bend_at(") == 2 and m.shader.get_shader_uniform_list().any(func(u): return u.name == "bend")), true)
	expect("the planes in strips", range(5).all(func(k): return drawn.planes[k].mesh == drawn.bent_plane_mesh), true)
	expect("only the one without a width slides", range(5).map(func(k): return drawn.planes[k].material_override.get_shader_parameter("endless")), [false, false, false, false, true])
	expect("a box in strips", drawn.solids.map(func(m): return m.mesh), [drawn.flat_mesh, drawn.bent_box_mesh])
	expect("how far", [drawn.bend_at(-1000), drawn.bend_at(-2000), drawn.bend_at(-500), drawn.bend_at(0), drawn.bend_at(800)],
			[Vector2(300, -100), Vector2(1200, -400), Vector2(75, -25), Vector2.ZERO, Vector2.ZERO])
	expect("found by the camera where they've gone", drawn.solids[0].extra_cull_margin >= drawn.bend_at(drawn.solids[0].position.z).length(), true)
	# The straight pieces stay close to the curve, at the limit: b * (length / 1000)^2 / 4
	var strip := (SceneryRenderer.LENGTH + SceneryRenderer.BEHIND_PX) / (drawn.bent_plane_mesh.subdivide_depth + 1)
	expect("a smooth curve", 1000.0 * pow(strip / 1000.0, 2) / 4.0 < 1.5, true)
	# Hidden by the fog from where it's drawn, not from where it would be
	state.set_param(B.FOG_FAR, 1100 * 256)
	drawn.refresh()
	expect("still in sight", drawn.solids[0].visible, true)
	state.set_bend(1000 * 256, 0, 0, 0)
	drawn.refresh()
	expect("bent into the fog", drawn.solids_shown < 2, true)
	state.set_bend(0, 0, 0, 0)
	drawn.refresh()
	expect("straight again", [drawn.planes[0].mesh == drawn.plane_mesh, drawn.solids[0].extra_cull_margin], [true, 0.0])
	drawn.free()

# The 3D image: no bigger than MAX_3D_SCALE, shown as big as the field anyway
func check_cost() -> void:
	var holder := Node2D.new()
	runner.root.add_child(holder)
	var drawn := SceneryRenderer.new(SceneryState.new())
	holder.add_child(drawn)
	var area := drawn.field_size() + Vector2.ONE * 2.0 * SceneryRenderer.MARGIN
	for s: float in [1.0, 1.5, 2.0]:
		holder.scale = Vector2.ONE * s
		drawn.refresh()
		var most := minf(s, SceneryRenderer.MAX_3D_SCALE)
		expect("its size at %.1fx" % s, drawn.viewport.size, Vector2i((area * most).ceil()))
		expect("it covers the field at %.1fx" % s, (Vector2(drawn.viewport.size) * drawn.corridor.scale - area).length() < 1.5, true)
	for level in [RenderSettings.Effects.FEW, RenderSettings.Effects.ALL]:
		RenderSettings.shared.set_effects(level)
		drawn.refresh()
		expect("smooth edges with every effect only", drawn.viewport.msaa_3d, SceneryRenderer.SMOOTHING if level == RenderSettings.Effects.ALL else Viewport.MSAA_DISABLED)
	holder.free()

# The sky turns against the bend: a circle of radius BEND_AT^2 / (2 * bend)
func check_sky() -> void:
	var state := SceneryState.new()
	var drawn := SceneryRenderer.new(state)
	var width := SceneryState.DEFAULT_SKY_WIDTH
	expect("still", drawn.sky_drift(width), 0.0)
	state.set_param(B.SPEED, 2 * 256)
	state.set_bend(250 * 256, 400 * 256, 0, 0)
	for k in 100:
		state.step()
	expect("200px of a circle 2000px wide", is_equal_approx(drawn.sky_drift(width), -200.0 / 2000.0), true)
	state.bend_turned *= 1000
	expect("it stays a small number", absf(drawn.sky_drift(width)) <= 2.0 * drawn.to_rad(width), true)
	drawn.free()
