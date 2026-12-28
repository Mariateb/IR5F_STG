extends Node2D
class_name GameScreen

# ---------------------------------------------------------------------------
# The whole game screen for one player: the frame art, the field (FieldView)
# at its place, and the information panel (hi score, score, lives, bombs,
# power, graze, and up to 2 rows of the scripts: Panel.show). Over the field: the phase timer, the spell card's name and
# its bonus, the capture bonus and GAME OVER. In the bottom-right corner of
# the screen (the margin under the panel): the FPS, always. Under the field,
# at the boss's X: the boss marker.
# Only reads the game state.
#
#   var screen := GameScreen.new(game, FieldRenderer.for_game(game))
#   add_child(screen)
#   ...after stepping the game, every physics frame:
#   screen.refresh()
#
# screen.field_overlay: a node placed on the field's top-left corner, for
# text drawn over the field (the scenes' debug labels).
# Layout and screen size: ScreenLayout. Frame art: assets/ui/.
# ---------------------------------------------------------------------------

# Panel rows, in pairs spread evenly over the px above the info box: three
# pairs (tops 20, 44, 80, 104, 140, 164), four with the scripts' rows
const ROW_NAMES := ["HiScore", "Score", "Lives", "Bombs", "Power", "Graze"]
const ROWS_HEIGHT := 200.0   # px from the panel's top to the info box
const PAIR_STEP := 24.0      # px from a row's top to the next one's in a pair
const PAIR_HEIGHT := 40.0    # px from a pair's top to under its second row
const ROW_HEIGHT := 16.0   # px from a row's top to under its text
const BASELINE := 13.0     # px from a row's top to its text's baseline
const ICON_DY := 0.0       # px from a row's top to its icons' top
const SCORE_DIGITS := 9    # scores show every digit: 000,000,000
# The panel's text is drawn at the font's own 11 px, scaled by 4/3: 22 px in
# the default 1.5x window, twice the font's pixel grid (bigger and crisp)
const PANEL_TEXT_SCALE := 4.0 / 3.0
# The test scenes' debug text in the info box: 11 px scaled by 2/3, the
# font's own 11 px in the default 1.5x window (small, crisp, fits more)
const DEBUG_TEXT_SCALE := 2.0 / 3.0
# A dark backing under the rows, so the text reads over any screen art
const PANEL_SHADE := Color(0, 0, 0, 0.5)
const SHADE_PAD := 8.0     # px of backing around the rows
const TEXT := Color("f4e8ff")
const DIM := Color(1, 1, 1, 0.25)
const FONT_SIZE := UiFont.SMALL
const PANEL_INSET := 6.0   # px between the panel's sides and its text / icons

# The HUD sheet (assets/ui/hud.png): 16x16 icons, and the boss marker
const HUD_SHEET := preload("res://assets/ui/hud.png")
const LIFE_EMPTY := Rect2(0, 0, 16, 16)
const LIFE_HALF := Rect2(16, 0, 16, 16)    # the slot after the full hearts, with a life piece
const LIFE_FULL := Rect2(32, 0, 16, 16)
const BOMB_EMPTY := Rect2(0, 16, 16, 16)
const BOMB_FULL := Rect2(16, 16, 16, 16)
const BOSS_CARD := Rect2(32, 16, 16, 16)   # the boss's bars left, after its name
const ICON_STEP := 15.0                    # px between two icons
const BOSS_MARKER := Rect2(64, 0, 16, 16)  # under the field, at the boss's X
const BOSS_MARKER_TINT := Color(1, 1, 1, 0.55)   # see-through
const BOSS_MARKER_FEATHER := 0.4   # share of its width over which each side fades out
# Like a laser body (the same smoothed shading), but instead of a crisp
# outline its sides fade softly into the background
const BOSS_MARKER_SHADER := """
shader_type canvas_item;
""" + SpriteShaders.LASER_WRAP + """
uniform vec2 u_range;     // the marker's left and right U on the sheet
uniform float feather;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {""" + SpriteShaders.LASER_SMOOTH_SAMPLE + """
	float t = clamp((UV.x - u_range.x) / (u_range.y - u_range.x), 0.0, 1.0);
	float sides = smoothstep(0.0, feather, t) * smoothstep(0.0, feather, 1.0 - t);
	COLOR = vec4(rgb, a * sides) * tint;
}
"""

