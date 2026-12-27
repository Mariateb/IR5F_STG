extends Node2D
class_name LaserRenderer

# Draws a LaserManager's lasers, as one of two passes (see SpriteShaders):
#   LaserRenderer.new(lasers, false)   the body pass: whole laser sprites
#   LaserRenderer.new(lasers, true)    the core pass: their white parts only,
#                                      drawn later, above the bullets' rims
# FieldRenderer makes both and places them in its layers; every frame, call
# build() on the body pass, then queue_redraw() on both. Settings: RenderSettings.
#
# build() turns every laser into triangles, one triangle array per sheet
# (and one more per sheet for warning lines), drawn with one call each:
#   curvy bodies     one strip each, two vertices per point; the shaders
#                    repeat the body pattern along it (SpriteShaders.LASER_WRAP)
#   everything else  quads: caps, straight bodies, warning lines
# It runs in BulletCore (C++, laser_mesh) when a version 5 build is loaded,
# else in GDScript (build_gd, the same triangles). The core pass reuses the
# body pass's triangles (warning lines left out): built once a frame for both.
#
# Lasers are drawn smooth, not pixel-sharp like bullets: their sprites are
# stretched a lot (a 150 px beam from the 64 px sheet is 2.3x) and their
# shading is dithered. With RenderSettings.antialias on, the body pass uses
# SpriteShaders.LASER_BODY: the dithering averaged into a smooth gradient, and
# a crisp antialiased outline. Off: plain linear filtering (the old look).
#
# Laser sheets (16, 32 and 64 px wide): one column per color (BulletColors
# order), the capsule pointing up. A sheet of width W per cell has cells W wide
# and 3W tall (64 sheet: 640 x 192):
#     rows 0     .. W/2    transparent margin
#     rows W/2   .. W      top cap
#     rows W     .. 2W     body, repeated along the laser
#     rows 2W    .. 5W/2   bottom cap
#     rows 5W/2  .. 3W     transparent margin
# The body is repeated along the laser at the same scale as the caps, so the
# sprite's pixel pattern (dithering included) shows the same everywhere; on
# curvy lasers it follows the curve without breaking. The caps are drawn just
# past both ends. That matches the hitbox: a laser hits within
# half its width of its segment, ends included.

# The sheets, and which one a laser of a given width uses: BulletCatalog

const SPRITE_OFFSET := TAU / 4
const WARNING_WIDTH := 2.0      # px, a FIXED beam's warning line
const WARNING_ALPHA := 0.6      # the warning line's opacity (times the laser's)
const SHEET_COUNT := 3          # laser sheets: 16, 32, 64 px (BulletCatalog)

# Triangles drawn with one sheet: one triangle array
class Batch:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var inv_size := Vector2.ONE     # 1 / the sheet's size, in texels

	# A quad: corners p0 (src's top left), p1 (top right), p2, p3; src in texels
	func quad(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, src: Rect2, tint: Color) -> void:
		var v := points.size()
		var u0 := src.position.x * inv_size.x
		var v0 := src.position.y * inv_size.y
		var u1 := src.end.x * inv_size.x
		var v1 := src.end.y * inv_size.y
		points.append(p0)
		points.append(p1)
		points.append(p2)
		points.append(p3)
		uvs.append(Vector2(u0, v0))
		uvs.append(Vector2(u1, v0))
		uvs.append(Vector2(u1, v1))
		uvs.append(Vector2(u0, v1))
		for k in 4:
			colors.append(tint)
		indices.append_array([v, v + 1, v + 2, v, v + 2, v + 3])

	# Empties it, for the next frame
	func clear() -> void:
		points.resize(0)
		uvs.resize(0)
		colors.resize(0)
		indices.resize(0)

	# Draws it on a canvas item, with one sheet
	func draw(canvas: CanvasItem, texture: Texture2D) -> void:
		if indices.is_empty() or texture == null:
			return
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, points, colors, uvs,
				PackedInt32Array(), PackedFloat32Array(), texture.get_rid())

var lasers: LaserManager
var core_pass := false
var source: LaserRenderer       # core pass: the body pass whose triangles it reuses
# This frame's triangles: index sheet * 2 for the lasers, sheet * 2 + 1 for
# their warning lines (body pass only). Sheets: 0 = 16 px, 1 = 32, 2 = 64
var batches: Array[Batch] = []
var curve := PackedVector2Array()   # a curvy laser's points, in px (GDScript twin, reused)

