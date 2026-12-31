extends RefCounted
class_name WeatherRenderer

# ---------------------------------------------------------------------------
# Draws mist, rain, snow, petals and fireflies (SceneryWeather) in the 3D scene
# of SceneryRenderer. It only reads the state.
#   mist       flat layers of drifting noise, from its ground up. Under the
#              flat objects (lanterns, clouds), which would hide in it entirely
#   the rest   small pictures made by the shader, over everything in the
#              scene. They fill a square of BOX px in front of the camera that
#              repeats forever: the shader finds where each one is from its
#              number, the wind and how far they have fallen, so moving
#              thousands of them costs the processor nothing
# They're kept small and faint: nothing here should look like a bullet.
# The player's Effects option (RenderSettings.full_weather) halves them (mist: fewer layers).
# ---------------------------------------------------------------------------

const LAYER := 4             # of the 3D scene: seen by the camera, not by the glow image's
const MIST_LAYERS := 6       # each one covers most of the picture: more is smoother, and slower
const FEW_MIST_LAYERS := 4   # when Effects isn't All
const MIST_OPACITY := 0.31   # of a layer, at an amount of 1x
const MIST_REPEAT := 2640.0  # px before the noise repeats
const MIST_REACH := 4000.0   # px of mist around the camera
const MIST_SWAY := 40.0      # px the layers move around on their own
const MIST_STRIPS := 120     # along a layer: straight pieces that make a bend's curve
const NOISE_SIZE := 256
const NOISE_CELLS := 8       # patches of mist across MIST_REPEAT

const BOX := 1600.0          # px: the square the drops and flakes fill
const BEHIND := 100.0        # px of it behind the camera
const MIST_PRIORITY := -1    # over the see-through planes, under the flat objects
const SMALL_PRIORITY := 1    # over the flat objects

# How the small ones look (ECLNames.Weather order). count: how many at 1x;
# size: width and height in px; shine: added to what's behind, like a light
const LOOKS := [
	{},
	{ "count": 3200, "size": Vector2(1.6, 38), "opacity": 0.4, "shine": false },   # RAIN
	{ "count": 3200, "size": Vector2(3.2, 3.2), "opacity": 0.55, "shine": false },  # SNOW
	{ "count": 1000, "size": Vector2(10, 7), "opacity": 0.7, "shine": false },      # PETALS
	{ "count": 420, "size": Vector2(42, 42), "opacity": 0.75, "shine": true },      # FIREFLIES
]

const MIST_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int layers;
uniform int under;            // how many layers are under the camera
uniform float reach;
uniform float ground;
uniform float height;
uniform float opacity;        // of a layer
uniform vec2 drift;           // how far the noise has moved (0-1 of a repeat)
uniform float repeat_size;
uniform float sway;           // 0-1 of a repeat
uniform float phase;          // 0 to 2 pi
uniform vec3 tint;            // 0-1, as seen
uniform float light;
uniform vec3 fog_color : source_color;
uniform float fog_near;
uniform float fog_far;
varying vec3 world;           // before the bend: where the noise goes
varying vec3 seen;            // after it
varying flat float level;        // 0: the lowest layer, 1: the highest
""" + SceneryRenderer.BEND_CODE + SceneryRenderer.SKY_CODE + """
void vertex() {
	// Far to near: from the lowest up to the camera, then from the highest down to it
	int k = INSTANCE_ID < under ? INSTANCE_ID : layers - 1 - (INSTANCE_ID - under);
	level = (float(k) + 0.5) / float(layers);
	world = vec3(CAMERA_POSITION_WORLD.x + VERTEX.x * 2.0 * reach, ground + level * height, CAMERA_POSITION_WORLD.z + VERTEX.y * 2.0 * reach);
	vec2 moved = bend_at(world.z);
	seen = world + vec3(0.0, moved.y, 0.0);
	world.x -= moved.x;   // the layer stays around the camera, its noise moves
	VERTEX = (VIEW_MATRIX * vec4(seen, 1.0)).xyz;
}