# Over the field, top right under the boss bar: the phase timer (spell cards
# and non-spells), then the card's name, which slides up from the bottom when
# it's declared, and its bonus under it
const TIMER_Y := 38.0
const TIMER_SIZE := UiFont.LARGE
const TIMER_SMALL := UiFont.SMALL
# Timeout cards: bigger, at the top center, instead of the boss bar
const CENTER_TIMER_Y := 40.0
const CENTER_TIMER_SIZE := UiFont.HUGE
const CENTER_TIMER_SMALL := UiFont.LARGE
const LAST_WORD_COLOR := Color("ff9ad0")
const DISSOLVE_COLOR := Color("c8a8ff")
const TIMER_HURRY := 10 * 60        # frames left when the timer turns red
const TIMER_COLOR := Color("f4e8ff")
const TIMER_HURRY_COLOR := Color("ff6060")
const NAME_Y := 62.0                # where the name settles (baseline)
const NAME_FROM_Y := 400.0          # where it appears
const NAME_SLIDE := 50              # frames to slide up
const NAME_SIZE := UiFont.SMALL
const NAME_COLOR := Color("fff2c0")
const BONUS_SIZE := UiFont.SMALL
const GOAL_DONE_COLOR := Color("a8ffb0")
const RIBBON := Color(0, 0, 0, 0.45)   # the plain strip (RenderSettings.name_ribbon off)
const RIBBON_ART := preload("res://assets/effects/ribbon.png")   # white: it takes RIBBON_COLOR
const RIBBON_COLOR := Color(0.75, 0.22, 0.42, 0.9)
const LAST_WORD_RIBBON := Color(0.55, 0.3, 0.75, 0.9)
const RIBBON_BEFORE := 70.0         # px of it before the name, where it fades
const RIGHT_MARGIN := 10.0

# Over the field, top left under the boss bar: the boss's name (ENA) and a
# star per HP bar left after this one (ECR)
const BOSS_NAME_POS := Vector2(10, 30)    # baseline
const BOSS_NAME_SIZE := UiFont.SMALL
const BOSS_NAME_STEP := 18.0              # from a boss's name to the next one
const BOSS_NAME_COLOR := Color("f4e8ff")
const BAR_ICON_STEP := 16.0               # the bars left: BOSS_CARD icons

# Over the field: the stage's title (STS), its small lines above and under it.
# Y: the middle of each line. They slide in from the sides, one way and the other
const TITLE_SIZES := [15, 36, 14]          # of the dialogue font
const TITLE_Y := [176.0, 207.0, 250.0]
const TITLE_COLORS := [Color("c8d7eb"), Color.WHITE, Color("d7e1f0")]
const TITLE_SLIDE := 14.0                  # px they come from
const TITLE_MARGIN := 20.0                 # px kept on each side: a longer line is drawn smaller
const TITLE_LINE_Y := 234.0
const TITLE_LINE_WIDTH := 210.0
const TITLE_LINE_COLOR := Color("ffe08a")
const TITLE_OUTLINE := Color("0a0e1e")

# The FPS: bottom-right corner of the screen, in the margin under the panel
const FPS_SIZE := UiFont.SMALL
const FPS_MARGIN := 4.0

