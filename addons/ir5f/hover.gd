@tool
extends RefCounted

# ---------------------------------------------------------------------------
# Finds what to show for the word under the mouse in an .ir5f script: the
# engine's own from docs.json (written by tools/write_syntax.gd), and the
# script's classes, methods and variables with the comment above them.
# tools/vscode-ir5f/extension.js does the same for VS Code: change both.
# ---------------------------------------------------------------------------

const DOCS := "res://addons/ir5f/docs.json"
const PACKS := "res://ecl/packs"
const WIDTH := 88            # characters in a line of the tooltip
const CALL_LINES := 30       # how far above a word its function can start
const VISIBILITY := "(?:(?:public|protected|private|pack_private|abstract)\\s+)*"   # the words before a declaration

var docs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DOCS))
var word_at := RegEx.create_from_string("[A-Za-z_]\\w*")
var class_at := RegEx.create_from_string("^\\s*" + VISIBILITY + "class\\s+(\\w+)\\s*:\\s*([\\w.]+)")
var method_at := RegEx.create_from_string("^\\s*" + VISIBILITY + "(?!else\\b)[A-Za-z]\\w*(?:\\[\\])?\\s+(\\w+)\\s*\\([^;{]*\\)\\s*(?:\\{|$)")
var visibility_at := RegEx.create_from_string("^" + VISIBILITY)

# The tooltip of a place of a script, "" for nothing
func find(lines: PackedStringArray, line: int, column: int) -> String:
	var text := lines[line]
	for found in word_at.search_all(text):
		if column >= found.get_start() and column < found.get_end():
			return "\n\n\n".join(entries(lines, line, found.get_string(), found.get_start(), found.get_end()).map(to_text))
	return ""

# What's known about a word: [{ sig, intro, params... }] (tools/hover_docs.gd)
func entries(lines: PackedStringArray, line: int, word: String, start: int, end: int) -> Array:
	var text := lines[line]
	var from := start
	while from > 0 and (text[from - 1] == "." or text[from - 1].is_valid_ascii_identifier() or text[from - 1].is_valid_int()):
		from -= 1
	var path := text.substr(from, end - from)   # This.hp, Background.set_fog
	var after := text.substr(end).strip_edges(true, false)
	var is_given := after.begins_with("=") and not after.begins_with("==")
	var own := find_declaration(lines, word)
	var place := find_place(lines, line)

	if path.contains("."):
		if docs.has(path):
			return choose(docs[path], place)
		if word == word.to_upper() and docs.has(path.get_slice(".", 0)):   # Color.RED
			return docs[path.get_slice(".", 0)]
		var first := find_declaration(lines, path.get_slice(".", 0))
		if visibility_at.sub(first.get("sig", ""), "").begins_with("enum "):   # Phase.CALM
			return [first]
		var packed := find_declaration(read_pack(lines, path.get_slice(".", 0)), path.get_slice(".", 1))
		if not packed.is_empty() and path.get_slice_count(".") == 2:   # Petals.Flower
			return [packed]
		var after_dot := find_after_dot(lines, path, word, place)
		if not after_dot.is_empty():
			return after_dot
	if is_given:
		var argument := find_argument(lines, line, start, word, place)
		if not argument.is_empty():
			return [argument]
	if not own.is_empty() and own.line == line and not docs.has(word):
		return [own]
	if is_given and docs.has("=" + word):
		return choose(docs["=" + word], place)
	if docs.has(word):
		return choose(docs[word], place)
	return [own] if not own.is_empty() else choose(docs.get("=" + word, []), place)

# The variables that take orders: type -> the "for" of its entries
const HANDLES := { "Laser": "laser", "Plane": "plane", "Decoration": "decoration", "StageEffect": "stageeffect" }

