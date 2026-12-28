extends RefCounted
class_name SpriteShaders

# ---------------------------------------------------------------------------
# The shaders used to draw bullets, lasers and the player's sprites, in one place.
#
# Two ideas, shared by both:
#
# PIXEL-ART ANTIALIASING (aa_uv, bullets only): the sheet is sampled with
# linear filtering, but only across the one screen pixel where two texels
# meet. Pixels stay sharp, and rotated sprites get smooth edges instead of
# jagged ones. The sample stays inside the sprite's own cell, so neighbors on
# the sheet never bleed in. The sheet's own opacities: SoftSheets. (Lasers are stretched and dithered: they get their
# own smooth shaders instead, LASER_BODY and LASER_CORE.)
#
# MERGED CORES: everything is drawn twice. First the whole sprites (the
# "body" passes, with their colored rims), then only their white pixels (the
# "core" passes) on top of every rim. Overlapping bullets (or crossing
# lasers) then merge into one white shape with a single outline. A bullet's core
# brings the light ring around it, fading out toward the rim: without it, the
# rim of the bullet above would leave dark notches where two cores meet.
#
# Draw order (FieldRenderer): laser bodies, laser cores, enemies, bullet
# bodies, bullet cores. Lasers merge with lasers and bullets with bullets,
# but bullets always stay readable on top of lasers. Settings: RenderSettings.
# ---------------------------------------------------------------------------

const CORE_THRESHOLD := 0.85   # how white a pixel must be to count as core (0-1): raise it if tinted highlights count as core, lower it if cores look too small
const CORE_SOFTNESS := 0.15    # pixels this much less white fade in, for a soft core edge
const CORE_RING := 0.2         # how white the ring around a bullet's core starts (0-1): lower it for softer joins, raise it if hidden bullets show through

const MAX_ROWS := 64   # of a bullet sheet, in `middles`: 64 in the shaders too. The rows after have no middle of their own

const COMMON := """
shader_type canvas_item;

// Where to sample the sheet so texels stay sharp and only their edges blend.
// size: the sheet's size in texels. width: how many texels one screen pixel
// covers (fwidth). lo / hi: the cell's corners (UV units), so neighbors never
// bleed in. (TEXTURE itself can't be passed to a function on every renderer,
// so the fragment functions sample it with this UV.)
vec2 aa_uv(vec2 uv, vec2 size, vec2 width, vec2 lo, vec2 hi) {
	vec2 texel = uv * size;
	vec2 seam = floor(texel + 0.5);
	texel = seam + clamp((texel - seam) / max(width, vec2(1e-4)), -0.5, 0.5);
	vec2 half_texel = 0.5 / size;
	return clamp(texel / size, lo + half_texel, hi - half_texel);
}

// How much of a screen pixel is inside the cell: the edge of a picture that
// fills its cell is smooth too (the quad goes a texel further)
float cell_cover(vec2 uv, vec2 size, vec2 width, vec2 lo, vec2 hi) {
	vec2 inside = min(uv - lo, hi - uv) * size;
	vec2 cover = clamp(inside / max(width, vec2(1e-4)) + 0.5, 0.0, 1.0);
	return cover.x * cover.y;
}
"""

# --- Bullets (MultiMesh: one quad per bullet, see BulletRenderer) -----------
# INSTANCE_CUSTOM.xy = top-left corner of the bullet's cell, in UV units.
# COLOR.rg = the sprite's box, COLOR.b = how much of its white core shows (none
# on a ghost), COLOR.a = opacity; INSTANCE_CUSTOM.zw = the
# white core's box. The quad is shrunk to the box, so the empty corners of the
# cell are never drawn (see BulletRenderer.CELL_BOX).

