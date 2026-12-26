extends Node2D
class_name DialogueRenderer

# ---------------------------------------------------------------------------
# Draws what the characters say (DialogueState, which it only reads): the
# portraits at the bottom of the field, and the speech bubbles:
#   - someone whose portrait is shown speaks next to it (tail on the side)
#   - the others speak on the field, next to their sprite, and the bubble
#     follows them (the up tail, or the same one upside down)
#
# The bubbles are put together from the pieces of assets/ui/dialogue.png
# (below), at the size of their text. Placed by GameScreen on the field's
# top-left corner, over everything on it.
# ---------------------------------------------------------------------------

# --- Tune here (px on the field, unless said) ---
const FONT_SIZE := UiFont.DIALOGUE
const LINE_HEIGHT := 17
const TEXT_WIDTH := 200.0          # a line is cut at this width
const TEXT_MARGIN := Vector2i(15, 7)   # between the text and the bubble's sides
const TEXT_COLOR := Color.BLACK
const FADE_FRAMES := 6.0           # frames to appear and to go away
const APPEAR_SLIDE := 5.0          # a new bubble comes from this far

const EDGE := 6                    # a bubble stays this far from the field's sides
const SPEAKER_GAP := 4.0           # between a character and the tip of the tail
const PLAYER_HALF_HEIGHT := 24.0   # of the player's sprite

const PORTRAIT_X := [84.0, 300.0]  # where the middle of each portrait is: left, right
const PORTRAIT_SLIDE := 70.0       # they come from this far
const PORTRAIT_FRAMES := 14.0      # in this many frames
const PORTRAIT_DIM := Color(0.5, 0.48, 0.58)   # the one who isn't speaking
const SIDE_BUBBLE_X := [142.0, 242.0]   # the bubbles next to them: the left one's left side, the right one's right side
const SIDE_BUBBLE_Y := [212.0, 306.0]   # their top

# --- The pieces on assets/ui/dialogue.png (192 x 128) ---
const SHEET := "res://assets/ui/dialogue.png"
const BODY := Rect2i(16, 0, 64, 96)       # a whole bubble: its corners are kept, the rest is stretched
const CORNER := 16
const LEFT_TAIL := Rect2i(0, 96, 32, 16)  # a top left corner with a tail, TAIL px out of the bubble
const RIGHT_TAIL := Rect2i(64, 96, 32, 16)
const UP_TAIL := Rect2i(128, 80, 32, 32)  # over the bubble's top side, TAIL px out of it
const TAIL := 16
const PAD := 1                            # transparent px around a picture: smooth sides
const MIN_SIZE := Vector2i(64, 32)

enum Tail { NONE, LEFT, RIGHT }           # the ones that are a part of the bubble's picture
const MAX_PICTURES := 32                  # bubbles kept ready, by size

var game: GameState
var portrait_box: Control                 # cuts the portraits at the field's sides
var portrait_nodes: Array[Node2D] = []    # by side
var bubble_nodes: Array[Node2D] = []      # by bubble: the picture...
var text_nodes: Array[Node2D] = []        # ...and the text over it
var sheet: Image
var pictures := {}                        # [size, tail] -> texture
var up_tail: Texture2D
var down_tail: Texture2D
var lines: Array[PackedStringArray] = []  # by bubble: its text, cut
var line_text := PackedStringArray()      # the text they were cut from
const ANSWER_INDENT := "    "              # in front of the answers of a question, where the arrow goes
var is_drawn := false                     # something is on the screen

# The portraits as they're drawn (they slide out after they're hidden)
var shown := [0.0, 0.0]                   # 0 hidden, 1 in place
var light := [1.0, 1.0]                   # 0 dark, 1 the one speaking
var number := [-1, -1]
var face := [0, 0]
static var images := {}                   # path -> texture

# Makes the nodes
func _init(p_game: GameState) -> void:
	game = p_game
	portrait_box = Control.new()
	portrait_box.size = ScreenLayout.FIELD_SIZE
	portrait_box.clip_contents = true
	portrait_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(portrait_box)
	for side in DialogueState.SIDES:
		var node := Node2D.new()
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		node.draw.connect(draw_portrait.bind(side))
		portrait_box.add_child(node)
		portrait_nodes.append(node)
	for b in DialogueState.MAX_BUBBLES:
		var node := Node2D.new()
		node.draw.connect(draw_bubble.bind(b))
		node.material = SpriteShaders.material(SpriteShaders.SPRITE)
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(node)
		bubble_nodes.append(node)
		var text := Node2D.new()
		text.draw.connect(draw_text.bind(b))
		node.add_child(text)
		text_nodes.append(text)
		lines.append(PackedStringArray())
	line_text.resize(DialogueState.MAX_BUBBLES)

