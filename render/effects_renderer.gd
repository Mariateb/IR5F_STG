extends RefCounted
class_name EffectsRenderer

# ---------------------------------------------------------------------------
# Feedback effects: drawing only. They never touch the game state: after each
# step, update() looks at what happened (the player's state and graze count,
# enemies.kills, the boss coming and going, spell_serial) and starts effects
# in its own small pools, which live and fade on their own. Pausing stops
# them too (update() isn't called). After a rollback an effect may play
# twice: harmless, it's only a look.
#
#   volley fired     a small light of its color, one for each place
#   graze            a few sparks off the player
#   enemy shot down  a small ring and sparks
#   bullet hit       (one with HP) sparks off it; shot down: a ring too
#   boss phase ends  (a boss in enemies.kills: HP at 0 or a threshold) two
#                    rings, sparks, a light flash
#   boss gone        three big rings, many sparks, a bright flash
#   player hit       a red ring closing on her over the deathbomb window
#   player dies      a ring sweeping out (the bullet clear), red and white
#                    shards, a flash
#   spell card       the boss's art (its look's image) slides
#                    across the field behind everything (a cut-in)
#   bomb starts      a flash, rings bursting from the player, sparks
#   bomb lasts       a spinning magic circle around the player; the bomb's
#                    shots glow and leave sparkle trails (rainbow colors)
#   bullets cleared  a twinkle where each one was (PlayerRules.cleared)
#   bomb ends        each bomb shot still flying bursts
#
# Two layers (FieldRenderer puts them in its list, with the field transform):
#   back   the cut-in: over the background, under enemies and bullets
#   front  rings, sparks, flashes: additive, over the enemies and the player,
#          under the lasers and the bullets (they always stay readable)
# ---------------------------------------------------------------------------

const FIELD := Vector2(ScreenLayout.FIELD_SIZE)   # px

# Sparks: short lines flying out and slowing down
const MAX_SPARKS := 512
const SPARK_DRAG := 0.9
# Rings: an outline growing (or shrinking) from r0 to r1
const MAX_RINGS := 48

const GRAZE_SPARKS := 2
const GRAZE_COLOR := Color(0.75, 0.85, 1.0)
const DISSOLVE_COLOR := Color("b08cff")   # Dissolve Spell (a Last Word ended by a hit)
const KILL_COLOR := Color(1.0, 0.85, 0.6)
const BULLET_HIT_COLOR := Color(0.85, 1.0, 0.85)
const BOSS_COLOR := Color(1.0, 0.75, 0.5)
const DEATH_COLOR := Color(1.0, 0.35, 0.45)
const HIT_COLOR := Color(1.0, 0.2, 0.3)

# Twinkles: a four-point star that pops and spins
const MAX_TWINKLES := 160
# Puffs: the light where a volley is fired
const MAX_PUFFS := 96
const PUFF_FRAMES := 9
const PUFF_SIZE := 0.9                   # its radius when it starts, times the bullet's cell
const PUFF_GROWTH := 0.6                 # how much bigger it is at the end
const PUFF_ALPHA := 0.55
const PUFF_NEAR := 6.0                   # px: two volleys closer than this make one
# Bombs
const BOMB_FLASH := 0.55                 # strength of the flash when a bomb starts
const BOMB_RINGS := 4
const BOMB_SPARKS := 48
const BOMB_TRAIL_SPARKS := 16            # trail sparks a frame, shared by the bomb's shots (half also twinkle)
const BOMB_HALO := 1.6                   # glow radius, times the shot's drawn size
const EXPLOSION_COLOR := Color(1.0, 0.35, 0.35)   # a bomb shot exploding (EXP)
const EXPLOSION_SPARKS := 24
const EXPLOSION_FLASH := 0.3
const BOMB_HUE_SPEED := 0.006            # rainbow colors drifting, per frame
const BOMB_CIRCLE_RADIUS := 64.0         # the magic circle around the player, px
const BOMB_CIRCLE_SPIN := 0.035          # radians a frame
const CLEAR_TWINKLES := 40               # twinkles at most per frame for cleared bullets
const SPARK_WIDTH := 2.0                 # every spark and twinkle line (drawn in one batch each)

