extends "res://tests/plane_tests.gd"
# Mist, rain, snow, petals and fireflies in the background (SceneryWeather):
# their life, their settings, what a script does with them, and what's drawn.

const W := SceneryWeather.Param
const Kinds := ECLNames.Weather
const Set := ECLNames.WeatherSettings
const GROUND := -200 * 256

func test_weather(_cards: PackedStringArray) -> void:
	group = "weather"
	check_life()
	check_settings()
	check_movement()
	check_weather_script()
	check_weather_rollback()
	check_weather_mistakes()
	check_drawn()

func of(weather: SceneryWeather, i: int, list: Array) -> Array:
	return list.map(func(p): return weather.value[i * W.COUNT + p])

func check_life() -> void:
	var weather := SceneryState.new().weather
	expect("as many as names", [SceneryWeather.KINDS.size(), WeatherRenderer.LOOKS.size(), SceneryWeather.SETTINGS.size()], [Kinds.size(), Kinds.size(), Set.size()])
	weather.add(Kinds.SNOW, 256, GROUND, 0, 10)
	var snow := weather.last_number
	expect("coming", [weather.find_effect(snow), weather.kind[0], weather.ground[0], of(weather, 0, [W.AMOUNT, W.HEIGHT, W.WIND_X, W.RED])], [0, Kinds.SNOW, GROUND, [0, 640 * 256, 32, 235]])
	for k in 5:
		weather.step()
	expect("half way", of(weather, 0, [W.AMOUNT]), [128])
	weather.add(Kinds.MIST, 9999, 7, 80 * 256, 0)
	expect("at once, with a height, as much as there can be", [weather.ground[1], of(weather, 1, [W.AMOUNT, W.HEIGHT])], [7, [512, 80 * 256]])
	weather.change(snow, Set.WEATHER_TINT, [1, 2, 3], 90, 0)   # not over when it goes
	weather.remove(snow, 10)
	weather.change(snow, Set.WEATHER_AMOUNT, [256, 0, 0], 0, 0)   # too late
	for k in 9:
		weather.step()
	expect("almost gone", weather.is_used[0], 1)
	weather.step()
	expect("gone", [weather.is_used[0], weather.find_effect(snow), weather.is_changing.count(1)], [0, -1, 0])
	weather.add(Kinds.RAIN, 256, 0, 0, 0)
	expect("its place taken again, from the start", [weather.find_effect(weather.last_number), weather.last_number != snow, weather.age[0], weather.drift_x[0]], [0, true, 0, 0])
	weather.change(snow, Set.WEATHER_AMOUNT, [5, 0, 0], 0, 0)
	weather.remove(snow, 0)
	expect("orders to one that's gone", [weather.is_used[0], of(weather, 0, [W.AMOUNT])], [1, [256]])
	for number in [0, -5, 63, 999999]:
		expect("not a number of one: %d" % number, weather.find_effect(number), -1)
	weather.remove(weather.last_number, 0)
	expect("removed at once", weather.is_used[0], 0)

func check_settings() -> void:
	var weather := SceneryState.new().weather
	weather.add(Kinds.MIST, 256, GROUND, 0, 0)
	var it := weather.last_number
	weather.change(it, Set.WEATHER_AMOUNT, [-5, 0, 0], 0, 0)
	weather.change(it, Set.WEATHER_HEIGHT, [-5, 0, 0], 0, 0)
	weather.change(it, Set.WEATHER_WIND, [1 << 24, -(1 << 24), 0], 0, 0)
	weather.change(it, Set.WEATHER_TINT, [-5, 300, 40], 0, 0)
	expect("limits", of(weather, 0, range(W.COUNT)), [0, 256, SceneryWeather.MAX_WIND, -SceneryWeather.MAX_WIND, 0, 255, 40])
	expect("none of it isn't removed", weather.is_used[0], 1)
	weather.change(it, Set.WEATHER_AMOUNT, [256, 0, 0], 10, 0)
	for k in 10:
		weather.step()
	expect("back", of(weather, 0, [W.AMOUNT]), [256])

