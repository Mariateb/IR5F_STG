extends Node2D
class_name BackgroundEffects

# ---------------------------------------------------------------------------
# Effects on the stage background (GFX, GVC, GHC): blur, glow, saturation,
# contrast, a colored shadow around the border, wobble, drifting haze.
# Drawing only: it reads SceneryState's FX_ values, never changes them.
#
# The background is drawn into its own image (source), then shown through the
# combine shader. Blur and glow use a half-size copy, three parts side by side:
#   0  the background, for BLUR
#   1  only its bright parts (GLOW_LEVEL), for GLOW
#   2  only the objects that glow by themselves (the GLOW of GOB, GOR, GBX,
#      GBR), drawn by SceneryRenderer
# blurred across (blur_h) then down (blur_v): the tight halo. That is blurred
# again at a quarter of the size (wide_h, wide_v) for the wide, faint one
# around it. The images are nested so they are drawn in order in the same
# frame: source, down, blur_h, blur_v, wide_h, wide_v.
# `ripples` (from BossEffects, not from the scripts): the air moves around the bosses.
# With no blur and no glow the small images aren't drawn at all.
# ---------------------------------------------------------------------------

# Half size copy, the three parts at once; bright pass on the second
const DOWN_SHADER := """
shader_type canvas_item;
uniform sampler2D src : filter_linear, repeat_disable;
uniform sampler2D objects : filter_linear, repeat_disable;
uniform float level;   // 0-1: brightness that starts glowing
void fragment() {
	float part = floor(UV.x * 3.0);
	vec2 uv = vec2(fract(UV.x * 3.0), UV.y);
	vec3 c = part > 1.5 ? texture(objects, uv).rgb : texture(src, uv).rgb;   // src: between 2x2 texels, their average
	if (part == 1.0) {
		float m = max(c.r, max(c.g, c.b));
		c *= smoothstep(level, level + 0.15, m);
	}
	COLOR = vec4(c, 1.0);
}
"""

# Gaussian blur along `dir`, each part with its own radius, never crossing into the next one
const BLUR_SHADER := """
shader_type canvas_item;
uniform sampler2D tex : filter_linear, repeat_disable;
uniform vec2 texel;          // 1 / the image's size
uniform vec2 dir;            // (1, 0) across, (0, 1) down
uniform vec3 sigmas;         // of each part, in texels
void fragment() {
	float part = floor(UV.x * 3.0);
	float sigma = max(part < 0.5 ? sigmas.x : (part < 1.5 ? sigmas.y : sigmas.z), 0.01);
	float lo = part / 3.0 + texel.x * 0.5;
	float hi = (part + 1.0) / 3.0 - texel.x * 0.5;
	float spacing = max(1.0, sigma / 3.0);
	vec3 sum = vec3(0.0);
	float total = 0.0;
	for (int k = -7; k <= 7; k++) {
		float d = float(k) * spacing;
		float w = exp(-0.5 * d * d / (sigma * sigma));
		vec2 uv = UV + dir * texel * d;
		uv.x = clamp(uv.x, lo, hi);
		sum += texture(tex, uv).rgb * w;
		total += w;
	}
	COLOR = vec4(sum / total, 1.0);
}
"""

