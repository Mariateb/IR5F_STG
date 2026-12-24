extends RefCounted
class_name SavedFile

# A small JSON file in the player's folder. Someone may have changed it, or it
# may be damaged: whoever reads it checks every value.

const MAX_BYTES := 1 << 22

# What's in it, {} if it isn't there or can't be read
static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return {}
	var bytes := file.get_buffer(file.get_length())
	for b in bytes:
		if b > 126 or b < 9:   # write only writes ASCII
			return {}
	var json := JSON.new()
	return json.data if json.parse(bytes.get_string_from_ascii()) == OK and json.data is Dictionary else {}

# Writes it, false if it can't. Next to the old one first: closing the game at
# the wrong moment leaves one of them whole
static func write(path: String, data: Dictionary) -> bool:
	var fresh := path + ".new"
	var file := FileAccess.open(fresh, FileAccess.WRITE)
	if file == null or not file.store_string(Replay.only_ascii(JSON.stringify(data, "\t", false))):
		return false
	file.close()
	return DirAccess.rename_absolute(fresh, path) == OK

# A whole number of the file between two others, `usual` if it's anything else
static func read_int(data: Dictionary, key: String, least: int, most: int, usual: int) -> int:
	var value: Variant = data.get(key)
	return int(value) if (value is float or value is int) and value >= least and value <= most and value == floor(value) else usual
