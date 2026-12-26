extends Node2D
class_name DrawingRenderer

# ---------------------------------------------------------------------------
# Draws what the scripts draw themselves: on_draw() (EDW, DRL, DRC...), listed
# each frame in EnemyState.drawings. Two of them: one under the bullets, one
# over them (on_top=true).
# ---------------------------------------------------------------------------

const OUTLINE := 4   # px around a text

var enemies: EnemyManager
var on_top := false

func _init(p_enemies: EnemyManager, p_on_top: bool) -> void:
	enemies = p_enemies
	on_top = p_on_top
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

# Draws it all. A drawing: EnemyState.add_drawing
func _draw() -> void:
	for drawing in enemies.drawings:
		if drawing.on_top != on_top:
			continue
		var v: PackedFloat32Array = drawing.values   # px
		var color := Color(AreaRenderer.COLORS[posmod(drawing.color, AreaRenderer.COLORS.size())], clampf(drawing.opacity / 256.0, 0.0, 1.0))
		match drawing.kind:
			EnemyState.Drawing.LINE:
				draw_line(Vector2(v[0], v[1]), Vector2(v[2], v[3]), color, maxf(v[4], 0.5), true)
			EnemyState.Drawing.CIRCLE:
				if v[3] > 0.0:
					draw_arc(Vector2(v[0], v[1]), v[2], 0.0, TAU, 72, color, v[3], true)
				else:
					draw_circle(Vector2(v[0], v[1]), v[2], color, true, -1.0, true)
			EnemyState.Drawing.BOX:
				var box := Rect2(v[0], v[1], v[2] - v[0], v[3] - v[1]).abs()
				draw_set_transform(box.get_center(), v[5])
				box.position = -box.size / 2
				if v[4] > 0.0:
					draw_rect(box, color, false, v[4], true)
				else:
					draw_rect(box, color)
				draw_set_transform(Vector2.ZERO)
			EnemyState.Drawing.SPRITE:
				draw_look(drawing.number, Vector2(v[0], v[1]), v[2], v[3], color.a)
			EnemyState.Drawing.TEXT:
				var font := UiFont.font()
				var size := maxi(roundi(UiFont.SMALL * v[2]), 1)
				var at := Vector2(v[0], v[1] + font.get_ascent(size))
				draw_string_outline(font, at, drawing.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, OUTLINE, Color(0, 0, 0, color.a))
				draw_string(font, at, drawing.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

# Draws the image of a look (or its circle), turned
func draw_look(look: int, at: Vector2, size: float, turn: float, opacity: float) -> void:
	var image := FieldRenderer.enemy_image(look)
	if image == null:
		draw_circle(at, 8.0 * size, Color(FieldRenderer.enemy_color(look), opacity), true, -1.0, true)
		return
	var region := EnemyAnimation.first_region(look)
	var drawn: Vector2 = region.size * float(AssetList.entry_of("looks", look).scale) * size
	draw_set_transform(at, turn)
	draw_texture_rect_region(image, Rect2(-drawn / 2, drawn), region, Color(1, 1, 1, opacity))
	draw_set_transform(Vector2.ZERO)
