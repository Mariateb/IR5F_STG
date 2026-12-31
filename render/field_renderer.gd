extends Node2D
class_name FieldRenderer

# ---------------------------------------------------------------------------
# Draws one playing field: background, lasers, enemies, bullets, the player,
# screen effects (SCR) and the boss health bar. It only reads the game state,
# it never changes it.
#
#   var field := FieldRenderer.new(enemy_manager, bullet_manager, player)
#   add_child(FieldView.new(field))   # or add_child(field)
#   ...after stepping the game, every physics frame:
#   field.refresh()
#
# Bullets: BulletRenderer. Lasers: LaserRenderer. Their shaders:
# SpriteShaders. How they are drawn (antialiasing, merged cores):
# RenderSettings.shared.
#
# Enemies: ELK SPRITE picks their look, an image or a colored circle (see
# ENEMY ART below).
#
# Layers, bottom to top (see `layers` in _init):
#   background: the stage background (SceneryRenderer: corridor or still
#               image, its objects, the spell card background)
#   time veil: darkens the background while time is stopped (STP)
#   terrain: the map and the walls (TerrainRenderer)
#   areas: zones and warnings (AreaRenderer)
#   boss effects: the magic circle and the ring of text (BossEffects)
#   effects back: the spell card cut-in (EffectsRenderer)
#   player shots   (shot_layer, sprites from the player's sheet)
#   enemies, the health bars around them, items
#   drawings of the scripts (DrawingRenderer; on_top=true: over the bullets)
#   player: her sprite, its options (blinks while invincible); a bomb's look is its shots
#   effects front: rings, sparks, flashes (EffectsRenderer, additive)
#   laser glow: a soft light around the lasers (LaserGlow)
#   laser bodies   over the player and the enemies: what can hit is never hidden
#   laser cores    white parts only: crossing lasers merge
#   bullet glow: a soft light and a dark edge around the bullets (BulletGlow)
#   bullet bodies: 64x64 sheet, 32x32 sheet, then 16x16 sheet
#   bullet cores   white parts only: overlapping bullets merge
#               (the focus hitbox is the last bullet: an ORB scaled to the
#               player's hitbox, merging with them)
#   hitboxes (debug, show_hitboxes): every bullet's, enemy's and the
#               player's hitbox as a red circle at its true size, and every
#               harmful laser's hit area (a red capsule along it)
# Lasers and bullets merge among themselves, not with each other: a bullet
# crossing a big beam's white center would vanish into it, so bullets always
# stay on top of lasers, rims included.
#   the effects put on the layers by a script, or on all of them (LayerEffects)
#   darkness (SCR DARK)
#   health bars at the top: red lasers (LaserRenderer.draw_straight), not moved by
#               the screen effects
# ---------------------------------------------------------------------------

# --- ENEMY ART ----------------------------------------------------------------
# An enemy's look is its ELK sprite number. Your own looks: one line each in
# assets/assets.json (AssetList), an image, a sheet of animations
# (EnemyAnimation) or a color. The built-in ones are
# colored circles (ENEMY_LOOKS, white if missing).

# Placeholder colors by sprite number
const ENEMY_LOOKS := {
	0: Color("5aa0ff"),   # e.g. a small blue fairy
	1: Color("ff5a5a"),   # a small red fairy
	2: Color("ffd84a"),   # a big fairy
}

const ENEMY_BOB := 2.0            # px a look that "bobs" goes up and down
const ENEMY_BOB_FRAMES := 120.0   # frames for one bob up and down

# --- ITEM ART -------------------------------------------------------------------
const ITEMS_SHEET := preload("res://assets/items/items.png")   # regions: Items

# --- PLAYER ART -----------------------------------------------------------------
# The sheets, frames and regions come from the character's file ("art":
# Character); these are only the looks shared by every character
const SHOT_ALPHA := 0.7          # shots are see-through, so bullets stay readable
const BOMB_SHOT_ALPHA := 0.9     # the bomb's shots (its look), less see-through
const BEAM_OPENS := 6.0           # frames a beam takes to open, and to close
const OPTION_SPIN := 0.1         # radians per frame
# Its trail (RenderSettings.player_trail)
const TRAIL_FRAMES := 9          # how far back it goes, an image every TRAIL_STEP
const TRAIL_STEP := 3
const TRAIL_SPEED := 3.0         # px a frame: no trail when it's slower
const TRAIL_ALPHA := 0.3

# --- STOPPED TIME ---------------------------------------------------------------
const TIME_STOP_VEIL := Color(0.0, 0.0, 0.05, 0.65)   # over the background only: bullets stay bright
const TIME_STOP_FADE_IN := 6.0    # frames to darken
const TIME_STOP_FADE_OUT := 15.0  # frames to come back

# --- DEBUG ----------------------------------------------------------------------
# Debug overlay (show_hitboxes): this sprite drawn 2r x 2r on each hitbox.
# The circle fills the image.
const HITBOX_SPRITE := preload("res://assets/debug/hitbox.png")
# Lasers: the same look drawn as shapes (a capsule along the laser)
const HITBOX_FILL := Color(1.0, 0.24, 0.24, 0.3)
const HITBOX_RIM := Color(1.0, 0.16, 0.16, 1.0)

