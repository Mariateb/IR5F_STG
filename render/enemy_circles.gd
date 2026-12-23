extends Node2D
class_name EnemyCircles

# ---------------------------------------------------------------------------
# The enemies without art, as circles. Making a smooth circle is slow, moving
# one isn't: each has its own node, drawn again only when its size or its color
# changes.
# ---------------------------------------------------------------------------

const RIM_POINTS := 48
const RIM_WIDTH := 1.5

# One circle
class Circle extends Node2D:
	var radius := 0.0
	var color := Color.WHITE

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius, color, true, -1.0, true)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, RIM_POINTS, Color(1, 1, 1, color.a), RIM_WIDTH, true)

var circles: Array[Circle] = []
var shown := 0

# Before the circles of a frame
func start() -> void:
	shown = 0

# Shows a circle, over the ones before it
func add(at: Vector2, radius: float, color: Color) -> void:
	if shown == circles.size():
		circles.append(Circle.new())
		add_child(circles[shown])
	var circle := circles[shown]
	circle.position = at
	circle.visible = true
	if circle.radius != radius or circle.color != color:
		circle.radius = radius
		circle.color = color
		circle.queue_redraw()
	shown += 1

# After them: hides the ones left over
func finish() -> void:
	for k in range(shown, circles.size()):
		circles[k].visible = false