func check_movement() -> void:
	var weather := SceneryState.new().weather
	weather.add(Kinds.RAIN, 256, GROUND, 640 * 256, 0)
	weather.change(weather.last_number, Set.WEATHER_WIND, [100, -40, 0], 0, 0)
	for k in 10:
		weather.step()
	var turn := SceneryWeather.FALL_TURN
	expect("pushed, fallen, older", [weather.drift_x[0], weather.drift_y[0], weather.fallen[0], weather.age[0]], [1000, -400, 10 * (3584 * turn / (640 * 256)), 10])
	var before := weather.fallen[0]
	weather.change(weather.last_number, Set.WEATHER_HEIGHT, [320 * 256, 0, 0], 0, 0)
	expect("no jump with another height", weather.fallen[0], before)
	weather.step()
	expect("twice the part of half the height", weather.fallen[0] - before, 3584 * turn / (320 * 256))
	for k in 3000:
		weather.step()
		if weather.fallen[0] < 0 or weather.fallen[0] >= turn * SceneryWeather.FALL_TURNS:
			fail("weather: fallen too far: %d" % weather.fallen[0])
			return

func check_weather_script() -> void:
	var game := stage_of("""
	StageEffect mist = null;
	void main() {
		This.mist = Background.add_effect(Effect.MIST, amount=0.5x, y=-100px, height=80px);
		StageEffect rain = Background.add_effect(Effect.RAIN);
		rain.set_wind((-3px, 2px));
		rain.set_amount(2x);
		Background.add_effect(Effect.FIREFLIES, over=2s);
		wait(20f);
		This.change_it();
		rain.remove(over=30f);
		wait(60f);
	}
	void change_it() { This.mist.set_height(50px); This.mist.set_tint(1, 2, 3); }""")
	if game == null:
		return
	play(game, 15)
	var weather := game.scenery.weather
	expect("the ones of a script", [weather.is_used.count(1), weather.kind.slice(0, 3), weather.ground.slice(0, 2)], [3, PackedInt32Array([Kinds.MIST, Kinds.RAIN, Kinds.FIREFLIES]), PackedInt32Array([-100 * 256, GROUND])])
	expect("the mist", of(weather, 0, [W.AMOUNT, W.HEIGHT]), [128, 80 * 256])
	expect("the rain", of(weather, 1, [W.AMOUNT, W.WIND_X, W.WIND_Y]), [512, -768, 512])
	expect("the fireflies are coming", [weather.tween_total[2 * W.COUNT], of(weather, 2, [W.AMOUNT])[0] < 60], [120, true])
	play(game, 15)
	expect("changed", of(weather, 0, [W.HEIGHT, W.RED, W.GREEN, W.BLUE]), [50 * 256, 1, 2, 3])
	expect("less rain", of(weather, 1, [W.AMOUNT])[0] < 512, true)
	play(game, 30)
	expect("no more rain", weather.is_used.slice(0, 3), PackedByteArray([1, 0, 1]))

func check_weather_rollback() -> void:
	var game := stage_of("""void main() {
		StageEffect snow = Background.add_effect(Effect.SNOW, over=60f);
		wait(30f);
		snow.set_wind((2px, 1px), over=40f);
		snow.set_height(300px, over=50f, ease=Easing.OUT);
		wait(40f);
		snow.remove(over=20f);
		Background.add_effect(Effect.PETALS, over=30f);
		wait(100f);
	}""")
	if game == null:
		return
	play(game, 20)
	var saved := game.snapshot()
	var hashes := []
	for k in 90:
		game.step(0)
		hashes.append(game.state_hash())
	game.restore(saved)
	for k in 90:
		game.step(0)
		if game.state_hash() != hashes[k]:
			fail("weather: another state after a rollback, %d frames later" % (k + 1))
			return
	var weather := game.scenery.weather
	for changed in [func(): weather.drift_x[0] += 1, func(): weather.fallen[0] += 1, func(): weather.age[0] += 1, func(): weather.ground[0] += 1]:
		var before := game.state_hash()
		changed.call()
		expect("in the hash", game.state_hash() != before, true)