var enemies: EnemyManager
var bullets: BulletManager
var player: PlayerState
var shot_sheet: Texture2D   # the character's art (Character: "art")
var sprite_sheets: Array[Texture2D] = []   # each shot sprite's own image (most: shot_sheet)
var body_sheet: Texture2D
var shots: PlayerShots   # optional (set by for_game): the player's shots
var items: Items         # optional (set by for_game)
var game: GameState      # optional (set by for_game): the frame count, for the collection line

# The item collection line (Items.COLLECT_LINE): shown at the start of a game,
# then faded out, like the originals' "item get border line"
const COLLECT_LINE_SHOW := 180      # frames fully shown
const COLLECT_LINE_FADE := 60       # frames fading out
const COLLECT_LINE_COLOR := Color(0.75, 0.9, 1.0, 0.7)
const FOCUS_COLOR := ECLNames.BulletColors.RED   # the focus hitbox's ORB color

var field_xform := Transform2D.IDENTITY   # screen rotation / flip / shake (SCR)
var background: CanvasItem   # SceneryRenderer (the stage background), or a plain color without one
var scenery: SceneryRenderer
var time_veil: Polygon2D     # the darkness of stopped time
var bullet_renderer: BulletRenderer
var laser_bodies: LaserRenderer
var laser_cores: LaserRenderer
var screen: ScreenEffects
var player_layer: Node2D   # the player, its options, under the lasers and the bullets
var trail := PackedVector2Array()     # where the player was, the last place first (px)
var boss_effects: BossEffects   # behind the bosses
var laser_glow: LaserGlow       # under the lasers
var bullet_glow: BulletGlow     # under the bullets
var animations: EnemyAnimation  # which picture the enemies show
var motion: SmoothMotion        # slow motion, drawn smoothly (null without a game)
var effects: EffectsRenderer   # feedback effects (drawing only): cut-in behind, bursts in front
var shot_layer: Node2D     # the player's shots, under the enemies
var top_layer: Node2D      # the boss bar, above the darkness
var circle_layer: Node2D   # enemies without art, the collection line
var circles: EnemyCircles  # in it
var line_layer: Node2D     # in it, over them
var drawings_under: DrawingRenderer   # what the scripts draw (on_draw), under the bullets
var drawings_over: DrawingRenderer    # and over them
var layer_effects: LayerEffects       # Screen.blur...
var ring_layer: Node2D     # health bars around and above enemies
var enemy_layer: Node2D    # enemies with real art (assets.json), over the circles
var item_layer: Node2D     # items, over the enemies, under the bullets (pixel-art AA)
var hitbox_layer: Node2D   # debug: every hitbox, above the player
var show_hitboxes := false:   # debug overlay (spell test: F11)
	set(value):
		show_hitboxes = value
		if hitbox_layer != null:
			hitbox_layer.visible = value
var field_layers: Array[CanvasItem] = []   # every layer moved by the screen effects

# The frames the player has lived through: its animations stand still while time
# is stopped for it
var player_frame := 0
var last_frame := 0   # game.frame at the last refresh

# Optional debug drawing: a rectangle (in pixels) drawn under the player, e.g. a shot area
var debug_rect := Rect2()
var area_layer: AreaRenderer   # zones and warnings
var terrain_layer: TerrainRenderer   # the map and the walls

