extends Node2D
class_name AreaRenderer

# ---------------------------------------------------------------------------
# Draws the zones and the warnings (BulletAreas), and the part of the field the
# player can't go to (Player.set_area), under the lasers, the enemies and the bullets. Attraction isn't drawn.
# ---------------------------------------------------------------------------

const FADE := 12.0                     # frames an area takes to appear, and to leave
const ZONE_COLOR := Color("9fb4ff")    # of a zone that doesn't change the color
const ZONE_FILL := 0.14                # opacity of its inside
const ZONE_RIM := 0.7                  # opacity of its edge
const WARNING_COLOR := Color("ff4a4a")
const WARNING_FILL := 0.22
const WARNING_RIM := 0.9
const WARNING_BLINK := 8.0             # frames from bright to dim
const RIM_WIDTH := 1.5
const OUTSIDE := Color(0.02, 0.0, 0.08, 0.55)   # where the player can't go
const OUTSIDE_RIM := Color("c8a0ff")

# Same order as ECLParser.BulletColors
const COLORS: Array[Color] = [
	Color("ff7ac8"), Color("3fd0b0"), Color("ff5050"), Color("5a8cff"), Color("ffe05a"),
	Color("6ae06a"), Color("ffffff"), Color("6ae8ff"), Color("ffa04a"), Color("b070ff"),
]

var areas: BulletAreas
var player: PlayerState

func _init(p_areas: BulletAreas, p_player: PlayerState) -> void:
	areas = p_areas
	player = p_player

# Draws them all
func _draw() -> void:
	if player.effect_on[PlayerState.Effect.AREA] == 1:
		draw_player_area()
	var a := areas.is_used.find(1)
	while a != -1:
		if areas.visible[a]:
			draw_area(a)
		a = areas.is_used.find(1, a + 1)

# Darkens what's around the player's area, and draws its edge
func draw_player_area() -> void:
	var unit := float(GameBoard.UNIT)
	var field := Vector2(GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT) / unit
	var from := Vector2(player.area[0], player.area[1]) / unit
	var to := Vector2(player.area[2], player.area[3]) / unit
	if from == Vector2.ZERO and to == field:
		return
	draw_rect(Rect2(0, 0, field.x, from.y), OUTSIDE)
	draw_rect(Rect2(0, to.y, field.x, field.y - to.y), OUTSIDE)
	draw_rect(Rect2(0, from.y, from.x, to.y - from.y), OUTSIDE)
	draw_rect(Rect2(to.x, from.y, field.x - to.x, to.y - from.y), OUTSIDE)
	draw_box(Rect2(from, to - from), Color.TRANSPARENT, OUTSIDE_RIM)

# Draws one area
func draw_area(a: int) -> void:
	var row := a * BulletAreas.Param.COUNT
	var p := areas.params
	var unit := float(GameBoard.UNIT)
	var at := Vector2(p[row + BulletAreas.Param.X], p[row + BulletAreas.Param.Y]) / unit
	var box := Vector2(p[row + BulletAreas.Param.WIDTH], p[row + BulletAreas.Param.HEIGHT]) / unit
	var kind := p[row + BulletAreas.Param.KIND]
	var strength := minf(areas.age[a] / FADE, 1.0)
	if areas.time[a] > 0:
		strength = minf(strength, (areas.time[a] - areas.age[a] + 1) / FADE)
	var color := WARNING_COLOR
	var fill := WARNING_FILL
	var rim := WARNING_RIM
	if kind == BulletAreas.Kind.ZONE:
		var tint := p[row + BulletAreas.Param.COLOR]
		color = COLORS[tint] if tint >= 0 and tint < COLORS.size() else ZONE_COLOR
		fill = ZONE_FILL
		rim = ZONE_RIM
	else:
		strength *= 0.65 + 0.35 * cos(areas.age[a] * PI / WARNING_BLINK)
	var inside := Color(color, fill * strength)
	var edge := Color(color, rim * strength)
	if kind == BulletAreas.Kind.WARNING_LINE:
		draw_set_transform(at, areas.angle[a] * TAU / GameBoard.ANGLE_UNIT)
		draw_box(Rect2(0, -box.x / 2, box.y, box.x), inside, edge)
		draw_set_transform(Vector2.ZERO)
	elif box.x > 0:
		draw_box(Rect2(at - box / 2, box), inside, edge)
	else:
		var r := p[row + BulletAreas.Param.RADIUS] / unit
		draw_circle(at, r, inside, true, -1.0, true)
		draw_arc(at, r, 0.0, TAU, 72, edge, RIM_WIDTH, true)

# Draws a box with its edge
func draw_box(box: Rect2, inside: Color, edge: Color) -> void:
	draw_rect(box, inside)
	var b := box.end
	draw_polyline(PackedVector2Array([box.position, Vector2(b.x, box.position.y), b, Vector2(box.position.x, b.y), box.position]), edge, RIM_WIDTH, true)
