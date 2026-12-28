extends "res://tests/test_group.gd"
# The planes of the background (SceneryPlanes): the corridor's sides and the
# ones a script adds, what the language does with them, and how they're drawn.

const P := SceneryPlanes.Param

var group := "planes"   # in the messages

func test_planes(_cards: PackedStringArray) -> void:
	check_sides()
	check_added()
	check_changes()
	check_script()
	check_rollback()
	check_mistakes()
	check_drawing()

func expect(what: String, got: Variant, wanted: Variant) -> void:
	if got != wanted:
		fail("%s: %s: %s, not %s" % [group, what, got, wanted])

func value(planes: SceneryPlanes, i: int, p: int) -> int:
	return planes.value[i * P.COUNT + p]

func values(planes: SceneryPlanes, i: int, list: Array) -> Array:
	return list.map(func(p): return value(planes, i, p))

# A stage from the text of its main, and the methods after it
func stage_of(code: String) -> GameState:
	var path := "user://plane_%d_%d.ir5f" % [OS.get_process_id(), hash(code)]
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("class S : Stage {\n%s\n}" % code)
	file.close()
	var game: GameState = Scenario.create_stage(path)
	DirAccess.remove_absolute(path)
	if game == null:
		fail(group + ": a test stage doesn't compile")
	return game

func play(game: GameState, count: int) -> void:
	for k in count:
		game.step(0)

func check_sides() -> void:
	var planes := SceneryState.new().planes
	expect("the sides at first", [planes.is_used.count(1), planes.surface_to.slice(0, 4), values(planes, 0, [P.OPACITY, P.SIZE, P.RED, P.MIX])],
			[4, PackedInt32Array(SceneryState.DEFAULT_SURFACES), [256, 0, 255, 256]])
	expect("their numbers", [1, 4, 5, 6, 0, 7, 63, -1].map(planes.find_planes), [[0], [3], [2, 3], [0, 1, 2, 3], [], [], [], []])
	planes.set_surface("GTX", ECLNames.Sides.WALLS + 1, ECLNames.Surfaces.STARS, 0, 10)
	expect("both walls fade", planes.surface_to.slice(0, 4), PackedInt32Array([0, 4, 5, 5]))
	for k in 4:
		planes.step()
	planes.set_surface("GTX", 3, ECLNames.Surfaces.WATER, 5120, 10)   # less than half way: from the first image
	expect("another image early", [planes.surface_from[2], planes.surface_to[2], planes.size_from[2], value(planes, 2, P.MIX)], [ECLNames.Surfaces.BRICK_WALL, ECLNames.Surfaces.WATER, 0, 0])
	for k in 8:
		planes.step()
	planes.set_surface("GTX", 3, ECLNames.Surfaces.STARS, 2560, 0)   # past half way: from the second one, with its size
	expect("another image late", [planes.surface_from[2], planes.surface_to[2], planes.size_from[2], value(planes, 2, P.SIZE), value(planes, 2, P.MIX)],
			[ECLNames.Surfaces.WATER, ECLNames.Surfaces.STARS, 5120, 2560, 256])

func add(planes: SceneryPlanes) -> int:
	planes.add(ECLNames.Surfaces.WATER, 100, -200, 0, 0, 5120, 128, 0, false)
	return planes.last_number

func check_added() -> void:
	var planes := SceneryState.new().planes
	var first := add(planes)
	expect("a plane", [planes.find_planes(first), values(planes, 4, [P.X, P.Y, P.SIZE, P.OPACITY])], [[4], [100, -200, 5120, 128]])
	planes.change(first, ECLNames.PlaneSettings.PLANE_TINT, [10, 20, 30], 50, 0)
	planes.remove(first, 10)
	for k in 9:
		planes.step()
	expect("fading out", [planes.is_used[4], value(planes, 4, P.OPACITY) > 0], [1, true])
	planes.step()
	expect("gone", [planes.is_used[4], planes.find_planes(first), planes.is_changing.count(1)], [0, [], 0])
	var second := add(planes)
	expect("its place taken again", [planes.find_planes(second), second != first, planes.find_planes(first), value(planes, 4, P.RED)], [[4], true, [], 255])
	planes.change(first, ECLNames.PlaneSettings.PLANE_OPACITY, [0, 0, 0], 0, 0)   # of the one that's gone
	expect("an order to one that's gone", value(planes, 4, P.OPACITY), 128)
	planes.change(second, ECLNames.PlaneSettings.PLANE_OPACITY, [0, 0, 0], 0, 0)
	expect("hidden isn't removed", planes.is_used[4], 1)
	planes.remove(second, 0)
	expect("removed while hidden", planes.is_used[4], 0)