# Makes the field's layers
func _init(p_enemies: EnemyManager, p_bullets: BulletManager, p_player: PlayerState, p_scenery: SceneryState = null) -> void:
	enemies = p_enemies
	bullets = p_bullets
	player = p_player
	shot_sheet = sheet(player.character.shot_sheet)
	for path in player.character.sprite_sheets:
		sprite_sheets.append(shot_sheet if path == "" else sheet(path))
	body_sheet = sheet(player.character.body_sheet)

	# The background is a bit bigger than the field, so shaking never shows its edges
	if p_scenery != null:
		scenery = SceneryRenderer.new(p_scenery)
		background = scenery
	else:
		background = field_cover(Color("370124"))
	time_veil = field_cover(TIME_STOP_VEIL)
	time_veil.modulate.a = 0.0
	bullet_renderer = BulletRenderer.new(bullets)
	bullet_glow = BulletGlow.new(bullet_renderer)
	area_layer = AreaRenderer.new(enemies.areas, player)
	terrain_layer = TerrainRenderer.new(enemies)
	laser_bodies = LaserRenderer.new(enemies.lasers, false)
	laser_cores = LaserRenderer.new(enemies.lasers, true, laser_bodies)   # reuses the bodies' quads
	laser_glow = LaserGlow.new(laser_bodies)
	player_layer = Node2D.new()
	player_layer.draw.connect(draw_in_between.bind(draw_player))
	effects = EffectsRenderer.new(enemies, player)
	boss_effects = BossEffects.new(enemies)
	animations = EnemyAnimation.new(enemies)
	shot_layer = Node2D.new()
	shot_layer.draw.connect(draw_in_between.bind(draw_shots))
	circle_layer = Node2D.new()
	circle_layer.draw.connect(draw_debug_rect)
	circles = EnemyCircles.new()
	circle_layer.add_child(circles)
	line_layer = Node2D.new()
	line_layer.draw.connect(draw_collect_line)
	circle_layer.add_child(line_layer)
	drawings_under = DrawingRenderer.new(enemies, false)
	drawings_over = DrawingRenderer.new(enemies, true)
	ring_layer = Node2D.new()
	ring_layer.draw.connect(draw_in_between.bind(draw_health_bars))
	ring_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # a laser too
	enemy_layer = Node2D.new()
	enemy_layer.draw.connect(draw_in_between.bind(draw_enemy_sprites))
	item_layer = Node2D.new()
	item_layer.draw.connect(draw_in_between.bind(draw_items))
	hitbox_layer = Node2D.new()
	hitbox_layer.draw.connect(draw_in_between.bind(draw_hitboxes))
	hitbox_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	hitbox_layer.visible = false
	screen = ScreenEffects.new()
	top_layer = Node2D.new()
	top_layer.draw.connect(draw_top_bars)
	# The boss bar is drawn as a laser: same filtering and shader as laser bodies
	top_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	RenderSettings.shared.changed.connect(apply_settings)
	apply_settings()

	# The layers, bottom to top
	layer_effects = LayerEffects.new(self, [[background], [laser_bodies, laser_cores], [shot_layer], [circle_layer, enemy_layer, ring_layer, item_layer],
			[player_layer], bullet_renderer.body_nodes + bullet_renderer.core_nodes])   # ECLNames.Layers
	var layers: Array[CanvasItem] = [
		background,
		time_veil,
		terrain_layer,
		area_layer,
		boss_effects,
		effects.back,
		shot_layer,
		circle_layer,
		enemy_layer,
		ring_layer,
		item_layer,
		drawings_under,
		player_layer,
		effects.front,
		laser_glow,
		laser_bodies,
		laser_cores,
		bullet_glow,
		bullet_renderer.body_nodes[0],
		bullet_renderer.body_nodes[1],
		bullet_renderer.body_nodes[2],
		bullet_renderer.core_nodes[0],
		bullet_renderer.core_nodes[1],
		bullet_renderer.core_nodes[2],
		drawings_over,
		layer_effects.copy,
		layer_effects.cover,
		hitbox_layer,
		screen,
		top_layer,
	]
	for layer in layers:
		add_child(layer)
	field_layers = [background, time_veil, terrain_layer, area_layer, laser_bodies, laser_cores, shot_layer, circle_layer, enemy_layer, ring_layer, item_layer, drawings_under, drawings_over, player_layer, hitbox_layer, boss_effects, laser_glow, bullet_glow, effects.back, effects.front]
	field_layers.append_array(bullet_renderer.body_nodes)
	field_layers.append_array(bullet_renderer.core_nodes)

# A plain color over the whole field, and a bit more (see the background)
static func field_cover(color: Color) -> Polygon2D:
	var field_size := Vector2(GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT) / float(GameBoard.UNIT)
	var cover := Polygon2D.new()
	cover.color = color
	cover.polygon = PackedVector2Array([Vector2(-16, -16), Vector2(field_size.x + 16, -16), field_size + Vector2(16, 16), Vector2(-16, field_size.y + 16)])
	return cover

# A character's sheet, or a placeholder (with an error) if it can't be loaded
static func sheet(path: String) -> Texture2D:
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	if texture == null:
		push_error("FieldRenderer: cannot load the character's sheet %s" % path)
		var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		image.fill(Color.MAGENTA)
		texture = ImageTexture.create_from_image(image)
	return texture

# A renderer for a whole game
static func for_game(game: GameState, with_scenery: bool = true) -> FieldRenderer:
	var field := FieldRenderer.new(game.enemies, game.bullets, game.player, game.scenery if with_scenery else null)
	field.shots = game.shots
	field.effects.shots = game.shots
	field.effects.rules = game.rules
	field.items = game.items
	field.game = game
	field.motion = SmoothMotion.new(game)
	field.boss_effects.motion = field.motion
	field.effects.motion = field.motion
	field.terrain_layer.motion = field.motion
	return field

# Applies the render settings
func apply_settings() -> void:
	top_layer.material = LaserRenderer.body_material()
	ring_layer.material = LaserRenderer.body_material()
	var aa := RenderSettings.shared.antialias
	for layer in [shot_layer, enemy_layer, item_layer, player_layer]:
		layer.material = SpriteShaders.material(SpriteShaders.SPRITE) if aa else null
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if aa else CanvasItem.TEXTURE_FILTER_NEAREST

# Draws one frame
func refresh() -> void:
	if motion != null:
		motion.follow()
	draw_in_between(refresh_layers)

# The health bars around the bosses, and above the enemies
func draw_health_bars() -> void:
	draw_ring_bars()
	draw_above_bars()

# Runs drawing code; in slow motion, what moves is between two of its frames
func draw_in_between(code: Callable) -> void:
	if motion != null:
		motion.draw(code)
	else:
		code.call()

