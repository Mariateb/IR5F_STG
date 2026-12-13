extends RefCounted
class_name LayerEffects

# ---------------------------------------------------------------------------
# The effects a script puts on a layer of the field (SLE: Screen.blur,
# Screen.pixelate...): the layer's nodes are drawn together into an image, then
# that image through a shader. A layer without any effect costs nothing: it's
# drawn as usual.
#
#   var effects := LayerEffects.new(self, [[background], [laser_bodies, laser_cores]...])
#   ...every frame: effects.update(enemies, frame)
#
# The layers: ECLParser.Layers, same order. The last one, EVERYTHING, is
# everything under `cover`.
# ---------------------------------------------------------------------------

const WAVE_LENGTH := 48.0     # px from a wave to the next
const WAVE_SPEED := 0.08      # how fast they go up, radians a frame
const MARGIN := 24.0          # px around the field, so nothing is cut at its edges

const SHADER_CODE := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 px;             // one px of the field, in UV
uniform float blur;          // px
uniform float pixelate;      // px
uniform float wave;          // px
uniform float wave_length;
uniform float phase;
uniform float hue;           // radians
uniform float saturation;    // 1 = as it is
uniform float brightness;
uniform float opacity;

void fragment() {
	vec2 uv = SCREEN_UV;
	if (wave > 0.0) {
		uv.x += sin(uv.y / px.y * 6.28318 / wave_length + phase) * wave * px.x;
		uv.y += cos(uv.x / px.x * 6.28318 / wave_length + phase * 0.8) * wave * 0.5 * px.y;
	}
	if (pixelate > 1.0) {
		uv = (floor(uv / px / pixelate) + 0.5) * pixelate * px;
	}
	vec4 c = textureLod(screen, uv, 0.0);
	if (blur > 0.0) {
		float total = 1.0;
		for (int ring = 1; ring <= 3; ring++) {
			float r = float(ring) / 3.0;
			float weight = exp(-2.0 * r * r);
			for (int k = 0; k < 12; k++) {
				float a = (float(k) + 0.5 * float(ring)) * 0.5235988;
				c += textureLod(screen, uv + vec2(cos(a), sin(a)) * r * blur * px, 0.0) * weight;
				total += weight;
			}
		}
		c /= total;
	}
	if (c.a > 0.0001) {
		c.rgb /= c.a;   // a group's image is premultiplied
	}
	if (hue != 0.0) {   // a turn around the gray axis
		vec3 axis = vec3(0.57735);
		c.rgb = c.rgb * cos(hue) + cross(axis, c.rgb) * sin(hue) + axis * dot(axis, c.rgb) * (1.0 - cos(hue));
	}
	float gray = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = max(mix(vec3(gray), c.rgb, saturation) * brightness, vec3(0.0));
	COLOR = vec4(c.rgb, c.a * opacity);
}
"""

static var shader: Shader

var parent: Node2D
var layers: Array             # per layer: its nodes, next to each other in the parent
var cover: ColorRect          # EVERYTHING: what's drawn so far, again
var copy: BackBufferCopy
var groups := []              # per layer: its CanvasGroup while it has an effect, null = as usual
var field_size := Vector2(GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT) / float(GameBoard.UNIT)

func _init(p_parent: Node2D, p_layers: Array) -> void:
	parent = p_parent
	layers = p_layers
	groups.resize(layers.size())
	if shader == null:
		shader = Shader.new()
		shader.code = SHADER_CODE
	copy = BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	copy.visible = false
	cover = ColorRect.new()
	cover.size = field_size
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.material = make_material()
	cover.visible = false

func make_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("px", Vector2.ONE / field_size)
	material.set_shader_parameter("wave_length", WAVE_LENGTH)
	return material

# Shows the effects of this frame
func update(enemies: EnemyManager, frame: int) -> void:
	for layer in layers.size():
		var is_on := has_effect(enemies, layer)
		if is_on and groups[layer] == null:
			group(layer)
		elif not is_on and groups[layer] != null:
			ungroup(layer)
		if is_on:
			set_values(groups[layer].material, enemies, layer, frame)
	var last := ECLParser.Layers.LAYER_EVERYTHING
	var is_covered := has_effect(enemies, last)
	cover.visible = is_covered
	copy.visible = is_covered
	if is_covered:
		set_values(cover.material, enemies, last, frame)

# Test for a layer that isn't as usual
func has_effect(enemies: EnemyManager, layer: int) -> bool:
	for effect in EnemyState.LAYER_DEFAULTS.size():
		if enemies.layer_value[layer * EnemyState.LAYER_DEFAULTS.size() + effect] != EnemyState.LAYER_DEFAULTS[effect]:
			return true
	return false

# Gives a shader its numbers
func set_values(material: ShaderMaterial, enemies: EnemyManager, layer: int, frame: int) -> void:
	var fx := ECLParser.LayerFx
	var row := layer * EnemyState.LAYER_DEFAULTS.size()
	var values := enemies.layer_value
	var unit := float(GameBoard.UNIT)
	material.set_shader_parameter("blur", values[row + fx.FX_BLUR] / unit)
	material.set_shader_parameter("pixelate", values[row + fx.FX_PIXELATE] / unit)
	material.set_shader_parameter("wave", values[row + fx.FX_WAVE] / unit)
	material.set_shader_parameter("phase", fmod(frame * WAVE_SPEED, TAU * 5.0))
	material.set_shader_parameter("hue", values[row + fx.FX_HUE] * TAU / GameBoard.ANGLE_UNIT)
	material.set_shader_parameter("saturation", values[row + fx.FX_SATURATION] / 256.0)
	material.set_shader_parameter("brightness", values[row + fx.FX_BRIGHTNESS] / 256.0)
	material.set_shader_parameter("opacity", values[row + fx.FX_OPACITY] / 256.0)

# Puts a layer's nodes in one image
func group(layer: int) -> void:
	var made := CanvasGroup.new()
	made.material = make_material()
	made.fit_margin = MARGIN
	made.clear_margin = MARGIN
	# The image covers the whole field, whatever is in it
	var whole := Node2D.new()
	whole.draw.connect(func(): whole.draw_rect(Rect2(Vector2.ZERO, field_size), Color.TRANSPARENT))
	made.add_child(whole)
	var place: int = layers[layer][0].get_index()
	for node: Node in layers[layer]:
		parent.remove_child(node)
		made.add_child(node)
	parent.add_child(made)
	parent.move_child(made, place)
	groups[layer] = made

# Back to normal
func ungroup(layer: int) -> void:
	var made: CanvasGroup = groups[layer]
	var place := made.get_index()
	for node: Node in layers[layer]:
		made.remove_child(node)
		parent.add_child(node)
		parent.move_child(node, place)
		place += 1
	parent.remove_child(made)
	made.queue_free()
	groups[layer] = null
