extends RefCounted
class_name BulletRenderer

# ---------------------------------------------------------------------------
# Draws a BulletManager's bullets with MultiMeshes: every frame, each bullet
# writes one record (transform, opacity, sheet cell, sprite boxes) into a
# buffer, and the GPU draws them all in one call per sheet.
#
# It makes six nodes, which FieldRenderer places in its layers:
#   body_nodes   the 64x64, 32x32 and 16x16 sheets (small bullets on top): whole sprites
#   core_nodes   the same bullets again, white parts and the light around them (merged cores)
# The core nodes share the body nodes' MultiMeshes: no extra CPU work.
# Shaders: SpriteShaders. Settings: RenderSettings.
#
#   var bullet_renderer := BulletRenderer.new(bullet_manager)
#   ...every frame, after stepping the game: bullet_renderer.draw()
# ---------------------------------------------------------------------------

const SPRITE_OFFSET := TAU / 4
# Spawn effect starts at twice the size (same in C++)
const SPAWN_SCALE := 2.0

# Floats per bullet in the buffer
const RECORD := 16

# Rotation tables
static var ROT_COS: PackedFloat32Array
static var ROT_SIN: PackedFloat32Array
# Top-left UV of each type/color cell. Index: type * COLOR_COUNT + color
static var CELL_U: PackedFloat32Array
static var CELL_V: PackedFloat32Array
# Part of each cell the sprite uses
static var CELL_BOX: PackedFloat32Array
static var tables_version := 0   # the BulletCatalog.version they were made for
static var COLOR_COUNT: int = ECLNames.BulletColors.size()

var bullets: BulletManager
var body_nodes: Array[MultiMeshInstance2D] = []
var core_nodes: Array[MultiMeshInstance2D] = []
# The records, one buffer per sheet (filled by BulletCore.fill_multimesh, in
# C++, or by fill_buffers below)
var buffer_big := PackedFloat32Array()
var buffer_small := PackedFloat32Array()
var buffer_huge := PackedFloat32Array()
const SMALLEST_UPLOAD := 256   # records
var use_core := BulletManager.HAS_CORE   # fill them with BulletCore (C++)

# The player's focus hitbox, drawn as one more 16x16 bullet after all the
# others (set every frame with set_marker): it sits over the bullets and its
# white core merges with theirs. Drawing only, never game state
var marker_on := false
var marker_pos := Vector2.ZERO   # px on the field
var marker_scale := 1.0
var marker_cell := 0

# Makes the bullet drawing nodes
func _init(p_bullets: BulletManager) -> void:
	bullets = p_bullets
	if tables_version != BulletCatalog.version:
		build_tables()
	body_nodes.append(make_body_node(BulletCatalog.CELL_64))
	body_nodes.append(make_body_node(BulletCatalog.CELL_32))
	body_nodes.append(make_body_node(BulletCatalog.CELL_16))
	for body in body_nodes:
		core_nodes.append(make_core_node(body))
	buffer_big.resize(GameBoard.MAX_BULLETS * RECORD)
	buffer_small.resize(GameBoard.MAX_BULLETS * RECORD)
	buffer_huge.resize(GameBoard.MAX_BULLETS * RECORD)
	RenderSettings.shared.changed.connect(apply_settings)
	apply_settings()

# Applies the render settings
func apply_settings() -> void:
	var settings := RenderSettings.shared
	var filter := CanvasItem.TEXTURE_FILTER_LINEAR if settings.antialias else CanvasItem.TEXTURE_FILTER_NEAREST
	for node in body_nodes + core_nodes:
		node.texture_filter = filter
	for node in core_nodes:
		node.visible = settings.merged_cores
	for i in body_nodes.size():
		var cell: int = [BulletCatalog.CELL_64, BulletCatalog.CELL_32, BulletCatalog.CELL_16][i]
		for node in [body_nodes[i], core_nodes[i]]:
			node.texture = SoftSheets.get_sheet(cell) if settings.antialias else BulletCatalog.get_sheet(cell)
			(node.material as ShaderMaterial).set_shader_parameter("antialias", settings.antialias)

