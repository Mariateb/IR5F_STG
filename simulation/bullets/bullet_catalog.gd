extends RefCounted
class_name BulletCatalog

# ---------------------------------------------------------------------------
# Every bullet type and laser sheet, in one place: which sheet it is drawn
# from, where, and its default hitbox. The built-in types (TYPES), then the
# project's own, from the "bullets" of assets/assets.json (AssetList): those
# need no code, build() gives them a row under the built-in ones.
#
# Bullet sheets: one row per type, one column per color (ECLNames.BulletColors
# order), cells of CELL_16, CELL_32 or CELL_64 px.
#
# Adding a built-in bullet type:
#   1. its name in ECLNames.BulletTypes (the 16x16 types, then the
#      32x32, then the 64x64 ones: checked at startup)
#   2. its line in TYPES below: sheet, row, hitbox radius in px
#   3. its row on the sheet image (the sheet grows a row taller)
# Adding a color: its name in ECLNames.BulletColors, and a column on every
# bullet and laser sheet. Nothing else: the renderers read the sizes from here.
# ---------------------------------------------------------------------------

const SHEET_16: Texture2D = preload("res://assets/bullets/bullet_16.png")
const SHEET_32: Texture2D = preload("res://assets/bullets/bullet_32.png")
const SHEET_64: Texture2D = preload("res://assets/bullets/bullet_64.png")
const CELL_16 := 16
const CELL_32 := 32
const CELL_64 := 64

# Every bullet type: sheet, row, hitbox radius (px), and how far its picture goes
# from its middle (px; the tests measure it on the sheets), to bounce with its edge
const TYPES := [
	[16, 0, 2.4, 8.0],    # CRYSTAL
	[16, 1, 2.4, 8.0],    # GEMSTONE
	[16, 2, 4.0, 8.0],    # LASER
	[16, 3, 2.4, 8.0],    # ARROWHEAD
	[16, 4, 4.0, 8.0],    # RING
	[16, 5, 4.0, 8.0],    # ORB
	[16, 6, 2.4, 7.0],    # RICE
	[16, 7, 2.4, 8.0],    # INVERTED_RICE
	[16, 8, 2.4, 4.0],    # SMALL_ORB
	[16, 9, 2.8, 7.0],    # OFUDA
	[16, 10, 2.4, 8.0],   # KUNAI
	[16, 11, 2.4, 8.0],   # BULLET
	[16, 12, 4.0, 7.0],   # STAR
	[16, 13, 2.4, 7.0],   # DART
	[16, 14, 4.0, 8.0],   # COIN
	[16, 15, 2.4, 6.0],   # FLASH
	[32, 0, 8.5, 16.0],    # BIG_ORB
	[32, 1, 5.0, 14.0],    # BUTTERFLY    (its body)
	[32, 2, 2.4, 16.0],    # KNIFE        (its blade is 6 px wide)
	[32, 3, 10.0, 16.0],   # YIN_YANG
	[32, 4, 2.4, 15.0],    # ARROW        (thin like the kunai)
	[32, 5, 7.0, 15.0],    # HEART
	[32, 6, 4.0, 14.0],    # BIG_RICE
	[32, 7, 4.0, 24.0],    # QUAVER       (from its head: MIDDLES)
	[32, 8, 3.0, 14.0],    # REST
	[32, 9, 7.0, 14.0],    # BIG_STAR
	[32, 10, 4.0, 11.0],   # BIG_FLASH
	[64, 0, 20.0, 32.0],   # HUGE_ORB
	[64, 1, 8.0, 18.0],    # HUGE_FLASH   (36 px wide in its cell)
	[64, 2, 20.0, 32.0],   # HUGE_YIN_YANG
	[64, 3, 20.0, 31.0],   # HUGE_INVERTED_ORB
]

# The types whose middle, where the hitbox is, isn't the middle of their cell: how
# far it is from it (px). The bullet is there, and turns around it
const MIDDLES := { ECLNames.BulletTypes.QUAVER: Vector2(-0.5, 9.0) }   # the note's head

# The types that are a light: they fade out around their middle (SoftSheets)
const GLOWS := [ECLNames.BulletTypes.FLASH, ECLNames.BulletTypes.BIG_FLASH, ECLNames.BulletTypes.HUGE_FLASH]

# The first built-in types of the 32x32 and the 64x64 sheets
const FIRST_32 := ECLNames.BulletTypes.BIG_ORB
const FIRST_64 := ECLNames.BulletTypes.HUGE_ORB