# Brings every layer up to date
func refresh_layers() -> void:
	field_xform = ScreenEffects.field_transform(enemies)
	for layer in field_layers:
		layer.transform = field_xform
	screen.update_darkness(enemies, field_xform * to_pixels(player.x_pos, player.y_pos))
	var stopped := enemies.is_time_stopped()
	var is_waiting := stopped or (game != null and game.speed.is_between)   # the world doesn't move
	time_veil.modulate.a = move_toward(time_veil.modulate.a, float(stopped), 1.0 / (TIME_STOP_FADE_IN if stopped else TIME_STOP_FADE_OUT))
	var frames := game.frame - last_frame if game != null else 1
	if game != null:
		if not enemies.is_player_stopped() and (not game.speed.is_between or game.speed.spares_player):
			player_frame += maxi(game.frame - last_frame, 0)
		last_frame = game.frame
	boss_effects.update()
	animations.update(live_enemies(), 0 if is_waiting else frames)
	update_trail(frames)
	if scenery != null:
		scenery.effects.ripples = boss_effects.list_ripples() if RenderSettings.shared.boss_ripples else PackedVector3Array()
		scenery.refresh()
	update_focus_marker()
	bullet_renderer.draw()
	circle_layer.queue_redraw()
	line_layer.queue_redraw()
	update_circles()
	drawings_under.queue_redraw()
	drawings_over.queue_redraw()
	layer_effects.update(enemies, game.frame if game != null else Engine.get_physics_frames())
	area_layer.queue_redraw()
	terrain_layer.queue_redraw()
	laser_bodies.build()
	laser_bodies.queue_redraw()
	laser_glow.update(layer_effects.groups[ECLNames.Layers.LAYER_LASERS] == null)
	bullet_glow.update(layer_effects.groups[ECLNames.Layers.LAYER_BULLETS] == null)
	laser_cores.queue_redraw()
	player_layer.queue_redraw()
	effects.update()
	enemy_layer.queue_redraw()
	ring_layer.queue_redraw()
	item_layer.queue_redraw()
	if show_hitboxes:
		hitbox_layer.queue_redraw()
	shot_layer.queue_redraw()
	top_layer.queue_redraw()

# Units to pixels
func to_pixels(x: int, y: int) -> Vector2:
	return Vector2(x, y) / float(GameBoard.UNIT)

# ---------------------------------------------------------------------------

# The slots with an enemy (find skips the free ones natively)
func live_enemies() -> PackedInt32Array:
	var slots := PackedInt32Array()
	var i := enemies.is_used.find(1)
	while i != -1:
		slots.append(i)
		i = enemies.is_used.find(1, i + 1)
	return slots

# Draws the debug rectangle
func draw_debug_rect() -> void:
	if debug_rect.size != Vector2.ZERO:
		circle_layer.draw_rect(debug_rect, Color(1, 1, 1, 0.08))

# Shows the enemies without art
func update_circles() -> void:
	circles.start()
	for i in live_enemies():
		if enemies.sprite[i] >= 0 and enemy_image(enemies.sprite[i]) == null:
			show_circle(i)
	circles.finish()

# Draws the item collection line
func draw_collect_line() -> void:
	if game == null or game.frame >= COLLECT_LINE_SHOW + COLLECT_LINE_FADE:
		return
	var color := COLLECT_LINE_COLOR
	if game.frame > COLLECT_LINE_SHOW:
		color.a *= 1.0 - float(game.frame - COLLECT_LINE_SHOW) / COLLECT_LINE_FADE
	var y := player.rule[ECLNames.Rules.COLLECT_LINE] / float(GameBoard.UNIT)
	var width := GameBoard.FIELD_WIDTH / float(GameBoard.UNIT)
	var x := 0.0
	while x < width:
		line_layer.draw_line(Vector2(x, y), Vector2(minf(x + 8.0, width), y), color, 1.0, true)
		x += 14.0
	var font := UiFont.font()
	line_layer.draw_string_outline(font, Vector2(0, y - 6), "ITEM GET BORDER LINE", HORIZONTAL_ALIGNMENT_CENTER, width, UiFont.SMALL, 4, Color(0, 0, 0, color.a))
	line_layer.draw_string(font, Vector2(0, y - 6), "ITEM GET BORDER LINE", HORIZONTAL_ALIGNMENT_CENTER, width, UiFont.SMALL, color)

# Draws the player's shots
func draw_shots() -> void:
	if shots == null:
		return
	var tint := Color(1, 1, 1, SHOT_ALPHA)
	var bomb_tint := Color(1, 1, 1, BOMB_SHOT_ALPHA)
	var i := -1
	while true:
		i = shots.is_used.find(1, i + 1)
		if i == -1:
			break
		var pos := to_pixels(shots.x_pos[i], shots.y_pos[i])
		var shot_sprites := player.character.sprites
		if shots.sprite[i] >= shot_sprites.size():
			continue
		var region: Rect2 = shot_sprites[shots.sprite[i]]
		var spin := player.character.sprite_spin[shots.sprite[i]]
		var turn := deg_to_rad(spin * shots.age[i]) if spin != 0.0 else shots.flight_angle(i) * TAU / GameBoard.ANGLE_UNIT + PI / 2
		shot_layer.draw_set_transform(pos, turn)
		var drawn := region.size * (shots.size[i] / 256.0)   # SSZ
		var color := bomb_tint if shots.from_bomb[i] else tint
		if shots.beam[i] > 0:
			draw_beam(sprite_sheets[shots.sprite[i]], region, drawn, shots.reach[i] / float(GameBoard.UNIT),
					minf(minf(shots.age[i], shots.beam[i]) / BEAM_OPENS, 1.0), color)
			continue
		shot_layer.draw_texture_rect_region(sprite_sheets[shots.sprite[i]], Rect2(-drawn / 2, drawn), region, color)
	shot_layer.draw_set_transform(Vector2.ZERO)

