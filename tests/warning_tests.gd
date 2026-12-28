extends RefCounted

# ---------------------------------------------------------------------------
# The compiler's warnings (StgWarnings): what each one finds, on which line,
# what silences it, and that the engine's own scripts have none. Run by the
# stg tests.
# ---------------------------------------------------------------------------

# Around each piece of code, which goes on line 3
const FRAME := """class Test : SpellCard { name = 'Test'; int level = 1;
void main() {
%s
wait(This.level * 1f); helper(1); }
void attack(int n) { wait(n * 1f); }
}
void helper(int x) { wait(x * 1f); }
enum Mood { CALM, ANGRY, TIRED }   // ok: unused
Bullet rice = Bullet(Shape.RICE, Color.RED);   // ok: unused
"""

# [code, the warning's name, what it says]
const FOUND := [
	["This.attack(1); int count = 0;", "unused", "count is never used"],
	["This.attack(1); int count = 0; count += 1;", "unused", "count is given values that nothing reads"],
	["This.attack(1); const int ARMS = 4;", "unused", "ARMS is never used"],
	["This.attack(1); for (Angle a in circle(6)) { wait(1f); }", "unused", "a is never used"],
	["This.attack(1); Laser beam = rice.fire_beam(0deg, 90px, 9px, 9f, 9f);", "unused", "beam is never used"],
	["This.attack(1); return; wait(3f);", "unreachable", "this never runs: the return of line 3 leaves before it"],
	["This.attack(1); forever { wait(3f); } wait(3f);", "unreachable", "the forever of line 3 never ends"],
	["This.attack(1); while (This.level > 1) { wait(1f); break; wait(2f); }", "unreachable", "the break of line 3"],
	["This.attack(1); while (This.level > 1) { wait(1f); continue; wait(2f); }", "unreachable", "the continue of line 3"],
	["This.attack(1); if (This.level > 1) { return; } else { return; } wait(2f);", "unreachable", "the return of line 3"],
	["This.attack(1); Mood m = Mood.CALM; switch (m) { case Mood.CALM: wait(1f); }", "switch", "no case for Mood.ANGRY, Mood.TIRED, and no default"],
	["This.attack(1); int level = 2; wait(level * 1f);", "shadow", "level has the name of a field of Test"],
	["This.attack(1); int a = 2; a = a; wait(a * 1f);", "redundant", "a = a changes nothing"],
	["This.attack(1); This.level = This.level;", "redundant", "This.level = This.level changes nothing"],
	["This.attack(1); if (This.level == This.level) { wait(1f); }", "redundant", "both sides of this == are the same"],
	["This.attack(1); if (2 > 1) { wait(1f); }", "redundant", "this condition is always true"],
	["This.attack(1); wait(false ? 1f : 2f);", "redundant", "this condition is always false"],
	["This.attack(1); while (!true) { wait(1f); }", "redundant", "this condition is always false"],
	["This.attack(1);  // ok: unusd", "ok", "there's no warning called 'unusd' - did you mean unused?"],
]

# Nothing to say about these
const FINE := [
	"This.attack(1); int count = 0; wait(count * 1f);",
	"This.attack(1); forever { wait(3f); break; } wait(3f);",
	"This.attack(1); if (This.level > 1) { return; } wait(3f);",
	"This.attack(1); on_hp(50%) { wait(1f); } if (This.level > 1) { forever { wait(3f); } }",
	"start(This.attack(1)); if (This.level > 1) { forever { wait(3f); } } else { wait(1f); }",
	"This.attack(1); Mood m = Mood.CALM; switch (m) { case Mood.CALM: wait(1f); default: wait(2f); }",
	"This.attack(1); Mood m = Mood.CALM; switch (m) { case Mood.CALM, Mood.ANGRY: wait(1f); case Mood.TIRED: wait(2f); }",
	"This.attack(1); if (random(1, 6) == random(1, 6)) { wait(1f); }",
	"This.attack(1); int[] spots = []; spots.add(3);",
	"This.attack(1); Group left; rice.fire(0deg, 1px, group=left);",
	"This.attack(1); timeline { at 1s { wait(1f); } at 5s { wait(1f); } }",
]

