extends Node2D
class_name BossEffects

# What shows that an enemy is a boss: a magic circle that turns and tilts behind
# it, bigger during a spell card, and a ring of text around it when a card
# starts. It also says where the background ripples (BackgroundEffects.ripple).
# Drawing only, like EffectsRenderer: it looks at the enemies, never changes them.
# Which ones are drawn: RenderSettings.

const CIRCLE := preload("res://assets/effects/magic_circle.png")   # white: it takes CIRCLE_COLOR
const CIRCLE_COLOR := Color(1.0, 0.72, 0.86, 0.55)
const CIRCLE_RADIUS := 68.0       # px, between two cards
const CARD_RADIUS := 100.0        # px, during a card
const CIRCLE_SPIN := 0.012        # radians a frame
const TILT := 0.3                 # how much it flattens, 0 = seen from the front
const TILT_SPEED := 0.017         # radians a frame
const FADE_FRAMES := 30.0         # to appear and to go away
const GROW := 0.06                # share of the way to its size it does each frame

const TEXT := "SPELL CARD ATTACK   ~   "
const TEXT_FRAMES := 100
const TEXT_FADE := 25
const TEXT_COLOR := Color(1.0, 0.86, 0.92, 0.8)
const TEXT_RINGS := [[70.0, 135.0, 0.014], [60.0, 105.0, -0.02]]   # radius at the start and the end, spin (radians a frame)

# A boss that's there, or fading out
class Shown:
	var generation := 0
	var at := Vector2.ZERO   # px
	var alpha := 0.0
	var radius := CIRCLE_RADIUS * 0.5

var enemies: EnemyManager
var motion: SmoothMotion   # set by FieldRenderer.for_game
var shown := {}                       # enemy -> Shown
var text_age := PackedInt32Array()    # per card: frames since it started, -1 = no text
var last_serial := PackedInt32Array()
var ticks := 0

func _init(p_enemies: EnemyManager) -> void:
	enemies = p_enemies
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	text_age.resize(EnemyState.MAX_CARDS)
	text_age.fill(-1)
	last_serial = enemies.spell_serial.duplicate()

# After each frame of the game
func update() -> void:
	queue_redraw()
	if enemies.is_time_stopped():
		return
	ticks += 1
	for i: int in shown.keys():
		if not is_shown_boss(i) or enemies.generation[i] != shown[i].generation:
			shown[i].alpha -= 1.0 / FADE_FRAMES
			if shown[i].alpha <= 0.0:
				shown.erase(i)
	var i := enemies.is_boss.find(1)
	while i != -1:
		if is_shown_boss(i):
			follow(i)
		i = enemies.is_boss.find(1, i + 1)
	for card in EnemyState.MAX_CARDS:
		if enemies.spell_serial[card] != last_serial[card] and enemies.spell_active[card]:
			text_age[card] = 0
		elif text_age[card] >= 0:
			text_age[card] = text_age[card] + 1 if text_age[card] < TEXT_FRAMES else -1
		last_serial[card] = enemies.spell_serial[card]

# Test for a boss that fights: not one that waits for its turn, or that's down
func is_shown_boss(i: int) -> bool:
	return enemies.is_used[i] == 1 and enemies.is_boss[i] == 1 and enemies.sprite[i] >= 0 and enemies.dying[i] == 0 and enemies.is_waiting[i] == 0

# The circle of a boss goes with it
func follow(i: int) -> void:
	if not shown.has(i):
		shown[i] = Shown.new()
		shown[i].generation = enemies.generation[i]
	var circle: Shown = shown[i]
	if circle.generation != enemies.generation[i]:
		return   # the one of the last boss there is still fading
	circle.at = position_of(i)
	circle.alpha = minf(circle.alpha + 1.0 / FADE_FRAMES, 1.0)
	circle.radius = lerpf(circle.radius, CARD_RADIUS if enemies.spell_active[enemies.card_of(i)] else CIRCLE_RADIUS, GROW)

func position_of(i: int) -> Vector2:
	return Vector2(enemies.x_pos[i], enemies.y_pos[i]) / float(GameBoard.UNIT)

# Where the background ripples: x, y (px on the field), strength 0-1
func list_ripples() -> PackedVector3Array:
	var ripples := PackedVector3Array()
	for circle: Shown in shown.values():
		ripples.append(Vector3(circle.at.x, circle.at.y, circle.alpha))
	return ripples

func _draw() -> void:
	if motion != null:
		motion.draw(draw_all)
	else:
		draw_all()

# Draws it all
func draw_all() -> void:
	if RenderSettings.shared.boss_circle:
		for circle: Shown in shown.values():
			# Turned, flattened along an axis that turns too, then to its place
			var axis := ticks * TILT_SPEED
			var flat := Vector2(1.0, 1.0 - TILT * (0.5 + 0.5 * sin(ticks * TILT_SPEED * 1.7)))
			draw_set_transform_matrix(Transform2D(axis, circle.at) * Transform2D(0.0, flat, 0.0, Vector2.ZERO) * Transform2D(ticks * CIRCLE_SPIN - axis, Vector2.ZERO))
			draw_texture_rect(CIRCLE, Rect2(-Vector2.ONE * circle.radius, Vector2.ONE * circle.radius * 2.0), false, Color(CIRCLE_COLOR, CIRCLE_COLOR.a * circle.alpha))
	if RenderSettings.shared.card_text:
		for card in EnemyState.MAX_CARDS:
			var boss := enemies.boss_with(card)
			if text_age[card] >= 0 and boss != -1:
				for ring: Array in TEXT_RINGS:
					draw_text_ring(position_of(boss), text_age[card], ring)
	draw_set_transform(Vector2.ZERO)

# Text around a point, as many times as there's room for
func draw_text_ring(at: Vector2, age: int, ring: Array) -> void:
	var t := age / float(TEXT_FRAMES)
	var radius := lerpf(ring[0], ring[1], 1.0 - pow(1.0 - t, 3.0))
	var alpha := TEXT_COLOR.a * minf(age / float(TEXT_FADE), minf(1.0, (TEXT_FRAMES - age) / float(TEXT_FADE)))
	var font := UiFont.font()
	var length := font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.SMALL).x
	var times := maxi(roundi(TAU * radius / length), 1)
	var stretch := TAU / (times * length)   # radians per px of text: the end meets the start
	var along := 0.0
	for n in times:
		for letter in TEXT:
			var width := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.SMALL).x
			var angle: float = ring[2] * age + (along + width / 2.0) * stretch
			draw_set_transform(at + Vector2.from_angle(angle) * radius, angle + PI / 2)
			draw_char(font, Vector2(-width / 2.0, 0), letter, UiFont.SMALL, Color(TEXT_COLOR, alpha))
			along += width