void fragment() {
	vec2 turn = vec2(cos(phase + level * 5.0), sin(phase + level * 7.0)) * sway;
	float n = texture(noise, (world.xz / repeat_size) - drift + turn + level * vec2(0.37, 0.71)).r;
	float away = length(VERTEX);
	float fog = smoothstep(fog_near, fog_far, away);
	float a = smoothstep(0.36 + 0.22 * level, 0.72 + 0.15 * level, n) * opacity * (1.0 - 0.6 * level);
	a *= smoothstep(60.0, 220.0, away) * (1.0 - smoothstep(fog_far * 0.8, fog_far * 1.7, away));
	vec3 behind = has_sky ? sky_at(normalize(seen - CAMERA_POSITION_WORLD), fog_color) : fog_color;
	ALBEDO = mix(pow(tint * (0.82 + 0.25 * level), vec3(2.2)) * light, mix(fog_color, behind, fog_opacity) * min(light, 1.0), fog * fog_opacity * 0.75);   // 3D colors are linear here
	ALPHA = min(a, 1.0);
}
"""

# %s: how it's put over the scene (blend_mix, blend_add)
const SMALL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, %s;
const int RAIN = 1;
const int SNOW = 2;
const int PETALS = 3;
const int FIREFLIES = 4;
uniform int kind;
uniform float amount;         // how many there are
uniform float opacity;
uniform vec2 size;
uniform float box;
uniform vec2 middle;          // of the box, x and z
uniform float ground;
uniform float height;
uniform vec2 drift;           // x and z, inside the box
uniform float fall;           // how many times through the height: 0 to 64
uniform vec3 way;             // where a drop goes, px a frame
uniform float phase;          // 0 to 2 pi
uniform float pixel;          // how big a pixel is, 1 px away
uniform vec3 tint;            // 0-1, as seen
uniform float light;
uniform float fog_near;
uniform float fog_far;
varying flat float shown;
varying flat float shade;
""" + SceneryRenderer.BEND_CODE + """

// A number from 0 to 1, always the same for one of them and a use
float pick(int id, uint use) {
	uint h = uint(id) * 0x9E3779B1u ^ use * 0x85EBCA6Bu;
	h = (h ^ (h >> 15u)) * 0x2C1B3C6Du;
	h = (h ^ (h >> 12u)) * 0x297A2D39u;
	return float((h ^ (h >> 15u)) >> 8u) / 16777216.0;
}

// Goes back and forth: a whole number of times in a turn of `phase`, from `least`
float wave(int id, uint use, float least, float choices) {
	return sin(phase * (least + floor(pick(id, use) * choices)) + pick(id, use + 1u) * TAU);
}

void vertex() {
	// Some fall faster: in 64ths, so they all come back to where they were after 64 times
	float y = fract(pick(INSTANCE_ID, 1u) - fall * (48.0 + floor(pick(INSTANCE_ID, 2u) * 32.0)) / 64.0);
	vec2 at = vec2(pick(INSTANCE_ID, 3u), pick(INSTANCE_ID, 4u)) * box + drift;
	at.y = mod(at.y - middle.y + box * 0.5, box) - box * 0.5;
	vec2 moved = bend_at(at.y + middle.y);
	at.x = mod(at.x + moved.x - middle.x + box * 0.5, box) - box * 0.5;   // the box stays in front of the camera
	float edge = max(abs(at.x), abs(at.y)) / (box * 0.5);
	vec3 p = vec3(at.x + middle.x, ground + y * height + moved.y, at.y + middle.y);
	if (kind == FIREFLIES) {
		p += vec3(wave(INSTANCE_ID, 10u, 1.0, 3.0), wave(INSTANCE_ID, 12u, 1.0, 3.0) * 0.5, wave(INSTANCE_ID, 14u, 1.0, 3.0)) * 40.0;
	} else if (kind != RAIN) {
		p += vec3(wave(INSTANCE_ID, 10u, 3.0, 4.0), 0.0, wave(INSTANCE_ID, 12u, 3.0, 4.0)) * (kind == PETALS ? 22.0 : 9.0);
	}
	vec3 from_camera = p - CAMERA_POSITION_WORLD;
	float away = length(from_camera);

	// Never thinner than a pixel: fainter instead
	vec2 drawn = max(size * (kind == RAIN ? 1.0 : 0.7 + 0.6 * pick(INSTANCE_ID, 5u)), vec2(away * pixel));
	shown = opacity * min(size.x / drawn.x, 1.0);
	shown *= clamp((amount - float(INSTANCE_ID)) / (amount * 0.15 + 1.0), 0.0, 1.0);   // the last ones come and go softly
	shown *= smoothstep(120.0, 320.0, away) * (1.0 - smoothstep(fog_near, fog_far, away)) * (1.0 - smoothstep(0.85, 1.0, edge));
	if (kind != FIREFLIES) {
		shown *= smoothstep(0.0, 0.03, y) * (1.0 - smoothstep(0.92, 1.0, y));
	}
	shade = 1.0;
	vec2 corner = VERTEX.xy;
	if (kind == RAIN) {   // along its way
		vec3 along = normalize(way);
		vec3 side = cross(along, from_camera);
		p += side / max(length(side), 0.001) * corner.x * drawn.x + along * corner.y * drawn.y;
		corner = vec2(0.0);
	} else if (kind == PETALS) {   // it tumbles
		shade = 0.85 + 0.15 * pick(INSTANCE_ID, 6u);
		corner.y *= 0.3 + 0.7 * abs(wave(INSTANCE_ID, 16u, 2.0, 4.0));
		float turn = phase * (floor(pick(INSTANCE_ID, 7u) * 7.0) - 3.0) + pick(INSTANCE_ID, 8u) * TAU;
		corner *= drawn;
		corner = vec2(corner.x * cos(turn) - corner.y * sin(turn), corner.x * sin(turn) + corner.y * cos(turn));
		drawn = vec2(1.0);
	} else if (kind == FIREFLIES) {   // it lights up now and then
		float lit = 0.5 + 0.5 * wave(INSTANCE_ID, 18u, 4.0, 4.0);
		shown *= lit * lit * (0.4 + 0.6 * pick(INSTANCE_ID, 9u));
	}
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(corner * drawn, 0.0);
	if (shown <= 0.002) {
		VERTEX = vec3(0.0);   // nothing to draw
	}
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a;
	if (kind == RAIN) {
		a = 1.0 - q.y * q.y;
	} else if (kind == SNOW) {
		a = 1.0 - smoothstep(0.4, 1.0, length(q));
	} else if (kind == PETALS) {   // rounder at one end
		a = 1.0 - smoothstep(0.75, 1.0, length(vec2(q.x, q.y / (0.8 - 0.2 * q.x))));
	} else {
		float r = dot(q, q);
		a = (0.45 * exp(-r * 4.5) + exp(-r * 70.0)) * max(1.0 - r, 0.0);
	}
	ALBEDO = pow(tint * shade, vec3(2.2)) * (kind == FIREFLIES ? 1.0 : min(light, 1.0));   // 3D colors are linear here
	ALPHA = min(a * shown, 1.0);
}
"""