# Cut-in: frames, size (times the sprite's on-field size), path, opacity
const CUTIN_FRAMES := 110
const CUTIN_FADE_IN := 14
const CUTIN_FADE_OUT := 30
const CUTIN_SCALE := 1.6
const CUTIN_FROM := Vector2(330, 330)   # the art's center, field px
const CUTIN_TO := Vector2(250, 230)
const CUTIN_ALPHA := 0.75

var back := Node2D.new()
var front := Node2D.new()

var enemies: EnemyManager
var motion: SmoothMotion   # set by FieldRenderer.for_game
var player: PlayerState
var shots: PlayerShots   # set by FieldRenderer.for_game (bomb effects need them)
var rules: PlayerRules

# Sparks, flat arrays: position, velocity, frames left, lifetime, color, width
var s_pos: Array[Vector2] = []
var s_vel: Array[Vector2] = []
var s_left := PackedInt32Array()
var s_life := PackedInt32Array()
var s_color: Array[Color] = []
var s_width := PackedFloat32Array()
# Rings: center, from / to radius, frames left, lifetime, delay, color, width
var r_pos: Array[Vector2] = []
var r_from := PackedFloat32Array()
var r_to := PackedFloat32Array()
var r_left := PackedInt32Array()
var r_life := PackedInt32Array()
var r_delay := PackedInt32Array()
var r_color: Array[Color] = []
var r_width := PackedFloat32Array()
# Twinkles: position, frames left, lifetime, color, size
var t_pos: Array[Vector2] = []
var t_left := PackedInt32Array()
var t_life := PackedInt32Array()
var t_color: Array[Color] = []
var t_size := PackedFloat32Array()
# Puffs: position, frames left, color, radius
var p_pos: Array[Vector2] = []
var p_left := PackedInt32Array()
var p_color: Array[Color] = []
var p_size := PackedFloat32Array()
# Flash over the field: strength now, frames of fade
var flash := 0.0
var flash_fade := 1.0
var flash_color := Color.WHITE
# Cut-in: the art, frames shown so far (-1: none)
var cutin_tex: Texture2D
var cutin_region := Rect2()
var cutin_scale := 1.0   # the scale of its look
var cutin_age := -1

# What was seen last frame
var last_state := -1
var last_graze := 0
var last_serial := PackedInt32Array()          # one entry per card (EnemyState.MAX_CARDS), like the next two
var last_dissolve := 0
var last_boss := PackedVector2Array()
var had_boss := PackedByteArray()
var last_bomb_timer := 0
var bomb_shots_seen: Array[Vector2] = []   # the bomb's shots last frame (they burst when the bomb ends)
var bomb_age := 0                          # frames since the bomb started (drawing)
var ticks := 0                             # frames seen, for the colors and spins

# Makes the effect layers
func _init(p_enemies: EnemyManager, p_player: PlayerState) -> void:
	enemies = p_enemies
	player = p_player
	back.draw.connect(draw_in_between.bind(draw_back))
	back.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	front.draw.connect(draw_in_between.bind(draw_front))
	front.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # the glow texture
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	front.material = add
	if player != null:
		last_state = player.state
		last_graze = player.graze
	last_serial = enemies.spell_serial.duplicate()
	last_boss.resize(EnemyState.MAX_CARDS)
	had_boss.resize(EnemyState.MAX_CARDS)

# Updates the effects
func update() -> void:
	look_at_game()
	step_effects()
	back.queue_redraw()
	front.queue_redraw()

# --- What happened this frame ---------------------------------------------------

# The boss with this card: where it is, and whether it just left or began a card
func look_at_boss(card: int) -> void:
	var e := enemies
	var boss := e.boss_with(card)
	if boss != -1:
		last_boss[card] = Vector2(e.x_pos[boss], e.y_pos[boss]) / float(GameBoard.UNIT)
	elif had_boss[card]:
		boss_gone(last_boss[card])
	had_boss[card] = int(boss != -1)
	# A new spell card: the cut-in, if the boss has real art
	if e.spell_serial[card] != last_serial[card] and e.spell_active[card] and boss != -1:
		var tex := FieldRenderer.enemy_image(e.sprite[boss])
		if tex != null:
			cutin_tex = tex
			cutin_region = EnemyAnimation.first_region(e.sprite[boss])
			cutin_scale = AssetList.entry_of("looks", e.sprite[boss]).scale
			cutin_age = 0
	last_serial[card] = e.spell_serial[card]