# Makes a laser drawing pass (body or core). A core pass reuses `p_source`'s
# triangles (the body pass, built first); without one it builds its own
func _init(p_lasers: LaserManager, p_core_pass: bool = false, p_source: LaserRenderer = null) -> void:
	lasers = p_lasers
	core_pass = p_core_pass
	source = p_source
	for k in SHEET_COUNT * 2:
		batches.append(Batch.new())
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if core_pass:
		material = SpriteShaders.material(SpriteShaders.LASER_CORE)
	RenderSettings.shared.changed.connect(apply_settings)
	apply_settings()

# Applies the render settings
func apply_settings() -> void:
	var settings := RenderSettings.shared
	if core_pass:
		visible = settings.merged_cores
	else:
		material = body_material()

# The sheet with index k (0 = 16 px, 1 = 32, 2 = 64; null if missing)
static func sheet(k: int) -> Texture2D:
	match k:
		0: return BulletCatalog.LASER_SHEET_16
		1: return BulletCatalog.LASER_SHEET_32
		_: return BulletCatalog.LASER_SHEET_64

# Index of the sheet a laser this wide (px) uses (as BulletCatalog.laser_sheet)
static func sheet_index(width: float) -> int:
	if width >= BulletCatalog.LASER_64_FROM and BulletCatalog.LASER_SHEET_64 != null:
		return 2
	if width >= BulletCatalog.LASER_32_FROM:
		return 1
	return 0

# What BulletCore.laser_mesh needs to know (same order as LaserMeshParam in bullet_core.cpp)
static func mesh_params() -> PackedFloat32Array:
	var size_64 := BulletCatalog.LASER_SHEET_64.get_size() if BulletCatalog.LASER_SHEET_64 != null else Vector2.ZERO
	return PackedFloat32Array([
		BulletCatalog.LASER_32_FROM,
		BulletCatalog.LASER_64_FROM if BulletCatalog.LASER_SHEET_64 != null else 1e9,
		BulletCatalog.LASER_SHEET_16.get_width(), BulletCatalog.LASER_SHEET_16.get_height(),
		BulletCatalog.LASER_SHEET_32.get_width(), BulletCatalog.LASER_SHEET_32.get_height(),
		size_64.x, size_64.y,
		WARNING_WIDTH,
		WARNING_ALPHA,
	])

# Test for the C++ triangles (version 5)
func core_mesh() -> bool:
	return lasers.use_core and BulletManager.CORE_VERSION >= BulletManager.CORE_LASER_MESH

# Draws what was built this frame
@warning_ignore("integer_division")
func _draw() -> void:
	if core_pass and source == null:
		build()
	var from := source if core_pass and source != null else self
	for k in from.batches.size():
		if core_pass and k % 2 == 1:
			continue   # warning lines have no core
		from.batches[k].draw(self, sheet(k / 2))

# Builds every laser's triangles for this frame, in C++ or GDScript
func build() -> void:
	if lasers.is_used.find(1) == -1:
		for b in batches:
			b.clear()
		return
	if core_mesh():
		var built: Array = ClassDB.class_call_static(&"BulletCore", &"laser_mesh", lasers, mesh_params(), Math.sin_table, BulletManager.CORE_CONSTANTS)
		if built.size() == batches.size():
			for k in built.size():
				var b := batches[k]
				b.points = built[k][0]
				b.uvs = built[k][1]
				b.colors = built[k][2]
				b.indices = built[k][3]
			return
	build_gd()