static var noise: ImageTexture         # shared by every field
static var shaders := {}               # MIST_SHADER, and SMALL_SHADER for each blending

var scene: SceneryRenderer
var nodes := {}                        # slot * number of effects + effect -> its MultiMeshInstance3D
var quad := QuadMesh.new()             # 1 x 1
var mist_quad := QuadMesh.new()        # the same cut in MIST_STRIPS along the corridor

func _init(p_scene: SceneryRenderer) -> void:
	scene = p_scene
	quad.size = Vector2.ONE
	mist_quad.size = Vector2.ONE
	mist_quad.subdivide_depth = MIST_STRIPS - 1

# Draws one frame of the effects
func refresh(fog_color: Color, light: float) -> void:
	for node: MultiMeshInstance3D in nodes.values():
		node.visible = false
	var weather := scene.state.weather
	var i := weather.is_used.find(1)
	while i != -1:
		if weather.value[i * weather.stride + SceneryWeather.Param.AMOUNT] > 0:
			if weather.kind[i] == ECLNames.Weather.MIST:
				show_mist(i, fog_color, light)
			else:
				show_small(i, light)
		i = weather.is_used.find(1, i + 1)

# The node that draws a slot's effect (made the first time), and shows it
func node_for(i: int) -> MultiMeshInstance3D:
	var kind := scene.state.weather.kind[i]
	var key := i * SceneryWeather.KINDS.size() + kind
	if not nodes.has(key):
		var is_mist := kind == ECLNames.Weather.MIST
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mist_quad if is_mist else quad
		many.instance_count = MIST_LAYERS if is_mist else count_of(kind, SceneryWeather.MAX_AMOUNT)
		var material := ShaderMaterial.new()
		material.shader = shader_of(kind)
		material.render_priority = MIST_PRIORITY if is_mist else SMALL_PRIORITY
		if is_mist:
			material.set_shader_parameter("noise", noise_image())
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = material
		node.layers = LAYER
		node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)   # the shader places them: always in sight
		scene.viewport.add_child(node)
		nodes[key] = node
	nodes[key].visible = true
	return nodes[key]