# The background with every effect, in this order: wobble, blur and glow,
# colors, fog, haze, border shadow
const COMBINE_SHADER := """
shader_type canvas_item;
uniform sampler2D blurred : filter_linear, repeat_disable;
uniform sampler2D wide : filter_linear, repeat_disable;
uniform float wide_texel;    // half a texel of `wide`, across
uniform float wide_share;    // strength of the wide halo
uniform float object_glow;   // strength of the third part
uniform bool use_blurred;
uniform float half_texel;    // half a texel of `blurred`, across
uniform float blur_mix;      // 0 sharp, 1 blurred
uniform float glow;
uniform vec2 glow_center;     // px drawn, margins included
uniform float glow_radius;    // px, 0 = everywhere
uniform float saturation;
uniform float contrast;
uniform vec2 area;           // px drawn, margins included
uniform float margin;        // px
uniform float wobble;        // px
uniform float wobble_phase;  // radians
uniform float screen_fog;    // 0-1
uniform vec3 fog_color;
uniform float haze;          // 0-1
uniform int ripple_count;
uniform vec3 ripples[4];     // x, y (px drawn, margins included), strength 0-1
uniform float ripple_size;   // px
uniform float ripple_radius; // px
uniform float ripple_phase;  // radians
uniform vec2 haze_drift;     // px
uniform vec3 haze_color;
uniform float vignette;      // 0-1
uniform float vignette_start;  // 0 = from the middle, 1 = only at the very edge
uniform vec3 vignette_color;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
// Soft clouds, 0-1: three sizes, the smaller ones drifting their own way
float clouds(vec2 p) {
	return (noise(p) * 0.5 + noise(p * 2.03 + haze_drift * 0.004) * 0.3 + noise(p * 4.1 - haze_drift * 0.006) * 0.2);
}

// One of the three parts of an image
vec3 part_of(sampler2D tex, vec2 uv, float part, float half_t) {
	float x = clamp(uv.x / 3.0, half_t, 1.0 / 3.0 - half_t);
	return texture(tex, vec2(x + part / 3.0, uv.y)).rgb;
}
// The glow of a part: tight and wide halos together
vec3 halo(vec2 uv, float part) {
	return part_of(blurred, uv, part, half_texel) + part_of(wide, uv, part, wide_texel) * wide_share;
}

void fragment() {
	vec2 px = UV * area;
	vec2 uv = UV;
	if (wobble > 0.0) {
		uv += vec2(sin(px.y * 0.045 + wobble_phase), sin(px.x * 0.038 + wobble_phase + 1.7) * 0.6) * wobble / area;
	}
	for (int k = 0; k < ripple_count; k++) {
		vec2 from = px - ripples[k].xy;
		float near = 1.0 - smoothstep(0.0, ripple_radius, length(from));
		vec2 move = vec2(sin(from.y * 0.16 + ripple_phase * 2.0) + sin(from.y * 0.07 - from.x * 0.05 + ripple_phase),
				sin(from.x * 0.11 + ripple_phase * 1.3) * 0.7);
		uv += move * near * ripples[k].z * ripple_size / area;
	}
	vec3 c = texture(TEXTURE, uv).rgb;
	if (use_blurred) {
		c = mix(c, part_of(blurred, uv, 0.0, half_texel), blur_mix);
		float g = glow;
		if (glow_radius > 0.0) {
			g *= 1.0 - smoothstep(glow_radius * 0.5, glow_radius, length(px - glow_center));
		}
		// A little noise hides the steps of the halos' 8-bit colors on dark backgrounds
		float strength = g + object_glow;
		vec3 light = halo(uv, 1.0) * g + halo(uv, 2.0) * object_glow;
		c += max(light + (hash(px) - 0.5) * strength * min(length(light) * 20.0, 1.0) / 255.0, 0.0);
	}
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(luma), c, saturation);
	c = (c - 0.5) * contrast + 0.5;
	c = mix(c, fog_color, screen_fog);
	if (haze > 0.0) {
		float n = clouds((px + haze_drift) / 140.0);
		c = mix(c, haze_color, clamp(haze * smoothstep(0.15, 0.85, n) * 0.9, 0.0, 1.0));
	}
	if (vignette > 0.0) {
		vec2 field_half = area * 0.5 - margin;
		float d = length((px - area * 0.5) / field_half);   // 1 at the middle of each field edge
		c = mix(c, vignette_color, vignette * smoothstep(vignette_start, 1.35, d));
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
"""

const RIPPLE_SIZE := 2.2      # px it moves, at most about twice that
const RIPPLE_RADIUS := 120.0  # px around the boss
const RIPPLE_SPEED := 0.05    # radians a frame
const MAX_RIPPLES := 4        # (COMBINE_SHADER's list)

const WIDE_SIZE := 3.0        # the wide halo's radius, in tight ones
const WIDE_SHARE := 0.7       # its strength (the tight one: 1)

var margin: float
var area: Vector2              # px drawn, margins included
var source: SubViewport        # the background, sharp
var down: SubViewport          # half size: background | bright parts | glowing objects
var blur_h: SubViewport
var blur_v: SubViewport
var wide_h: SubViewport        # quarter size
var wide_v: SubViewport
var down_rect: ColorRect
var h_rect: ColorRect
var v_rect: ColorRect
var wide_h_rect: ColorRect
var wide_v_rect: ColorRect
var display: Sprite2D
var combine: ShaderMaterial
var render_scale := 1.0
var given := []                # what the combine shader was last made from
var ripples := PackedVector3Array()   # x, y (px on the field), strength 0-1
var ripple_time := 0

