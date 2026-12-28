extends "res://tests/plane_tests.gd"
# The objects of the background (SceneryObjects): single ones, rows and
# scatters, what a script does with them, and how they're drawn. The sky too.

const O := SceneryObjects.Param
const V := SceneryState.Param
const FAR := 1000 * 256

func test_objects(_cards: PackedStringArray) -> void:
	group = "objects"
	check_life()
	check_rows()
	check_scatter()
	check_settings()
	check_object_script()
	check_object_rollback()
	check_object_mistakes()
	check_sky()
	check_sky_script()
	check_objects_drawn()
	check_sky_drawn()

func of(objects: SceneryObjects, i: int, list: Array) -> Array:
	return list.map(func(p): return objects.value[i * O.COUNT + p])

# A background with its fog's end at a known place
func scenery() -> SceneryState:
	var state := SceneryState.new()
	state.set_param(V.FOG_FAR, FAR)
	state.set_param(V.SPEED, 10 * 256)
	return state

func check_life() -> void:
	var state := scenery()
	var objects := state.objects
	state.add_object(ECLNames.Props.LANTERN, 100, 200, 300, 0, 64)
	var first := objects.last_number
	expect("an object", [objects.find_object(first), objects.z[0], of(objects, 0, [O.X, O.Y, O.SIZE, O.OPACITY, O.GLOW, O.RED])], [0, FAR, [100, 200, 300, 256, 64, 255]])
	state.add_box(ECLNames.Surfaces.WOOD_FLOOR, 0, 0, Vector3i(256, 256, 512), 0)
	expect("a box: its front at the end of the fog", objects.z[1], FAR + 256)
	state.add_object(ECLNames.Props.LANTERN, 0, 0, 256, 500 * 256)
	expect("nearer", objects.z[2], 500 * 256)
	state.stop_objects(first)
	expect("nothing to stop", objects.last_z[0], SceneryObjects.ENDLESS)
	objects.change(objects.last_number, ECLNames.ObjectSettings.OBJECT_SIZE, [999, 0, 0], 90, 0)   # not over when it goes
	objects.remove(objects.last_number, 5)
	objects.change(first, ECLNames.ObjectSettings.OBJECT_SPEED, [-10 * 256, 0, 0], 0, 0)
	for k in 5:
		state.step()
	expect("faded out", [objects.is_used[2], objects.is_changing.count(1)], [0, 0])
	expect("on its own speed", FAR - objects.z[0], 50 * 256)
	# It has 1000 px to go at 20 px a frame, then 300 behind the camera
	for k in 60:
		state.step()
	expect("just behind the camera", objects.is_used[0], 1)
	state.step()
	expect("far behind it", [objects.is_used[0], objects.find_object(first)], [0, -1])
	state.add_object(ECLNames.Props.CLOUD, 7, 0, 256, 0)
	expect("its place taken again", [objects.find_object(objects.last_number), objects.last_number != first], [0, true])
	objects.change(first, ECLNames.ObjectSettings.OBJECT_POSITION, [99, 99, 0], 0, 0)
	objects.remove(first, 0)
	expect("orders to one that's gone", [objects.is_used[0], of(objects, 0, [O.X])], [1, [7]])
	for number in [0, -5, 127, 999999]:
		expect("not a number of one: %d" % number, objects.find_object(number), -1)
	state.clear_objects(true)
	expect("nothing left", objects.is_used.count(1), 0)