# Looks for what happened this frame
func look_at_game() -> void:
	var e := enemies
	if RenderSettings.shared.fired_puffs:
		look_at_volleys(e.bullet_manager.fired_from)
	# Shot down this frame (or a boss crossing a threshold / losing a bar)
	var k := 0
	while k + EnemyManager.KILL_SIZE <= e.kills.size():
		var at := Vector2(e.kills[k], e.kills[k + 1]) / float(GameBoard.UNIT)
		if e.kills[k + 4] != 0:
			boss_phase(at)
		else:
			enemy_down(at)
		k += EnemyManager.KILL_SIZE
	# The bosses: where they are, and whether one just left
	for card in EnemyState.MAX_CARDS:
		look_at_boss(card)
	# The player
	if player == null:
		return
	var p := player
	var at := Vector2(p.x_pos, p.y_pos) / float(GameBoard.UNIT)
	if p.graze > last_graze:
		for n in mini(p.graze - last_graze, 4) * GRAZE_SPARKS:
			add_spark(at, randf_range(2.0, 4.0), 10, GRAZE_COLOR, 1.5)
	last_graze = p.graze
	if p.state != last_state:
		if p.state == PlayerState.State.HIT:
			player_hit(at)
		elif p.state == PlayerState.State.DEAD:
			player_dies(at)
	last_state = p.state
	if p.dissolve_timer > last_dissolve:
		spell_dissolves(at)
	last_dissolve = p.dissolve_timer
	look_at_bomb(at)

# A puff for each place bullets were fired from
func look_at_volleys(fired: PackedInt32Array) -> void:
	var first := p_pos.size()   # the ones of this frame
	for k in range(0, fired.size(), 4):
		var at := Vector2(fired[k], fired[k + 1]) / float(GameBoard.UNIT)
		var type := fired[k + 2]
		var color := fired[k + 3]
		if type < 0 or type >= BulletCatalog.CELL.size() or color < 0 or color >= BulletCatalog.TINTS.size():
			continue   # not a real one (from an expression)
		var is_new := true
		for other in range(first, p_pos.size()):
			if p_pos[other].distance_to(at) < PUFF_NEAR:
				is_new = false
				break
		if is_new and p_pos.size() < MAX_PUFFS:
			p_pos.append(at)
			p_left.append(PUFF_FRAMES)
			p_color.append(Color(BulletCatalog.TINTS[color]))
			p_size.append(BulletCatalog.CELL[type] * PUFF_SIZE)

# Bomb effects: its start, its shots, the bullets it clears, its end
func look_at_bomb(at: Vector2) -> void:
	if enemies.is_player_stopped():
		return   # the bomb stands still too
	var p := player
	ticks += 1
	if p.bomb_timer > last_bomb_timer:
		bomb_starts(at)
	last_bomb_timer = p.bomb_timer
	if p.bomb_timer > 0:
		bomb_age += 1
	if rules != null:
		var c := rules.cleared
		var step := maxi(1, c.size() / 2 / CLEAR_TWINKLES)
		var k := 0
		while k + 1 < c.size():
			var spot := Vector2(c[k], c[k + 1]) / float(GameBoard.UNIT)
			add_twinkle(spot, randf_range(5.0, 9.0), 18, rainbow(spot.x * 0.004 + spot.y * 0.003))
			k += 2 * step
		if c.size() > 400:
			start_flash(0.3, 20, Color(1.0, 0.95, 1.0))
	if shots == null:
		return
	for k in range(0, shots.explosions.size(), 3):
		explosion(Vector2(shots.explosions[k], shots.explosions[k + 1]) / float(GameBoard.UNIT), shots.explosions[k + 2] / float(GameBoard.UNIT))
	for k in range(0, shots.bursts.size(), 3):
		shot_bursts(Vector2(shots.bursts[k], shots.bursts[k + 1]) / float(GameBoard.UNIT), shots.bursts[k + 2] / float(GameBoard.UNIT))
	for k in range(0, shots.bullet_hits.size(), 3):
		bullet_hit(Vector2(shots.bullet_hits[k], shots.bullet_hits[k + 1]) / float(GameBoard.UNIT), shots.bullet_hits[k + 2] == 1)
	# The bomb's shots: trails, and a burst for each one still out when it ends
	var now: Array[Vector2] = []
	var i := shots.from_bomb.find(1)
	while i != -1:
		if shots.is_used[i]:
			now.append(Vector2(shots.x_pos[i], shots.y_pos[i]) / float(GameBoard.UNIT))
		i = shots.from_bomb.find(1, i + 1)
	if not now.is_empty():
		var chance := minf(1.0, float(BOMB_TRAIL_SPARKS) / now.size())
		for n in now.size():
			if randf() < chance:
				add_spark(now[n], randf_range(0.5, 2.0), 16, rainbow(n * 0.13), 2.0)
				if randf() < 0.5:
					add_twinkle(now[n] + Vector2(randf_range(-10, 10), randf_range(-10, 10)), randf_range(3.0, 6.0), 14, Color.WHITE)
	elif not bomb_shots_seen.is_empty() and p.bomb_timer == 0 and shots.explosions.is_empty():
		for n in bomb_shots_seen.size():
			if n % maxi(1, bomb_shots_seen.size() / 16) == 0:
				burst(bomb_shots_seen[n], rainbow(n * 0.13))
		start_flash(0.35, 24, Color(1.0, 0.95, 1.0))
	bomb_shots_seen = now

