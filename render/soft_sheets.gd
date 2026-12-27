extends RefCounted
class_name SoftSheets

# ---------------------------------------------------------------------------
# The bullet sheets as they're drawn with antialiasing: the art's pixels, each
# with its own opacity. Made when the game starts, the images aren't changed.
#
#   the outline   lets a bit of what's behind show through. Thin parts (a
#                 butterfly's wings) stay solid, or they'd be lost
#   the flashes   (BulletCatalog.GLOWS) solid in the middle, clearer and clearer
#                 away from it
#
# A picture that already has partly clear pixels is left as it was drawn.
# ---------------------------------------------------------------------------

const GLOW_HEART := 1.7   # how far a flash stays solid: higher is further (1 fades from its middle)

static var sheets := {}   # cell size -> texture
static var made_for := 0  # the BulletCatalog.version they were made for

# The sheet of a cell size
static func get_sheet(cell: int) -> Texture2D:
	if made_for != BulletCatalog.version:
		sheets.clear()
		made_for = BulletCatalog.version
	if not sheets.has(cell):
		sheets[cell] = ImageTexture.create_from_image(soften(cell))
	return sheets[cell]

# The pixels of a sheet, with their opacities
static func soften(cell: int) -> Image:
	var image := BulletCatalog.read_image(BulletCatalog.get_sheet(cell))
	var width := image.get_width()
	var bytes := image.get_data()
	for type in BulletCatalog.CELL.size():
		if BulletCatalog.CELL[type] != cell:
			continue
		for color in ECLNames.BulletColors.size():
			var at := Vector2i(BulletCatalog.get_region(type, color).position)
			var alphas := PackedByteArray()
			for y in cell:
				for x in cell:
					alphas.append(bytes[((at.y + y) * width + at.x + x) * 4 + 3])
			var softer := choose_opacities(alphas, cell, type in BulletCatalog.GLOWS)
			for y in cell:
				for x in cell:
					bytes[((at.y + y) * width + at.x + x) * 4 + 3] = softer[y * cell + x]
	return Image.create_from_data(width, image.get_height(), false, Image.FORMAT_RGBA8, bytes)

# The opacities of a picture's pixels, from the ones in the image
static func choose_opacities(alphas: PackedByteArray, cell: int, glows: bool) -> PackedByteArray:
	if alphas.count(0) + alphas.count(255) < cell * cell:
		return alphas   # they were drawn
	var softer := soften_outline(alphas, cell)
	if glows:
		fade_out(softer, cell)
	return softer

# The outline's pixels, as solid as the part of what's around them that's full.
# Only those that touch the inside of the picture: the others are a thin part
@warning_ignore("integer_division")
static func soften_outline(alphas: PackedByteArray, cell: int) -> PackedByteArray:
	# With an empty border, so the pixels at the edge of the cell have neighbors
	var row := cell + 2
	var full := PackedInt32Array()
	full.resize(row * row)
	for y in cell:
		for x in cell:
			full[(y + 1) * row + x + 1] = 1 if alphas[y * cell + x] else 0
	var around := PackedInt32Array()   # out of 16
	around.resize(row * row)
	for y in range(1, cell + 1):
		for x in range(1, cell + 1):
			var i := y * row + x
			if full[i]:
				around[i] = 4 + 2 * (full[i - 1] + full[i + 1] + full[i - row] + full[i + row]) \
						+ full[i - row - 1] + full[i - row + 1] + full[i + row - 1] + full[i + row + 1]
	var softer := alphas.duplicate()
	for y in range(1, cell + 1):
		for x in range(1, cell + 1):
			var i := y * row + x
			if around[i] in [0, 16]:
				continue
			for near: int in [i - row - 1, i - row, i - row + 1, i - 1, i + 1, i + row - 1, i + row, i + row + 1]:
				if around[near] == 16:
					softer[(y - 1) * cell + x - 1] = around[i] * 255 / 16
					break
	return softer

# A flash: each pixel by its distance from the middle
static func fade_out(alphas: PackedByteArray, cell: int) -> void:
	var middle := Vector2.ONE * cell / 2.0
	var far := 0.0
	for i in alphas.size():
		if alphas[i]:
			far = maxf(far, middle.distance_to(Vector2(i % cell + 0.5, floorf(float(i) / cell) + 0.5)))
	for i in alphas.size():
		var out := middle.distance_to(Vector2(i % cell + 0.5, floorf(float(i) / cell) + 0.5)) / (far + 0.5)
		alphas[i] = roundi(alphas[i] * clampf((1.0 - out) * GLOW_HEART, 0.0, 1.0))