var game: GameState
var field: FieldRenderer
var view: FieldView
var frame_art: Sprite2D
var panel: Node2D
var dialogue: DialogueRenderer   # speech bubbles and portraits, under the overlay
var field_overlay: Node2D
var title_card: Node2D
var fps_label: Node2D
var icons: Node2D   # the panel's lives and bombs (sprites: pixel-art AA; the text stays on `panel`)
var boss_icons: Node2D   # over the field: the boss's bars left (pixel-art AA)
var boss_marker: Node2D
var boss_marker_x := PackedFloat32Array()   # px on the field, per card, -1 = no boss (what was last drawn)
var name_age := PackedInt32Array()      # per card: frames since it was declared (its name slides up)
var name_serial := PackedInt32Array()
var fps_shown := -1.0
var shows_game_over := true   # off for a scene with its own end screen
var hi_score := 0   # best score seen (not game state: the scene can set it)
var shown := {}     # layer (panel, icons, overlay...) -> what it last drew: redrawn only when it changes

# Makes the game screen
func _init(p_game: GameState, p_field: FieldRenderer) -> void:
	game = p_game
	field = p_field
	name_serial.resize(EnemyState.MAX_CARDS)
	name_age.resize(EnemyState.MAX_CARDS)
	name_age.fill(NAME_SLIDE)
	frame_art = Sprite2D.new()
	frame_art.centered = false
	frame_art.texture = load(ScreenLayout.FRAME)
	frame_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # painted art: smooth when scaled
	add_child(frame_art)
	view = FieldView.new(field)
	view.position = ScreenLayout.field_rect().position
	add_child(view)
	dialogue = DialogueRenderer.new(game)
	dialogue.position = view.position
	add_child(dialogue)
	field_overlay = Node2D.new()
	field_overlay.position = view.position
	field_overlay.draw.connect(draw_field_overlay)
	add_child(field_overlay)
	boss_icons = Node2D.new()
	boss_icons.position = view.position
	boss_icons.draw.connect(draw_boss_bars)
	smooth_sprites(boss_icons)
	add_child(boss_icons)
	title_card = Node2D.new()
	title_card.position = view.position
	title_card.draw.connect(draw_title)
	add_child(title_card)
	panel = Node2D.new()
	panel.position = ScreenLayout.panel_rect().position
	panel.scale = Vector2.ONE * PANEL_TEXT_SCALE
	panel.draw.connect(draw_panel)
	add_child(panel)
	# The game is drawn at the window's resolution (1.5x by default): sprites
	# get the pixel-art antialiasing shader, sharp but without uneven pixels
	icons = Node2D.new()
	icons.position = panel.position
	icons.draw.connect(draw_icon_rows)
	smooth_sprites(icons)
	add_child(icons)
	boss_marker = Node2D.new()
	boss_marker.position = Vector2(view.position.x, view.position.y + ScreenLayout.FIELD_SIZE.y)
	boss_marker.draw.connect(draw_boss_marker)
	# Laser-like shading, sides fading into the background (BOSS_MARKER_SHADER)
	var marker_material := ShaderMaterial.new()
	marker_material.shader = SpriteShaders.material(BOSS_MARKER_SHADER).shader
	var sheet_w := float(HUD_SHEET.get_width())
	marker_material.set_shader_parameter("u_range", Vector2(BOSS_MARKER.position.x / sheet_w, BOSS_MARKER.end.x / sheet_w))
	marker_material.set_shader_parameter("feather", BOSS_MARKER_FEATHER)
	boss_marker.material = marker_material
	boss_marker.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(boss_marker)
	fps_label = Node2D.new()
	fps_label.draw.connect(draw_fps)
	add_child(fps_label)