# A rainbow color, drifting with time
func rainbow(offset: float) -> Color:
	return Color.from_hsv(fposmod(offset + ticks * BOMB_HUE_SPEED, 1.0), 0.55, 1.0)

# Bomb started effect
func bomb_starts(at: Vector2) -> void:
	bomb_age = 0
	start_flash(BOMB_FLASH, 30, Color(1.0, 0.9, 1.0))
	for n in BOMB_RINGS:
		add_ring(at, 8.0, 160.0 + n * 50.0, 36, rainbow(n * 0.25), 5.0 - n, n * 5)
	for n in BOMB_SPARKS:
		add_spark(at, randf_range(3.0, 10.0), 34, rainbow(n * 0.07) if n % 3 else Color.WHITE, 3.0)
	for n in 16:
		add_twinkle(at + Vector2.from_angle(n * TAU / 16) * 40.0, 14.0, 30, rainbow(n / 16.0))

# A bomb shot exploding (EXP), as wide as the circle it hurts and clears
func explosion(at: Vector2, radius: float) -> void:
	var color := rainbow(at.x * 0.004)
	start_flash(EXPLOSION_FLASH, 16, Color(1.0, 0.92, 0.9))
	add_ring(at, radius * 0.2, radius, 26, EXPLOSION_COLOR, 7.0)
	add_ring(at, radius * 0.1, radius * 0.75, 22, Color.WHITE, 4.0, 3)
	add_ring(at, radius * 0.1, radius * 1.2, 32, color, 3.0, 6)
	for n in EXPLOSION_SPARKS:
		add_spark(at, randf_range(0.03, 0.1) * radius, 28, [EXPLOSION_COLOR, Color.WHITE, color][n % 3], 3.0)
	add_twinkle(at, radius * 0.5, 20, Color.WHITE)

# An ordinary shot that explodes: small, there are many
func shot_bursts(at: Vector2, radius: float) -> void:
	add_ring(at, radius * 0.3, radius, 12, EXPLOSION_COLOR, 2.5)
	add_spark(at, randf_range(0.5, 1.5), 12, Color.WHITE, 2.0)

# A bomb shot bursting
func burst(at: Vector2, color: Color) -> void:
	add_ring(at, 6.0, 70.0, 24, color, 4.0)
	add_ring(at, 4.0, 40.0, 18, Color.WHITE, 2.0, 4)
	for n in 12:
		add_spark(at, randf_range(2.0, 6.0), 22, color, 2.5)
	add_twinkle(at, 26.0, 22, Color.WHITE)

# Dissolve Spell effect (hit during a Last Word): the card falls apart
func spell_dissolves(at: Vector2) -> void:
	start_flash(0.6, 40, DISSOLVE_COLOR)
	for n in 3:
		add_ring(at, 10.0, 220.0 + n * 90.0, 50, DISSOLVE_COLOR, 5.0 - n, n * 6)
	for n in 48:
		add_spark(at, randf_range(2.0, 9.0), 40, DISSOLVE_COLOR if n % 2 else Color.WHITE, 2.5)