# Where each bullet is, and its cell on the sheet
const BULLET_PLACE := COMMON + """
uniform vec2 cell_uv;   // size of one cell, in UV units
uniform vec2 middles[64];   // of each row's type (BulletCatalog.MIDDLES)
vec2 middle_of(int row) {
	return row < 64 ? middles[row] : vec2(0.0);
}
varying vec2 cell_min;
varying vec2 cell_max;
varying float fade;
void vertex() {
	vec2 box = COLOR.rg;
	VERTEX = VERTEX * box - middle_of(int(round(INSTANCE_CUSTOM.y / cell_uv.y)));
	cell_min = INSTANCE_CUSTOM.xy;
	cell_max = INSTANCE_CUSTOM.xy + cell_uv;
	UV = INSTANCE_CUSTOM.xy + (0.5 + (UV - 0.5) * box) * cell_uv;
	fade = COLOR.a;
}
"""

const BULLET_BODY := BULLET_PLACE + """
uniform bool antialias = true;
void fragment() {
	vec2 size = vec2(textureSize(TEXTURE, 0));
	vec2 width = antialias ? fwidth(UV * size) : vec2(0.0);
	vec4 c = texture(TEXTURE, aa_uv(UV, size, width, cell_min, cell_max));
	c.a *= cell_cover(UV, size, width, cell_min, cell_max);
	COLOR = vec4(c.rgb, c.a * fade);
}
"""

const BULLET_CORE := COMMON + """
const float CORE_CLEAR = 0.9;   // a pixel less solid than this isn't in the core
uniform vec2 cell_uv;
uniform float threshold;
uniform bool antialias = true;
uniform vec2 middles[64];   // of each row's type (BulletCatalog.MIDDLES)
vec2 middle_of(int row) {
	return row < 64 ? middles[row] : vec2(0.0);
}
uniform float softness;
uniform float ring;
varying vec2 cell_min;
varying vec2 cell_max;
varying float fade;
void vertex() {
	vec2 box = INSTANCE_CUSTOM.zw;
	VERTEX = VERTEX * box - middle_of(int(round(INSTANCE_CUSTOM.y / cell_uv.y)));
	cell_min = INSTANCE_CUSTOM.xy;
	cell_max = INSTANCE_CUSTOM.xy + cell_uv;
	UV = INSTANCE_CUSTOM.xy + (0.5 + (UV - 0.5) * box) * cell_uv;
	fade = COLOR.a * COLOR.b;
}
void fragment() {
	vec2 size = vec2(textureSize(TEXTURE, 0));
	vec2 width = antialias ? fwidth(UV * size) : vec2(0.0);
	vec4 c = texture(TEXTURE, aa_uv(UV, size, width, cell_min, cell_max));
	c.a *= cell_cover(UV, size, width, cell_min, cell_max);
	float whiteness = min(c.r, min(c.g, c.b));
	if (whiteness < ring) {
		discard;
	}
	// Only the solid pixels: drawn a second time, a clear one would be more solid.
	// So the ring isn't there on a bullet that fades
	float solid = smoothstep(CORE_CLEAR, 1.0, c.a);
	float white = solid * fade * smoothstep(threshold - softness, threshold, whiteness);
	float around = solid * smoothstep(CORE_CLEAR, 1.0, fade) * smoothstep(ring, threshold, whiteness);
	// The white over the ring, as one color
	float alpha = white + around * (1.0 - white);
	COLOR = vec4(mix(c.rgb, vec3(1.0), white / max(alpha, 1e-4)), alpha);
}
"""

# --- Plain sprites (draw_texture_rect_region: the player, its options and shots)
# The same pixel-art antialiasing, over the whole sheet (no cell bounds: keep a
# transparent pixel between sprites on such sheets so neighbors never bleed in).
# Untextured shapes drawn on the same node (circles) are unaffected.

# Shader for the player, shots, items and icons
# Tint from the vertex color: COLOR already holds texture * modulate
const SPRITE := COMMON + """
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec2 size = vec2(textureSize(TEXTURE, 0));
	COLOR = texture(TEXTURE, aa_uv(UV, size, fwidth(UV * size), vec2(0.0), vec2(1.0))) * tint;
}
"""

