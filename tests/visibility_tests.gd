extends RefCounted

# ---------------------------------------------------------------------------
# public, protected, private and pack_private (StgVisibility): each rule with
# a script that works and one that's refused. Run by the stg tests. The pack
# "vault" is in tests/ecl/packs.
# ---------------------------------------------------------------------------

const TEST_ROOT := "res://tests/ecl"   # where the scripts are looked for meanwhile

# Added to the scripts below that need a class to use
const GUARD := """
class Guard : Enemy { public int seen = 0; protected int kept = 1; private int anger = 2; int free = 3;
	private const int ARMS = 4; private int[] spots = [];
	void main() { This.anger += ARMS; This.kept += This.anger; This.spots.add(This.kept); This.grow(This.spots[0]); start(This.spin); }
	private void grow(int by) { This.anger += by; }
	private void spin() { wait(1f); }
	protected void calm() { This.anger = 0; }
	void copy(Guard other_one) { This.anger = other_one.anger; other_one.start(grow(2)); }
	void make() { summon(Guard(anger=5, kept=1), at=This); } }
"""
# A boss, its card between them
const BOSS := """class Keeper : Boss { %s int phase = 1; bars = [[First]]; void on_start() { This.phase = 2; } }
class First : NonSpell { void main() {
%s } }"""

const WORKING := {
	"a class uses its own": GUARD,
	"a protected one in a class that extends it": GUARD + "class Big : Guard { kept = 5; void main() { This.kept += 1; This.calm(); super.calm(); super.main(); } }",
	"an inherited method keeps its private ones": GUARD + "class Big : Guard { }",
	"a member with the name of a parent's private one": GUARD + "class Big : Guard { int anger = 9; const int ARMS = 2; void grow() { This.anger += ARMS; } void main() { This.grow(); super.main(); } }",
	"both private": GUARD + "class Big : Guard { private int anger = 9; private void grow() { This.anger += 1; } void main() { This.grow(); super.main(); } }",
	"the hidden ones are skipped by position": GUARD + "class Other : Enemy { void main() { summon(Guard(1, 2), at=This); } }",
	"a constant outside with the name of a hidden one": GUARD + "const int ARMS = 1; class Big : Guard { void main() { wait(ARMS * 1f); } }",
	"a boss's public field in its card": BOSS % ["", "wait(This.boss.phase * 1f); This.boss.phase += 1;"],
	"more visible than the parent's": GUARD + "class Big : Guard { public void calm() { } }",
	"a private struct": "struct Wave { int count; Length speed = 2px; }\nclass E : Enemy { private Wave wave = Wave(3); private Wave[] waves = []; void main() { This.waves.add(This.wave); This.wave = This.waves[0]; wait(This.wave.count * 1f); } }",
	"a pattern's": "class F : Pattern { private int made = 0; int petals = 5; void main() { This.made += This.petals; wait(This.made * 1f); } }\nclass A : NonSpell { void main() { run(F(3)); } }",
	"a bullet's": "class B : Bullet { shape = Shape.RICE; color = Color.RED; private int left = 2; void on_burst() { B.fire_ring(This.left, speed=1px, left=This.left - 1); } void main() { wait(3f); burst(); } }\nclass A : NonSpell { void main() { B.fire(0deg, 1px); } }",
	"a curve's": "class C : Curve { private Length size = 20px; Point get_point(Angle t) { return (cos(t, This.size), sin(t, This.size)); } }\nclass A : NonSpell { void main() { move_along(C(), over=60f); } }",
	"what a pack offers": "use pack \"vault\";\nclass Mine : Vault.Guard { void main() { This.count_kept(); super.main(); This.kept_count += Vault.KNOWN; } }\nclass A : NonSpell { void main() { Vault.Guard guard = summon(Vault.Guard(2), at=This); wait(guard.open_count * 1f); } }",
}