# Builds the rotation and cell tables
static func build_tables() -> void:
	tables_version = BulletCatalog.version
	ROT_COS.resize(GameBoard.ANGLE_UNIT)
	ROT_SIN.resize(GameBoard.ANGLE_UNIT)
	for a in GameBoard.ANGLE_UNIT:
		var r := a * TAU / GameBoard.ANGLE_UNIT + SPRITE_OFFSET
		ROT_COS[a] = cos(r)
		ROT_SIN[a] = sin(r)
	var type_count := BulletCatalog.CELL.size()
	CELL_U.resize(type_count * COLOR_COUNT)
	CELL_V.resize(type_count * COLOR_COUNT)
	for type in type_count:
		var sheet := BulletCatalog.get_texture(type).get_size()
		for color in COLOR_COUNT:
			var region := BulletCatalog.get_region(type, color)
			CELL_U[type * COLOR_COUNT + color] = region.position.x / sheet.x
			CELL_V[type * COLOR_COUNT + color] = region.position.y / sheet.y
	measure_boxes(type_count)

# Measures each sprite's size on the sheets, and a texel more for its smooth edge
static func measure_boxes(type_count: int) -> void:
	CELL_BOX.resize(type_count * COLOR_COUNT * 4)
	var images := {}
	for type in type_count:
		var texture := BulletCatalog.get_texture(type)
		if not images.has(texture):
			var image := texture.get_image()
			if image.is_compressed():
				image.decompress()
			images[texture] = image
		var image: Image = images[texture]
		for color in COLOR_COUNT:
			var region := Rect2i(BulletCatalog.get_region(type, color))
			var half := region.size / 2.0
			var body := Vector2.ZERO
			var core := Vector2.ZERO   # with the ring around it
			var has_core := false
			for y in region.size.y:
				for x in region.size.x:
					var c := image.get_pixel(region.position.x + x, region.position.y + y)
					if c.a <= 0.0:
						continue
					# Distance from the cell's center to this texel's far edge
					var reach := Vector2(maxf(absf(x - half.x), absf(x + 1 - half.x)), maxf(absf(y - half.y), absf(y + 1 - half.y)))
					body = body.max(reach)
					var whiteness := minf(c.r, minf(c.g, c.b))
					has_core = has_core or whiteness >= SpriteShaders.CORE_THRESHOLD - SpriteShaders.CORE_SOFTNESS
					if whiteness >= SpriteShaders.CORE_RING:
						core = core.max(reach)
			if not has_core:
				core = Vector2.ZERO   # only colors: nothing to merge
			var i := (type * COLOR_COUNT + color) * 4
			CELL_BOX[i] = (body.x + 1.0) / half.x if body.x > 0.0 else 0.0
			CELL_BOX[i + 1] = (body.y + 1.0) / half.y if body.y > 0.0 else 0.0
			CELL_BOX[i + 2] = (core.x + 1.0) / half.x if core.x > 0.0 else 0.0
			CELL_BOX[i + 3] = (core.y + 1.0) / half.y if core.y > 0.0 else 0.0

# Where the middle of each row's type is on a sheet (BulletCatalog.MIDDLES)
static func middles_of(cell: int) -> PackedVector2Array:
	var middles := PackedVector2Array()
	middles.resize(SpriteShaders.MAX_ROWS)
	for type: int in BulletCatalog.MIDDLES:
		if BulletCatalog.CELL[type] == cell:
			middles[BulletCatalog.ROW[type]] = BulletCatalog.MIDDLES[type]
	return middles