# Draws one frame
func refresh() -> void:
	var d := game.enemies.dialogue
	var talks: bool = Array(d.text).any(func(t): return t != "") or d.portrait[0] >= 0 or d.portrait[1] >= 0 or shown.max() > 0.0
	if not talks and not is_drawn:
		return
	is_drawn = talks
	refresh_portraits(d)
	# The newest bubble over the others
	var by_age := range(DialogueState.MAX_BUBBLES)
	by_age.sort_custom(func(a, b): return d.order[a] < d.order[b])
	for b: int in by_age:
		move_child(bubble_nodes[b], -1)
		bubble_nodes[b].visible = d.text[b] != ""
		if d.text[b] == "":
			continue
		var answers := "\n".join(d.choices) if b == d.question_bubble() else ""
		if line_text[b] != d.text[b] + answers:
			line_text[b] = d.text[b] + answers
			lines[b] = cut_lines(d.text[b])
			for answer in d.choices if answers != "" else PackedStringArray():
				lines[b].append(ANSWER_INDENT + answer)
		bubble_nodes[b].queue_redraw()
		text_nodes[b].queue_redraw()

# ---------------------------------------------------------------------------
# Portraits
# ---------------------------------------------------------------------------

# Slides the portraits in and out, and lights the one who speaks
func refresh_portraits(d: DialogueState) -> void:
	var speaker := DialogueState.NOBODY   # the last one who spoke
	var newest := 0
	for b in DialogueState.MAX_BUBBLES:
		if d.text[b] != "" and (speaker == DialogueState.NOBODY or d.order[b] > newest):
			newest = d.order[b]
			speaker = d.speaker[b]
	for side in DialogueState.SIDES:
		var is_here := d.portrait[side] >= 0
		if is_here:
			number[side] = d.portrait[side]
			face[side] = d.portrait_face[side]
			if shown[side] == 0.0:
				light[side] = 1.0
		shown[side] = move_toward(shown[side], 1.0 if is_here else 0.0, 1.0 / PORTRAIT_FRAMES)
		if is_here and speaker != DialogueState.NOBODY:
			light[side] = move_toward(light[side], 1.0 if speaker == d.portrait_speaker[side] else 0.0, 1.0 / FADE_FRAMES)
		var away := 1.0 - ease(shown[side], 0.3)
		var node := portrait_nodes[side]
		node.visible = shown[side] > 0.0
		node.position = Vector2(PORTRAIT_X[side] + away * PORTRAIT_SLIDE * (-1 if side == 0 else 1), ScreenLayout.FIELD_SIZE.y)
		node.modulate = Color(PORTRAIT_DIM.lerp(Color.WHITE, light[side]), shown[side])
		node.queue_redraw()

# Draws a portrait, standing on the bottom of the field (0, 0 is under its middle)
func draw_portrait(side: int) -> void:
	var entry := AssetList.entry_of("portraits", number[side])
	if entry.is_empty():
		return
	var path := AssetList.face_image(number[side], face[side])
	if path == "":
		draw_placeholder(portrait_nodes[side], Color(entry.color), face[side])
		return
	if not images.has(path):
		images[path] = load(path)
	var drawn: Vector2 = images[path].get_size() * float(entry.scale)
	portrait_nodes[side].draw_texture_rect(images[path], Rect2(-drawn.x / 2, -drawn.y, drawn.x, drawn.y), false)

# A plain shape for a portrait that has only a color, with the name of its face
func draw_placeholder(node: Node2D, color: Color, p_face: int) -> void:
	var body := PackedVector2Array([Vector2(-84, 0), Vector2(-76, -96), Vector2(-58, -134), Vector2(-20, -152),
			Vector2(20, -152), Vector2(58, -134), Vector2(76, -96), Vector2(84, 0)])
	node.draw_colored_polygon(body, color)
	node.draw_polyline(body, color, 1.5, true)
	node.draw_circle(Vector2(0, -190), 46, color, true, -1.0, true)
	var text: String = AssetList.faces.find_key(p_face)
	node.draw_string(UiFont.font(), Vector2(-60, -186), text, HORIZONTAL_ALIGNMENT_CENTER, 120, UiFont.SMALL, Color(1, 1, 1, 0.8))

