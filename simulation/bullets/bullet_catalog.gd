extends RefCounted
class_name BulletCatalog

# ---------------------------------------------------------------------------
# Every bullet type and laser sheet, in one place: which sheet it is drawn
# from, where, and its default hitbox.
#
# Bullet sheets: one row per type, one column per color (ECLParser.BulletColors
# order), cells of CELL_16, CELL_32 or CELL_64 px.
#
# Adding a bullet type:
#   1. its name in ECLParser.BulletTypes (the 16x16 types, then the
#      32x32, then the 64x64 ones: checked at startup)
#   2. its line in TYPES below: sheet, row, hitbox radius in px
#   3. its row on the sheet image (the sheet grows a row taller)
# Adding a color: its name in ECLParser.BulletColors, and a column on every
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
	[32, 1, 7.0, 14.0],    # BUTTERFLY
	[32, 2, 2.4, 16.0],    # KNIFE        (its blade is 6 px wide)
	[32, 3, 10.0, 16.0],   # YIN_YANG
	[32, 4, 2.4, 15.0],    # ARROW        (thin like the kunai)
	[32, 5, 7.0, 15.0],    # HEART
	[32, 6, 4.0, 14.0],    # BIG_RICE
	[32, 7, 4.0, 15.0],    # QUAVER
	[32, 8, 3.0, 14.0],    # REST
	[32, 9, 7.0, 14.0],    # BIG_STAR
	[32, 10, 4.0, 11.0],   # BIG_FLASH
	[64, 0, 20.0, 32.0],   # HUGE_ORB
	[64, 1, 8.0, 18.0],    # HUGE_FLASH   (36 px wide in its cell)
	[64, 2, 20.0, 32.0],   # HUGE_YIN_YANG
	[64, 3, 20.0, 31.0],   # HUGE_INVERTED_ORB
]

# The first types drawn from the 32x32 and the 64x64 sheets
const FIRST_32 := ECLParser.BulletTypes.BIG_ORB
const FIRST_64 := ECLParser.BulletTypes.HUGE_ORB

# Default hitbox radius of every type, in units (for BulletManager.spawn and BulletCore)
static var HITBOX: PackedInt32Array = make_radii(2)
# The one of a type, also of one that doesn't exist (from an expression)
static func hitbox_of(type: int) -> int:
	return HITBOX[type] if type >= 0 and type < HITBOX.size() else BulletState.DEFAULT_RADIUS

# How far the picture of every type goes from its middle, in units (BWL BOUNCE_EDGE)
static var EDGE: PackedInt32Array = make_radii(3)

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

# A column of TYPES in units
static func make_radii(column: int) -> PackedInt32Array:
	var radii := PackedInt32Array()
	for t in TYPES:
		radii.append(roundi(t[column] * GameBoard.UNIT))   # 2.4 px = 614 units
	return radii

# Checks that TYPES matches the bullet types, and the sheets fit them
static func _static_init() -> void:
	var names: Array = ECLParser.BulletTypes.keys()
	if TYPES.size() != names.size():
		push_error("BulletCatalog: TYPES has %d entries, ECLParser.BulletTypes %d" % [TYPES.size(), names.size()])
	var colors := ECLParser.BulletColors.size()
	for type in mini(TYPES.size(), names.size()):
		var cell: int = TYPES[type][0]
		var row: int = TYPES[type][1]
		if cell != get_cell_size(type):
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
	return SHEET_64 if type >= FIRST_64 else SHEET_32 if type >= FIRST_32 else SHEET_16

# Cell size of a bullet type (16, 32 or 64)
static func get_cell_size(type: int) -> int:
	return CELL_64 if type >= FIRST_64 else CELL_32 if type >= FIRST_32 else CELL_16

# Sprite of a bullet type and color on its sheet
static func get_region(type: int, color: int) -> Rect2:
	var row: int = TYPES[type][1]
	var cell := get_cell_size(type)
	return Rect2(color * cell, row * cell, cell, cell)

# Laser sheet for a laser this wide
static func laser_sheet(width: float) -> Texture2D:
	if width >= LASER_64_FROM and LASER_SHEET_64 != null:
		return LASER_SHEET_64
	if width >= LASER_32_FROM:
		return LASER_SHEET_32
	return LASER_SHEET_16