# What a word after a dot means: turn isn't the same in beam.turn (a Laser) and
# in Rice.all.turn, nor clear in marks.clear (a list)
func find_after_dot(lines: PackedStringArray, path: String, word: String, place: String) -> Array:
	var list: Array = docs.get("." + word, [])
	var declared: String = find_declaration(lines, path.get_slice(".", path.get_slice_count(".") - 2)).get("sig", "")
	var of_list := list.filter(func(e): return e.get("for", "") == "list")
	if not of_list.is_empty() and declared.contains("[]"):
		return of_list
	var of_handles := list.filter(func(e): return e.get("for", "") in HANDLES.values())
	if of_handles.is_empty():
		return choose(list, place)
	var type := visibility_at.sub(declared, "").get_slice(" ", 0)
	var of_type := of_handles.filter(func(e): return e["for"] == HANDLES.get(type, ""))
	if not of_type.is_empty():
		return of_type
	var others := list.filter(func(e): return not e in of_handles)
	return choose(others, place) if not others.is_empty() else choose(docs[word], place) if docs.has(word) else of_handles

# Of the meanings of a word, the one for this place of the script
func choose(list: Array, place: String) -> Array:
	for wanted in [place, ""]:
		var here := list.filter(func(e): return e.get("for", "") == wanted)
		if not here.is_empty():
			return here
	return list

# The place a line is in: "steps" (a bullet's main), "event" (its on_burst, its
# on_bounce), "player" (a shot type, a bomb, their shots), or ""
func find_place(lines: PackedStringArray, line: int) -> String:
	var method := ""
	for n in range(line, -1, -1):
		var found := class_at.search(lines[n])
		if found == null:
			var started := method_at.search(lines[n])
			if method == "" and started != null:
				method = started.get_string(1)
			continue
		var kind := found.get_string(2)
		for up in 10:   # up to the engine's class
			var parent := find_declaration(lines, kind)
			var match_ := class_at.search(parent.get("sig", "") + " ")
			if match_ == null:
				break
			kind = match_.get_string(2)
		if kind in ["ShotType", "Bomb", "PlayerShot"]:
			return "player"
		if kind != "Bullet" and not kind.contains("."):
			return ""
		return "steps" if method == "main" and kind == "Bullet" else ("event" if method.begins_with("on_") else "")
	return ""

# speed in Rice.fire(0deg, speed=2px): what the function says about it, {} if
# the word isn't one of its parameters
func find_argument(lines: PackedStringArray, line: int, column: int, word: String, place: String) -> Dictionary:
	var before := "\n".join(lines.slice(maxi(0, line - CALL_LINES), line)) + "\n" + lines[line].left(column)
	var depth := 0
	for i in range(before.length() - 1, -1, -1):
		if before[i] == ")":
			depth += 1
		elif before[i] in [";", "{", "}"]:
			return {}
		elif before[i] == "(":
			depth -= 1
			if depth < 0:
				var start := i
				while start > 0 and (before[start - 1] == "." or before[start - 1].is_valid_ascii_identifier() or before[start - 1].is_valid_int()):
					start -= 1
				var path := before.substr(start, i - start)
				var name := path.get_slice(".", path.get_slice_count(".") - 1)
				var known: Array = docs[path] if docs.has(path) else find_after_dot(lines, path, name, place)
				for entry in choose(known if not known.is_empty() else docs.get(name, []), place):   # This.boss.say: say
					for param in entry.params:
						if param[0].get_slice(" = ", 0).get_slice(" ", 1) == word:
							return { "sig": param[0], "in": "For " + name, "intro": [["text", param[1]]] }
				return {}
	return {}

# The lines of a pack this script uses, by its name
func read_pack(lines: PackedStringArray, name: String) -> PackedStringArray:
	var used := RegEx.create_from_string("^\\s*use\\s+pack\\s+[\"'](\\w+)[\"']")
	var result := PackedStringArray()
	for text in lines:
		var found := used.search(text)
		if found == null:
			continue
		var dir := PACKS + "/" + found.get_string(1)
		var info = JSON.parse_string(FileAccess.get_file_as_string(dir + "/pack.json")) if FileAccess.file_exists(dir + "/pack.json") else null
		if info is Dictionary and info.get("name") == name:
			for file in DirAccess.get_files_at(dir):
				if file.get_extension() == "ir5f":
					result.append_array(FileAccess.get_file_as_string(dir + "/" + file).split("\n"))
	return result