func check_rows() -> void:
	var state := scenery()
	var objects := state.objects
	state.add_row(ECLNames.Props.PILLAR, 0, 0, 100 * 256, 256)
	var row := objects.last_number
	state.add_box_row(ECLNames.Surfaces.WOOD_FLOOR, 0, 0, 100 * 256, Vector3i(256, 256, 200 * 256), 0, 256)
	expect("rows", [objects.find_object(row), objects.spacing[64], objects.z[65]], [64, 100 * 256, 256])
	state.stop_objects(row)
	expect("only one is stopped", [objects.last_z[64], objects.last_z[65]], [FAR, SceneryObjects.ENDLESS])
	state.clear_objects(false)
	expect("both are", [objects.last_z[64], objects.last_z[65]], [FAR, FAR + 100 * 256])
	for k in 130:
		state.step()
	expect("the last one goes by", objects.is_used[64], 1)
	state.step()
	expect("no more row", objects.is_used[64], 0)
	state.add_row(ECLNames.Props.PILLAR, 0, 0, 100 * 256, 256)
	row = objects.last_number
	state.stop_objects(row)
	objects.change(row, ECLNames.ObjectSettings.OBJECT_SPEED, [256, 0, 0], 0, 0)
	var first_z := objects.z[64]
	var end := objects.last_z[64]
	state.step()
	expect("a stopped row that moves: its end too", [objects.z[64] - first_z, objects.last_z[64] - end], [256, 256])

# The places of a scatter: always the same, inside its area, out of its gap
func check_scatter() -> void:
	var state := scenery()
	var objects := state.objects
	state.add_scatter(ECLNames.Props.CLOUD, 0, 0, 50, 800 * 256, 200 * 256, Vector2i(512, 128), 0, 0, 1234)
	var i := 64
	expect("a scatter", [objects.is_used[i], objects.spacing[i], objects.min_size[i], objects.max_size[i]], [1, FAR / 50, 128, 512])
	var sides := [0, 0]
	var nearest := 1 << 40
	var widest := 0
	var sizes := [1 << 40, 0]
	for n in 500:
		var place := objects.place_in_scatter(i, n)
		if absi(place.x) < 100 * 256 or absi(place.x) > 400 * 256 or place.z < 128 or place.z > 512 or place.y < n * objects.spacing[i] or place.y >= (n + 1) * objects.spacing[i]:
			fail("objects: number %d of a scatter is out of its place: %s" % [n, place])
			return
		sides[int(place.x > 0)] += 1
		nearest = mini(nearest, absi(place.x))
		widest = maxi(widest, absi(place.x))
		sizes = [mini(sizes[0], place.z), maxi(sizes[1], place.z)]
	expect("on both sides", sides.min() > 200, true)
	expect("everywhere in its area", [nearest < 105 * 256, widest > 395 * 256, sizes[0] < 135, sizes[1] > 505], [true, true, true, true])
	var places := range(20).map(func(n): return objects.place_in_scatter(i, n))
	state.add_scatter(ECLNames.Props.CLOUD, 0, 0, 50, 800 * 256, 200 * 256, Vector2i(128, 512), 0, 0, 1234)
	expect("the same seed", range(20).map(func(n): return objects.place_in_scatter(65, n)), places)
	state.add_scatter(ECLNames.Props.CLOUD, 0, 0, 50, 800 * 256, 200 * 256, Vector2i(128, 512), 0, 0, 99)
	expect("another seed", range(20).map(func(n): return objects.place_in_scatter(66, n)) != places, true)
	state.add_scatter(ECLNames.Props.CLOUD, 0, 0, 9999, 0, 500, Vector2i(256, 256), 0, 0, 5)
	expect("as many as there can be, in a line", [objects.spacing[67], objects.place_in_scatter(67, 3).x, objects.place_in_scatter(67, 3).z], [FAR / SceneryObjects.MAX_SCATTERED, 0, 256])