# ---------------------------------------------------------------------------
# Bubbles
# ---------------------------------------------------------------------------

# Cuts a text into lines that fit in a bubble
func cut_lines(text: String) -> PackedStringArray:
	var result := PackedStringArray()
	var now := ""
	for word in text.split(" ", false):
		var longer := word if now == "" else now + " " + word
		if width_of(longer) <= TEXT_WIDTH:
			now = longer
			continue
		if now != "":
			result.append(now)
		now = ""
		for letter in word:   # alone, it can still be too long (or a text without spaces)
			if width_of(now + letter) > TEXT_WIDTH:
				result.append(now)
				now = ""
			now += letter
	if now != "":
		result.append(now)
	return result

func width_of(text: String) -> float:
	return UiFont.dialogue_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x

# The size of a bubble, for its text
func size_of(b: int) -> Vector2i:
	var width := 0.0
	for line in lines[b]:
		width = maxf(width, width_of(line))
	return Vector2i(ceili(width), lines[b].size() * LINE_HEIGHT).max(MIN_SIZE - TEXT_MARGIN * 2) + TEXT_MARGIN * 2

# Draws a bubble, its node placed on its top-left corner
func draw_bubble(b: int) -> void:
	var d := game.enemies.dialogue
	if sheet == null and not read_sheet():
		return
	var node := bubble_nodes[b]
	var size := size_of(b)
	var field := Vector2(ScreenLayout.FIELD_SIZE)
	var side := d.side_of(d.speaker[b])
	var moved := Vector2(d.offset_x[b], d.offset_y[b]) / float(GameBoard.UNIT)   # say(..., offset=...)
	var limit := (field - Vector2(size) - Vector2(EDGE, EDGE)).max(Vector2(EDGE, EDGE))
	var spot := Vector2.ZERO
	var from := Vector2.ZERO   # where it comes from as it appears
	if side != -1:
		spot = Vector2(SIDE_BUBBLE_X[side], SIDE_BUBBLE_Y[side])
		if side == 1:
			spot.x -= size.x
		spot = (spot + moved).clamp(Vector2(EDGE, EDGE), limit)
		from = Vector2(-1 if side == 0 else 1, 0)
		draw_picture(node, picture_of(size, Tail.LEFT if side == 0 else Tail.RIGHT), Vector2(-TAIL, 0))
	else:
		# Under whoever speaks in the top half of the field, over the others
		var at := Vector2(d.x_pos[b], d.y_pos[b]) / float(GameBoard.UNIT)
		var gap := half_height(d.speaker[b]) + SPEAKER_GAP + TAIL
		var is_under := at.y < field.y / 2
		spot = Vector2(at.x - size.x / 2.0, at.y + gap if is_under else at.y - gap - size.y)
		spot = (spot + moved).clamp(Vector2(EDGE, EDGE), limit)
		from = Vector2(0, -1 if is_under else 1)
		# The tail points at them, as long as it stays on the straight part of the side
		@warning_ignore("integer_division")
		var tail_x := clampi(roundi(at.x - spot.x), CORNER + UP_TAIL.size.x / 2, size.x - CORNER - UP_TAIL.size.x / 2) - UP_TAIL.size.x / 2
		draw_picture(node, picture_of(size, Tail.NONE), Vector2(-TAIL, 0))
		if is_under:
			draw_picture(node, up_tail, Vector2(tail_x, -TAIL))
		else:
			draw_picture(node, down_tail, Vector2(tail_x, size.y + TAIL - UP_TAIL.size.y))
	var here := clampf(d.age[b] / FADE_FRAMES, 0.0, 1.0)
	if d.time_left[b] > 0:
		here = minf(here, d.time_left[b] / FADE_FRAMES)
	node.position = spot + from * APPEAR_SLIDE * (1.0 - here)
	node.modulate = Color(1, 1, 1, here)

# Draws a picture made with PAD transparent px around it
func draw_picture(node: Node2D, picture: Texture2D, at: Vector2) -> void:
	node.draw_texture(picture, at - Vector2(PAD, PAD))