func check_changes() -> void:
	var planes := SceneryState.new().planes
	var i := 4
	var plane := add(planes)
	var S := ECLNames.PlaneSettings
	expect("as many settings as names", SceneryPlanes.SETTINGS.size(), S.size())
	planes.change(plane, S.PLANE_POSITION, [1100, 800, 0], 10, 0)
	planes.change(plane, S.PLANE_SCROLL, [3, -5, 0], 0, 0)
	for k in 5:
		planes.step()
	expect("half way", [values(planes, i, [P.X, P.Y]), planes.slide_x[i], planes.slide_y[i]], [[600, 300], 15, -25])
	for k in 20:
		planes.step()
	expect("there", values(planes, i, [P.X, P.Y]), [1100, 800])
	planes.change(plane, S.PLANE_WIDTH, [2560, 0, 0], 10, 0)
	expect("a width from 0", value(planes, i, P.WIDTH), 2560)
	planes.change(plane, S.PLANE_WIDTH, [5120, 0, 0], 10, 0)
	expect("a width from a width", value(planes, i, P.WIDTH), 2560)
	planes.change(plane, S.PLANE_WIDTH, [0, 0, 0], 10, 0)
	planes.step()
	expect("a width to 0", value(planes, i, P.WIDTH), 0)
	planes.change(plane, S.PLANE_TINT, [-5, 300, 40], 0, 0)
	planes.change(plane, S.PLANE_OPACITY, [999, 0, 0], 0, 0)
	planes.change(plane, S.PLANE_GLOW, [9999, 0, 0], 0, 0)
	planes.change(plane, S.PLANE_ANGLE, [-1024, 0, 0], 0, 0)
	expect("limits", values(planes, i, [P.RED, P.GREEN, P.BLUE, P.OPACITY, P.GLOW, P.ANGLE]), [0, 255, 40, 256, SceneryState.MAX_OBJECT_GLOW, -1024])

func check_script() -> void:
	var game := stage_of("""
	Plane kept = null;
	void main() {
		Background.hide_side(Side.WALLS, over=10f);
		Background.set_texture(Side.FLOOR, Surface.WATER, size=20px);
		This.kept = Background.add_floor(Surface.WATER, y=-50px);
		Plane wall = Background.add_wall(Surface.STARS, x=30px, height=40px, texture_size=10px, opacity=0.5x, glow=1x);
		Plane slope = Background.add_plane(Surface.STARS, at=(1px, 2px), angle=90deg);
		Background.add_ceiling(Surface.STARS);
		wall.set_texture(Surface.WATER, size=8px);
		slope.set_angle(45deg);
		slope.set_width(9px);
		slope.set_texture_size(7px);
		Plane sides = Background.get_side(Side.ALL);
		sides.set_tint(1, 2, 3);
		wait(20f);
		This.change_it();
		This.kept.set_scroll((1px, 2px));
		Background.show_side(Side.LEFT);
		slope.remove();
		wait(20f);
	}
	void change_it() { This.kept.move_to((3px, 4px)); This.kept.set_opacity(0.25x); This.kept.set_glow(0.5x); }""")
	if game == null:
		return
	play(game, 15)
	var planes := game.scenery.planes
	expect("the sides", [values(planes, 0, [P.SIZE, P.OPACITY, P.BLUE]), values(planes, 2, [P.OPACITY, P.RED]), value(planes, 3, P.OPACITY)], [[5120, 256, 3], [0, 1], 0])
	expect("the floor", values(planes, 4, [P.X, P.Y, P.WIDTH, P.SIZE, P.OPACITY]), [0, -12800, 0, SceneryPlanes.DEFAULT_SIZE, 256])
	expect("the wall", [values(planes, 5, [P.X, P.Y, P.ANGLE, P.WIDTH, P.SIZE, P.OPACITY, P.GLOW]), planes.is_upright[5], planes.surface_to[5]],
			[[7680, 0, 1024, 10240, 2048, 128, 256], 1, ECLNames.Surfaces.WATER])
	expect("the slope", [values(planes, 6, [P.X, P.Y, P.ANGLE, P.WIDTH, P.SIZE]), planes.is_upright[6]], [[256, 512, 512, 2304, 1792], 0])
	expect("the ceiling", values(planes, 7, [P.Y, P.ANGLE]), [51200, 0])
	play(game, 15)
	expect("later", [values(planes, 4, [P.X, P.Y, P.OPACITY, P.GLOW, P.SCROLL_X, P.SCROLL_Y]), value(planes, 2, P.OPACITY), value(planes, 3, P.OPACITY), planes.is_used[6]],
			[[768, 1024, 64, 128, 256, 512], 256, 0, 0])