# Draws one frame (only what changed)
func refresh() -> void:
	field.refresh()
	dialogue.refresh()
	var p := game.player
	hi_score = maxi(hi_score, p.score)
	# Text drawing isn't free: redraw only when a number on screen changed
	var e := game.enemies
	for card in EnemyState.MAX_CARDS:
		name_age[card] = mini(name_age[card] + 1, NAME_SLIDE)
		if e.spell_serial[card] != name_serial[card]:
			name_serial[card] = e.spell_serial[card]
			name_age[card] = 0
	var marker_x := bosses_x()
	# (copies: the state's arrays change in place)
	var labels := e.panel_labels.duplicate()
	redraw_if_new(panel, [hi_score, p.score, p.power, p.graze, labels, e.panel_values.duplicate(), e.panel_out_of.duplicate()])
	redraw_if_new(icons, [p.lives, p.life_pieces, p.bombs, labels])
	var names := [e.boss_name.duplicate(), Array(marker_x).map(func(x): return x >= 0), top_shift()]
	redraw_if_new(boss_icons, [names, e.boss_bars.duplicate()])
	redraw_if_new(field_overlay, [names, name_age.duplicate(), p.bonus_timer > 0, p.last_bonus, p.is_playing(), p.dissolve_timer > 0,
			e.spell_active.duplicate(), e.spell_name.duplicate(), e.spell_type.duplicate(), e.spell_timer.duplicate(), e.spell_frames.duplicate(),
			p.spell_seen.duplicate(), p.spell_failed.duplicate(), e.is_bonus_lost.duplicate(), e.spell_goal.duplicate(), e.goal_reached.duplicate()])
	redraw_if_new(title_card, [title_shown(), e.title_lines.duplicate()])
	if marker_x != boss_marker_x:
		boss_marker_x = marker_x
		boss_marker.queue_redraw()
	var fps := Engine.get_frames_per_second()   # updated once a second
	if fps != fps_shown:
		fps_shown = fps
		fps_label.queue_redraw()

# Redraws a layer if what it shows isn't what it last drew
func redraw_if_new(layer: Node2D, now: Array) -> void:
	if now != shown.get(layer):
		shown[layer] = now
		layer.queue_redraw()

# The X of each card's boss in pixels, -1 for the ones that aren't there
func bosses_x() -> PackedFloat32Array:
	var e := game.enemies
	var list := PackedFloat32Array()
	for card in EnemyState.MAX_CARDS:
		var boss := e.boss_with(card)
		list.append(clampf(e.x_pos[boss] / float(GameBoard.UNIT), 0.0, ScreenLayout.FIELD_SIZE.x) if boss != -1 else -1.0)
	return list

# How much lower the texts under the health bars are: several bars, one under the other
func top_shift() -> float:
	return maxi(field.count_top_bars() - 1, 0) * FieldRenderer.BOSS_BAR_STEP

# Draws the boss markers
func draw_boss_marker() -> void:
	for boss_x in boss_marker_x:
		if boss_x >= 0:
			var x := boss_x - BOSS_MARKER.size.x / 2.0   # sub-pixel: the shader smooths it
			boss_marker.draw_texture_rect_region(HUD_SHEET, Rect2(Vector2(x, 0), BOSS_MARKER.size), BOSS_MARKER, BOSS_MARKER_TINT)

# Draws the FPS
func draw_fps() -> void:
	var font := UiFont.font()
	var text := "%.2ffps" % fps_shown
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FPS_SIZE).x
	var pos := Vector2(ScreenLayout.SCREEN_SIZE.x - FPS_MARGIN - w, ScreenLayout.SCREEN_SIZE.y - FPS_MARGIN)
	fps_label.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FPS_SIZE, 4, Color.BLACK)
	fps_label.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FPS_SIZE, TEXT)

# ---------------------------------------------------------------------------

