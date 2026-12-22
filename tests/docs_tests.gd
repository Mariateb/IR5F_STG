extends "res://tests/test_group.gd"
# The documentation and the editors: every example works, the colors and the hover help are up to date.

# The colors of the editors: up to date, and the pieces of a few lines
func test_docs(_cards: PackedStringArray) -> void:
	var writer := load("res://tools/write_syntax.gd")
	for path in writer.FILES:
		if FileAccess.get_file_as_string(path) != writer.text_of(path):
			fail("syntax: %s is old: run tools/write_syntax.gd" % path)
	var scanner = load("res://addons/ir5f/scanner.gd").new()
	var K: Dictionary = scanner.Kind
	var cases := [
		["class Fairy : Enemy {", [K.KEYWORD, K.USER_CLASS, K.SYMBOL, K.CLASS, K.SYMBOL]],
		["	hp = 1.5x; // 'x'", [K.TEXT, K.SYMBOL, K.NUMBER, K.SYMBOL, K.COMMENT]],
		["if (a) { fire(Color.RED, 'a // b'); }", [K.CONTROL, K.SYMBOL, K.TEXT, K.SYMBOL, K.SYMBOL, K.FUNCTION, K.SYMBOL, K.CLASS, K.SYMBOL, K.CONSTANT, K.SYMBOL, K.STRING, K.SYMBOL, K.SYMBOL, K.SYMBOL]],
		["switch (a) { case Mood.CALM:", [K.CONTROL, K.SYMBOL, K.TEXT, K.SYMBOL, K.SYMBOL, K.CONTROL, K.USER_CLASS, K.SYMBOL, K.CONSTANT, K.SYMBOL]],
		["/* a */ Length x2", [K.COMMENT, K.TYPE, K.TEXT]],
	]
	var ok := true
	for case in cases:
		var kinds: Array = scanner.scan(case[0]).map(func(s): return s[1])
		if kinds != case[1]:
			fail("syntax: '%s' gives %s" % [case[0], kinds])
			ok = false
	var lines := ["/* one", "two", "*/ int a;", "b"]
	var inside := range(4).map(func(n): return scanner.starts_in_comment(func(k): return lines[k], n))
	if inside != [false, true, true, false] or scanner.scan(lines[2], true).size() != 4:
		fail("syntax: a comment over several lines gives %s" % [inside])
	elif ok:
		print("  ok the editors' colors")

	# The documentation: everything has its entry, and every example works
	var reader = load("res://tools/language_docs.gd")
	var written: Dictionary = reader.build()
	for problem in reader.problems:
		fail("docs: " + problem)
	var examples := 0
	for section in written:
		for name in written[section]:
			for block in written[section][name].more:
				if block[0] == "code":
					examples += 1
					var errors := try_example(block[1])
					if not errors.is_empty():
						fail("docs: the example of %s (%s) doesn't work: %s" % [name, written[section][name].line, errors])
	print("  ok %d examples in the documentation" % examples)

	# On hover: every word of the language has its description
	var hover = load("res://addons/ir5f/hover.gd").new()
	var known: Dictionary = writer.words()
	for word in known.keywords + known.control + known.types + known.classes:
		if not hover.docs.has(word):
			fail("hover: %s has no entry in tools/docs/" % word)
	var hovers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOVER_CASES))
	var script := PackedStringArray(hovers.script)
	for asked: Array in hovers.cases:
		var answer: String = hover.find(script, asked[0], script[asked[0]].find(asked[1]))
		if not answer.contains(asked[2]) if asked[2] != "" else answer != "":
			fail("hover: %s of line %d says '%s'" % [asked[1], asked[0], answer])
			return
	print("  ok %d words explained on hover" % hover.docs.size())

# Shared with the VS Code extension (tests/hover_test.js)
const HOVER_CASES := "res://tests/hover_cases.json"
# What the examples of the documentation use without declaring it
const EXAMPLE_CLASSES := {
	"Rice": "Bullet Rice = Bullet(Shape.RICE, Color.RED);", "Orb": "Bullet Orb = Bullet(Shape.ORB, Color.RED);", "Knife": "Bullet Knife = Bullet(Shape.KNIFE, Color.RED);",
	"Ray": "Bullet Ray = Bullet(Shape.LASER, Color.RED);",
	"Clockmaker": "class Clockmaker : Boss { bars = [[Opening]]; }",
	"Fairy": "class Fairy : Enemy { void attack() { } }", "Spinner": "class Spinner : Enemy { Angle place = 0deg; }",
	"Flower": "class Flower : Pattern { int petals = 5; Length speed = 2px; void main() { Rice.fire(0deg, This.speed); wait(1f); } }",
	"Rose": "class Rose : Curve { int petals = 5; Length size = 60px; Point get_point(Angle t) { return (cos(t, This.size), sin(t, This.size)); } }",
	"Opening": "class Opening : NonSpell { }", "SilverClockwork": "class SilverClockwork : SpellCard { name = 'S'; }", "LastBell": "class LastBell : SpellCard { name = 'L'; }",
}