# (GDSCRIPT TWIN) Builds every laser's triangles
@warning_ignore("integer_division")
func build_gd() -> void:
	for k in batches.size():
		var b := batches[k]
		b.clear()
		var texture := sheet(k / 2)
		b.inv_size = Vector2.ONE / texture.get_size() if texture != null else Vector2.ONE
	var unit := float(GameBoard.UNIT)
	var l := lasers
	var i := -1
	while true:
		i = l.is_used.find(1, i + 1)
		if i == -1:
			break
		if l.alpha[i] <= 0:
			continue   # invisible (it still hurts)
		var width := l.current_width(i) / unit
		var tint := Color(1, 1, 1, l.alpha[i] / float(BulletManager.OPAQUE) * Ghosts.opacity(l.age[i], l.ghost[i]) / 256.0)
		var warning := false

		if l.kind[i] == LaserManager.Kind.FIXED:
			var age := l.age[i]
			var warn := l.warn[i]
			var active := l.active[i]
			if age < warn:
				# Warning line: thin and see-through
				width = WARNING_WIDTH
				tint.a *= WARNING_ALPHA
				warning = true
			elif age >= warn + active:
				# Fading out: thinner and more transparent
				var fade := l.fade_frames[i]
				var t := float(age - warn - active) / fade if fade > 0 else 1.0
				width *= 1.0 - t
				tint.a *= 1.0 - t
			elif age < warn + l.grow_frames[i]:
				# Widening from the warning line: never thinner than the line was
				width = maxf(width, WARNING_WIDTH)
		if width <= 0.0:
			continue

		# The sheet, and the cell's parts for this color
		var s := sheet_index(width)
		var cell := float(sheet(s).get_width()) / ECLNames.BulletColors.size()
		var x := l.color[i] * cell + 0.5     # half a pixel in: no bleeding from the neighbors
		var w := cell - 1.0
		var top_cap := Rect2(x, cell / 2.0, w, cell / 2.0)
		var body := Rect2(x, cell, w, cell)
		var bottom_cap := Rect2(x, cell * 2.0, w, cell / 2.0)
		var out := batches[s * 2 + (1 if warning else 0)]

		if l.has_points(i):
			var count := mini(l.point_count[i], LaserState.MAX_POINTS)
			if count < 2:
				continue
			# The points, head (0) to tail, read straight from the ring buffer
			curve.resize(count)
			var base := i * LaserState.MAX_POINTS
			var head := l.point_head[i]
			for k in count:
				var index := base + (head - k + LaserState.MAX_POINTS) % LaserState.MAX_POINTS
				curve[k] = Vector2(l.points_x[index], l.points_y[index]) / unit
			if l.kind[i] == LaserManager.Kind.FOLDED:
				add_folds(out, body, width, tint)
				var last := curve.size() - 1
				if last > 0:   # (the caps as on a straight laser)
					add_cap(out, top_cap, false, curve[last], curve[last] - curve[last - 1], width, tint)
					add_cap(out, bottom_cap, true, curve[0], curve[0] - curve[1], width, tint)
				continue
			add_strip(out, body, width, tint)
			# Caps: past the head (point 0) and past the tail
			add_cap(out, top_cap, false, curve[0], curve[0] - curve[1], width, tint)
			add_cap(out, bottom_cap, true, curve[count - 1], curve[count - 1] - curve[count - 2], width, tint)
		else:
			var a := Vector2(l.x_pos[i], l.y_pos[i]) / unit
			var b := Vector2(l.end_point(i)) / unit
			if a.is_equal_approx(b):
				continue
			if warning:
				# Just a thin line: one row stretched is enough
				add_line(out, Rect2(x, cell * 1.5 - 0.25, w, 0.5), a, b, width, tint)
				continue
			add_body(out, body, a, b, width, tint)
			add_cap(out, top_cap, false, b, b - a, width, tint)
			add_cap(out, bottom_cap, true, a, a - b, width, tint)

# Adds the body of the curvy laser in `curve` as one strip: two vertices per
# point, UV.y = 2 + the position along the body pattern (in pattern lengths,
# growing from the tail toward the head). The shaders wrap it (LASER_WRAP)
func add_strip(out: Batch, src: Rect2, width: float, tint: Color) -> void:
	var count := curve.size()
	var tile := maxf(width * src.size.y / src.size.x, 1.0)
	var u0 := src.position.x * out.inv_size.x
	var u1 := src.end.x * out.inv_size.x
	var half := width / 2.0
	var base := out.points.size()
	out.points.resize(base + count * 2)
	out.uvs.resize(base + count * 2)
	var along := Vector2.UP
	var v := 2.0
	var k := count - 1
	while k >= 0:
		var p := curve[k]
		if k < count - 1 and not is_gap(p, curve[k + 1]):
			v += p.distance_to(curve[k + 1]) / tile
		# Toward the head, averaged over the point's two segments
		var before := maxi(k - 1, 0)
		var after := mini(k + 1, count - 1)
		if is_gap(curve[before], p):
			before = k
		if is_gap(p, curve[after]):
			after = k
		var d := curve[before] - curve[after]
		if not d.is_zero_approx():
			along = d.normalized()
		var across := Vector2(-along.y, along.x) * half
		out.points[base + k * 2] = p + across
		out.points[base + k * 2 + 1] = p - across
		out.uvs[base + k * 2] = Vector2(u0, v)
		out.uvs[base + k * 2 + 1] = Vector2(u1, v)
		k -= 1
	for n in count * 2:
		out.colors.append(tint)
	for n in count - 1:
		if is_gap(curve[n], curve[n + 1]):
			continue
		var o := base + n * 2
		out.indices.append_array([o, o + 1, o + 3, o, o + 3, o + 2])

