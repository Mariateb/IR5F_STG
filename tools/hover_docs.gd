extends RefCounted
# What the editors show when the mouse is over a word of an .ir5f script: the
# documentation of tools/docs/ (read by tools/language_docs.gd), arranged by
# word. Written to a file by tools/write_syntax.gd.
#
# The result: key -> [{ sig, intro, params, more, notes, see, in, for }]. Keys:
#   move_to       a word by itself, or Background.set_fog, this.hp with its path
#   .fire         after any dot (Rice.fire, left.hp)
#   =color        a setting
# "in" says where it's true, and "for" is the place of a script it's about, when
# a word means different things (language_docs.gd says what the rest is).

const LanguageDocs := preload("language_docs.gd")

static func build() -> Dictionary:
	AssetList.load_text("{}")   # the engine's names only, not the project's
	var docs := LanguageDocs.build()
	AssetList._static_init()
	var result := {}
	for section in docs:
		var place: Dictionary = LanguageDocs.SECTIONS[section]
		for name: String in docs[section]:
			var entry: Dictionary = docs[section][name]
			var where: String = place.get("in", "")
			var word := name
			if section == "settings" and name.contains("."):   # PlayerShot.hitbox
				where = "In a " + name.get_slice(".", 0)
				word = name.get_slice(".", 1)
			var key: String = place.get("before", "") + word
			var shown := {
				"sig": entry.sig, "in": where, "for": "player" if where in ["In a PlayerShot", "In a Bomb"] else place.get("for", ""),
				"intro": entry.intro.duplicate(), "params": entry.params, "more": entry.more.map(func(b): return [b[0].replace("text_code", "code"), b[1].replace("\t", "    ")]),
				"notes": entry.notes, "see": ", ".join(entry.see.map(func(s): return LanguageDocs.see_text(docs, s))),
			}
			if entry.get("names", []).size() > 0:
				shown.intro.append(["text", "Names: " + ", ".join(entry.names)])
			if not result.has(key):
				result[key] = []
			result[key].append(shown)
	return result