func check_settings() -> void:
	var state := scenery()
	var objects := state.objects
	var N := ECLNames.ObjectSettings
	expect("as many settings as names", SceneryObjects.SETTINGS.size(), N.size())
	state.add_object(ECLNames.Props.CLOUD, 0, 0, 256, 0)
	var it := objects.last_number
	objects.change(it, N.OBJECT_POSITION, [1000, -500, 0], 10, 0)
	for k in 5:
		state.step()
	expect("half way", of(objects, 0, [O.X, O.Y]), [500, -250])
	for k in 5:
		state.step()
	expect("there", [of(objects, 0, [O.X, O.Y]), objects.is_changing.count(1)], [[1000, -500], 0])
	for change in [[N.OBJECT_SIZE, [-4, 0, 0]], [N.OBJECT_ANGLE, [512, 0, 0]], [N.OBJECT_FACING, [-1024, 0, 0]], [N.OBJECT_OPACITY, [999, 0, 0]],
			[N.OBJECT_TINT, [-5, 300, 40]], [N.OBJECT_GLOW, [9999, 0, 0]], [N.OBJECT_SPEED, [1 << 24, 0, 0]]]:
		objects.change(it, change[0], change[1], 0, 0)
	expect("limits", of(objects, 0, [O.SIZE, O.ANGLE, O.FACING, O.OPACITY, O.RED, O.GREEN, O.BLUE, O.GLOW, O.SPEED]),
			[1, 512, -1024, 256, 0, 255, 40, SceneryState.MAX_OBJECT_GLOW, SceneryObjects.MAX_SPEED])
	objects.change(it, N.OBJECT_OPACITY, [0, 0, 0], 0, 0)
	expect("hidden isn't removed", objects.is_used[0], 1)

func check_object_script() -> void:
	var game := stage_of("""
	Decoration kept = null;
	void main() {
		This.kept = Background.add_object(Prop.LANTERN, at=(1px, 2px), size=2x, distance=700px, glow=0.5x);
		Decoration box = Background.add_box(Surface.WOOD_FLOOR, at=(3px, 4px), width=10px, height=20px, depth=30px, distance=700px);
		Decoration row = Background.add_object_row(Prop.PILLAR, at=(5px, 6px), spacing=90px, distance=1px);
		Decoration boxes = Background.add_box_row(Surface.WOOD_FLOOR, at=(0px, 0px), spacing=80px, width=10px, height=10px, depth=0px, distance=2px);
		Decoration field = Background.scatter(Prop.CLOUD, amount=20, width=500px, y=-30px, x=9px, gap=100px, min_size=0.5x, max_size=2x, distance=3px, glow=1x);
		box.set_angle(45deg);
		box.set_facing(90deg);
		box.set_size(0.5x);
		row.set_speed(-1px);
		row.set_tint(1, 2, 3);
		boxes.stop();
		field.set_opacity(0.25x);
		wait(20f);
		This.change_it();
		box.remove();
		field.remove(over=30f);
		wait(20f);
	}
	void change_it() { This.kept.move_to((3px, 4px)); This.kept.set_glow(1x); }""")
	if game == null:
		return
	play(game, 15)
	var objects := game.scenery.objects
	expect("the object", [objects.prop[0], of(objects, 0, [O.X, O.Y, O.SIZE, O.GLOW])], [ECLNames.Props.LANTERN, [256, 512, 512, 128]])
	expect("the box", [objects.prop[1], objects.box_w[1], objects.box_h[1], objects.box_d[1], of(objects, 1, [O.X, O.Y, O.ANGLE, O.FACING, O.SIZE])],
			[ECLNames.Surfaces.WOOD_FLOOR, 2560, 5120, 7680, [768, 1024, 512, 1024, 128]])
	expect("the row", [objects.spacing[64], of(objects, 64, [O.X, O.Y, O.SPEED, O.RED, O.GREEN, O.BLUE]), objects.last_z[64]], [90 * 256, [1280, 1536, -256, 1, 2, 3], SceneryObjects.ENDLESS])
	expect("the row of boxes", [objects.spacing[65], objects.last_z[65] < SceneryObjects.ENDLESS], [80 * 256, true])
	expect("the scatter", [objects.area[66], objects.gap[66], objects.min_size[66], objects.max_size[66], objects.z[66], of(objects, 66, [O.X, O.Y, O.OPACITY, O.GLOW])],
			[500 * 256, 100 * 256, 128, 512, 768, [2304, -7680, 64, 256]])
	expect("the ones there are", objects.is_used.count(1), 5)
	play(game, 20)
	expect("later", [of(objects, 0, [O.X, O.Y, O.GLOW]), objects.is_used[1], objects.is_used[66], of(objects, 66, [O.OPACITY])[0] < 64], [[768, 1024, 256], 0, 1, true])
	play(game, 25)
	expect("faded out by a script", objects.is_used[66], 0)