# A beam going up from 0 0: the sprite's bottom half, then its middle row
# stretched as far as the beam goes. open: how wide it is now, 0 to 1
func draw_beam(sheet: Texture2D, region: Rect2, drawn: Vector2, reach: float, open: float, color: Color) -> void:
	var width := drawn.x * open
	var half := region.size.y / 2.0
	shot_layer.draw_texture_rect_region(sheet, Rect2(-width / 2, 0, width, drawn.y / 2), Rect2(region.position + Vector2(0, half), Vector2(region.size.x, half)), color)
	shot_layer.draw_texture_rect_region(sheet, Rect2(-width / 2, -reach, width, reach), Rect2(region.position + Vector2(0, half - 0.5), Vector2(region.size.x, 1)), color)

# Draws the items
func draw_items() -> void:
	if items == null:
		return
	var i := -1
	while true:
		i = items.is_used.find(1, i + 1)
		if i == -1:
			break
		var region: Rect2 = Items.SHEET_REGIONS[items.kind[i]]
		var pos := to_pixels(items.x_pos[i], items.y_pos[i]) - region.size / 2
		if pos.y < -region.size.y:
			# Above the field: a small marker at the top edge shows where it is
			item_layer.draw_rect(Rect2(pos.x + 4, 0, 8, 3), Color(1, 1, 1, 0.6))
			continue
		item_layer.draw_texture_rect_region(ITEMS_SHEET, Rect2(pos, region.size), region)

# The image of an enemy's look, null if it's a circle
static var enemy_images := {}
static func enemy_image(look: int) -> Texture2D:
	var path: String = AssetList.entry_of("looks", look).get("image", "")
	if path == "":
		return null
	return load_image(path)

# Loads an image, the first time only
static func load_image(path: String) -> Texture2D:
	if not enemy_images.has(path):
		enemy_images[path] = load(path)
	return enemy_images[path]

# The color of an enemy's look drawn as a circle
static func enemy_color(look: int) -> Color:
	var color: String = AssetList.entry_of("looks", look).get("color", "")
	return Color(color) if color != "" else ENEMY_LOOKS.get(look, Color.WHITE)

# Shows an enemy as a circle
func show_circle(i: int) -> void:
	var e := enemies
	var pos := to_pixels(e.x_pos[i], e.y_pos[i])
	var r := maxf(e.radius[i] / float(GameBoard.UNIT), 6.0)
	var color := enemy_color(e.sprite[i])
	if is_faded(i):
		color.a = 0.35   # shot down, running its death code
	circles.add(pos, r, color)

# Draws enemies with art
func draw_enemy_sprites() -> void:
	var e := enemies
	var frame := game.frame if game != null else 0
	for i in live_enemies():
		var tex := enemy_image(e.sprite[i])
		if tex == null:
			continue
		var look := AssetList.entry_of("looks", e.sprite[i])
		var region := animations.region(i)
		var size: Vector2 = region.size * look.scale
		var bob := 0.0 if not look.bobs else sin((frame + i * 17) * TAU / ENEMY_BOB_FRAMES) * ENEMY_BOB
		var pos := to_pixels(e.x_pos[i], e.y_pos[i]) - size / 2 + Vector2(0, bob)
		if animations.is_flipped(i):
			size.x = -size.x   # (drawn in the same place, turned around)
		enemy_layer.draw_texture_rect_region(tex, Rect2(pos, size), region, Color(1, 1, 1, 0.35 if is_faded(i) else 1.0))

# On player_layer (under the lasers and the bullets: they always show over her; the layer
# itself carries field_xform)
@warning_ignore("integer_division")
# Draws the player and options
func draw_player() -> void:
	var p := player
	if not p.is_playing() or p.state == PlayerState.State.DEAD:
		return
	var player_pos := to_pixels(p.x_pos, p.y_pos)
	var alpha := 1.0
	if p.invincible > 0 and p.bomb_timer == 0 and (p.invincible / 4) % 2 == 0:
		alpha = 0.35   # blinking: invincible after respawning
	if p.state == PlayerState.State.HIT:
		alpha = 0.6
	var c := p.character
	var anim := (player_frame / c.body_frame_time) % c.body_frames
	var body := Rect2(Vector2(anim * c.body_frame.x, 0), c.body_frame)
	draw_trail(body, alpha)
	player_layer.draw_texture_rect_region(body_sheet, Rect2(player_pos - c.body_frame / 2, c.body_frame), body, Color(1, 1, 1, alpha))
	# The options, spinning
	var spin := player_frame * OPTION_SPIN
	for k in p.option_count():
		var at := p.option_position(k)
		player_layer.draw_set_transform(to_pixels(at.x, at.y), spin)
		player_layer.draw_texture_rect_region(shot_sheet, Rect2(-c.option_region.size / 2, c.option_region.size), c.option_region, Color(1, 1, 1, alpha))
	player_layer.draw_set_transform(Vector2.ZERO)

