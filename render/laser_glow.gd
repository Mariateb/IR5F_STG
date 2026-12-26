extends Node2D
class_name LaserGlow

# A soft light around the lasers, under them. The triangles LaserRenderer built
# are drawn again in a small image, which is blurred and added to the field: the
# cost is the same for one laser or a hundred. Without any laser, or with
# RenderSettings.laser_glow off, nothing is drawn. It's faint and close on
# purpose: a laser must not look wider than it hits.

const STRENGTH := 0.5         # of the light, added to what's behind
const RADIUS := 9.0           # px, how far it goes
const IMAGE_SCALE := 0.25     # size of the small image, a px of the field = 1
const MARGIN := 16.0          # px drawn around the field

const BLUR := """
shader_type canvas_item;
uniform vec2 reach;   // the blur's radius, in UV
void fragment() {
	vec3 sum = texture(TEXTURE, UV).rgb;
	float total = 1.0;
	for (int ring = 1; ring <= 3; ring++) {
		float r = float(ring) / 3.0;
		float weight = exp(-2.0 * r * r);
		for (int k = 0; k < 8; k++) {
			float a = (float(k) + 0.5 * float(ring)) * 0.7853982;
			sum += texture(TEXTURE, UV + vec2(cos(a), sin(a)) * r * reach).rgb * weight;
			total += weight;
		}
	}
	COLOR = vec4(sum / total, 1.0);
}
"""

var source: LaserRenderer     # the bodies, built first
var small := SubViewport.new()    # the lasers on black
var blurred := SubViewport.new()  # the same, blurred
var bodies := Node2D.new()

func _init(p_source: LaserRenderer) -> void:
	source = p_source
	var area := Vector2(GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT) / float(GameBoard.UNIT) + Vector2.ONE * MARGIN * 2.0
	var size := Vector2i((area * IMAGE_SCALE).ceil())
	for viewport: SubViewport in [small, blurred]:
		viewport.disable_3d = true
		viewport.size = size
	add_child(blurred)
	blurred.add_child(small)   # a viewport in another is drawn before it
	bodies.draw.connect(draw_bodies)
	bodies.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	bodies.material = SpriteShaders.material(SpriteShaders.LASER_PLAIN)
	bodies.transform = Transform2D(0.0, Vector2.ONE * IMAGE_SCALE, 0.0, Vector2.ONE * MARGIN * IMAGE_SCALE)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = size
	small.add_child(black)
	small.add_child(bodies)
	var blur := TextureRect.new()
	blur.texture = small.get_texture()
	blur.size = size
	blur.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	blur.material = SpriteShaders.material(BLUR)
	blur.material.set_shader_parameter("reach", Vector2.ONE * RADIUS / area)
	blurred.add_child(blur)
	var light := Sprite2D.new()
	light.centered = false
	light.texture = blurred.get_texture()
	light.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	light.position = -Vector2.ONE * MARGIN
	light.scale = Vector2.ONE / IMAGE_SCALE
	light.modulate = Color(STRENGTH, STRENGTH, STRENGTH)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	light.material = add
	add_child(light)

# Once the lasers are built. is_plain: no effect of a script is on them (LayerEffects)
func update(is_plain: bool) -> void:
	visible = RenderSettings.shared.laser_glow and is_plain and source.lasers.is_used.find(1) != -1
	var mode := SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	small.render_target_update_mode = mode
	blurred.render_target_update_mode = mode
	if visible:
		bodies.queue_redraw()

@warning_ignore("integer_division")
func draw_bodies() -> void:
	for k in range(0, source.batches.size(), 2):   # not the warning lines
		source.batches[k].draw(bodies, LaserRenderer.sheet(k / 2))