# Test for a laser that went around the field between two points (LaserState.is_gap)
static func is_gap(a: Vector2, b: Vector2) -> bool:
	return absf(b.x - a.x) > GameBoard.FIELD_WIDTH / (2.0 * GameBoard.UNIT) or absf(b.y - a.y) > GameBoard.FIELD_HEIGHT / (2.0 * GameBoard.UNIT)

const SHARPEST_JOIN := 0.25   # 1 + cos of the turn: under this, a corner is too sharp to join its two sides

# Adds the body of the bounced laser in `curve`: a band per segment, cut at
# the corners so that they join with the same width all along
func add_folds(out: Batch, src: Rect2, width: float, tint: Color) -> void:
	# Points on top of each other have no direction
	var kept := 1
	for k in range(1, curve.size()):
		if curve[k].distance_to(curve[kept - 1]) > 0.01:
			curve[kept] = curve[k]
			kept += 1
	curve.resize(kept)
	var tile := maxf(width * src.size.y / src.size.x, 1.0)
	var u0 := src.position.x * out.inv_size.x
	var u1 := src.end.x * out.inv_size.x
	var half := width / 2.0
	var v := 2.0
	for k in range(kept - 2, -1, -1):
		var tail := curve[k + 1]
		var head := curve[k]
		var length := head.distance_to(tail)
		var along := (head - tail) / length
		var tail_side := Vector2(-along.y, along.x)
		var head_side := tail_side
		if k + 2 < kept:
			tail_side = join_side(along, length, curve[k + 1] - curve[k + 2], half)
		if k > 0:
			head_side = join_side(along, length, curve[k - 1] - curve[k], half)
		var o := out.points.size()
		var tail_shift := tail_side.dot(along) * half / tile
		var head_shift := head_side.dot(along) * half / tile
		var end := v + length / tile
		out.points.append(tail + tail_side * half)
		out.points.append(tail - tail_side * half)
		out.points.append(head - head_side * half)
		out.points.append(head + head_side * half)
		out.uvs.append(Vector2(u0, v + tail_shift))
		out.uvs.append(Vector2(u1, v - tail_shift))
		out.uvs.append(Vector2(u1, end - head_shift))
		out.uvs.append(Vector2(u0, end + head_shift))
		for n in 4:
			out.colors.append(tint)
		out.indices.append_array([o, o + 1, o + 2, o, o + 2, o + 3])
		v = end

# Which way a segment's end is cut (its left side, for half a width of 1), next
# to a segment going along `other`. Straight across if they can't join
static func join_side(along: Vector2, length: float, other: Vector2, half: float) -> Vector2:
	var side := Vector2(-along.y, along.x)
	var other_length := other.length()
	var other_along := other / other_length
	var turn := 1.0 + along.dot(other_along)
	if turn < SHARPEST_JOIN:
		return side
	var joined := (side + Vector2(-other_along.y, other_along.x)) / turn
	if absf(joined.dot(along)) * half > minf(length, other_length):
		return side
	return joined

# Adds a straight laser's body from a to b: the body texels repeated along it
static func add_body(out: Batch, src: Rect2, a: Vector2, b: Vector2, width: float, tint: Color) -> void:
	var length := a.distance_to(b)
	if length <= 0.0:
		return
	var tile := maxf(width * src.size.y / src.size.x, 1.0)
	# Across (texel x) and along from b toward a (texel y)
	var along := (a - b) / length
	var across := Vector2(-along.y, along.x) * (width / 2.0)
	var done := 0.0
	while done < length:
		var phase := fmod(done, tile)
		if tile - phase < 0.01:   # float rounding: we're at the start of the next copy
			phase = 0.0
		var piece := minf(tile - phase, length - done)
		var part := Rect2(src.position.x, src.position.y + phase / tile * src.size.y, src.size.x, piece / tile * src.size.y)
		var p := b + along * done
		var q := p + along * piece
		out.quad(p + across, p - across, q - across, q + across, part, tint)
		done += piece

# Adds a warning line
static func add_line(out: Batch, src: Rect2, a: Vector2, b: Vector2, width: float, tint: Color) -> void:
	var along := (a - b).normalized()
	var across := Vector2(-along.y, along.x) * (width / 2.0)
	out.quad(b + across, b - across, a - across, a + across, src, tint)

