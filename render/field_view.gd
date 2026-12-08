extends Node2D
class_name FieldView

# Draws a FieldRenderer into its own offscreen image (a SubViewport) at a
# fixed resolution, then shows that image scaled to the screen. The cost of
# drawing the bullets then depends on this resolution only, not on the window
# size: a fullscreen 4K window costs the same as a small one.
#
#   var field := FieldRenderer.new(enemy_manager, bullet_manager, player)
#   add_child(FieldView.new(field))      # instead of add_child(field)
#
# The resolution follows the field's size on screen, capped at MAX_SCALE
# times the field's size in pixels (384 x 448). The HUD stays outside, sharp.

const MAX_SCALE := 2.0   # 1.0 = cheapest (pixel-for-pixel field), 2.0 = sharper rotations on big windows

var field: FieldRenderer
var viewport: SubViewport
var display: Sprite2D
var render_scale := 0.0

# Puts the field in its own image
func _init(p_field: FieldRenderer) -> void:
	field = p_field
	viewport = SubViewport.new()
	viewport.disable_3d = true
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(viewport)
	viewport.add_child(field)
	display = Sprite2D.new()
	display.centered = false
	display.texture = viewport.get_texture()
	add_child(display)

# Sizes the image
func _ready() -> void:
	get_viewport().size_changed.connect(update_scale)
	update_scale()

# Field size in pixels
func field_size() -> Vector2:
	return Vector2(GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT) / float(GameBoard.UNIT)

# Matches the image to the field's size on screen
func update_scale() -> void:
	var on_screen := (get_viewport().get_final_transform() * get_global_transform()).get_scale().x
	# (The project uses stretch mode "canvas_items": everything is drawn at the
	# window's resolution, so the field image follows the window. In mode
	# "viewport" the whole game would be drawn at its base size, then scaled
	# up, so a bigger field image would be shrunk back for nothing.)
	var window := get_viewport() as Window
	if window != null and window.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT:
		on_screen = get_global_transform().get_scale().x
	var s := clampf(on_screen, 1.0, MAX_SCALE)
	if is_equal_approx(s, render_scale):
		return
	render_scale = s
	viewport.size = Vector2i((field_size() * s).ceil())
	field.scale = Vector2(s, s)
	display.scale = Vector2(1.0 / s, 1.0 / s)
	# Shrinking a sharper image to the screen: smooth. Same size: exact pixels.
	display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if is_equal_approx(s, on_screen) else CanvasItem.TEXTURE_FILTER_LINEAR
