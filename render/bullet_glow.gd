extends Node2D
class_name BulletGlow

# ---------------------------------------------------------------------------
# What's around the bullets, under them: a soft light of their color, and a
# dark edge close behind them so they stand out from any background. The
# bullets themselves aren't touched: they stay sharp.
#
# The bullets (BulletRenderer's MultiMeshes, no extra CPU work) are drawn again
# in a small image, which is blurred and put under them: the blur costs the
# same for one bullet or thousands. Switches and strengths: RenderSettings.
# With both off, or without any bullet, nothing is drawn.
# ---------------------------------------------------------------------------

const LIGHT_RADIUS := 11.0    # px, how far the light goes
const EDGE_RADIUS := 5.0      # px, how far the dark edge goes
const IMAGE_SCALE := 0.5      # size of the small image, a px of the field = 1
const MARGIN := 32.0          # px drawn around the field: a big bullet just outside it still shines

# The bullets in the small image: their color without most of its white, or
# everything would shine white, and in the alpha how much they cover
const SOURCE := SpriteShaders.BULLET_PLACE + """
const float WHITE_LOST = 0.75;
void fragment() {
	vec2 half_texel = 0.5 / vec2(textureSize(TEXTURE, 0));
	vec4 c = texture(TEXTURE, clamp(UV, cell_min + half_texel, cell_max - half_texel));
	COLOR = vec4(c.rgb - min(c.r, min(c.g, c.b)) * WHITE_LOST, c.a * fade);
}
"""

# Blurs the color over light_reach, and the alpha over edge_reach
const BLUR := """
shader_type canvas_item;
render_mode blend_disabled;
uniform vec2 light_reach;   // in UV
uniform vec2 edge_reach;
void fragment() {
	vec4 sum = texture(TEXTURE, UV);
	float total = 1.0;
	for (int ring = 1; ring <= 3; ring++) {
		float r = float(ring) / 3.0;
		float weight = exp(-2.0 * r * r);
		for (int k = 0; k < 8; k++) {
			float a = (float(k) + 0.5 * float(ring)) * 0.7853982;
			vec2 way = vec2(cos(a), sin(a)) * r;
			sum.rgb += texture(TEXTURE, UV + way * light_reach).rgb * weight;
			sum.a += texture(TEXTURE, UV + way * edge_reach).a * weight;
			total += weight;
		}
	}
	COLOR = sum / total;
}
"""

# Darkens what's behind by the edge, and adds the light to it
const SHOW := """
shader_type canvas_item;
render_mode blend_premul_alpha;
uniform float light;
uniform float edge;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(c.rgb * light, c.a * edge);
}
"""

var small := SubViewport.new()    # the bullets, on nothing
var blurred := SubViewport.new()  # the same, blurred
var shown := Sprite2D.new()
var bodies: Array[MultiMeshInstance2D] = []   # BulletRenderer's

func _init(source: BulletRenderer) -> void:
	bodies = source.body_nodes
	var area := Vector2(GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT) / float(GameBoard.UNIT) + Vector2.ONE * MARGIN * 2.0
	var size := Vector2i((area * IMAGE_SCALE).ceil())
	for viewport: SubViewport in [small, blurred]:
		viewport.disable_3d = true
		viewport.transparent_bg = true
		viewport.size = size
	add_child(blurred)
	blurred.add_child(small)   # a viewport in another is drawn before it
	for body in bodies:
		var node := MultiMeshInstance2D.new()
		node.multimesh = body.multimesh
		node.texture = body.texture
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		node.material = SpriteShaders.material(SOURCE)
		for name: String in ["cell_uv", "middles"]:
			node.material.set_shader_parameter(name, body.material.get_shader_parameter(name))
		node.transform = Transform2D(0.0, Vector2.ONE * IMAGE_SCALE, 0.0, Vector2.ONE * MARGIN * IMAGE_SCALE)
		small.add_child(node)
	var blur := TextureRect.new()
	blur.texture = small.get_texture()
	blur.size = size
	blur.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	blur.material = SpriteShaders.material(BLUR)
	blur.material.set_shader_parameter("light_reach", Vector2.ONE * LIGHT_RADIUS / area)
	blur.material.set_shader_parameter("edge_reach", Vector2.ONE * EDGE_RADIUS / area)
	blurred.add_child(blur)
	shown.centered = false
	shown.texture = blurred.get_texture()
	shown.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shown.position = -Vector2.ONE * MARGIN
	shown.scale = Vector2.ONE / IMAGE_SCALE
	shown.material = SpriteShaders.material(SHOW)
	add_child(shown)

# Once the bullets are uploaded. is_plain: no effect of a script is on them (LayerEffects)
func update(is_plain: bool) -> void:
	var settings := RenderSettings.shared
	visible = (settings.bullet_glow or settings.bullet_edge) and is_plain and has_bullets()
	var mode := SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	small.render_target_update_mode = mode
	blurred.render_target_update_mode = mode
	if visible:
		shown.material.set_shader_parameter("light", RenderSettings.BULLET_GLOW_STRENGTH if settings.bullet_glow else 0.0)
		shown.material.set_shader_parameter("edge", RenderSettings.BULLET_EDGE_STRENGTH if settings.bullet_edge else 0.0)

# Test for something to draw: bullets, or the ones fading out
func has_bullets() -> bool:
	return bodies.any(func(body: MultiMeshInstance2D) -> bool: return body.multimesh.visible_instance_count > 0)