func check_rollback() -> void:
	var game := stage_of("""void main() {
		Plane water = Background.add_floor(Surface.WATER);
		water.set_scroll((1px, 2px), over=50f);
		water.move_to((50px, 50px), over=60f, ease=Easing.OUT);
		wait(40f);
		water.set_texture(Surface.STARS, over=30f);
		water.remove(over=50f);
		wait(100f);
	}""")
	if game == null:
		return
	play(game, 20)
	var moved := 4 * P.COUNT + P.X
	expect("how long, and its easing", [game.scenery.planes.tween_total[moved], game.scenery.planes.tween_ease[moved]], [60, ECLNames.Easing.OUT])
	var saved := game.snapshot()
	var hashes := []
	for k in 100:
		game.step(0)
		hashes.append(game.state_hash())
	game.restore(saved)
	for k in 100:
		game.step(0)
		if game.state_hash() != hashes[k]:
			fail("planes: another state after a rollback, %d frames later" % (k + 1))
			return
	var before := game.state_hash()
	game.scenery.planes.slide_x[0] += 1
	expect("in the hash", game.state_hash() != before, true)

func check_mistakes() -> void:
	for case in [
		["Plane p = Background.add_floor(Surface.WATER); p.sink();", "a Plane has no sink()"],
		["Plane p = 3;", "p"],
		["Plane p = Background.add_floor(Surface.WATER); if (p > 2) { wait(1f); }", "a Plane can only be compared with == and !="],
		["Plane p = Background.add_wall(Surface.WATER);", "needs x"],
	]:
		var compiler := StgCompiler.new()
		compiler.quiet = true
		compiler.compile("planes", "class S : Stage { void main() { %s wait(1f); } }" % case[0])
		if compiler.errors.is_empty() or not str(compiler.errors).contains(case[1]):
			fail("planes: '%s' should say '%s', says %s" % [case[0], case[1], compiler.errors])

# What the shader is given: the sides where the corridor has them, and a size
# that doesn't depend on the plane's
func check_drawing() -> void:
	for alpha in ["", "ALPHA = c.a * opacity;"]:
		var shader := Shader.new()
		shader.code = SceneryRenderer.PLANE_SHADER % alpha
		expect("a shader that can't be read", shader.get_shader_uniform_list().is_empty(), false)
	var state := SceneryState.new()
	var drawn := SceneryRenderer.new(state)
	runner.root.add_child(drawn)
	drawn.refresh()
	expect("the sides, drawn", drawn.planes.map(func(m): return m.visible).count(true), 4)
	var given := func(k: int, name: String) -> Variant: return drawn.planes[k].material_override.get_shader_parameter(name)
	expect("solid", range(4).map(func(k): return drawn.planes[k].material_override == drawn.plane_materials[k]), [true, true, true, true])
	expect("as wide as the side", range(4).map(func(k): return given.call(k, "across_size").y), [320.0, 320.0, 400.0, 400.0])
	expect("where they are", range(4).map(func(k): return drawn.planes[k].transform.origin.round()),
			[Vector3(0, -200, -2700), Vector3(0, 200, -2700), Vector3(-160, 0, -2700), Vector3(160, 0, -2700)])
	expect("which way their image runs", range(4).map(func(k): return [given.call(k, "upright"), given.call(k, "flip")]).slice(2), [[true, 1.0], [true, -1.0]])
	state.planes.change(ECLNames.Sides.WALLS + 1, ECLNames.PlaneSettings.PLANE_OPACITY, [0, 0, 0], 0, 0)
	state.planes.change(1, ECLNames.PlaneSettings.PLANE_OPACITY, [100, 0, 0], 0, 0)
	state.planes.add(ECLNames.Surfaces.WATER, 0, -100 * 256, 0, 0, 80 * 256, 256, 256, false)
	state.set_param(SceneryState.Param.CAM_X, 500 * 256)
	drawn.refresh()
	expect("hidden", drawn.planes.map(func(m): return m.visible).slice(0, 6), [true, true, false, false, true, false])
	expect("see-through", drawn.planes[0].material_override == drawn.clear_materials[0], true)
	expect("without a width: around the camera", [drawn.planes[4].transform.origin.round(), given.call(4, "middle"), drawn.planes[4].transform.basis.x.length() >= 2.0 * SceneryRenderer.LENGTH],
			[Vector3(500, -100, -2700), Vector2(0, -100), true])
	expect("the image's size", [given.call(4, "across_size").y, given.call(4, "tile").y], [80.0, 80.0])
	expect("it glows", drawn.glowing, true)
	drawn.free()