# Puts `content` (drawn in field px) in its own image, shown with the effects.
# `objects`: the image of the objects that glow
func _init(content: Node2D, p_margin: float, p_area: Vector2, objects: Texture2D) -> void:
	margin = p_margin
	area = p_area
	wide_v = new_viewport()
	add_child(wide_v)
	wide_h = new_viewport()
	wide_v.add_child(wide_h)
	blur_v = new_viewport()
	wide_h.add_child(blur_v)
	blur_h = new_viewport()
	blur_v.add_child(blur_h)
	down = new_viewport()
	blur_h.add_child(down)
	source = new_viewport()
	down.add_child(source)
	source.add_child(content)

	down_rect = new_pass(DOWN_SHADER, down)
	down_rect.material.set_shader_parameter("src", source.get_texture())
	down_rect.material.set_shader_parameter("objects", objects)
	h_rect = new_pass(BLUR_SHADER, blur_h)
	h_rect.material.set_shader_parameter("tex", down.get_texture())
	h_rect.material.set_shader_parameter("dir", Vector2(1, 0))
	v_rect = new_pass(BLUR_SHADER, blur_v)
	v_rect.material.set_shader_parameter("tex", blur_h.get_texture())
	v_rect.material.set_shader_parameter("dir", Vector2(0, 1))

	wide_h_rect = new_pass(BLUR_SHADER, wide_h)
	wide_h_rect.material.set_shader_parameter("tex", blur_v.get_texture())
	wide_h_rect.material.set_shader_parameter("dir", Vector2(1, 0))
	wide_v_rect = new_pass(BLUR_SHADER, wide_v)
	wide_v_rect.material.set_shader_parameter("tex", wide_h.get_texture())
	wide_v_rect.material.set_shader_parameter("dir", Vector2(0, 1))

	display = Sprite2D.new()
	display.centered = false
	display.position = Vector2(-margin, -margin)
	display.texture = source.get_texture()
	display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var combine_shader := Shader.new()
	combine_shader.code = COMBINE_SHADER
	combine = ShaderMaterial.new()
	combine.shader = combine_shader
	combine.set_shader_parameter("blurred", blur_v.get_texture())
	combine.set_shader_parameter("wide", wide_v.get_texture())
	combine.set_shader_parameter("wide_share", WIDE_SHARE)
	combine.set_shader_parameter("area", area)
	combine.set_shader_parameter("margin", margin)
	combine.set_shader_parameter("ripple_size", RIPPLE_SIZE)
	combine.set_shader_parameter("ripple_radius", RIPPLE_RADIUS)
	add_child(display)
	set_render_scale(1.0)

# An offscreen image for one step
func new_viewport() -> SubViewport:
	var v := SubViewport.new()
	v.disable_3d = true
	v.transparent_bg = false
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	return v

# A rectangle covering `viewport`, drawn with a shader
func new_pass(code: String, viewport: SubViewport) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The shader's code first: a material given to a node while its shader is
	# still empty is ignored, and the rectangle is drawn plain white
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	rect.material = material
	viewport.add_child(rect)
	return rect

# Image sizes for the field drawn `s` times its size in px
func set_render_scale(s: float) -> void:
	render_scale = s
	var half := Vector2i((area * s / 2.0).ceil())
	source.size = half * 2           # even, so each half-size texel is exactly 2x2 of it
	var small := Vector2i(half.x * 3, half.y)
	var quarter := Vector2i(ceili(half.x / 2.0) * 3, ceili(half.y / 2.0))
	for pair in [[down, down_rect, small], [blur_h, h_rect, small], [blur_v, v_rect, small], [wide_h, wide_h_rect, quarter], [wide_v, wide_v_rect, quarter]]:
		var size := Vector2(pair[2])
		pair[0].size = pair[2]
		pair[1].size = size
		if pair[1] != down_rect:
			pair[1].material.set_shader_parameter("texel", Vector2.ONE / size)
	combine.set_shader_parameter("half_texel", 0.5 / small.x)
	combine.set_shader_parameter("wide_texel", 0.5 / quarter.x)
	var content := source.get_child(0) as Node2D
	content.transform = Transform2D(0.0, Vector2(s, s), 0.0, Vector2(margin, margin) * s)
	display.scale = Vector2(1.0 / s, 1.0 / s)