# Adds a laser's end at `at`, sticking out along `outward`
static func add_cap(out: Batch, src: Rect2, is_bottom: bool, at: Vector2, outward: Vector2, width: float, tint: Color) -> void:
	if outward.is_zero_approx():
		return
	var forward := outward.normalized() * (width / 2.0)
	var across := Vector2(-forward.y, forward.x)
	if is_bottom:
		# The texels' top row at the laser, the bottom row past the end
		out.quad(at + across, at - across, at + forward - across, at + forward + across, src, tint)
	else:
		# The texels' top row past the end, the bottom row at the laser
		out.quad(at + forward - across, at + forward + across, at + across, at - across, src, tint)

# Draws a whole straight laser (the boss bar)
# The canvas item needs a linear texture filter and the body material
static func draw_straight(canvas: CanvasItem, color: int, a: Vector2, b: Vector2, width: float, tint: Color) -> void:
	var texture := BulletCatalog.laser_sheet(width)
	var cell := float(texture.get_width()) / ECLNames.BulletColors.size()
	var x := color * cell + 0.5
	var w := cell - 1.0
	var out := Batch.new()
	out.inv_size = Vector2.ONE / texture.get_size()
	add_body(out, Rect2(x, cell, w, cell), a, b, width, tint)
	add_cap(out, Rect2(x, cell / 2.0, w, cell / 2.0), false, b, b - a, width, tint)
	add_cap(out, Rect2(x, cell * 2.0, w, cell / 2.0), true, a, a - b, width, tint)
	out.draw(canvas, texture)

const RING_PIECES := 96
const RING_START := -PI / 2   # a ring starts at its top
const RING_STEP := TAU / RING_PIECES
const MAX_RINGS := 32
static var ring_indices := PackedInt32Array()   # the triangles of a whole ring
static var rings := {}        # color, radius, width -> the whole ring around (0, 0): [points, uvs]

# Draws a part of a ring as a laser, between two angles (radians, from
# RING_START and clockwise). Its ends are flat. Same filtering and material as
# draw_straight. The whole ring is kept, and only its two ends are worked out
static func draw_ring(canvas: CanvasItem, color: int, center: Vector2, radius: float, from: float, to: float, width: float) -> void:
	if to <= from:
		return
	var key := Vector3(color, radius, width)
	if not rings.has(key):
		if rings.size() >= MAX_RINGS:
			rings.clear()
		rings[key] = make_ring(color, radius, width)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	add_ring_edge(points, uvs, color, radius, width, from)
	var first := ceili((from - RING_START) / RING_STEP)
	var last := mini(floori((to - RING_START) / RING_STEP), RING_PIECES)
	if first <= last:
		points.append_array(rings[key][0].slice(first * 2, last * 2 + 2))
		uvs.append_array(rings[key][1].slice(first * 2, last * 2 + 2))
	add_ring_edge(points, uvs, color, radius, width, to)
	@warning_ignore("integer_division")
	var indices := ring_indices.slice(0, (points.size() / 2 - 1) * 6)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, Transform2D(0.0, center) * points,
			PackedColorArray([Color.WHITE]), uvs, PackedInt32Array(), PackedFloat32Array(), BulletCatalog.laser_sheet(width).get_rid())

# A whole ring: its points and their places on the laser sheet
static func make_ring(color: int, radius: float, width: float) -> Array:
	if ring_indices.is_empty():
		for k in RING_PIECES + 2:   # and the two ends
			ring_indices.append_array([k * 2, k * 2 + 1, k * 2 + 3, k * 2, k * 2 + 3, k * 2 + 2])
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for k in RING_PIECES + 1:
		add_ring_edge(points, uvs, color, radius, width, RING_START + k * RING_STEP)
	return [points, uvs]

# Adds the two points across a ring at an angle, outer first
static func add_ring_edge(points: PackedVector2Array, uvs: PackedVector2Array, color: int, radius: float, width: float, angle: float) -> void:
	var texture := BulletCatalog.laser_sheet(width)
	var cell := float(texture.get_width()) / ECLNames.BulletColors.size()
	var v := 2.0 + (angle - RING_START) * radius / width   # the body pattern, wrapped by the shader (add_strip)
	var outward := Vector2.from_angle(angle)
	points.append(outward * (radius + width / 2.0))
	points.append(outward * (radius - width / 2.0))
	uvs.append(Vector2((color * cell + 0.5) / texture.get_width(), v))
	uvs.append(Vector2(((color + 1) * cell - 0.5) / texture.get_width(), v))

# Laser body material (antialias on: smooth, off: plain)
static func body_material() -> Material:
	return SpriteShaders.material(SpriteShaders.LASER_BODY if RenderSettings.shared.antialias else SpriteShaders.LASER_PLAIN)