# Where the script declares a class, an enum, a method or a variable, {} if it doesn't
func find_declaration(lines: PackedStringArray, word: String) -> Dictionary:
	var declared := RegEx.create_from_string("^\\s*" + VISIBILITY + "(?:(?:class|enum|struct|interface)\\s+%s\\b|(?:const\\s+)?(?!return\\b|class\\b|enum\\b|struct\\b)[A-Za-z]\\w*(?:\\[\\])?\\s+%s\\s*[=(;])" % [word, word])
	for n in lines.size():
		if declared.search(lines[n]) == null:
			continue
		var code := lines[n].get_slice("//", 0)
		var bare := visibility_at.sub(code.strip_edges(), "")   # without private...
		var notes := PackedStringArray()
		var above := n - 1
		while above >= 0 and lines[above].strip_edges().begins_with("//"):
			notes.insert(0, lines[above].strip_edges().trim_prefix("//").strip_edges())
			above -= 1
		if code != lines[n] and not StgParser.ok_comment.search(lines[n].substr(code.length()).strip_edges()):
			notes.append(lines[n].substr(code.length() + 2).strip_edges())
		var fields := []   # a pattern's are its settings: they're shown with it
		if code.contains(":") and bare.begins_with("class "):
			for k in range(n + 1, lines.size()):
				var text := lines[k].strip_edges()
				if text == "" or text.begins_with("//"):
					continue
				if not text.contains("=") or not text.contains(";") or text.contains("(") and text.find("(") < text.find("="):
					break
				if text.get_slice("=", 0).strip_edges().contains(" ") and not text.begins_with("private "):
					fields.append([text.get_slice(";", 0), text.substr(text.find("//") + 2).strip_edges() if text.contains("//") else ""])
		if bare.begins_with("enum ") or bare.begins_with("struct ") or bare.begins_with("interface "):   # with its values, maybe on several lines
			for k in range(n + 1, lines.size()):
				if code.contains("}"):
					break
				code = code.strip_edges() + " " + lines[k].get_slice("//", 0).strip_edges()
			return { "sig": code.strip_edges(), "in": "", "intro": [["text", " ".join(notes)]], "params": [], "line": n }
		return { "sig": code.get_slice("{", 0).strip_edges(), "in": "", "intro": [["text", " ".join(notes)]], "params": fields, "fields": true, "line": n }
	return {}

# One entry as plain text
func to_text(entry: Dictionary) -> String:
	var parts := PackedStringArray()
	parts.append(entry.sig if entry.in == "" else "%s:\n%s" % [entry.in, entry.sig])
	parts.append_array(entry.intro.filter(func(b): return b[1] != "").map(block_text))
	if not entry.get("params", []).is_empty():
		var list := PackedStringArray(["FIELDS" if entry.get("fields", false) else "PARAMETERS"])
		for param in entry.params:
			list.append("    " + param[0])
			if param[1] != "":
				list.append(wrap_text(param[1], "        "))
		parts.append("\n".join(list))
	if not entry.get("more", []).is_empty():
		parts.append("EXAMPLE" + "\n" + "\n\n".join(entry.more.map(block_text)))
	if not entry.get("notes", []).is_empty():
		parts.append("NOTES\n" + "\n".join(entry.notes.map(func(n): return wrap_text(n, "      ").erase(0, 6).insert(0, "    - "))))
	if entry.get("see", "") != "":
		parts.append("SEE ALSO\n" + wrap_text(entry.see, "    "))
	return "\n\n".join(parts)

func block_text(block: Array) -> String:
	return block[1].indent("    ") if block[0] == "code" else wrap_text(block[1], "")

# Plain text in lines of WIDTH characters, each starting with `before`
func wrap_text(text: String, before: String) -> String:
	var shown := PackedStringArray()
	var now := ""
	for word in text.replace("`", "").replace("**", "").split(" ", false):
		if now != "" and before.length() + now.length() + word.length() >= WIDTH:
			shown.append(before + now)
			now = ""
		now += word if now == "" else " " + word
	shown.append(before + now)
	return "\n".join(shown)