# Enemy killed effect
func enemy_down(at: Vector2) -> void:
	add_ring(at, 4.0, 28.0, 16, KILL_COLOR, 2.0)
	for n in 8:
		add_spark(at, randf_range(1.5, 3.5), 16, KILL_COLOR, 2.0)

# A bullet with HP hit by a shot
func bullet_hit(at: Vector2, shot_down: bool) -> void:
	if shot_down:
		add_ring(at, 3.0, 22.0, 14, BULLET_HIT_COLOR, 2.0)
	for n in 6 if shot_down else 1:
		add_spark(at, randf_range(1.5, 3.0), 12, BULLET_HIT_COLOR, 1.5)

# Boss phase effect
func boss_phase(at: Vector2) -> void:
	add_ring(at, 10.0, 90.0, 30, BOSS_COLOR, 3.0)
	add_ring(at, 6.0, 60.0, 24, Color.WHITE, 2.0, 6)
	for n in 24:
		add_spark(at, randf_range(2.0, 6.0), 26, BOSS_COLOR, 2.5)
	start_flash(0.25, 20, Color(1.0, 0.9, 0.8))

# Boss defeated effect
func boss_gone(at: Vector2) -> void:
	for n in 3:
		add_ring(at, 10.0, 240.0 - n * 50.0, 50, BOSS_COLOR if n != 1 else Color.WHITE, 4.0, n * 10)
	for n in 64:
		add_spark(at, randf_range(2.0, 9.0), 40, BOSS_COLOR if n % 3 != 0 else Color.WHITE, 3.0)
	start_flash(0.6, 45, Color(1.0, 0.95, 0.9))

# Player hit effect
func player_hit(at: Vector2) -> void:
	# Closes on her over the deathbomb window: bomb before it's gone
	add_ring(at, 48.0, 4.0, player.character.deathbomb_frames, HIT_COLOR, 3.0)
	start_flash(0.2, 10, HIT_COLOR)

# Player death effect
func player_dies(at: Vector2) -> void:
	add_ring(at, 8.0, 260.0, 36, Color.WHITE, 4.0)
	add_ring(at, 8.0, 180.0, 30, DEATH_COLOR, 3.0, 4)
	for n in 40:
		add_spark(at, randf_range(2.0, 7.0), 30, DEATH_COLOR if n % 2 == 0 else Color.WHITE, 2.5)
	start_flash(0.35, 25, DEATH_COLOR)

# --- The pools ---------------------------------------------------------------

# Adds a spark
func add_spark(at: Vector2, speed: float, frames: int, color: Color, width: float) -> void:
	if s_pos.size() >= MAX_SPARKS:
		return
	s_pos.append(at)
	s_vel.append(Vector2.from_angle(randf() * TAU) * speed)
	s_left.append(frames)
	s_life.append(frames)
	s_color.append(color)
	s_width.append(width)

# Adds a ring
func add_ring(at: Vector2, from: float, to: float, frames: int, color: Color, width: float, delay: int = 0) -> void:
	if r_pos.size() >= MAX_RINGS:
		return
	r_pos.append(at)
	r_from.append(from)
	r_to.append(to)
	r_left.append(frames)
	r_life.append(frames)
	r_delay.append(delay)
	r_color.append(color)
	r_width.append(width)

# Adds a twinkle
func add_twinkle(at: Vector2, size: float, frames: int, color: Color) -> void:
	if t_pos.size() >= MAX_TWINKLES:
		return
	t_pos.append(at)
	t_left.append(frames)
	t_life.append(frames)
	t_color.append(color)
	t_size.append(size)

# Starts a flash
func start_flash(strength: float, frames: int, color: Color) -> void:
	if strength >= flash:
		flash = strength
		flash_fade = strength / frames
		flash_color = color

