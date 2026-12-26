extends Node2D
class_name TerrainRenderer

# ---------------------------------------------------------------------------
# Draws what's solid (TerrainState): the walls of the map, the ones placed by
# scripts, and the objects that are walls and have no look of their own. Under
# the lasers, the enemies and the bullets.
# ---------------------------------------------------------------------------

const PLAIN := Color("3a3550")        # a wall without a surface
const EDGE := Color("b9a8e8")         # the sides the player can touch
const EDGE_WIDTH := 1.5
const TEXTURE_SIZE := 64.0            # px a surface's image covers

var terrain: TerrainState
var enemies: EnemyManager
var motion: SmoothMotion   # set by FieldRenderer.for_game

func _init(p_enemies: EnemyManager) -> void:
	enemies = p_enemies
	terrain = p_enemies.terrain
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func _draw() -> void:
	if motion != null:
		motion.draw(draw_all)
	else:
		draw_all()

# Draws it all
func draw_all() -> void:
	if terrain.map != -1:
		draw_map()
	var unit := float(GameBoard.UNIT)
	var w := terrain.is_used.find(1)
	while w != -1:
		var from := Vector2(terrain.x1[w], terrain.y1[w]) / unit
		draw_wall(Rect2(from, Vector2(terrain.x2[w], terrain.y2[w]) / unit - from), terrain.surface[w], from)
		w = terrain.is_used.find(1, w + 1)
	if enemies.wall_count == 0:
		return
	for e in GameBoard.MAX_ENEMIES:
		if enemies.is_used[e] == 1 and enemies.wall_width[e] > 0 and enemies.sprite[e] < 0 and enemies.dying[e] == 0:
			var size := Vector2(enemies.wall_width[e], enemies.wall_height[e]) / unit
			var from := Vector2(enemies.x_pos[e], enemies.y_pos[e]) / unit - size / 2
			draw_wall(Rect2(from, size), -1, from)

# The cells of the map that are on the screen
func draw_map() -> void:
	var m := TerrainState.read_map(terrain.map)
	var tile := terrain.tile / float(GameBoard.UNIT)
	var camera := Vector2(terrain.camera_x, terrain.camera_y) / GameBoard.UNIT
	var field := Vector2(GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT) / GameBoard.UNIT
	for row in range(maxi(floori(camera.y / tile), 0), mini(floori((camera.y + field.y) / tile) + 1, m.rows)):
		for column in range(maxi(floori(camera.x / tile), 0), mini(floori((camera.x + field.x) / tile) + 1, m.columns)):
			var wall := terrain.cell_wall(m, column, row)
			if wall == 0:
				continue
			var at := Vector2(column, row) * tile - camera
			fill_wall(Rect2(at, Vector2(tile, tile)), wall - 2, -camera)
			# An edge where the next cell is empty
			if terrain.cell_wall(m, column - 1, row) == 0:
				draw_line(at, at + Vector2(0, tile), EDGE, EDGE_WIDTH, true)
			if terrain.cell_wall(m, column + 1, row) == 0:
				draw_line(at + Vector2(tile, 0), at + Vector2(tile, tile), EDGE, EDGE_WIDTH, true)
			if terrain.cell_wall(m, column, row - 1) == 0:
				draw_line(at, at + Vector2(tile, 0), EDGE, EDGE_WIDTH, true)
			if terrain.cell_wall(m, column, row + 1) == 0:
				draw_line(at + Vector2(0, tile), at + Vector2(tile, tile), EDGE, EDGE_WIDTH, true)

# A wall with its edges
func draw_wall(box: Rect2, surface: int, origin: Vector2) -> void:
	fill_wall(box, surface, origin)
	draw_rect(box, EDGE, false, EDGE_WIDTH, true)

# Its inside. origin: where the image starts, so the cells of a map join
func fill_wall(box: Rect2, surface: int, origin: Vector2) -> void:
	var image: Texture2D = SceneryCatalog.surface(surface) if surface >= 0 else null
	if image == null:
		draw_rect(box, PLAIN)
		return
	var scale_to_image := image.get_size() / TEXTURE_SIZE
	draw_texture_rect_region(image, box, Rect2((box.position - origin) * scale_to_image, box.size * scale_to_image))
