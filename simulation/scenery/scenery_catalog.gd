extends RefCounted
class_name SceneryCatalog

# ---------------------------------------------------------------------------
# The art of the stage backgrounds, one list per kind, in the order of the
# names in ECLParser (Surfaces, Images, Props, SpellBacks).
#
# Your own: one line in assets/assets.json (AssetList). Adding a built-in one:
# its name in the ECLParser enum, its file here (same place in
# the list), the file in assets/scenery/. Any size works: the game reads it
# from the file. How each kind of image is laid out:
#   surfaces  corridor sides. Floor and ceiling: left to right = across the
#             corridor, the top of the image = farther away; it repeats from
#             top to bottom as the camera travels. Walls: drawn upright (top =
#             ceiling), left to right = along the corridor; repeats sideways.
#             Each image is stretched across its whole side, or as wide as the
#             script says (texture_size), and repeated keeping its proportions.
#             Transparent parts show what's behind.
#   images    still backgrounds (GIM), scaled to cover the whole field
#   props     objects (GOB / GOR): real 3D shapes in the corridor, as many px
#             tall as the image at SIZE 256. A flat rectangle showing the image
#             (transparent background allowed), or a box when it's in BOXES
#   spell     spell card backgrounds (GSC): repeat in both directions
# ---------------------------------------------------------------------------

const DIR := "res://assets/scenery/"

const SURFACES := [   # ECLNames.Surfaces
	"surfaces/stone_floor.png",    # STONE_FLOOR
	"surfaces/wood_floor.png",     # WOOD_FLOOR
	"surfaces/brick_wall.png",     # BRICK_WALL
	"surfaces/shoji_wall.png",     # SHOJI_WALL
	"surfaces/beam_ceiling.png",   # BEAM_CEILING
	"surfaces/stars.png",          # STARS
	"surfaces/water.png",          # WATER
]
const IMAGES := [     # ECLNames.Images
	"images/city_night.png",       # CITY_NIGHT
	"images/dawn_peaks.png",       # DAWN_PEAKS
]
const PROPS := [      # ECLNames.Props
	"props/pillar.png",            # PILLAR
	"props/lantern.png",           # LANTERN
	"props/ice_shard.png",         # ICE_SHARD
	"props/cloud.png",             # CLOUD
]
# Props that are square boxes instead of flat: the part of the image shown on
# the four sides (its width is also the depth), and the part shown on the top
# and bottom. Both must have no transparent pixels
const BOXES := {
	ECLNames.Props.PILLAR: { "side": Rect2i(9, 0, 46, 224), "cap": Rect2i(9, 0, 46, 14) },
}
const SPELLS := [     # ECLNames.SpellBacks
	"spell/sigil.png",             # SIGIL
	"spell/starfield.png",         # STARFIELD
]

# Loaded textures, with mipmaps (they are drawn small and far away a lot)
static var cache := {}
static var holes := {}   # texture -> it has transparent parts

# Loads the background art
static func _static_init() -> void:
	for pair in [[SURFACES, ECLNames.Surfaces], [IMAGES, ECLNames.Images], [PROPS, ECLNames.Props], [SPELLS, ECLNames.SpellBacks]]:
		if pair[0].size() != pair[1].size():
			push_error("SceneryCatalog: %d files for %d names (%s)" % [pair[0].size(), pair[1].size(), pair[1].keys()])

# Texture of a surface
static func surface(id: int) -> Texture2D:
	return texture("surfaces", SURFACES, id)

# Test for an image with transparent parts
static func has_holes(tex: Texture2D) -> bool:
	if tex == null:
		return false
	if not holes.has(tex):
		holes[tex] = tex.get_image().detect_alpha() != Image.ALPHA_NONE
	return holes[tex]

# Texture of a still image
static func image(id: int) -> Texture2D:
	return texture("images", IMAGES, id)

# Texture of an object
static func prop(id: int) -> Texture2D:
	return texture("props", PROPS, id)

# Texture of a box's sides, or of its top and bottom ("side" / "cap")
static func box_face(id: int, part: String) -> Texture2D:
	var key := "%d %s" % [id, part]
	if not cache.has(key):
		var tex := prop(id)
		if tex != null:
			var img := tex.get_image().get_region(BOXES[id][part])
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
		cache[key] = tex
	return cache[key]

# Texture of a spell background
static func spell(id: int) -> Texture2D:
	return texture("backdrops", SPELLS, id)

# Texture in a list, or the project's own (kind: its part of assets.json)
static func texture(kind: String, list: Array, id: int) -> Texture2D:
	var own := AssetList.entry_of(kind, id)
	if own.is_empty() and (id < 0 or id >= list.size()):
		return null
	var path: String = DIR + list[id] if own.is_empty() else own.file
	if not cache.has(path):
		var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
		if tex == null:
			push_error("SceneryCatalog: can't load %s" % path)
		else:
			var img := tex.get_image()
			if img != null:
				if img.is_compressed():
					img.decompress()
				img.fix_alpha_edges()   # no dark outline around transparent images
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
		cache[path] = tex
	return cache[path]