const EXAMPLE_PLAYER := { "Needle": "class Needle : PlayerShot { sprite = Sprite.NEEDLE; }", "Blast": "class Blast : Bomb { void main() { } }",
	"Shot": "class Shot : ShotType { name = 'S'; bomb = Blast; void main() { wait(1f); } }" }

const EXAMPLE_SPIRAL := "void fire_spiral(Length speed, Angle turn = 7deg) { Rice.fire(turn, speed); wait(1f); }\n"
# Where an example can go
const EXAMPLE_PLACES := [
	"%s\nclass Test : SpellCard { name = 'T'; void main() { } }",
	"class Test : SpellCard { name = 'T'; void main() {\n%s\n} }",
	"class Test : SpellCard { name = 'T';\n%s\nvoid main() { } }",
	"class B : Bullet { shape = Shape.ORB; color = Color.RED; void main() {\n%s\n} }\nclass Test : SpellCard { name = 'T'; void main() { B.fire(0deg, 1px); } }",
	"class A : Bullet { shape = Shape.ORB; color = Color.RED; }\nclass B : A {\n%s\n}\nclass Test : SpellCard { name = 'T'; void main() { B.fire(0deg, 1px); } }",
	"class A : SpellCard { name = 'A'; }\nclass Test : A {\n%s\nvoid main() { } }",
	"class Test : Enemy {\n%s\nvoid main() { } }",
	"class Test : Boss { name = 'T';\n%s\nbars = [[Opening]]; }",
	"class Talk : Dialogue {\n%s\nvoid main() { This.boss.say('Hi'); } }\nclass Test : SpellCard { name = 'T'; void main() { run(Talk); } }",
]

const EXAMPLE_PLAYER_PLACES := ["%s", "class Shot : ShotType { name = 'S'; bomb = Blast; void main() {\n%s\nwait(1f); } }", "class Blast : Bomb { void main() {\n%s\n} }",
	"class Needle : PlayerShot { sprite = Sprite.NEEDLE;\n%s\n}", "class A : PlayerShot { sprite = Sprite.AMULET; }\nclass Needle : A {\n%s\n}", "class Blast : Bomb {\n%s\nvoid main() { } }"]

# The mistakes of an example where it fits best: none if it works somewhere
func try_example(code: String) -> Array:
	var best := []
	# A player script ignores the classes of the other side: it would say yes to them
	var is_enemies: bool = RegEx.create_from_string("class \\w+ : (%s)\\b" % "|".join(StgLibrary.ENEMY_SIDE + StgLibrary.PATTERNS + ["Map"])).search(code) != null
	for places in [EXAMPLE_PLACES] if is_enemies else [EXAMPLE_PLACES, EXAMPLE_PLAYER_PLACES]:
		for place in places:
			var text: String = place % (code if code.contains("void fire_spiral") else code.replace("This.fire_spiral", "fire_spiral"))   # EXAMPLE_SPIRAL is outside the classes
			var known := EXAMPLE_PLAYER if places == EXAMPLE_PLAYER_PLACES else EXAMPLE_CLASSES
			for name in known:
				if RegEx.create_from_string("(class|Bullet) %s " % name).search(text) == null:
					text = known[name] + "\n" + text
			if known == EXAMPLE_CLASSES and not code.contains("void fire_spiral"):
				text += "\n" + EXAMPLE_SPIRAL
			if text.contains("use "):   # at the top
				for line in code.split("\n"):
					if line.begins_with("use "):
						text = (line if line.contains("pack") else "") + "\n" + text.replace(line, "")
			var compiler := StgCompiler.new()
			compiler.quiet = true
			if known == EXAMPLE_PLAYER:
				compiler.compile_player("example", text, ["NEEDLE", "AMULET"])
			else:
				compiler.compile("example", text)
			if compiler.errors.is_empty():
				return []
			if best.is_empty() or compiler.errors.size() < best.size():
				best = compiler.errors
	return best