# Whole scripts: [script, the only warning (with its line), "" for none]
const SCRIPTS := [
	["class A : NonSpell {\nint count = 0;\nvoid main() { This.count += 1; } }", ":2: This.count is never read [unused]"],
	["class A : NonSpell {\nvoid spiral() { }\nvoid main() { } }", ":2: nothing calls spiral() [unused]"],
	["class A : NonSpell { void main() { This.spiral(3); }\nvoid spiral(int n) { } }", ":2: the parameter n of spiral() is never used [unused]"],
	["void helper() { }\nclass A : NonSpell { void main() { } }", ":1: nothing calls helper() [unused]"],
	["const int ARMS = 4;\nclass A : NonSpell { void main() { } }", ":1: ARMS is never used [unused]"],
	["class A : NonSpell { void main() { This.spiral(3); } void spiral(int n) { wait(n * 1f); } }\nclass B : A { void spiral(int n) { } }", ""],
	["class A : Enemy { private int count = 2; void main() { wait(This.count * 1f); } }\nclass B : A { void main() { int count = 2; wait(count * 1f); } }", ""],
	["class A : NonSpell { void main() { Fairy f = summon(Fairy, at=This); f.count = 3; wait(f.count * 1f); } }\nclass Fairy : Enemy { int count = 2; }", ""],
	["class A : NonSpell { void main() { S.fire(0deg, 1px); } }\nclass S : Bullet { shape = Shape.RICE; color = Color.RED; void on_touch(S other) { This.disappear(); } }", ""],
	["class S : Bullet { shape = Shape.RICE; color = Color.RED; }\nclass A : NonSpell { void main() { } }", ":1: S is never used [unused]"],
	["class S : Bullet { shape = Shape.RICE; color = Color.RED; }   // ok: unused\nclass A : NonSpell { void main() { } }", ""],
	["class A : NonSpell { void main() { } }\nclass F : Enemy { void main() { F other = find_nearest(F); if (other != null) { disappear(); } } }", ":2: F is never used [unused]"],   # only by itself
	["class A : NonSpell { void main() { } }\nclass B : NonSpell { void main() { } }", ":1: A is never used [unused]"],   # the last one is played
	["struct P { int a; }\nclass A : NonSpell { void main() { } }", ":1: P is never used [unused]"],
	["enum Mood { CALM, ANGRY }\nclass A : NonSpell { void main() { } }", ":1: Mood is never used [unused]"],
	["interface Switchable { }\nclass A : NonSpell { void main() { } }", ":1: Switchable is never used [unused]"],
	["Bullet rice = Bullet(Shape.RICE, Color.RED);\nclass A : NonSpell { void main() { } }", ":1: rice is never used [unused]"],
	["use pack \"loose\";\nclass A : NonSpell { void main() { run(Loose.Ring()); } }", ""],   # the pack's own aren't shown here
]

# Compiles a script: the compiler, with its errors and warnings
static func compile(text: String, path := "script", play := "") -> StgCompiler:
	var compiler := StgCompiler.new()
	compiler.quiet = true
	if text.contains(": ShotType"):
		compiler.compile_player(path, text)
	else:
		compiler.compile(path, text, play)
	return compiler

# Every problem found
func run() -> PackedStringArray:
	var problems := PackedStringArray()
	var before := ScriptFolder.root
	ScriptFolder.root = load("res://tests/visibility_tests.gd").TEST_ROOT
	for found in FOUND:
		var text := FRAME % found[0]
		var c := compile(text)
		if not c.errors.is_empty() or c.warnings.size() != 1 or not c.warnings[0].begins_with("script:3: ") \
				or not c.warnings[0].contains(found[2]) or not c.warnings[0].ends_with(" [%s]" % found[1]):
			problems.append("'%s' should only warn '%s' [%s], says %s %s" % [found[0], found[2], found[1], c.errors, c.warnings])
		if found[1] == "ok":
			continue
		# Silenced on its line, and in the whole file: nothing else changes
		var on_line := compile(FRAME % (found[0] + "   // ok: shadow, %s" % found[1]))
		var in_file := compile(text + "// ok in this file: %s\n" % found[1])
		for silenced in [on_line, in_file]:
			if not silenced.warnings.is_empty() or not silenced.errors.is_empty() or silenced.out != c.out:
				problems.append("'%s' should be silenced by // ok, says %s" % [found[0], silenced.warnings])
	for code in FINE:
		var c := compile(FRAME % code)
		if not c.errors.is_empty() or not c.warnings.is_empty():
			problems.append("'%s' has nothing wrong, says %s %s" % [code, c.errors, c.warnings])
	for script in SCRIPTS:
		var c := compile(script[0])
		if not c.errors.is_empty() or c.warnings != PackedStringArray(["script" + script[1]] if script[1] != "" else []):
			problems.append("'%s' should warn '%s', says %s %s" % [script[0], script[1], c.errors, c.warnings])
	# A pack's own: only what it keeps for itself is reported when unused
	var pack := compile("use pack \"loose\";", ScriptFolder.packs() + "/loose#Ring", "Loose__Ring")
	var wanted := ["count is never used", "nothing calls hide()", "nothing calls Loose.count_twice()"]
	if not pack.errors.is_empty() or pack.warnings.size() != wanted.size() or not wanted.all(func(w): return "\n".join(pack.warnings).contains(w)):
		problems.append("the pack loose should warn %s, says %s %s" % [wanted, pack.errors, pack.warnings])
	ScriptFolder.root = before
	problems.append_array(check_shipped())
	return problems

# The scripts that come with the engine, and the tests': none has a warning
func check_shipped() -> PackedStringArray:
	var problems := PackedStringArray()
	var folders := ["res://ecl/cards", "res://ecl/stages", "res://tests/stages", "res://tests/stg"]
	for character in DirAccess.get_directories_at("res://character"):
		folders.append("res://character/" + character)
	var tried := []
	for folder in folders:
		for file in DirAccess.get_files_at(folder):
			var text := FileAccess.get_file_as_string(folder + "/" + file)
			if file.get_extension() == "ir5f" and (not folder.begins_with("res://character") or text.contains(": ShotType")):   # not the bullets they share
				tried.append([folder + "/" + file, text, ""])
	for pack in StgCompiler.list_packs():
		for name in StgCompiler.pack_classes(pack, StgLibrary.PATTERNS + StgLibrary.ATTACKS):
			tried.append(["%s/%s#%s" % [ScriptFolder.packs(), pack, name], "use pack \"%s\";" % pack, "%s__%s" % [StgCompiler.pack_info(pack).name, name]])
	for script in tried:
		var c := compile(script[1], script[0], script[2])
		if not c.errors.is_empty() or not c.warnings.is_empty():
			problems.append("%s should have no warning, says %s %s" % [script[0], c.errors, c.warnings])
	return problems