# Simulates one frame of the effects
func step_effects() -> void:
	var i := s_pos.size() - 1
	while i >= 0:
		s_pos[i] += s_vel[i]
		s_vel[i] *= SPARK_DRAG
		s_left[i] -= 1
		if s_left[i] <= 0:
			remove_spark(i)
		i -= 1
	i = r_pos.size() - 1
	while i >= 0:
		if r_delay[i] > 0:
			r_delay[i] -= 1
		else:
			r_left[i] -= 1
			if r_left[i] <= 0:
				remove_ring(i)
		i -= 1
	i = t_pos.size() - 1
	while i >= 0:
		t_left[i] -= 1
		if t_left[i] <= 0:
			var last := t_pos.size() - 1
			t_pos[i] = t_pos[last]; t_left[i] = t_left[last]; t_life[i] = t_life[last]
			t_color[i] = t_color[last]; t_size[i] = t_size[last]
			t_pos.resize(last); t_left.resize(last); t_life.resize(last); t_color.resize(last); t_size.resize(last)
		i -= 1
	i = p_pos.size() - 1
	while i >= 0:
		p_left[i] -= 1
		if p_left[i] <= 0:   # (the first one in is the first one out)
			p_pos.remove_at(i)
			p_left.remove_at(i)
			p_color.remove_at(i)
			p_size.remove_at(i)
		i -= 1
	flash = maxf(flash - flash_fade, 0.0)
	if cutin_age >= 0:
		cutin_age += 1
		if cutin_age >= CUTIN_FRAMES:
			cutin_age = -1

# Removes a spark
func remove_spark(i: int) -> void:
	var last := s_pos.size() - 1
	s_pos[i] = s_pos[last]; s_vel[i] = s_vel[last]; s_left[i] = s_left[last]
	s_life[i] = s_life[last]; s_color[i] = s_color[last]; s_width[i] = s_width[last]
	s_pos.resize(last); s_vel.resize(last); s_left.resize(last)
	s_life.resize(last); s_color.resize(last); s_width.resize(last)

# Removes a ring
func remove_ring(i: int) -> void:
	var last := r_pos.size() - 1
	r_pos[i] = r_pos[last]; r_from[i] = r_from[last]; r_to[i] = r_to[last]
	r_left[i] = r_left[last]; r_life[i] = r_life[last]; r_delay[i] = r_delay[last]
	r_color[i] = r_color[last]; r_width[i] = r_width[last]
	r_pos.resize(last); r_from.resize(last); r_to.resize(last); r_left.resize(last)
	r_life.resize(last); r_delay.resize(last); r_color.resize(last); r_width.resize(last)

# --- Drawing -------------------------------------------------------------------

# Draws the cut-in
func draw_back() -> void:
	if cutin_age < 0 or cutin_tex == null:
		return
	var t := float(cutin_age) / CUTIN_FRAMES
	var ease := 1.0 - pow(1.0 - t, 3.0)    # fast in, slowing down
	var alpha := CUTIN_ALPHA
	if cutin_age < CUTIN_FADE_IN:
		alpha *= float(cutin_age) / CUTIN_FADE_IN
	elif cutin_age > CUTIN_FRAMES - CUTIN_FADE_OUT:
		alpha *= float(CUTIN_FRAMES - cutin_age) / CUTIN_FADE_OUT
	var size := cutin_region.size * cutin_scale * CUTIN_SCALE
	var center := CUTIN_FROM.lerp(CUTIN_TO, ease)
	back.draw_texture_rect_region(cutin_tex, Rect2(center - size / 2, size), cutin_region, Color(1, 1, 1, alpha))