# Number with commas
static func with_commas(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out

# Score with every digit, in groups of three: 000,012,340
static func score_text(n: int) -> String:
	var digits := str(absi(n)).lpad(SCORE_DIGITS, "0")
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out

# Top of each panel row (px from the panel's top), for COUNT rows
static func row_tops(count: int) -> Array[float]:
	@warning_ignore("integer_division")
	var pairs := (count + 1) / 2
	var gap := (ROWS_HEIGHT - pairs * PAIR_HEIGHT) / (pairs + 1)
	var tops: Array[float] = []
	for r in count:
		@warning_ignore("integer_division")
		tops.append(gap + (r / 2) * (PAIR_HEIGHT + gap) + (r % 2) * PAIR_STEP)
	return tops

# Draws the score panel (in its own scaled coordinates: panel px / PANEL_TEXT_SCALE)
func draw_panel() -> void:
	var p := game.player
	var e := game.enemies
	var font := UiFont.font()
	var s := PANEL_TEXT_SCALE
	var width := ScreenLayout.panel_rect().size.x
	var names: Array = ROW_NAMES + Array(e.panel_labels)
	var tops := row_tops(names.size())
	var top: float = tops[0] - SHADE_PAD
	var bottom: float = tops[tops.size() - 1] + ROW_HEIGHT + SHADE_PAD
	panel.draw_rect(Rect2(0, top / s, width / s, (bottom - top) / s), PANEL_SHADE)
	var left := PANEL_INSET / s
	var right := (width - PANEL_INSET) / s
	for r in names.size():
		var y: float = (tops[r] + BASELINE) / s
		panel.draw_string_outline(font, Vector2(left, y), names[r], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 4, Color.BLACK)
		panel.draw_string(font, Vector2(left, y), names[r], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)
		var value := ""
		match r:
			0: value = score_text(hi_score)
			1: value = score_text(p.score)
			4: value = "%.2f/%.2f" % [p.power / 100.0, PlayerState.MAX_POWER / 100.0]
			5: value = str(p.graze)
			2, 3: pass   # icons (draw_icon_rows)
			_: value = script_row_text(r - ROW_NAMES.size())
		if value != "":
			var x := right - font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
			panel.draw_string_outline(font, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 4, Color.BLACK)
			panel.draw_string(font, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)

# Smooth sprite material
static func smooth_sprites(node: CanvasItem) -> void:
	node.material = SpriteShaders.material(SpriteShaders.SPRITE)
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

# A script's row (Panel.show): its value, or value/out_of
func script_row_text(k: int) -> String:
	var e := game.enemies
	if e.panel_out_of[k] > 0:
		return "%s/%s" % [with_commas(e.panel_values[k]), with_commas(e.panel_out_of[k])]
	return with_commas(e.panel_values[k])

# Draws the lives and bombs
func draw_icon_rows() -> void:
	var p := game.player
	var right := ScreenLayout.panel_rect().size.x - PANEL_INSET
	var tops := row_tops(ROW_NAMES.size() + game.enemies.panel_labels.size())
	draw_icons(right, tops[2] + ICON_DY, p.lives, PlayerState.MAX_LIVES, LIFE_FULL, LIFE_EMPTY, LIFE_HALF if p.life_pieces > 0 else LIFE_EMPTY)
	draw_icons(right, tops[3] + ICON_DY, p.bombs, PlayerState.MAX_BOMBS, BOMB_FULL, BOMB_EMPTY, BOMB_EMPTY)

# Draws a row of icons
func draw_icons(right: float, row_y: float, count: int, slots: int, full: Rect2, empty: Rect2, next: Rect2) -> void:
	for k in slots:
		var pos := Vector2(right - 16 - (slots - 1 - k) * ICON_STEP, row_y)
		var frame := full if k < count else (next if k == count else empty)
		icons.draw_texture_rect_region(HUD_SHEET, Rect2(pos, frame.size), frame)

# Draws the text over the field
func draw_field_overlay() -> void:
	var p := game.player
	var font := UiFont.font()
	var width := float(ScreenLayout.FIELD_SIZE.x)
	var e := game.enemies
	# Each card under the one before
	var y := top_shift()
	for card in EnemyState.MAX_CARDS:
		if e.spell_timer[card] > 0:
			draw_timer(font, card, width, y)
		if e.spell_active[card]:
			draw_spell_name(font, card, width, y)
		y += card_height(card)
	for row in boss_names():
		outlined(font, row[1], e.boss_name[row[0]], BOSS_NAME_SIZE, BOSS_NAME_COLOR)
	if p.bonus_timer > 0:
		centered_text(font, "Spell Card Bonus!", 200, UiFont.LARGE, Color("ffe08a"), width)
		centered_text(font, with_commas(p.last_bonus), 226, UiFont.LARGE, Color("ffe08a"), width)
	elif p.dissolve_timer > 0:
		centered_text(font, "Dissolve Spell", 200, UiFont.LARGE, DISSOLVE_COLOR, width)
	if shows_game_over and not p.is_playing():
		centered_text(font, "GAME OVER", 224, UiFont.HUGE, Color("ff6f6f"), width)

# Whether a card's timer is the big one at the top center: a timeout card, alone
func is_timer_centered(card: int) -> bool:
	var e := game.enemies
	return e.is_survival(card) and e.spell_active.count(1) == 1

# The height a card's texts take, 0 if there are none
func card_height(card: int) -> float:
	var e := game.enemies
	if not e.spell_active[card]:
		return NAME_Y - TIMER_Y if e.spell_timer[card] > 0 else 0.0
	return NAME_Y - TIMER_Y + (BONUS_SIZE + 4) * (3 if e.spell_goal[card] != "" else 2)

# The bosses' names: [card, where], one under the other
func boss_names() -> Array:
	var rows := []
	for card in EnemyState.MAX_CARDS:
		if game.enemies.boss_name[card] != "" and game.enemies.boss_with(card) != -1:
			rows.append([card, BOSS_NAME_POS + Vector2(0, top_shift() + rows.size() * BOSS_NAME_STEP)])
	return rows

# Draws a card's timer
func draw_timer(font: Font, card: int, width: float, shift: float) -> void:
	var frames: int = game.enemies.spell_timer[card]
	var color := TIMER_HURRY_COLOR if frames <= TIMER_HURRY else TIMER_COLOR
	var big := "%02d" % (frames / 60)
	var small := ".%02d" % (frames % 60 * 100 / 60)
	var center := is_timer_centered(card)
	var size := CENTER_TIMER_SIZE if center else TIMER_SIZE
	var small_size := CENTER_TIMER_SMALL if center else TIMER_SMALL
	var y := (CENTER_TIMER_Y if center else TIMER_Y) + shift
	var small_w := font.get_string_size(small, HORIZONTAL_ALIGNMENT_LEFT, -1, small_size).x
	var big_w := font.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := (width + big_w - small_w) / 2.0 if center else width - RIGHT_MARGIN - small_w
	outlined(font, Vector2(x - big_w, y), big, size, color)
	outlined(font, Vector2(x, y), small, small_size, color)

# Draws a spell card's name and bonus
func draw_spell_name(font: Font, card: int, width: float, shift: float) -> void:
	var e := game.enemies
	var p := game.player
	var t := clampf(name_age[card] / float(NAME_SLIDE), 0.0, 1.0)
	t = 1.0 - pow(1.0 - t, 3.0)   # eases out
	var y := lerpf(NAME_FROM_Y, NAME_Y + shift, t)
	var name_w := font.get_string_size(e.spell_name[card], HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
	var x := width - RIGHT_MARGIN - name_w
	var is_last_word := e.spell_type[card] == ECLNames.CardTypes.LAST_WORD
	if RenderSettings.shared.name_ribbon:
		field_overlay.draw_texture_rect(RIBBON_ART, Rect2(x - RIBBON_BEFORE, y - NAME_SIZE - 4, width - x + RIBBON_BEFORE, NAME_SIZE + 12), false, LAST_WORD_RIBBON if is_last_word else RIBBON_COLOR)
	else:
		field_overlay.draw_rect(Rect2(x - 8, y - NAME_SIZE - 2, name_w + 8 + RIGHT_MARGIN - 4, NAME_SIZE + 6), RIBBON)
	outlined(font, Vector2(x, y), e.spell_name[card], NAME_SIZE, LAST_WORD_COLOR if is_last_word else NAME_COLOR)
	if t < 1.0:
		return
	var bonus := "Failed"
	if not (p.spell_seen[card] and p.spell_failed[card]) and not e.is_bonus_lost[card]:
		bonus = with_commas(PlayerRules.capture_bonus(e.spell_timer[card], e.spell_frames[card], e.spell_type[card]))
	var text := "Bonus  " + bonus
	var text_w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, BONUS_SIZE).x
	outlined(font, Vector2(width - RIGHT_MARGIN - text_w, y + BONUS_SIZE + 4), text, BONUS_SIZE, TIMER_COLOR)
	if e.spell_goal[card] != "":   # under the bonus
		var goal := e.spell_goal[card] + ("  OK" if e.goal_reached[card] else "")
		var goal_w := font.get_string_size(goal, HORIZONTAL_ALIGNMENT_LEFT, -1, BONUS_SIZE).x
		outlined(font, Vector2(width - RIGHT_MARGIN - goal_w, y + BONUS_SIZE * 2 + 8), goal, BONUS_SIZE, GOAL_DONE_COLOR if e.goal_reached[card] else TIMER_COLOR)

# Draws the bosses' bars left
func draw_boss_bars() -> void:
	var e := game.enemies
	var font := UiFont.font()
	for row in boss_names():
		var x: float = row[1].x + font.get_string_size(e.boss_name[row[0]], HORIZONTAL_ALIGNMENT_LEFT, -1, BOSS_NAME_SIZE).x + 6
		var y: float = row[1].y - 12   # centered on the name's letters
		for k in e.boss_bars[row[0]]:
			boss_icons.draw_texture_rect_region(HUD_SHEET, Rect2(Vector2(x + k * BAR_ICON_STEP, y), BOSS_CARD.size), BOSS_CARD)

# How much of the stage's title there is: 0 none, 1 all of it
func title_shown() -> float:
	var e := game.enemies
	if e.title_time == 0:
		return 0.0
	var left := e.title_time + 2 * EnemyState.TITLE_FADE - e.title_age
	return clampf(minf(e.title_age, left) / EnemyState.TITLE_FADE, 0.0, 1.0)

# Size a line of the title is drawn at: smaller when it's too wide for the field
static func title_size(font: Font, text: String, size: int) -> int:
	var room := ScreenLayout.FIELD_SIZE.x - 2 * TITLE_MARGIN
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return size if width <= room else maxi(floori(size * room / width), 1)

# Draws the stage's title
func draw_title() -> void:
	var there := title_shown()
	if there == 0.0:
		return
	var font := UiFont.dialogue_font()
	var alpha := smoothstep(0.0, 1.0, there)
	var middle := ScreenLayout.FIELD_SIZE.x / 2.0
	var half := TITLE_LINE_WIDTH / 2.0 * alpha
	title_card.draw_line(Vector2(middle - half, TITLE_LINE_Y), Vector2(middle + half, TITLE_LINE_Y), Color(TITLE_LINE_COLOR, alpha), 1.0, true)
	for k in TITLE_SIZES.size():
		var text := game.enemies.title_lines[k]
		var size := title_size(font, text, TITLE_SIZES[k])
		var slide := TITLE_SLIDE * (1.0 - alpha) * (1.0 if k == 1 else -1.0)
		var pos := Vector2(middle - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0 + slide,
				TITLE_Y[k] + (font.get_ascent(size) - font.get_descent(size)) / 2.0)
		title_card.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(TITLE_OUTLINE, alpha))
		title_card.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(TITLE_COLORS[k], alpha))

# Text with an outline
func outlined(font: Font, pos: Vector2, text: String, size: int, color: Color) -> void:
	field_overlay.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color.BLACK)
	field_overlay.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

# Centered text with an outline
func centered_text(font: Font, text: String, y: float, size: int, color: Color, width: float) -> void:
	var pos := Vector2(0, y)
	field_overlay.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, 5, Color.BLACK)
	field_overlay.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)