# Applies the FX_ values of the background state. object_glow: strength of the
# objects' own glow (0: none in sight)
func update(state: SceneryState, object_glow: float) -> void:
	var v := state.value
	var P := SceneryState.Param
	var blur := v[P.FX_BLUR] / float(GameBoard.UNIT)   # px
	var glow := v[P.FX_GLOW] / 256.0
	var saturation := v[P.FX_SATURATION] / 256.0
	var contrast := v[P.FX_CONTRAST] / 256.0
	var vignette := v[P.FX_VIGNETTE] / 256.0
	var wobble := v[P.FX_WOBBLE] / float(GameBoard.UNIT)
	var haze := v[P.FX_HAZE] / 256.0
	var screen_fog := v[P.FOG_SCREEN] / 256.0
	var blurring := blur > 0.0 or glow > 0.0 or object_glow > 0.0
	var mode := SubViewport.UPDATE_ALWAYS if blurring else SubViewport.UPDATE_DISABLED
	for vp in [down, blur_h, blur_v, wide_h, wide_v]:
		vp.render_target_update_mode = mode
	var plain := not blurring and saturation == 1.0 and contrast == 1.0 and vignette == 0.0 and wobble == 0.0 and haze == 0.0 and screen_fog == 0.0 and ripples.is_empty()
	display.material = null if plain else combine
	if plain:
		return
	# Nothing changed since the last frame: nothing to send again
	var settings := [v.slice(P.FX_BLUR, P.FX_GLOW_RADIUS + 1), object_glow, screen_fog, v[P.FOG_R], v[P.FOG_G], v[P.FOG_B], state.wobble_phase if wobble > 0.0 else 0, state.haze_drift if haze > 0.0 else 0, render_scale, ripples]
	if settings == given and ripples.is_empty():
		return
	given = settings
	combine.set_shader_parameter("use_blurred", blurring)
	var count := mini(ripples.size(), MAX_RIPPLES)
	combine.set_shader_parameter("ripple_count", count)
	if count > 0:
		ripple_time += 1
		var places := PackedVector3Array()
		for k in MAX_RIPPLES:
			places.append(ripples[k] + Vector3(margin, margin, 0) if k < count else Vector3.ZERO)
		combine.set_shader_parameter("ripples", places)
		combine.set_shader_parameter("ripple_phase", ripple_time * RIPPLE_SPEED)
	combine.set_shader_parameter("blur_mix", clampf(blur / 2.0, 0.0, 1.0))
	combine.set_shader_parameter("glow", glow)
	combine.set_shader_parameter("object_glow", object_glow)
	var unit := float(GameBoard.UNIT)
	combine.set_shader_parameter("glow_center", Vector2(v[P.FX_GLOW_X], v[P.FX_GLOW_Y]) / unit + Vector2(margin, margin))
	combine.set_shader_parameter("glow_radius", v[P.FX_GLOW_RADIUS] / unit)
	combine.set_shader_parameter("saturation", saturation)
	combine.set_shader_parameter("contrast", contrast)
	combine.set_shader_parameter("wobble", wobble)
	combine.set_shader_parameter("wobble_phase", state.wobble_phase * TAU / GameBoard.ANGLE_UNIT)
	combine.set_shader_parameter("screen_fog", screen_fog)
	combine.set_shader_parameter("fog_color", Color8(v[P.FOG_R], v[P.FOG_G], v[P.FOG_B]))
	combine.set_shader_parameter("haze", haze)
	var drift := state.haze_drift / float(GameBoard.UNIT)
	combine.set_shader_parameter("haze_drift", Vector2(drift, drift * 0.35))
	combine.set_shader_parameter("haze_color", Color8(v[P.FX_HAZE_R], v[P.FX_HAZE_G], v[P.FX_HAZE_B]))
	combine.set_shader_parameter("vignette", vignette)
	combine.set_shader_parameter("vignette_start", 1.0 - v[P.FX_VIGNETTE_SIZE] / 256.0)
	combine.set_shader_parameter("vignette_color", Color8(v[P.FX_VIGNETTE_R], v[P.FX_VIGNETTE_G], v[P.FX_VIGNETTE_B]))
	if blurring:
		# The radius is 2 sigma; the half-size image has render_scale / 2 texels per px
		var per_px := render_scale / 2.0
		down_rect.material.set_shader_parameter("level", v[P.FX_GLOW_LEVEL] / 256.0)
		var halo := v[P.FX_GLOW_SIZE] / float(GameBoard.UNIT) / 2.0 * per_px
		var sharp := maxf(blur, 1.0) / 2.0 * per_px
		# The wide halo blurs the tight one again (sizes add up as squares), in
		# texels twice as big
		var more := halo * sqrt(WIDE_SIZE * WIDE_SIZE - 1.0) / 2.0
		for r in [h_rect, v_rect]:
			r.material.set_shader_parameter("sigmas", Vector3(sharp, halo, halo))
		for r in [wide_h_rect, wide_v_rect]:
			r.material.set_shader_parameter("sigmas", Vector3(0.0, more, more))