func check_object_rollback() -> void:
	var game := stage_of("""void main() {
		Background.set_speed(4px);
		Background.set_sky(Image.DAWN_PEAKS, over=30f);
		Background.set_sky_speed(2deg, over=60f);
		Decoration rocks = Background.scatter(Prop.ICE_SHARD, amount=30, width=900px);
		Decoration lamp = Background.add_object(Prop.LANTERN, at=(0px, 0px), distance=700px);
		lamp.move_to((50px, 50px), over=60f, ease=Easing.OUT);
		rocks.set_size(2x, over=70f, ease=Easing.IN);
		wait(40f);
		Background.set_sky(Image.CITY_NIGHT, over=40f);
		rocks.stop();
		lamp.remove(over=50f);
		Background.scatter(Prop.CLOUD, amount=5, width=100px);
		wait(100f);
	}""")
	if game == null:
		return
	play(game, 20)
	var objects := game.scenery.objects
	expect("how long, and its easing", [objects.tween_total[O.X], objects.tween_ease[O.X], objects.tween_total[64 * O.COUNT + O.SIZE], objects.tween_ease[64 * O.COUNT + O.SIZE]],
			[60, ECLNames.Easing.OUT, 70, ECLNames.Easing.IN])
	var saved := game.snapshot()
	var hashes := []
	for k in 100:
		game.step(0)
		hashes.append(game.state_hash())
	var second_seed := objects.scatter_seed[65]
	game.restore(saved)
	for k in 100:
		game.step(0)
		if game.state_hash() != hashes[k]:
			fail("objects: another state after a rollback, %d frames later" % (k + 1))
			return
	expect("the same places after it", [objects.scatter_seed[65], second_seed != 0], [second_seed, true])
	for changed in [func(): objects.z[0] += 1, func(): objects.scatter_seed[64] += 2, func(): game.scenery.sky_drift += 1]:
		var before := game.state_hash()
		changed.call()
		expect("in the hash", game.state_hash() != before, true)

func check_object_mistakes() -> void:
	for case in [
		["Decoration d = Background.add_object(Prop.CLOUD, at=(0px, 0px)); d.sink();", "a Decoration has no sink()"],
		["Decoration d = Background.add_object(Prop.CLOUD, at=(0px, 0px)); if (d > 2) { wait(1f); }", "a Decoration can only be compared with == and !="],
		["Plane p = Background.add_object(Prop.CLOUD, at=(0px, 0px));", "p needs a plane of the background"],
		["Background.scatter(Prop.CLOUD, amount=5);", "needs width"],
	]:
		var compiler := StgCompiler.new()
		compiler.quiet = true
		compiler.compile("objects", "class S : Stage { void main() { %s wait(1f); } }" % case[0])
		if compiler.errors.is_empty() or not str(compiler.errors).contains(case[1]):
			fail("objects: '%s' should say '%s', says %s" % [case[0], case[1], compiler.errors])