func check_weather_mistakes() -> void:
	for case in [
		["StageEffect e = Background.add_effect(Effect.SNOW); e.sink();", "a StageEffect has no sink()"],
		["Decoration d = Background.add_effect(Effect.SNOW);", "d needs an object of the background"],
		["Background.add_effect(Effect.HAIL);", "HAIL"],
		["Background.add_effect(Prop.CLOUD);", "Effect"],
	]:
		var compiler := StgCompiler.new()
		compiler.quiet = true
		compiler.compile("weather", "class S : Stage { void main() { %s wait(1f); } }" % case[0])
		if compiler.errors.is_empty() or not str(compiler.errors).contains(case[1]):
			fail("weather: '%s' should say '%s', says %s" % [case[0], case[1], compiler.errors])

func check_drawn() -> void:
	for kind in Kinds.size():
		var names := WeatherRenderer.shader_of(kind).get_shader_uniform_list().map(func(u): return u.name)
		expect("a shader that can't be read: %d" % kind, names.has("ground"), true)
	RenderSettings.shared.set_effects(RenderSettings.Effects.ALL)
	var state := SceneryState.new()
	state.set_param(SceneryState.Param.SPEED, 0)
	var drawn := SceneryRenderer.new(state)
	runner.root.add_child(drawn)
	var shown := func() -> Array:
		drawn.refresh()
		return drawn.weather.nodes.values().filter(func(n): return n.visible)
	expect("nothing", shown.call(), [])
	state.weather.add(Kinds.SNOW, 128, GROUND, 0, 0)
	var snow := state.weather.last_number
	state.weather.change(snow, Set.WEATHER_WIND, [256, 512, 0], 0, 0)
	for k in 10:
		state.step()
	var node: MultiMeshInstance3D = shown.call()[0]
	var given := func(name: String) -> Variant: return shown.call()[0].material_override.get_shader_parameter(name)   # of the one shown
	var count: int = WeatherRenderer.LOOKS[Kinds.SNOW].count
	expect("half the snow", [node.multimesh.visible_instance_count, given.call("amount"), given.call("ground"), given.call("height"), given.call("kind")], [count / 2, count / 2.0, -200.0, 640.0, Kinds.SNOW])
	expect("pushed", given.call("drift"), Vector2(10, 20))
	expect("the shader uses every setting it's given", ["amount", "opacity", "size", "box", "middle", "drift", "fall", "way", "phase", "pixel", "light", "fog_near", "fog_far", "tint"].filter(
			func(n): return not node.material_override.shader.get_shader_uniform_list().any(func(u): return u.name == n)), [])
	state.travel += 30 * 256
	drawn.refresh()
	expect("the camera goes by", given.call("drift"), Vector2(10, 50))
	expect("only the camera sees them", [node.layers & drawn.camera.cull_mask, node.layers & drawn.glow_camera.cull_mask], [WeatherRenderer.LAYER, 0])
	RenderSettings.shared.set_effects(RenderSettings.Effects.FEW)
	drawn.refresh()
	expect("fewer effects", given.call("amount"), count / 4.0)
	state.weather.remove(snow, 0)
	expect("removed", shown.call().size(), 0)
	# Mist: its layers from far to near, so the ones under the camera are counted
	state.weather.add(Kinds.MIST, 256, GROUND, 100 * 256, 0)
	node = shown.call()[0]
	var few := WeatherRenderer.FEW_MIST_LAYERS
	expect("fewer layers", node.multimesh.visible_instance_count, few)
	expect("as thick together", is_equal_approx(pow(1.0 - given.call("opacity"), few), pow(1.0 - WeatherRenderer.MIST_OPACITY, WeatherRenderer.MIST_LAYERS)), true)
	RenderSettings.shared.set_effects(RenderSettings.Effects.ALL)
	drawn.refresh()
	expect("the camera over it", [given.call("layers"), given.call("under")], [WeatherRenderer.MIST_LAYERS, WeatherRenderer.MIST_LAYERS])
	state.weather.change(state.weather.last_number, Set.WEATHER_HEIGHT, [640 * 256, 0, 0], 0, 0)
	drawn.refresh()
	expect("the camera half way up", given.call("under"), WeatherRenderer.MIST_LAYERS / 2)
	expect("over the planes, under the objects", [node.material_override.render_priority > SceneryRenderer.PLANE_PRIORITY + SceneryPlanes.MAX_PLANES, node.material_override.render_priority < 0], [true, true])
	drawn.free()