# Node drawing one sheet
func make_body_node(cell: int) -> MultiMeshInstance2D:
	var sheet := BulletCatalog.get_sheet(cell)
	var h := cell / 2.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var quad := ArrayMesh.new()
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D   # these three must be set
	mm.use_colors = true                           # before instance_count
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = SMALLEST_UPLOAD   # it follows the number of bullets (upload)
	mm.visible_instance_count = 0
	# A fixed bounding box, covering the field with room to spare. Without it,
	# Godot recomputes the box from all the slots every time the buffer
	# is replaced (every frame), which cost several milliseconds of CPU time.
	mm.custom_aabb = AABB(Vector3(-100000, -100000, -1), Vector3(200000, 200000, 2))

	var material := SpriteShaders.material(SpriteShaders.BULLET_BODY)
	material.set_shader_parameter("cell_uv", Vector2(cell, cell) / sheet.get_size())
	material.set_shader_parameter("middles", middles_of(cell))

	var node := MultiMeshInstance2D.new()
	node.multimesh = mm
	node.texture = sheet
	node.material = material
	return node

# Node drawing the white cores
func make_core_node(body: MultiMeshInstance2D) -> MultiMeshInstance2D:
	var material := SpriteShaders.material(SpriteShaders.BULLET_CORE)
	material.set_shader_parameter("cell_uv", (body.material as ShaderMaterial).get_shader_parameter("cell_uv"))
	material.set_shader_parameter("middles", (body.material as ShaderMaterial).get_shader_parameter("middles"))
	var node := MultiMeshInstance2D.new()
	node.multimesh = body.multimesh
	node.texture = body.texture
	node.material = material
	return node

# Draws the bullets
func draw() -> void:
	var counts: Vector3i   # records of the 32x32, the 16x16 and the 64x64 bullets
	# An old BulletCore (before version 2) doesn't draw spawn effects: once a
	# bullet was fired with one, draw in GDScript (slower) until the .dll is rebuilt
	var core_can_draw := BulletManager.CORE_VERSION >= BulletManager.CORE_SPAWN_EFFECT or not bullets.spawn_effects_used
	if use_core and BulletManager.HAS_CORE and core_can_draw:
		counts = ClassDB.class_call_static(&"BulletCore", &"fill_multimesh", self, bullets, ROT_COS, ROT_SIN, CELL_U, CELL_V, CELL_BOX, BulletManager.CORE_CONSTANTS)
	else:
		counts = fill_buffers()
	counts = fill_fades(counts)
	counts = fill_marker(counts)
	upload(body_nodes[0].multimesh, buffer_huge, counts.z)
	upload(body_nodes[1].multimesh, buffer_big, counts.x)
	upload(body_nodes[2].multimesh, buffer_small, counts.y)

# Sends a sheet's first `count` records to the graphics card. A buffer is sent
# whole, so its size follows the number of bullets: all MAX_BULLETS records
# would be 1 MB per sheet every frame
static func upload(mm: MultiMesh, buffer: PackedFloat32Array, count: int) -> void:
	if count > 0:
		var size := fit_size(mm.instance_count, count)
		if size != mm.instance_count:
			mm.visible_instance_count = 0
			mm.instance_count = size
		RenderingServer.multimesh_set_buffer(mm.get_rid(), buffer.slice(0, size * RECORD))
	mm.visible_instance_count = count

# How many records to send for `count` bullets: it doubles when there are too
# many, and halves when they'd fit in a quarter (not each time a few come or go)
@warning_ignore("integer_division")
static func fit_size(size: int, count: int) -> int:
	while size < count:
		size *= 2
	while size > SMALLEST_UPLOAD and count * 4 <= size:
		size /= 2
	return mini(size, GameBoard.MAX_BULLETS)

# Shows the marker at `pos` (px): bullet `type` / `color`, scaled by `scale`
func set_marker(on: bool, pos: Vector2 = Vector2.ZERO, type: int = 0, color: int = 0, scale: float = 1.0) -> void:
	marker_on = on
	marker_pos = pos
	marker_cell = type * COLOR_COUNT + color
	marker_scale = scale