# What a "tint" picture's mid-gray becomes: the colors of the sheets, in
# ECLNames.BulletColors order. Its black stays black, its white stays white
const TINTS := ["b463ac", "6ab5cf", "d34949", "7d6de0", "cfcf22", "399e40", "a0a0a0", "38adb9", "edab49", "c16ded"]

# Of every type, the project's own too (build), also given to BulletCore:
static var HITBOX := PackedInt32Array()   # default hitbox radius, in units
static var EDGE := PackedInt32Array()     # how far its picture goes from its middle, in units (BWL BOUNCE_EDGE)
static var CELL := PackedInt32Array()     # its sheet: CELL_16, CELL_32 or CELL_64
static var ROW := PackedInt32Array()      # its row on it
# The sheets with the project's own types on them, by cell size (get_sheet)
static var own_sheets := {}
# How many times the types were read: BulletRenderer measures them again then
static var version := 0

# The one of a type, also of one that doesn't exist (from an expression)
static func hitbox_of(type: int) -> int:
	return HITBOX[type] if type >= 0 and type < HITBOX.size() else BulletState.DEFAULT_RADIUS

# --- Lasers ------------------------------------------------------------------
# Laser sheets (16, 32 and 64 px wide): one column per color, the capsule
# pointing up (see LaserRenderer for the layout). The 64 sheet is optional.
const LASER_SHEET_16: Texture2D = preload("res://assets/lasers/laser_16.png")
const LASER_SHEET_32: Texture2D = preload("res://assets/lasers/laser_32.png")
const LASER_SHEET_64_PATH := "res://assets/lasers/laser_64.png"
static var LASER_SHEET_64: Texture2D = load(LASER_SHEET_64_PATH) if ResourceLoader.exists(LASER_SHEET_64_PATH) else null
const LASER_32_FROM := 24.0     # px: lasers this wide or wider use the 32 sheet
const LASER_64_FROM := 48.0     # px: lasers this wide or wider use the 64 sheet (if it exists)

# ---------------------------------------------------------------------------

# Fills the tables: the built-in types, then the project's own. AssetList calls
# it again once it has read them (which class Godot sets up first can change)
@warning_ignore("integer_division")
static func build() -> void:
	HITBOX.clear()
	EDGE.clear()
	CELL.clear()
	ROW.clear()
	own_sheets.clear()
	version += 1
	for type in TYPES:
		CELL.append(type[0])
		ROW.append(type[1])
		HITBOX.append(roundi(type[2] * GameBoard.UNIT))   # 2.4 px = 614 units
		EDGE.append(roundi(type[3] * GameBoard.UNIT))
	var own: Dictionary = AssetList.entries.get("bullets", {})
	var rows := { CELL_16: SHEET_16.get_height() / CELL_16, CELL_32: SHEET_32.get_height() / CELL_32, CELL_64: SHEET_64.get_height() / CELL_64 }
	for type in range(TYPES.size(), TYPES.size() + own.size()):
		var image := read_image(load(own[type].image))
		var cell := image.get_height()
		CELL.append(cell)
		ROW.append(rows[cell])
		rows[cell] += 1
		HITBOX.append(roundi(own[type].hitbox * GameBoard.UNIT))
		EDGE.append(roundi(measure_edge(image) * GameBoard.UNIT))
	BulletManager.CORE_CONSTANTS = BulletManager.make_constants()

# The pixels of a texture
static func read_image(texture: Texture2D) -> Image:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	return image

# How far a picture goes from the middle of its cells (as tall as wide), in px
static func measure_edge(image: Image) -> float:
	var cell := image.get_height()
	var far := 0.0
	for y in cell:
		for x in image.get_width():
			if image.get_pixel(x, y).a >= 0.25:
				far = maxf(far, maxf(absf(x % cell + 0.5 - cell / 2.0), absf(y + 0.5 - cell / 2.0)) + 0.5)
	return far

# What's wrong with a picture for a type of the project, "" if nothing
@warning_ignore("integer_division")
static func check_own(texture: Texture2D, hitbox: float, tint: bool) -> String:
	var size := Vector2i(texture.get_size())
	var colors := ECLNames.BulletColors.size()
	if not size.y in [CELL_16, CELL_32, CELL_64] or not size.x in [size.y, size.y * colors]:
		return "its image is %dx%d: it has to be 16, 32 or 64 tall, and as wide as tall (or %d times as wide, a picture for each color)" % [size.x, size.y, colors]
	if tint and size.x != size.y:
		return "a \"tint\" image is a single picture, in grays: it has %d" % colors
	if hitbox <= 0.0 or hitbox > size.y / 2.0:
		return "it needs its \"hitbox\": a radius in px, at most %d for this image" % (size.y / 2)
	return ""