# How many drops or flakes there are for an amount
static func count_of(kind: int, amount: int) -> int:
	return ceili(LOOKS[kind].count * amount / float(SceneryWeather.FULL))

static func shader_of(kind: int) -> Shader:
	var is_mist := kind == ECLNames.Weather.MIST
	var key := "mist" if is_mist else "blend_add" if LOOKS[kind].shine else "blend_mix"
	if not shaders.has(key):
		shaders[key] = Shader.new()
		shaders[key].code = MIST_SHADER if is_mist else SMALL_SHADER % key
	return shaders[key]

# The patches of the mist: an image that repeats on every side
static func noise_image() -> ImageTexture:
	if noise == null:
		var maker := FastNoiseLite.new()
		maker.seed = 5
		maker.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		maker.frequency = NOISE_CELLS / float(NOISE_SIZE)
		maker.fractal_type = FastNoiseLite.FRACTAL_FBM
		maker.fractal_octaves = 4
		maker.fractal_gain = 0.55
		var image := maker.get_seamless_image(NOISE_SIZE, NOISE_SIZE)
		image.generate_mipmaps()
		noise = ImageTexture.create_from_image(image)
	return noise

# What both shaders need
func give_common(m: ShaderMaterial, i: int) -> void:
	var P := SceneryWeather.Param
	var weather := scene.state.weather
	var v := weather.value.slice(i * P.COUNT, (i + 1) * P.COUNT)
	m.set_shader_parameter("ground", scene.px(weather.ground[i]))
	m.set_shader_parameter("height", scene.px(v[P.HEIGHT]))
	m.set_shader_parameter("tint", Vector3(v[P.RED], v[P.GREEN], v[P.BLUE]) / 255.0)
	m.set_shader_parameter("phase", scene.to_rad((weather.age[i] * SWAY_SPEED) & GameBoard.ANGLE_MASK))

const SWAY_SPEED := 4   # angle units a frame of `phase`: once around in 17 seconds

# How far an effect has moved, x and z, back to 0 after `length`: numbers stay small
func drift_of(i: int, length: float) -> Vector2:
	var weather := scene.state.weather
	return Vector2(fposmod(scene.px(weather.drift_x[i]), length),
			fposmod(scene.px(weather.drift_y[i]) + scene.px(scene.state.travel), length))

