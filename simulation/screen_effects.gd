extends ColorRect
class_name ScreenEffects

# Shows the screen effects of SCR (stored in EnemyManager.screen_value):
#   darkness, rotation, mirroring and shaking.
#   - field_transform() gives the rotation / flip to apply to everything drawn
#     on the field (bullets, lasers, enemies, the player).
#   - This node itself is the darkness: a black overlay with a see-through
#     circle around the player. Add it above the field, below the HUD:
#
#     var screen := ScreenEffects.new()
#     add_child(screen)
#     ...every frame:
#     var xform := ScreenEffects.field_transform(enemy_manager)
#     screen.update_darkness(enemy_manager, xform * player_position_in_pixels)

const SOFT_EDGE := 24.0   # px: width of the fade between seen and unseen
const DARKNESS := 0.97    # opacity of the dark part

# Darkness shader: black except a circle around the player
const SHADER_CODE := """
shader_type canvas_item;
uniform vec2 center;
uniform float radius;
uniform float soft;
uniform float darkness;
uniform vec2 rect_size;
void fragment() {
	float d = distance(UV * rect_size, center);
	COLOR = vec4(0.0, 0.0, 0.0, darkness * smoothstep(radius - soft, radius, d));
}
"""

# Sets up the darkness overlay
func _init() -> void:
	size = Vector2(GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT) / float(GameBoard.UNIT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SHADER_CODE
	material = ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("rect_size", size)
	material.set_shader_parameter("soft", SOFT_EDGE)
	material.set_shader_parameter("darkness", DARKNESS)
	visible = false

# Rotation, mirroring and shaking of the field
static func field_transform(em: EnemyManager) -> Transform2D:
	var center := Vector2(GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT) / float(GameBoard.UNIT) / 2.0
	var rotation_rad := em.screen_value[ECLParser.Screen.ROTATE] * TAU / GameBoard.ANGLE_UNIT
	# Flips go from 1 to -1: the field squashes flat, then opens mirrored
	var flip_x := 1.0 - 2.0 * em.screen_value[ECLParser.Screen.FLIP_X] / EnemyManager.FLIP_FULL
	var flip_y := 1.0 - 2.0 * em.screen_value[ECLParser.Screen.FLIP_Y] / EnemyManager.FLIP_FULL
	# Shake: a jittery offset (visual only, so it doesn't need the game's random numbers)
	var shake := em.screen_value[ECLParser.Screen.SHAKE] / float(GameBoard.UNIT)
	var offset := Vector2.ZERO
	if shake > 0.0:
		var t := Engine.get_physics_frames()
		offset = Vector2(sin(t * 2.1) + sin(t * 5.3) * 0.5, cos(t * 2.7) + cos(t * 4.6) * 0.5) * shake / 1.5
	return Transform2D(0.0, center + offset) * Transform2D(rotation_rad, Vector2(flip_x, flip_y), 0.0, Vector2.ZERO) * Transform2D(0.0, -center)

# Shows the darkness around the player
func update_darkness(em: EnemyManager, center: Vector2) -> void:
	var radius := em.screen_value[ECLParser.Screen.DARK]
	visible = radius < EnemyManager.DARK_OFF
	if visible:
		material.set_shader_parameter("center", center)
		material.set_shader_parameter("radius", radius / float(GameBoard.UNIT))