# The sheet of a cell size, with the project's own types under the built-in ones
static func get_sheet(cell: int) -> Texture2D:
	var built_in: Texture2D = { CELL_16: SHEET_16, CELL_32: SHEET_32, CELL_64: SHEET_64 }[cell]
	var own := range(TYPES.size(), CELL.size()).filter(func(type): return CELL[type] == cell)
	if own.is_empty():
		return built_in
	if not own_sheets.has(cell):
		var base := read_image(built_in)
		var image := Image.create_empty(base.get_width(), (ROW[own[-1]] + 1) * cell, false, Image.FORMAT_RGBA8)
		image.blit_rect(base, Rect2i(Vector2i.ZERO, base.get_size()), Vector2i.ZERO)
		for type: int in own:
			var entry := AssetList.entry_of("bullets", type)
			var picture := read_image(load(entry.image))
			for color in ECLNames.BulletColors.size():
				var from := color * cell if picture.get_width() > cell else 0
				var part := picture.get_region(Rect2i(from, 0, cell, cell))
				if entry.tint:
					tint_image(part, Color(TINTS[color]))
				image.blit_rect(part, Rect2i(0, 0, cell, cell), Vector2i(color * cell, ROW[type] * cell))
		own_sheets[cell] = ImageTexture.create_from_image(image)
	return own_sheets[cell]

# Colors a picture in grays: from black to the color at mid-gray, then to white
static func tint_image(image: Image, color: Color) -> void:
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			var gray := pixel.get_luminance()
			var tinted := Color.BLACK.lerp(color, gray * 2.0) if gray < 0.5 else color.lerp(Color.WHITE, gray * 2.0 - 1.0)
			image.set_pixel(x, y, Color(tinted, pixel.a))

# Checks that TYPES matches the bullet types, and the sheets fit them
static func _static_init() -> void:
	build()
	var names: Array = ECLNames.BulletTypes.keys()
	if TYPES.size() != names.size():
		push_error("BulletCatalog: TYPES has %d entries, ECLNames.BulletTypes %d" % [TYPES.size(), names.size()])
	var colors := ECLNames.BulletColors.size()
	for type in mini(TYPES.size(), names.size()):
		var cell: int = TYPES[type][0]
		var row: int = TYPES[type][1]
		if cell != (CELL_64 if type >= FIRST_64 else CELL_32 if type >= FIRST_32 else CELL_16):
			push_error("BulletCatalog: the 16x16 types come first, then the 32x32 (FIRST_32), then the 64x64 ones (FIRST_64) (%s)" % names[type])
			continue
		var sheet := get_texture(type)
		if (row + 1) * cell > sheet.get_height() or colors * cell > sheet.get_width():
			push_error("BulletCatalog: %s (row %d) or %d colors don't fit the %dx%d sheet (%dx%d)" % [names[type], row, colors, cell, cell, sheet.get_width(), sheet.get_height()])
	for sheet: Texture2D in [LASER_SHEET_16, LASER_SHEET_32, LASER_SHEET_64]:
		if sheet != null and sheet.get_height() * colors != sheet.get_width() * 3:
			push_error("BulletCatalog: a laser sheet (%dx%d) should be %d cells wide, each 3 times as tall as wide (see LaserRenderer)" % [sheet.get_width(), sheet.get_height(), colors])

# Sheet of a bullet type
static func get_texture(type: int) -> Texture2D:
	return get_sheet(CELL[type])

# Cell size of a bullet type (16, 32 or 64)
static func get_cell_size(type: int) -> int:
	return CELL[type]

# Sprite of a bullet type and color on its sheet
static func get_region(type: int, color: int) -> Rect2:
	var cell := CELL[type]
	return Rect2(color * cell, ROW[type] * cell, cell, cell)

# Laser sheet for a laser this wide
static func laser_sheet(width: float) -> Texture2D:
	if width >= LASER_64_FROM and LASER_SHEET_64 != null:
		return LASER_SHEET_64
	if width >= LASER_32_FROM:
		return LASER_SHEET_32
	return LASER_SHEET_16