# Adds the marker after the bullets (a 16x16 type: the small sheet)
func fill_marker(counts: Vector3i) -> Vector3i:
	if not marker_on or counts.y >= GameBoard.MAX_BULLETS:
		return counts
	var buf := buffer_small   # taken out while written (see fill_fades_gd)
	buffer_small = PackedFloat32Array()
	var o := counts.y * RECORD
	var cell := marker_cell
	buf[o] = marker_scale
	buf[o + 1] = 0.0
	buf[o + 3] = marker_pos.x
	buf[o + 4] = 0.0
	buf[o + 5] = marker_scale
	buf[o + 7] = marker_pos.y
	buf[o + 8] = CELL_BOX[cell * 4]
	buf[o + 9] = CELL_BOX[cell * 4 + 1]
	buf[o + 10] = 1.0
	buf[o + 11] = 1.0
	buf[o + 12] = CELL_U[cell]
	buf[o + 13] = CELL_V[cell]
	buf[o + 14] = CELL_BOX[cell * 4 + 2]
	buf[o + 15] = CELL_BOX[cell * 4 + 3]
	buffer_small = buf
	return Vector3i(counts.x, counts.y + 1, counts.z)

# Draws the fades, in C++ or GDScript
func fill_fades(counts: Vector3i) -> Vector3i:
	if use_core and BulletManager.CORE_VERSION >= BulletManager.CORE_POOLS:
		return ClassDB.class_call_static(&"BulletCore", &"fill_fades", self, bullets.fades, counts, ROT_COS, ROT_SIN, CELL_U, CELL_V, CELL_BOX, BulletManager.CORE_CONSTANTS)
	return fill_fades_gd(counts)

# (GDSCRIPT TWIN) Draws the fades
func fill_fades_gd(counts: Vector3i) -> Vector3i:
	var f := bullets.fades
	if f.is_used.find(1) == -1:
		return counts
	var big_buf := buffer_big
	var small_buf := buffer_small
	var huge_buf := buffer_huge
	buffer_big = PackedFloat32Array()
	buffer_small = PackedFloat32Array()
	buffer_huge = PackedFloat32Array()
	var unit := float(GameBoard.UNIT)
	var big_count := counts.x
	var small_count := counts.y
	var huge_count := counts.z
	var i := -1
	while true:
		i = f.is_used.find(1, i + 1)
		if i == -1:
			break
		var t := float(f.left[i]) / f.total[i]   # 1 at the start, toward 0 at the end
		var k := f.scale[i] / float(BulletManager.NORMAL_SCALE) * (1.0 + (SPAWN_SCALE - 1.0) * (1.0 - t))
		var c := ROT_COS[f.rot[i]] * k
		var s := ROT_SIN[f.rot[i]] * k
		if f.type[i] < 0 or f.type[i] >= BulletCatalog.CELL.size() or f.color[i] < 0 or f.color[i] >= COLOR_COUNT or f.total[i] <= 0:
			continue   # nothing sensible to draw
		var cell := f.type[i] * COLOR_COUNT + f.color[i]
		var x := f.x_pos[i] / unit
		var y := f.y_pos[i] / unit
		var opacity := f.alpha[i] / float(BulletManager.OPAQUE) * t
		# (written straight into its buffer: a packed array copied into
		# another variable would be copied on its first write)
		if BulletCatalog.CELL[f.type[i]] == BulletCatalog.CELL_64:
			if huge_count >= GameBoard.MAX_BULLETS:
				continue
			var o := huge_count * RECORD
			huge_count += 1
			huge_buf[o] = c
			huge_buf[o + 1] = -s
			huge_buf[o + 3] = x
			huge_buf[o + 4] = s
			huge_buf[o + 5] = c
			huge_buf[o + 7] = y
			huge_buf[o + 8] = CELL_BOX[cell * 4]
			huge_buf[o + 9] = CELL_BOX[cell * 4 + 1]
			huge_buf[o + 10] = 1.0
			huge_buf[o + 11] = opacity
			huge_buf[o + 12] = CELL_U[cell]
			huge_buf[o + 13] = CELL_V[cell]
			huge_buf[o + 14] = CELL_BOX[cell * 4 + 2]
			huge_buf[o + 15] = CELL_BOX[cell * 4 + 3]
		elif BulletCatalog.CELL[f.type[i]] == BulletCatalog.CELL_32:
			if big_count >= GameBoard.MAX_BULLETS:
				continue
			var o := big_count * RECORD
			big_count += 1
			big_buf[o] = c
			big_buf[o + 1] = -s
			big_buf[o + 3] = x
			big_buf[o + 4] = s
			big_buf[o + 5] = c
			big_buf[o + 7] = y
			big_buf[o + 8] = CELL_BOX[cell * 4]
			big_buf[o + 9] = CELL_BOX[cell * 4 + 1]
			big_buf[o + 10] = 1.0
			big_buf[o + 11] = opacity
			big_buf[o + 12] = CELL_U[cell]
			big_buf[o + 13] = CELL_V[cell]
			big_buf[o + 14] = CELL_BOX[cell * 4 + 2]
			big_buf[o + 15] = CELL_BOX[cell * 4 + 3]
		else:
			if small_count >= GameBoard.MAX_BULLETS:
				continue
			var o := small_count * RECORD
			small_count += 1
			small_buf[o] = c
			small_buf[o + 1] = -s
			small_buf[o + 3] = x
			small_buf[o + 4] = s
			small_buf[o + 5] = c
			small_buf[o + 7] = y
			small_buf[o + 8] = CELL_BOX[cell * 4]
			small_buf[o + 9] = CELL_BOX[cell * 4 + 1]
			small_buf[o + 10] = 1.0
			small_buf[o + 11] = opacity
			small_buf[o + 12] = CELL_U[cell]
			small_buf[o + 13] = CELL_V[cell]
			small_buf[o + 14] = CELL_BOX[cell * 4 + 2]
			small_buf[o + 15] = CELL_BOX[cell * 4 + 3]
	buffer_big = big_buf
	buffer_small = small_buf
	buffer_huge = huge_buf
	return Vector3i(big_count, small_count, huge_count)