# Draws the text of a bubble
func draw_text(b: int) -> void:
	var font := UiFont.dialogue_font()
	var size := size_of(b)
	var top := (size.y - lines[b].size() * LINE_HEIGHT) / 2.0
	var base := (LINE_HEIGHT + font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) / 2.0
	var d := game.enemies.dialogue
	var first_answer := lines[b].size() - d.choices.size() if b == d.question_bubble() else lines[b].size()
	for i in lines[b].size():
		var is_dim := i >= first_answer and i != first_answer + d.choice
		var y := top + i * LINE_HEIGHT
		text_nodes[b].draw_string(font, Vector2(TEXT_MARGIN.x, y + base), lines[b][i], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(TEXT_COLOR, 0.5) if is_dim else TEXT_COLOR)
		if i == first_answer + d.choice:   # the arrow in front of it
			var middle := Vector2(TEXT_MARGIN.x + 1, y + LINE_HEIGHT / 2.0)
			var arrow := PackedVector2Array([middle + Vector2(0, -4), middle + Vector2(6, 0), middle + Vector2(0, 4)])
			text_nodes[b].draw_colored_polygon(arrow, TEXT_COLOR)
			arrow.append(arrow[0])
			text_nodes[b].draw_polyline(arrow, TEXT_COLOR, 1.0, true)

# Half the height of whoever speaks, px
func half_height(speaker: int) -> float:
	var e := game.enemies
	var i := -1 if speaker == DialogueState.PLAYER else e.find_enemy(speaker)
	if i == -1:
		return PLAYER_HALF_HEIGHT
	var image := FieldRenderer.enemy_image(e.sprite[i])
	if image != null:
		return EnemyAnimation.first_region(e.sprite[i]).size.y * float(AssetList.entry_of("looks", e.sprite[i]).scale) / 2
	return e.radius[i] / float(GameBoard.UNIT)

# ---------------------------------------------------------------------------
# The bubbles' pictures
# ---------------------------------------------------------------------------

# Reads the pieces. False if they can't be read
func read_sheet() -> bool:
	var texture := load(SHEET) as Texture2D
	sheet = texture.get_image() if texture != null else null
	if sheet == null:
		return false
	if sheet.is_compressed():
		sheet.decompress()
	sheet.convert(Image.FORMAT_RGBA8)
	var tail := make_image(UP_TAIL.size)
	tail.blit_rect(sheet, UP_TAIL, Vector2i(PAD, PAD))
	up_tail = ImageTexture.create_from_image(tail)
	tail.flip_y()
	down_tail = ImageTexture.create_from_image(tail)
	return true

func make_image(size: Vector2i) -> Image:
	return Image.create_empty(size.x + PAD * 2, size.y + PAD * 2, false, Image.FORMAT_RGBA8)

# The picture of a bubble of this size, with TAIL px free on its left and right
func picture_of(size: Vector2i, tail: Tail) -> Texture2D:
	var key := [size, tail]
	if pictures.has(key):
		return pictures[key]
	if pictures.size() >= MAX_PICTURES:
		pictures.clear()
	var image := make_image(size + Vector2i(TAIL * 2, 0))
	var body := Rect2i(Vector2i(TAIL + PAD, PAD), size)
	var far := size - Vector2i(CORNER, CORNER)   # the right and bottom corners, from the bubble's
	var far_piece := BODY.size - Vector2i(CORNER, CORNER)
	image.fill_rect(body.grow(-CORNER / 2), sheet.get_pixelv(BODY.get_center()))
	# The sides: one line of px of the piece, repeated
	for x in range(CORNER, far.x):
		image.blit_rect(sheet, Rect2i(BODY.position + Vector2i(CORNER, 0), Vector2i(1, CORNER)), body.position + Vector2i(x, 0))
		image.blit_rect(sheet, Rect2i(BODY.position + Vector2i(CORNER, far_piece.y), Vector2i(1, CORNER)), body.position + Vector2i(x, far.y))
	for y in range(CORNER, far.y):
		image.blit_rect(sheet, Rect2i(BODY.position + Vector2i(0, CORNER), Vector2i(CORNER, 1)), body.position + Vector2i(0, y))
		image.blit_rect(sheet, Rect2i(BODY.position + Vector2i(far_piece.x, CORNER), Vector2i(CORNER, 1)), body.position + Vector2i(far.x, y))
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		image.blit_rect(sheet, Rect2i(BODY.position + far_piece * corner, Vector2i(CORNER, CORNER)), body.position + far * corner)
	match tail:
		Tail.LEFT: image.blit_rect(sheet, LEFT_TAIL, body.position - Vector2i(TAIL, 0))
		Tail.RIGHT: image.blit_rect(sheet, RIGHT_TAIL, body.position + Vector2i(size.x + TAIL - RIGHT_TAIL.size.x, 0))
	pictures[key] = ImageTexture.create_from_image(image)
	return pictures[key]