# [script (its mistake on line 3), what the message says]
const REFUSED := [
	["class Other : Enemy { void main() { Guard one = summon(Guard, at=This);\n\nwait(one.anger * 1f); } }" + GUARD, "anger is private to Guard: only its own methods can use it"],
	["class Other : Enemy { void main() { Guard one = summon(Guard, at=This);\n\none.anger = 3; } }" + GUARD, "anger is private to Guard"],
	["class Other : Enemy { void main() { Guard one = summon(Guard, at=This);\n\none.kept = 3; } }" + GUARD, "kept is protected in Guard: only this class and the ones that extend it can use it"],
	["class Other : Enemy { void main() { Guard one = summon(Guard, at=This);\n\none.start(spin()); } }" + GUARD, "spin is private to Guard"],
	["class Other : Enemy { void main() {\n\nsummon(Guard(anger=3), at=This); } }" + GUARD, "anger is private to Guard"],
	["class Big : Guard { void main() {\n\nThis.anger = 3; } }" + GUARD, "anger is private to Guard"],
	["class Big : Guard { void main() {\n\nThis.grow(3); } }" + GUARD, "grow is private to Guard"],
	["class Big : Guard { void main() {\n\nstart(This.spin); } }" + GUARD, "spin is private to Guard"],
	["class Big : Guard { void main() {\n\nsuper.grow(3); } }" + GUARD, "grow is private to Guard"],
	["class Big : Guard { void main() {\n\nThis.spots.add(3); } }" + GUARD, "spots is private to Guard"],
	["class Big : Guard { void main() {\n\nwait(ARMS * 1f); } }" + GUARD, "ARMS is private to Guard"],
	["class Big : Guard {\n\nanger = 3; }" + GUARD, "anger is private to Guard"],
	["class Big : Guard {\n\nprivate void calm() { } }" + GUARD, "calm is protected in Guard: here it can't be private"],
	["class Big : Guard {\n\nprotected void make() { } }" + GUARD, "make is public in Guard: here it can't be protected"],
	["class Big : Guard {\n\nprivate int free = 3; }" + GUARD, "Big already has a field free, from Guard"],
	["int anger_of(Guard one) {\n\nreturn one.anger; }\nclass A : NonSpell { void main() { Guard one = summon(Guard, at=This); wait(anger_of(one) * 1f); } }" + GUARD, "anger is private to Guard"],
	[BOSS % ["private", "wait(This.boss.phase * 1f);"], "phase is private to Keeper"],
	[BOSS % ["protected", "This.boss.phase = 2;"], "phase is protected in Keeper"],
	["class E : Enemy {\n\nprivate void main() { } }", "main is called by the engine: it takes no private"],
	["class E : Enemy {\n\nprivate hp = 20; }", "a setting takes no private"],
	["class E : Enemy {\n\npack_private int count = 0; }", "this one isn't in a pack"],
	["\n\npack_private const int ARMS = 4;", "this one isn't in a pack"],
	["\n\nprivate const int ARMS = 4;", "outside the classes, only public and pack_private"],
	["\n\nprotected class E : Enemy { }", "outside the classes, only public and pack_private"],
	["class E : Enemy { void main() {\n\nprivate int count = 0; } }", "a variable only exists in its method"],
	["struct Wave {\n\nprivate int count; }", "the values of a struct are always public"],
	["class F : Pattern { private int made = 0; void main() { wait(This.made * 1f); } } class A : NonSpell { void main() {\n\nrun(F(made=3)); } }", "made is private to F"],
	["class B : Bullet { shape = Shape.RICE; color = Color.RED; private int left = 2; } class A : NonSpell { void main() {\n\nB.fire(0deg, 1px, left=3); } }", "left is private to B"],
	["class S : Stage { private int keys = 2; void main() { spawn(E, at=(0px, 0px)); } } class E : Enemy { void main() {\n\nThis.stage.keys = 3; } }", "keys is private to S"],
	["use pack \"vault\"; class A : NonSpell { void main() {\n\nrun(Vault.Hidden()); } }", "Hidden is pack_private in Vault: only the scripts of its pack can use it"],
	["use pack \"vault\"; class A : NonSpell { void main() {\n\nwait(Vault.SECRET * 1f); } }", "SECRET is pack_private in Vault"],
	["use pack \"vault\"; class A : NonSpell { void main() { Vault.Guard guard = summon(Vault.Guard, at=This);\n\nguard.pack_count = 3; } }", "pack_count is pack_private in Vault.Guard"],
	["use pack \"vault\"; class Mine : Vault.Guard { void main() {\n\nThis.count_in_pack(); } }", "count_in_pack is pack_private in Vault.Guard"],
	["use pack \"vault\"; class A : NonSpell { void main() { Vault.Guard guard = summon(Vault.Guard, at=This);\n\nguard.kept_count = 3; } }", "kept_count is protected in Vault.Guard"],
	["use pack \"vault\"; class Mine : Vault.Guard { void main() {\n\nThis.own_count = 3; } }", "own_count is private to Vault.Guard"],
]

# Compiles a script: its errors
static func try_script(text: String, path := "mistake", play := "") -> PackedStringArray:
	var compiler := StgCompiler.new()
	compiler.quiet = true
	if compiler.compile(path, text, play):
		if ECLParser.compile_file(path, compiler.ecl_text(), compiler.source_lines()) == -1:
			compiler.errors.append("the ECL doesn't compile")
	return compiler.errors

# Every problem found
func run() -> PackedStringArray:
	var problems := PackedStringArray()
	var before := ScriptFolder.root
	ScriptFolder.root = TEST_ROOT
	for name in WORKING:
		var errors := try_script(WORKING[name])
		if not errors.is_empty():
			problems.append("%s should work, says %s" % [name, errors])
	for refused in REFUSED:
		var errors := try_script(refused[0])
		if errors.size() != 1 or not errors[0].begins_with("mistake:3:") or not errors[0].contains(refused[1]):
			problems.append("'%s' should say only '%s', says %s" % [refused[0].get_slice(GUARD, 0), refused[1], errors])
	# The pack itself: its classes use each other's, and the tester's list
	# leaves out Hidden
	var pack := ScriptFolder.packs() + "/vault"
	var errors := try_script("use pack \"vault\";", pack + "#Opening", "Vault__Opening")
	if not errors.is_empty():
		problems.append("the pack vault should work, says %s" % errors)
	var listed := StgCompiler.pack_classes("vault", StgLibrary.PATTERNS + StgLibrary.ATTACKS)
	if listed != ["Opening"]:
		problems.append("the list of the pack vault should be Opening, is %s" % [listed])
	ScriptFolder.root = before
	return problems