# Remembers where the player was. Nothing is left once it dies
func update_trail(frames: int) -> void:
	if not RenderSettings.shared.player_trail or not player.is_playing() or player.state == PlayerState.State.DEAD:
		trail.clear()
	elif frames > 0:
		trail.insert(0, to_pixels(player.x_pos, player.y_pos))
		trail.resize(mini(trail.size(), TRAIL_FRAMES + 1))

# Images of the player where it was, fainter and fainter
func draw_trail(body: Rect2, alpha: float) -> void:
	for back in range(TRAIL_FRAMES, 0, -TRAIL_STEP):
		if back < trail.size() and trail[back].distance_to(trail[back - 1]) >= TRAIL_SPEED:
			var fade := TRAIL_ALPHA * (1.0 - (back - 1.0) / TRAIL_FRAMES)
			player_layer.draw_texture_rect_region(body_sheet, Rect2(trail[back] - body.size / 2, body.size), body, Color(1, 1, 1, alpha * fade))

# The focus hitbox: an ORB bullet sprite scaled so its hitbox is the
# player's, drawn by the bullet renderer as its last bullet (merged cores)
func update_focus_marker() -> void:
	var p := player
	var on := p != null and p.is_playing() and p.state != PlayerState.State.DEAD and p.is_focus
	if not on:
		bullet_renderer.set_marker(false)
		return
	var orb := ECLNames.BulletTypes.ORB
	var size := p.hitbox_radius / float(BulletCatalog.HITBOX[orb])   # (both in units)
	bullet_renderer.set_marker(true, to_pixels(p.x_pos, p.y_pos), orb, FOCUS_COLOR, size)

# Debug overlay: what can actually hit. Bullets still spawning (BSP) and
# ghosts can't hit, so they get no circle; the hitbox scales with the bullet (BSZ).
@warning_ignore("integer_division")
# (DEBUG) Draws every hitbox
func draw_hitboxes() -> void:
	var b := bullets
	var used := b.is_used
	var i := -1
	while true:
		i = used.find(1, i + 1)
		if i == -1:
			break
		if b.is_harmless(i):
			continue
		draw_hitbox(b.x_pos[i], b.y_pos[i], b.radius[i] * b.scale[i] / BulletState.NORMAL_SCALE)
	var l := enemies.lasers
	for k in LaserState.MAX_LASERS:
		if l.is_used[k] and l.is_harmful(k):
			draw_laser_hitbox(k)
	var e := enemies
	for k in GameBoard.MAX_ENEMIES:
		if e.is_hittable(k):
			draw_hitbox(e.x_pos[k], e.y_pos[k], e.radius[k])
	var p := player
	if p.is_playing() and p.state != PlayerState.State.DEAD:
		draw_hitbox(p.x_pos, p.y_pos, p.hitbox_radius)

# Laser k's hit area: everything within half its current width of its line
# (LaserManager.hits: the player is hit when its own hitbox reaches into it)
@warning_ignore("integer_division")
# (DEBUG) Draws a laser's hitbox
func draw_laser_hitbox(k: int) -> void:
	var l := enemies.lasers
	var hw := l.current_width(k) / 2 / float(GameBoard.UNIT)
	if hw <= 0.0:
		return
	var pts := PackedVector2Array()
	if l.has_points(k):
		for p in l.point_count[k]:
			var at := l.point(k, p)
			pts.append(to_pixels(at.x, at.y))
	else:
		var tail := l.end_point(k)
		pts.append(to_pixels(l.x_pos[k], l.y_pos[k]))
		pts.append(to_pixels(tail.x, tail.y))
	if pts.size() < 2:
		return
	# Fill: a band plus round joints and caps
	for p in pts.size() - 1:
		hitbox_layer.draw_line(pts[p], pts[p + 1], HITBOX_FILL, hw * 2.0, true)
	for p in pts.size():
		hitbox_layer.draw_circle(pts[p], hw, HITBOX_FILL, true, -1.0, true)
	# Rim: both edges (offset along each point's normal) and the two end caps
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for p in pts.size():
		var dir := (pts[mini(p + 1, pts.size() - 1)] - pts[maxi(p - 1, 0)]).normalized()
		var n := Vector2(-dir.y, dir.x) * hw
		left.append(pts[p] + n)
		right.append(pts[p] - n)
	hitbox_layer.draw_polyline(left, HITBOX_RIM, 1.0, true)
	hitbox_layer.draw_polyline(right, HITBOX_RIM, 1.0, true)
	var first := (pts[1] - pts[0]).angle()
	var last := (pts[pts.size() - 1] - pts[pts.size() - 2]).angle()
	hitbox_layer.draw_arc(pts[0], hw, first + PI / 2, first + PI * 1.5, 16, HITBOX_RIM, 1.0, true)
	hitbox_layer.draw_arc(pts[pts.size() - 1], hw, last - PI / 2, last + PI / 2, 16, HITBOX_RIM, 1.0, true)

# (DEBUG) Draws one hitbox
func draw_hitbox(x: int, y: int, r: int) -> void:
	var rp := r / float(GameBoard.UNIT)
	hitbox_layer.draw_texture_rect(HITBOX_SPRITE, Rect2(to_pixels(x, y) - Vector2(rp, rp), Vector2(rp, rp) * 2.0), false)