# Opacity of a layer: fewer layers hide as much together
static func layer_opacity(amount: float, layers: int) -> float:
	return 1.0 - pow(1.0 - minf(MIST_OPACITY * amount, 0.95), float(MIST_LAYERS) / layers)

func show_mist(i: int, fog_color: Color, light: float) -> void:
	var weather := scene.state.weather
	var P := SceneryWeather.Param
	var node := node_for(i)
	var m: ShaderMaterial = node.material_override
	var layers := MIST_LAYERS if RenderSettings.shared.full_weather else FEW_MIST_LAYERS
	node.multimesh.visible_instance_count = layers
	var amount := weather.value[i * P.COUNT + P.AMOUNT] / float(SceneryWeather.FULL)
	var ground := scene.px(weather.ground[i])
	var height := scene.px(weather.value[i * P.COUNT + P.HEIGHT])
	give_common(m, i)
	m.set_shader_parameter("layers", layers)
	m.set_shader_parameter("under", clampi(roundi((scene.camera.position.y - ground) / height * layers), 0, layers))
	m.set_shader_parameter("reach", MIST_REACH)
	m.set_shader_parameter("opacity", layer_opacity(amount, layers))
	m.set_shader_parameter("drift", drift_of(i, MIST_REPEAT) / MIST_REPEAT)
	m.set_shader_parameter("repeat_size", MIST_REPEAT)
	m.set_shader_parameter("sway", MIST_SWAY / MIST_REPEAT)
	scene.give_light(m)

func show_small(i: int, light: float) -> void:
	var weather := scene.state.weather
	var P := SceneryWeather.Param
	var kind := weather.kind[i]
	var look: Dictionary = LOOKS[kind]
	var node := node_for(i)
	var m: ShaderMaterial = node.material_override
	var amount: float = look.count * weather.value[i * P.COUNT + P.AMOUNT] / float(SceneryWeather.FULL)
	if not RenderSettings.shared.full_weather:
		amount *= 0.5
	node.multimesh.visible_instance_count = mini(ceili(amount), node.multimesh.instance_count)
	# The box: in front of the camera, whichever way it looks
	var ahead := -scene.camera.transform.basis.z
	var middle := Vector2(scene.camera.position.x, scene.camera.position.z) + Vector2(ahead.x, ahead.z) * (BOX / 2.0 - BEHIND)
	var wind := Vector2(scene.px(weather.value[i * P.COUNT + P.WIND_X]), scene.px(weather.value[i * P.COUNT + P.WIND_Y]))
	give_common(m, i)
	m.set_shader_parameter("drift", drift_of(i, BOX))
	m.set_shader_parameter("fall", weather.fallen[i] / float(SceneryWeather.FALL_TURN))
	var fog_near := scene.px(scene.state.value[SceneryState.Param.FOG_NEAR])
	var fog_far := scene.px(scene.state.value[SceneryState.Param.FOG_FAR])
	var way := Vector3(wind.x, -scene.px(SceneryWeather.KINDS[kind].fall), wind.y)
	var pixel := 2.0 * tan(deg_to_rad(scene.camera.fov) / 2.0) / scene.viewport.size.y
	if not scene.is_new(m, [kind, scene.bend(), amount, middle, way, pixel, light, fog_near, fog_far]):
		return
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("bend", scene.bend())
	m.set_shader_parameter("amount", amount)
	m.set_shader_parameter("opacity", look.opacity)
	m.set_shader_parameter("size", look.size)
	m.set_shader_parameter("box", BOX)
	m.set_shader_parameter("middle", middle)
	m.set_shader_parameter("way", way)
	m.set_shader_parameter("pixel", pixel)
	m.set_shader_parameter("light", light)
	m.set_shader_parameter("fog_near", fog_near)
	m.set_shader_parameter("fog_far", fog_far)