func check_sky() -> void:
	var state := SceneryState.new()
	var I := ECLNames.Images
	expect("no sky at first", [state.has_sky(), state.sky_to], [false, SceneryState.NONE])
	state.set_sky(I.DAWN_PEAKS, 10, 0, -100)
	expect("fading in", [state.sky_to, state.sky_width_to, state.sky_bottom_to, state.value[V.SKY_MIX], state.tween_total[V.SKY_SWAP]], [I.DAWN_PEAKS, SceneryState.DEFAULT_SKY_WIDTH, -100, 0, 0])   # nothing to swap with
	for k in 10:
		state.step()
	expect("there", [state.value[V.SKY_MIX], state.sky_from, state.sky_bottom_from], [256, I.DAWN_PEAKS, -100])
	state.set_sky(I.CITY_NIGHT, 10, 512, 0)
	for k in 5:
		state.step()
	expect("from one to the other", [state.sky_from, state.sky_to, state.value[V.SKY_SWAP], state.value[V.SKY_MIX]], [I.DAWN_PEAKS, I.CITY_NIGHT, 128, 256])
	for k in 5:
		state.step()
	expect("the other", [state.sky_from, state.sky_width_from, state.value[V.SKY_SWAP]], [I.CITY_NIGHT, 512, 0])
	state.set_param(V.SKY_SPEED, 100)
	for k in 60:
		state.step()
	expect("turned by its speed in a second", state.sky_drift, 100 * 60)
	state.set_sky_color(10, 20, 30, 10)   # nothing to change from: the color at once, faded in
	expect("its color", [state.value[V.SKY_R], state.value[V.SKY_B], state.value[V.SKY_COLOR_MIX]], [10, 30, 0])
	for k in 10:
		state.step()
	state.hide_sky(10)
	for k in 9:
		state.step()
	expect("still there", state.has_sky(), true)
	state.step()
	expect("no more", [state.has_sky(), state.sky_from, state.sky_to], [false, SceneryState.NONE, SceneryState.NONE])

func check_sky_script() -> void:
	var game := stage_of("""void main() {
		Background.set_sky(Image.DAWN_PEAKS, over=0f, width=90deg, bottom=-45deg);
		Background.set_sky_color(1, 2, 3);
		Background.set_sky_fog(45deg);
		Background.set_sky_speed(45deg);
		wait(20f);
		Background.hide_sky();
		wait(20f);
	}""")
	if game == null:
		return
	play(game, 15)
	var state := game.scenery
	expect("the sky of a script", [state.sky_to, state.sky_width_to, state.sky_bottom_to, [V.SKY_MIX, V.SKY_R, V.SKY_G, V.SKY_B, V.SKY_COLOR_MIX, V.SKY_FOG, V.SKY_SPEED].map(func(p): return state.value[p])],
			[ECLNames.Images.DAWN_PEAKS, 1024, -512, [256, 1, 2, 3, 256, 512, 512]])
	play(game, 15)
	expect("hidden by a script", state.has_sky(), false)