# Health bars. At the top (on top_layer, not affected by the screen effects): a
# red laser along the top of the field, shrinking from the right as HP falls;
# several are one under the other. Or a ring around the enemy (ring_layer), the
# same laser bent into a circle: it empties clockwise from the top, and thin
# lines show the part that's lost. Or a small bar above the enemy, that follows
# it (ring_layer too). Where the next attacks start is shown by
# the colors, or by blue notches on a red bar (bar_style).
const BOSS_BAR_Y := 8.0
const BOSS_BAR_WIDTH := 6.0         # px, the laser's thickness
const BOSS_BAR_MARGIN := 8.0        # px from the field's sides (caps included)
const BOSS_BAR_STEP := 9.0          # px from a bar to the next one under it
const RING_WIDTH := 4.0             # px, the ring's thickness
const RING_GAP := 24.0              # px between the enemy and its ring
const RING_SMALLEST := 52.0         # px, the radius of the ring around a small enemy
const RING_LINE := Color(0.75, 0.1, 0.16, 0.9)   # the two lines along the whole ring
const RING_LINE_WIDTH := 0.75       # px
const RING_POINTS := 64             # points of these circles: enough to look round
const RING_EMPTY := Color(0, 0, 0, 0.35)         # between them, where the HP is lost
const ABOVE_WIDTH := 3.0            # px, the thickness of a bar above an enemy
const ABOVE_GAP := 6.0              # px between the enemy and its bar
const ABOVE_SHORTEST := 28.0        # px: the bar is as long as the enemy is wide, between these two
const ABOVE_LONGEST := 64.0
const ABOVE_EMPTY := Color(0, 0, 0, 0.5)         # behind the bar: seen where the HP is lost
const ABOVE_BORDER := 1.0           # px of it around the bar
const NOTCH_COLOR := ECLNames.BulletColors.BLUE
const NOTCH_WIDTH := 4.0            # px along the bar
const NOTCH_OUT := 1.0              # px it sticks out of each side of the bar
const NOTCHED_BAR := 1              # color of a bar with notches (index in BAR_COLORS)
# Section colors by the attack's order in the bar: non-spell, 1st card, 2nd
# card... The phases of a card follow each other the same way
const BAR_COLORS := [ECLNames.BulletColors.PINK, ECLNames.BulletColors.RED, ECLNames.BulletColors.PURPLE,
		ECLNames.BulletColors.BLUE, ECLNames.BulletColors.TEAL, ECLNames.BulletColors.GREEN]

# Test for an enemy whose health bar is there now. During a timeout card
# there's nothing to shoot down: the timer is what counts
func has_health_bar(i: int, where: int) -> bool:
	var e := enemies
	return e.is_used[i] and e.health_bar[i] == where and e.mortal[i] and e.hp_max[i] > 0 and not (e.is_boss[i] and e.is_survival(e.card_of(i))) \
			and not (where == ECLNames.HealthBars.BAR_TOP and is_bar_shown(i))

# Test for a boss whose bar at the top is already there: one for a shared attack
func is_bar_shown(i: int) -> bool:
	if enemies.is_sharing[i] == 0:
		return false
	for other in i:
		if enemies.is_sharing[other] and enemies.health_bar[other] == ECLNames.HealthBars.BAR_TOP:
			return true
	return false

# Whether an enemy is half transparent: its death code runs, or it's a boss that
# is down and waits for the others (not the ones waiting for the fight to start)
func is_faded(i: int) -> bool:
	return enemies.dying[i] == 1 or (enemies.is_waiting[i] == 1 and enemies.team_round > 0)

# How many bars there are at the top
func count_top_bars() -> int:
	return enemies_with_bar(ECLNames.HealthBars.BAR_TOP).size()

# The enemies whose health bar is there, among the ones that have it `where`
func enemies_with_bar(where: int) -> PackedInt32Array:
	var slots := PackedInt32Array()
	var i := enemies.health_bar.find(where)
	while i != -1:
		if has_health_bar(i, where):
			slots.append(i)
		i = enemies.health_bar.find(where, i + 1)
	return slots

# The sections of a health bar, one per attack on it (each ETH starts the
# next): by their order in the bar, the non-spell pink, the first card red, a
# second card purple... A card's phases (on_phase) are sections too. The current attack is the first one, the ones to come are
# left of it. Each is [from, to, index of its color]: 1 = full HP, 0 = none
func bar_sections(i: int) -> Array:
	var e := enemies
	i = e.bar_owner(i)
	var full := maxf(e.hp_max[i], 1.0)
	var current := e.bar_cards[i] if e.spell_active[e.card_slot[i]] else 0
	var base := i * EnemyState.MAX_THRESHOLDS
	var starts := [0.0]   # where each attack ends
	for k in EnemyState.MAX_THRESHOLDS:
		if e.threshold_label[base + k] >= 0 and e.threshold_quiet[base + k] in [EnemyState.Threshold.ATTACK, EnemyState.Threshold.PHASE]:   # (an on_hp isn't a new part)
			starts.insert(starts.size() - 1, clampf(e.threshold_hp[base + k] / full, 0.0, 1.0))
	var sections := []
	var from := clampf(e.hp[i] / full, 0.0, 1.0)
	for k in starts.size():
		var to := minf(starts[k], from)
		if from > to:
			sections.append([from, to, mini(current + k, BAR_COLORS.size() - 1)])
		from = to
	return sections