# --- Lasers (drawn as textured rectangles, see LaserRenderer) --------------
# Lasers are drawn smooth rather than pixel-sharp: they are stretched a lot
# (a 150 px beam from the 64 px sheet is 2.3x) and their shading is dithered.
# LASER_BODY averages the dithering into a smooth gradient and rebuilds a
# crisp, antialiased outline; LASER_CORE takes the white parts of that same
# smoothed image, with an antialiased edge too.
# COLOR (the vertex color) = the laser's tint: white, with its opacity.

# Both laser shaders read the sheet through this average: about 2 texels
# across the laser (U) and 4 along it (V), premultiplied so edges don't
# darken. A laser's shading only changes across it, so blurring along its
# length erases any dither pattern without softening the gradient. (8 linear
# taps, each already blending 2x2 texels.)
# Curvy laser bodies come as one strip (LaserRenderer): their UV.y is 2 +
# the position along the body pattern, in pattern lengths. laser_uv wraps it
# into the cell's body rows (the sheet's middle third), so the pattern repeats
# along the whole curve with no seams. Other UVs (caps, straight lasers) are
# plain sheet UVs, below 1.
const LASER_WRAP := """
vec2 laser_uv(vec2 uv, vec2 offset) {
	if (uv.y < 2.0) {
		return uv + offset;
	}
	return vec2(uv.x + offset.x, (1.0 + fract(uv.y - 2.0 + offset.y * 3.0)) / 3.0);
}
"""

# (Needs LASER_WRAP earlier in the shader: it calls laser_uv)
const LASER_SMOOTH_SAMPLE := """
	vec2 texel = 1.0 / vec2(textureSize(TEXTURE, 0));
	vec4 sum = vec4(0.0);
	for (int i = 0; i < 8; i++) {
		vec2 offset = vec2(float(i % 2) - 0.5, float(i / 2) - 1.5) * texel;
		vec4 t = texture(TEXTURE, laser_uv(UV, offset));
		sum += vec4(t.rgb * t.a, t.a);
	}
	sum *= 0.125;
	float a = sum.a;
	vec3 rgb = sum.rgb / max(a, 1e-4);
"""

const LASER_BODY := """
shader_type canvas_item;
""" + LASER_WRAP + """
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {""" + LASER_SMOOTH_SAMPLE + """
	// Crisp, antialiased outline: the blurred edge is rebuilt where the sprite's
	// own edge is (half opacity), fading over one screen pixel at any angle
	float edge = max(fwidth(a), 1e-4);
	float coverage = smoothstep(0.5 - edge, 0.5 + edge, a);
	if (coverage <= 0.0) {
		discard;
	}
	COLOR = vec4(rgb, coverage) * tint;
}
"""

const LASER_CORE := """
shader_type canvas_item;
""" + LASER_WRAP + """
uniform float threshold;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {""" + LASER_SMOOTH_SAMPLE + """
	float whiteness = min(rgb.r, min(rgb.g, rgb.b));
	// Antialiased threshold: the edge fades over one screen pixel (fwidth),
	// whatever the laser's width and angle: no stair-steps
	float edge = max(fwidth(whiteness), 1e-4);
	float k = smoothstep(threshold - edge, threshold + edge, whiteness);
	if (k <= 0.0) {
		discard;
	}
	COLOR = vec4(1.0, 1.0, 1.0, a * tint.a * k);
}
"""

# Laser bodies with antialias off (the old look): plain linear sampling, but
# the curvy strips still need their UVs wrapped
const LASER_PLAIN := """
shader_type canvas_item;
""" + LASER_WRAP + """
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	COLOR = texture(TEXTURE, laser_uv(UV, vec2(0.0))) * tint;
}
"""

# Compiled shaders, shared by every material that uses them
static var compiled := {}

# Material for a shader
static func material(code: String) -> ShaderMaterial:
	if not compiled.has(code):
		var shader := Shader.new()
		shader.code = code
		compiled[code] = shader
	var m := ShaderMaterial.new()
	m.shader = compiled[code]
	if code == BULLET_CORE or code == LASER_CORE:
		m.set_shader_parameter("threshold", CORE_THRESHOLD)
	if code == BULLET_CORE:
		m.set_shader_parameter("softness", CORE_SOFTNESS)
		m.set_shader_parameter("ring", CORE_RING)
	return m