# (GDSCRIPT TWIN) Fills the bullet buffers
func fill_buffers() -> Vector3i:
	var b := bullets
	# Take the buffers out of the members while filling them: a packed array
	# that is referenced twice gets copied on its first write.
	var big_buf := buffer_big
	var small_buf := buffer_small
	var huge_buf := buffer_huge
	buffer_big = PackedFloat32Array()
	buffer_small = PackedFloat32Array()
	buffer_huge = PackedFloat32Array()

	var cells := BulletCatalog.CELL
	var color_count := COLOR_COUNT
	var type_count := BulletCatalog.CELL.size()
	var cell_u := CELL_U
	var cell_v := CELL_V
	var cell_box := CELL_BOX
	var rot_cos := ROT_COS
	var rot_sin := ROT_SIN
	var unit := float(GameBoard.UNIT)
	var normal_scale := float(BulletManager.NORMAL_SCALE)
	var opaque := float(BulletManager.OPAQUE)
	var gravity_shift := float(BulletManager.GRAVITY_SHIFT)
	var big_count := 0
	var small_count := 0
	var huge_count := 0

	var used := b.is_used
	var i := -1
	while true:
		i = used.find(1, i + 1)   # next live bullet (skips free slots natively)
		if i == -1:
			break
		if b.alpha[i] <= 0:
			continue   # invisible (it still hits)

		# Rotation: cos / sin of the sprite angle, from the tables
		var c := 1.0
		var s := 0.0
		match b.rot_mode[i]:
			ECLNames.Rotation.AIMED:
				if b.gvx[i] == 0 and b.gvy[i] == 0:
					var a: int = b.angle[i] & GameBoard.ANGLE_MASK
					c = rot_cos[a]
					s = rot_sin[a]
				else:
					# Gravity bends the path: face the real movement
					var r := atan2(b.dy[i] + b.gvy[i] / gravity_shift, b.dx[i] + b.gvx[i] / gravity_shift) + SPRITE_OFFSET
					c = cos(r)
					s = sin(r)
			ECLNames.Rotation.FIXED:
				var a: int = b.rot_value[i] & GameBoard.ANGLE_MASK
				c = rot_cos[a]
				s = rot_sin[a]
			ECLNames.Rotation.SPIN:
				var a: int = (b.rot_value[i] * b.age[i] - GameBoard.QUARTER_TURN) & GameBoard.ANGLE_MASK   # minus a quarter turn: no sprite offset
				c = rot_cos[a]
				s = rot_sin[a]
			ECLNames.Rotation.SPIN_R:
				var a: int = (-b.rot_value[i] * b.age[i] - GameBoard.QUARTER_TURN) & GameBoard.ANGLE_MASK
				c = rot_cos[a]
				s = rot_sin[a]

		var k := b.scale[i] / normal_scale
		var opacity := b.alpha[i] / opaque
		var core := 1.0
		if b.spawn_frames[i] >= Ghosts.GHOST:
			opacity *= Ghosts.opacity(b.age[i], b.spawn_frames[i]) / 256.0
			core -= Ghosts.share(b.age[i], b.spawn_frames[i]) / 256.0   # a ghost has no white core
		elif b.age[i] < b.spawn_frames[i]:
			# Spawn effect: from SPAWN_SCALE times the size, invisible, to normal
			var t := float(b.age[i]) / b.spawn_frames[i]
			k *= 1.0 + (SPAWN_SCALE - 1.0) * (1.0 - t)
			opacity *= t
		c *= k
		s *= k
		var type: int = b.type[i]
		if type < 0 or type >= type_count or b.color[i] < 0 or b.color[i] >= color_count:
			continue   # not a real type or color (from an expression): nothing to draw
		var cell := type * color_count + b.color[i]

		var o: int
		if cells[type] == BulletCatalog.CELL_64:
			o = huge_count * RECORD
			huge_count += 1
			huge_buf[o] = c
			huge_buf[o + 1] = -s
			huge_buf[o + 3] = b.x_pos[i] / unit
			huge_buf[o + 4] = s
			huge_buf[o + 5] = c
			huge_buf[o + 7] = b.y_pos[i] / unit
			huge_buf[o + 8] = cell_box[cell * 4]
			huge_buf[o + 9] = cell_box[cell * 4 + 1]
			huge_buf[o + 10] = core
			huge_buf[o + 11] = opacity
			huge_buf[o + 12] = cell_u[cell]
			huge_buf[o + 13] = cell_v[cell]
			huge_buf[o + 14] = cell_box[cell * 4 + 2]
			huge_buf[o + 15] = cell_box[cell * 4 + 3]
		elif cells[type] == BulletCatalog.CELL_32:
			o = big_count * RECORD
			big_count += 1
			big_buf[o] = c
			big_buf[o + 1] = -s
			big_buf[o + 3] = b.x_pos[i] / unit
			big_buf[o + 4] = s
			big_buf[o + 5] = c
			big_buf[o + 7] = b.y_pos[i] / unit
			big_buf[o + 8] = cell_box[cell * 4]
			big_buf[o + 9] = cell_box[cell * 4 + 1]
			big_buf[o + 10] = core
			big_buf[o + 11] = opacity
			big_buf[o + 12] = cell_u[cell]
			big_buf[o + 13] = cell_v[cell]
			big_buf[o + 14] = cell_box[cell * 4 + 2]
			big_buf[o + 15] = cell_box[cell * 4 + 3]
		else:
			o = small_count * RECORD
			small_count += 1
			small_buf[o] = c
			small_buf[o + 1] = -s
			small_buf[o + 3] = b.x_pos[i] / unit
			small_buf[o + 4] = s
			small_buf[o + 5] = c
			small_buf[o + 7] = b.y_pos[i] / unit
			small_buf[o + 8] = cell_box[cell * 4]
			small_buf[o + 9] = cell_box[cell * 4 + 1]
			small_buf[o + 10] = core
			small_buf[o + 11] = opacity
			small_buf[o + 12] = cell_u[cell]
			small_buf[o + 13] = cell_v[cell]
			small_buf[o + 14] = cell_box[cell * 4 + 2]
			small_buf[o + 15] = cell_box[cell * 4 + 3]

	buffer_big = big_buf
	buffer_small = small_buf
	buffer_huge = huge_buf
	return Vector3i(big_count, small_count, huge_count)