# Test for a bar with notches instead of colors
func has_notches(i: int) -> bool:
	return enemies.bar_style[i] == ECLNames.BarStyles.BAR_NOTCHES

# The parts of a bar as they're drawn: with notches, they're a single one
func drawn_sections(i: int) -> Array:
	var sections := bar_sections(i)
	if has_notches(i) and not sections.is_empty():
		return [[sections[0][0], sections[-1][1], NOTCHED_BAR]]
	return sections

# Where the notches are: the HP where each attack to come starts
func bar_notches(i: int) -> Array:
	if not has_notches(i):
		return []
	return bar_sections(i).slice(0, -1).map(func(section): return section[1])

# Draws the bars at the top
func draw_top_bars() -> void:
	# The caps stick out half the width past each end
	var left := BOSS_BAR_MARGIN + BOSS_BAR_WIDTH / 2.0
	var width := GameBoard.FIELD_WIDTH / float(GameBoard.UNIT) - left * 2.0
	var y := BOSS_BAR_Y
	for i in enemies_with_bar(ECLNames.HealthBars.BAR_TOP):
		for section in drawn_sections(i):
			if (section[0] - section[1]) * width >= 0.5:
				LaserRenderer.draw_straight(top_layer, BAR_COLORS[section[2]], Vector2(left + width * section[1], y), Vector2(left + width * section[0], y), BOSS_BAR_WIDTH, Color.WHITE)
		for notch in bar_notches(i):
			draw_notch(top_layer, Vector2(left + width * notch, y), Vector2.DOWN, BOSS_BAR_WIDTH)
		y += BOSS_BAR_STEP

# Draws a notch across a bar this thick
func draw_notch(layer: Node2D, at: Vector2, across: Vector2, thickness: float) -> void:
	var reach := across * (thickness / 2.0 + NOTCH_OUT - NOTCH_WIDTH / 2.0)   # (then its round ends)
	LaserRenderer.draw_straight(layer, NOTCH_COLOR, at - reach, at + reach, NOTCH_WIDTH, Color.WHITE)

# Where some HP is on a ring (1 = full): it empties clockwise from the top
static func ring_angle(amount: float) -> float:
	return (1.0 - amount) * TAU - PI / 2

# Half the size of an enemy, in px: its hitbox, its picture, or the block it is
func half_size(i: int) -> Vector2:
	var half := Vector2.ONE * enemies.radius[i]
	half = half.max(Vector2(enemies.wall_width[i], enemies.wall_height[i]) / 2.0) / float(GameBoard.UNIT)
	var image := enemy_image(enemies.sprite[i])
	if image != null:
		half = half.max(EnemyAnimation.first_region(enemies.sprite[i]).size * AssetList.entry_of("looks", enemies.sprite[i]).scale / 2.0)
	return half

# Draws the small bars above the enemies
func draw_above_bars() -> void:
	for i in enemies_with_bar(ECLNames.HealthBars.BAR_ABOVE):
		var half := half_size(i)
		var length := clampf(half.x * 2.0, ABOVE_SHORTEST, ABOVE_LONGEST)
		var left := to_pixels(enemies.x_pos[i], enemies.y_pos[i]) - Vector2(length / 2.0, half.y + ABOVE_GAP)
		# The laser's round ends stick out half its thickness past each end
		var out := Vector2(ABOVE_WIDTH / 2.0 + ABOVE_BORDER, 0)
		ring_layer.draw_line(left - out, left + Vector2(length, 0) + out, ABOVE_EMPTY, ABOVE_WIDTH + ABOVE_BORDER * 2.0, true)
		for section in drawn_sections(i):
			if (section[0] - section[1]) * length >= 0.5:
				LaserRenderer.draw_straight(ring_layer, BAR_COLORS[section[2]], left + Vector2(length * section[1], 0), left + Vector2(length * section[0], 0), ABOVE_WIDTH, Color.WHITE)
		for notch in bar_notches(i):
			draw_notch(ring_layer, left + Vector2(length * notch, 0), Vector2.DOWN, ABOVE_WIDTH)

# Draws the rings
func draw_ring_bars() -> void:
	for i in enemies_with_bar(ECLNames.HealthBars.BAR_AROUND):
		var pos := to_pixels(enemies.x_pos[i], enemies.y_pos[i])
		var half := half_size(i)
		var r := maxf(maxf(half.x, half.y) + RING_GAP, RING_SMALLEST)
		ring_layer.draw_arc(pos, r, 0.0, TAU, RING_POINTS, RING_EMPTY, RING_WIDTH, true)
		for side in [-0.5, 0.5]:
			ring_layer.draw_arc(pos, r + RING_WIDTH * side, 0.0, TAU, RING_POINTS, RING_LINE, RING_LINE_WIDTH, true)
		for section in drawn_sections(i):
			LaserRenderer.draw_ring(ring_layer, BAR_COLORS[section[2]], pos, r, ring_angle(section[0]), ring_angle(section[1]), RING_WIDTH)
		for notch in bar_notches(i):
			var out := Vector2.from_angle(ring_angle(notch))
			draw_notch(ring_layer, pos + out * r, out, RING_WIDTH)
