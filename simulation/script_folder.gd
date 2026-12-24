extends RefCounted
class_name ScriptFolder

# ---------------------------------------------------------------------------
# Where the scripts are read from. In the editor: res://ecl. In an exported
# game: the ecl folder next to the exe when there is one, so its cards,
# stages and packs can be read, changed and added to without Godot (F4 in the
# spell test reloads them). Without that folder, the ones packed in the exe.
# A pack's images and sounds still have to be imported by Godot: in a folder
# next to the exe, only its scripts and pack.json are used.
#
# It needs no other class of the engine: AssetList reads it while the classes load.
# ---------------------------------------------------------------------------

const BUILT_IN := "res://ecl"
const BUILT_IN_PACKS := BUILT_IN + "/packs"
const FOLDER_NAME := "ecl"   # next to the exe

static var root := BUILT_IN

# Picks the folder once
static func _static_init() -> void:
	if OS.has_feature("template"):   # an exported game
		var outside := OS.get_executable_path().get_base_dir().path_join(FOLDER_NAME)
		if DirAccess.dir_exists_absolute(outside):
			root = outside

# A path under res://ecl, in the folder in use
static func find(path: String) -> String:
	if root != BUILT_IN and path.begins_with(BUILT_IN + "/"):
		return root + path.substr(BUILT_IN.length())
	return path

# The other way: the path under res://ecl of a file in the folder in use
static func built_in(path: String) -> String:
	if root != BUILT_IN and path.begins_with(root + "/"):
		return BUILT_IN + path.substr(root.length())
	return path

# The folder of the packs
static func packs() -> String:
	return find(BUILT_IN_PACKS)

# What a list calls a script: its file, or its class in a pack
static func name_of(path: String) -> String:
	return path.get_slice("#", 1) if path.contains("#") else path.get_file().get_basename()