func check_objects_drawn() -> void:
	var state := scenery()
	var drawn := SceneryRenderer.new(state)
	runner.root.add_child(drawn)
	for shader: Shader in drawn.solid_shaders:
		expect("a shader that can't be read", shader.get_shader_uniform_list().is_empty(), false)
	var shown := func() -> Array[MeshInstance3D]:
		drawn.refresh()
		return drawn.solids.slice(0, drawn.solids_shown)
	expect("nothing", [shown.call().size(), drawn.glowing], [0, false])
	state.add_box(ECLNames.Surfaces.WOOD_FLOOR, 10 * 256, 20 * 256, Vector3i(30 * 256, 40 * 256, 50 * 256), 400 * 256, 128)
	var box := state.objects.last_number
	var node: MeshInstance3D = shown.call()[0]
	expect("a box", [node.transform.origin.round(), node.transform.basis.get_scale().round(), node.mesh == drawn.box_mesh, drawn.glowing], [Vector3(10, 20, -400), Vector3(30, 40, 50), true, true])
	expect("solid", node.material_override.shader == drawn.solid_shaders[SceneryRenderer.Look.SOLID], true)
	var N := ECLNames.ObjectSettings
	state.objects.change(box, N.OBJECT_SIZE, [512, 0, 0], 0, 0)
	state.objects.change(box, N.OBJECT_FACING, [1024, 0, 0], 0, 0)
	state.objects.change(box, N.OBJECT_OPACITY, [128, 0, 0], 0, 0)
	state.objects.change(box, N.OBJECT_TINT, [255, 0, 51], 0, 0)
	node = shown.call()[0]
	var given: ShaderMaterial = node.material_override
	expect("changed", [node.transform.basis.get_scale().round(), (node.transform.basis * Vector3.RIGHT).normalized().round(), given.shader == drawn.solid_shaders[SceneryRenderer.Look.CLEAR],
			given.get_shader_parameter("opacity"), given.get_shader_parameter("tint").is_equal_approx(Vector3(1, 0, 0.2))], [Vector3(60, 80, 100), Vector3(0, 0, 1), true, 0.5, true])
	state.objects.change(box, N.OBJECT_FACING, [0, 0, 0], 0, 0)
	state.objects.change(box, N.OBJECT_ANGLE, [1024, 0, 0], 0, 0)
	node = shown.call()[0]
	expect("on its right side", (node.transform.basis * Vector3.UP).normalized().round(), Vector3.RIGHT)
	state.objects.change(box, N.OBJECT_OPACITY, [0, 0, 0], 0, 0)
	expect("hidden", [shown.call().size(), drawn.glowing], [0, false])
	state.clear_objects(true)
	# A scatter stands on its ground, whatever the sizes
	state.add_scatter(ECLNames.Props.CLOUD, 0, -100 * 256, 40, 600 * 256, 0, Vector2i(128, 512), 256, 0, 77)
	var count := [1000, 0]
	for k in 300:
		state.step()
		if k % 20 == 0:
			var nodes: Array[MeshInstance3D] = shown.call()
			count = [mini(count[0], nodes.size()), maxi(count[1], nodes.size())]
			for one in nodes:
				var ground := one.transform.origin.y - one.transform.basis.get_scale().y / 2.0
				if absf(ground + 100.0) > 0.6:
					fail("objects: one of a scatter is at %.1f px, not on the ground" % ground)
					drawn.free()
					return
	expect("about as many as asked in sight: %s" % [count], [count[0] >= 30, count[1] <= 60], [true, true])
	drawn.free()

func check_sky_drawn() -> void:
	var shader := Shader.new()
	shader.code = SceneryRenderer.SKY_SHADER
	expect("the sky's shader", shader.get_shader_uniform_list().is_empty(), false)
	var state := SceneryState.new()
	var drawn := SceneryRenderer.new(state)
	runner.root.add_child(drawn)
	drawn.refresh()
	expect("no sky drawn", [drawn.sky.visible, drawn.plane_materials[0].get_shader_parameter("has_sky")], [false, false])
	state.set_sky(ECLNames.Images.DAWN_PEAKS, 0, 1024, 512)
	state.sky_drift = 60 * 512
	state.set_param(V.CAM_X, 500 * 256)
	drawn.refresh()
	var given := func(name: String) -> Variant: return drawn.sky_material.get_shader_parameter(name)
	var image := SceneryCatalog.image(ECLNames.Images.DAWN_PEAKS)
	expect("a sky", [drawn.sky.visible, drawn.plane_materials[0].get_shader_parameter("has_sky"), given.call("sky_b") == image], [true, true, true])
	expect("around the camera", drawn.sky.position.is_equal_approx(drawn.camera.position), true)
	expect("where and how big", [snappedf(given.call("sky_size_b").x, 0.001), snappedf(given.call("sky_size_b").y, 0.001), snappedf(given.call("sky_bottom").y, 0.001), snappedf(given.call("sky_drift_b"), 0.001)],
			[snappedf(PI / 2, 0.001), snappedf(PI / 2 * image.get_height() / image.get_width(), 0.001), snappedf(PI / 4, 0.001), snappedf(PI / 4, 0.001)])
	drawn.free()