# Draws sparks, rings and flash
func draw_front() -> void:
	if flash > 0.0:
		var c := flash_color
		c.a = flash
		front.draw_rect(Rect2(Vector2.ZERO, FIELD), c)
	for i in r_pos.size():
		if r_delay[i] > 0:
			continue
		var t := 1.0 - float(r_left[i]) / r_life[i]
		var ease := 1.0 - pow(1.0 - t, 2.0)
		var r := lerpf(r_from[i], r_to[i], ease)
		var c := r_color[i]
		c.a = 1.0 - t
		front.draw_arc(r_pos[i], maxf(r, 0.5), 0.0, TAU, 64, c, r_width[i] * (1.0 - 0.5 * t), true)
	for i in p_pos.size():
		var t := float(p_left[i]) / PUFF_FRAMES
		var half := Vector2.ONE * p_size[i] * (1.0 + PUFF_GROWTH * (1.0 - t))
		front.draw_texture_rect(glow_texture(), Rect2(p_pos[i] - half, half * 2.0), false, Color(p_color[i], PUFF_ALPHA * t))
	# Sparks and twinkles: every line in one call each (one draw call, not one per line)
	var lines := PackedVector2Array()
	var colors := PackedColorArray()
	for i in s_pos.size():
		var t := float(s_left[i]) / s_life[i]
		var c := s_color[i]
		c.a = t
		var tail := s_vel[i] * 2.0 + s_vel[i].normalized() * 1.5
		lines.append(s_pos[i] - tail)
		lines.append(s_pos[i])
		colors.append(c)
	if not lines.is_empty():
		front.draw_multiline_colors(lines, colors, SPARK_WIDTH)
	# Twinkles: grow fast, then shrink while turning
	lines.clear()
	colors.clear()
	for i in t_pos.size():
		var t := 1.0 - float(t_left[i]) / t_life[i]
		var s := t_size[i] * (t / 0.2 if t < 0.2 else 1.0 - (t - 0.2) / 0.8)
		var c := t_color[i]
		c.a = 1.0 - t * 0.6
		var a := t * 2.0 + i
		var u := Vector2.from_angle(a) * s
		var v := Vector2.from_angle(a + PI / 2) * s
		lines.append(t_pos[i] - u)
		lines.append(t_pos[i] + u)
		lines.append(t_pos[i] - v)
		lines.append(t_pos[i] + v)
		colors.append(c)
		colors.append(c)
	if not lines.is_empty():
		front.draw_multiline_colors(lines, colors, SPARK_WIDTH * 0.75)
	draw_bomb_glow()

# A soft round glow (white in the middle, fading out), made once: drawing
# the halos as this texture batches them, unlike antialiased circles
static var _glow: Texture2D
static func glow_texture() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.5))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_glow = t
	return _glow

# The bomb: the magic circle around the player, a glow on each of its shots
func draw_bomb_glow() -> void:
	if player == null or player.bomb_timer <= 0 or not player.is_playing():
		return
	var at := Vector2(player.x_pos, player.y_pos) / float(GameBoard.UNIT)
	var alpha := minf(1.0, minf(bomb_age / 12.0, player.bomb_timer / 24.0))
	var spin := ticks * BOMB_CIRCLE_SPIN
	var grow := minf(1.0, bomb_age / 10.0)
	var r := BOMB_CIRCLE_RADIUS * (0.6 + 0.4 * grow)
	var c := rainbow(0.0)
	c.a = 0.8 * alpha
	front.draw_arc(at, r, 0.0, TAU, 72, c, 2.0, true)
	front.draw_arc(at, r * 0.78, 0.0, TAU, 72, Color(1, 1, 1, 0.5 * alpha), 1.5, true)
	# Dashes turning one way, a star turning the other
	for k in 12:
		var a := spin + k * TAU / 12
		front.draw_arc(at, r * 1.18, a, a + 0.3, 8, Color(c, 0.7 * alpha), 2.5, true)
	var star := PackedVector2Array()
	for k in 9:
		star.append(at + Vector2.from_angle(-spin * 1.4 + k * 4 * TAU / 8) * r * 0.78)
	front.draw_polyline(star, Color(rainbow(0.5), 0.6 * alpha), 1.5, true)
	# Each bomb shot glows
	if shots == null:
		return
	var i := shots.from_bomb.find(1)
	var n := 0
	while i != -1:
		if shots.is_used[i]:
			var p := Vector2(shots.x_pos[i], shots.y_pos[i]) / float(GameBoard.UNIT)
			var region := player.character.sprites[shots.sprite[i]].size
			var size := 0.75 * maxf(region.x, region.y) * shots.size[i] / 256.0 * BOMB_HALO
			var pulse := 0.85 + 0.15 * sin(ticks * 0.3 + n)
			var half := Vector2.ONE * size * pulse
			front.draw_texture_rect(glow_texture(), Rect2(p - half, half * 2.0), false, Color(rainbow(n * 0.13), 0.45))
			n += 1
		i = shots.from_bomb.find(1, i + 1)

# Runs drawing code; in slow motion, what moves is between two of its frames
func draw_in_between(code: Callable) -> void:
	if motion != null:
		motion.draw(code)
	else:
		code.call()
