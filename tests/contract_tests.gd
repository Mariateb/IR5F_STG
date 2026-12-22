extends RefCounted

# ---------------------------------------------------------------------------
# Abstract classes, interfaces and `is` (StgContracts): scripts that work, and
# each rule with a script that breaks it. What they do when they're played is
# in feature_tests.gd. Run by the stg tests. The pack "deals" is in
# tests/ecl/packs.
# ---------------------------------------------------------------------------

# Added to every script
const BASE := """
interface Switchable { void turn_on(int times); void turn_off(); }
interface Breakable { void crack(int by); }
abstract class Guardian : Enemy { int anger = 1; abstract void strike(int times); abstract Length reach(); void main() { This.strike(2); } void calm() { This.anger = 0; } }
"""
const DOOR := "class Door : Entity, Switchable { void turn_on(int n) { wait(n * 1f); } void turn_off() { } }\n"
const FIRE := "class Fire : Guardian { void strike(int times) { wait(times * 1f); } Length reach() { return 3px; } }\n"
const USED := "class A : Enemy { void main() { Entity one = summon(Fire, at=This);\n%s } }\n" + FIRE + DOOR

const WORKING := {
	"nothing uses them": "class A : Enemy { }",
	"a class with two interfaces": "class Door : Entity, Switchable, Breakable { void turn_on(int n) { } void turn_off() { } void crack(int by) { } }",
	"the methods come from its parent": "class Old : Entity { void crack(int by) { } }\nclass New : Old, Breakable { }",
	"a child of a class that has it": DOOR + "class Gate : Door { void turn_off() { wait(1f); } }",
	"an interface that extends others": "interface Trap : Switchable, Breakable { void arm(); }\nclass T : Item, Trap { void turn_on(int n) { } void turn_off() { } void crack(int by) { } void arm() { } }",
	"the same method in two interfaces": "interface Fragile { void crack(int much); }\nclass Vase : Entity, Breakable, Fragile { void crack(int by) { } }",
	"an abstract class leaves an interface's methods": "abstract class Machine : Entity, Switchable { void main() { This.turn_on(3); This.turn_off(); } void turn_off() { } }\nclass Lamp : Machine { void turn_on(int n) { } }",
	"abstract, in several steps": "abstract class Burning : Guardian { Length reach() { return 1px; } }\nclass Fire : Burning { void strike(int times) { } }",
	"an abstract method the engine calls": "abstract class Loud : Enemy { abstract void on_death(); }\nclass L : Loud { void on_death() { } }",
	"words before abstract": "abstract class P : Enemy { protected abstract void step(); void main() { This.step(); } }\nclass Q : P { protected void step() { } }",
	"abstract bullets": "abstract class B : Bullet { shape = Shape.RICE; }\nclass Red : B { color = Color.RED; }\nclass C : Bullet { shape = Shape.ORB; color = Color.RED; touch_class = B; reaction = Reaction.BURST; void on_burst() { } }\nclass A : Enemy { void main() { Red.fire(0deg, 1px); C.fire(0deg, 1px); B.all.fade(0.5x, 3f); } }",
	"abstract cards": "abstract class Card : SpellCard { time = 30s; hp = 100; abstract void shoot(); void main() { This.shoot(); } }\nclass One : Card { name = 'One'; void shoot() { wait(1f); } }\nclass Z : Boss { name = 'Z'; bars = [[One]]; }",
	"abstract patterns": "abstract class F : Pattern { int n = 3; abstract void shoot(int i); void main() { This.shoot(This.n); } }\nclass G : F { void shoot(int i) { wait(i * 1f); } }\nclass A : Enemy { void main() { run(G(4)); } }",
	"abstract curves": "abstract class C : Curve { const Length SIZE = 9px; }\nclass D : C { Point get_point(Angle t) { return (cos(t, SIZE), 0px); } }\nclass A : Enemy { void main() { move_along(D(), over=60f); } }",
	"structs": "struct Wave { int count; Length speed = 2px; }\ninterface Sender { void send_wave(Wave w); }\nabstract class S : Enemy, Sender { }\nclass T : S { void send_wave(Wave w) { wait(w.count * 1f); } }\nclass A : Enemy { void main() { Sender s = find_nearest(Sender); s.start(send_wave(Wave(3))); } }",
	"values left out": "interface Slow { void go(int n = 4); }\nclass T : Enemy, Slow { void go(int n) { wait(n * 1f); } }\nclass A : Enemy { void main() { Slow s = find_nearest(Slow); s.start(go()); } }",
	"in parameters and lists": DOOR + "class A : Enemy { Switchable[] all = []; void main() { for (Switchable s in find_all(Switchable)) { This.all.add(s); This.take(s); } wait(count_enemies(Switchable) * 1f); } void take(Switchable s) { s.start(turn_off()); } }",
	"is, and what it tells": USED % "if (one is Guardian && one.anger > 0) { one.anger = 2; one.start(calm()); Guardian g = one; g.start(strike(1)); } else if (!(one is Switchable)) { wait(1f); }",
	"is, with built-in classes": USED % "wait_until(one is Enemy || one is Item || one is Boss || one is Entity);",
	"is, with nothing that is one": USED % "if (one is Breakable) { one.start(crack(1)); }",
	"from a pack": "use pack \"deals\";\nclass Box : Deals.Chest { int price() { return 3; } void open(int keys) { } }\nclass Door : Entity, Deals.Openable { void open(int keys) { } }\nclass A : Enemy { void main() { Deals.Openable o = find_nearest(Deals.Openable); if (o is Deals.Chest) { wait(o.left * 1f); } o.start(open(3)); } }",
}

# [script, the line of its only mistake, what the message says]
const REFUSED := [
	# What's asked for
	["class Door : Entity, Switchable {\nvoid turn_on(int n) { } }", 5, "Door has to write void turn_off(): Switchable asks for it (line 2)"],
	["class Fire : Guardian {\nvoid strike(int times) { } }", 5, "Fire has to write Length reach(): Guardian asks for it (line 4)"],
	["abstract class M : Entity, Breakable { }\nclass N : M { }", 6, "N has to write void crack(int by): Breakable asks for it (line 3)"],
	["class Vase : Entity, Breakable {\nvoid crack() { } }", 6, "Breakable asks for void crack(int by) (line 3): Vase has void crack()"],
	["class Vase : Entity, Breakable {\nvoid crack(Length by) { } }", 6, "Vase has void crack(Length by)"],
	["class Vase : Entity, Breakable {\nint crack(int by) { return by; } }", 6, "Vase has int crack(int by)"],
	["class Vase : Entity, Breakable {\nprotected void crack(int by) { } }", 6, "crack is protected: Breakable asks for it, so everyone can use it"],
	["class Vase : Entity, Breakable {\nprivate void crack(int by) { wait(by * 1f); } void main() { This.crack(1); } }", 5, "crack is private in Vase"],
	["class Fire : Guardian { Length reach() { return 1px; }\nvoid strike(Length far) { } }", 6, "Guardian asks for void strike(int times) (line 4): Fire has void strike(Length far)"],
	["interface Odd { void crack(Length by); }\nclass Vase : Entity, Breakable, Odd { void crack(int by) { } }", 6, "Vase can't be both Breakable and Odd: one asks for void crack(int by), the other for void crack(Length by)"],
	["use pack \"deals\";\nclass Box : Deals.Chest { void open(int keys) { } }", 6, "Box has to write int price(): Deals.Chest asks for it (deals.ir5f, line 11)"],
	# Making one
	["class A : Enemy { void main() {\nsummon(Guardian, at=This); } }\n" + FIRE, 6, "Guardian is abstract: here it takes a class that extends it, like Fire"],
	["class A : Enemy { void main() {\nsummon(Guardian(anger=3), at=This); } }", 6, "Guardian is abstract"],
	["class A : Enemy { void main() {\nsummon(Switchable, at=This); } }\n" + DOOR, 6, "Switchable is an interface: here it takes a class that has it, like Door"],
	["abstract class B : Bullet { shape = Shape.RICE; color = Color.RED; } class A : Enemy { void main() {\nB.fire(0deg, 1px); } }", 6, "B is abstract"],
	["abstract class P : Pattern { void main() { } } class A : Enemy { void main() {\nrun(P()); } }", 6, "P is abstract"],
	["abstract class N : NonSpell { time = 9s; } class Z : Boss { name = 'Z';\nbars = [[N]]; }", 6, "N is abstract"],
	["class Fire : Guardian { Length reach() { return 1px; } void strike(int times) {\nsuper.strike(times); } }", 6, "strike has no code in Guardian: it's abstract there"],
	# Writing one
	["class A : Enemy {\nabstract void go(); }", 6, "go is abstract, so its class is too: abstract class A"],
	["abstract class A : Enemy {\nabstract void go() { } }", 6, "an abstract method has no code"],
	["abstract class A : Enemy {\nprivate abstract void go(); }", 6, "an abstract method can't be private"],
	["abstract class A : Enemy {\nabstract int count = 3; }", 6, "only a method can be abstract"],
	["class A : Enemy {\nvoid go(); }", 6, "go needs its code"],
	["\nabstract Enemy a = null;", 6, "abstract goes before a class"],
	["interface I {\nint count = 0; }", 6, "an interface only has methods"],
	["interface I {\nvoid go() { } }", 6, "an interface has no code"],
	["interface I {\nint count(); }", 6, "an interface's methods are void"],
	["interface I {\nprotected void go(); }", 6, "protected can't go here"],
	["interface I {\nvoid on_death(); }", 6, "on_death is called by the engine"],
	["interface I {\nvoid move(); }", 6, "move() is already a built-in function"],
	["interface I { void go();\nvoid go(); }", 6, "I has two methods called go"],
	["\ninterface Enemy { }", 6, "Enemy is a built-in name"],
	["class I : Enemy { }\ninterface I { }", 6, "I is already a class"],
	["enum I { B, C }\ninterface I { }", 6, "I is already an enum"],
	["\ninterface I : I { }", 6, "I extends itself"],
	["\ninterface I : Guardian { }", 6, "an interface only extends interfaces"],
	# Naming them
	["\nclass Door : Switchable { }", 6, "Switchable is an interface: the class it extends goes first"],
	["\nclass Door : Entity, Guardian { }", 6, "Guardian is a class, not an interface: a class only extends one"],
	["\nclass Door : Entity, Enemy { }", 6, "Enemy is a class, not an interface"],
	["\nclass Door : Entity, Breakabel { }", 6, "unknown interface Breakabel - did you mean Breakable?"],
	["class D : Entity { void crack(int by) { } }\nclass Door : D, Breakable, Breakable { }", 6, "Door has Breakable twice"],
	["\nclass P : Pattern, Breakable { void main() { } void crack(int by) { } }", 6, "a Pattern can't have an interface"],
	["use pack \"deals\";\nclass D : Entity, Deals.Hidden { void hide() { } }", 6, "Hidden is pack_private in Deals"],
	# Using them
	[USED % "Switchable s = one;", 6, "s needs a Switchable"],
	[USED % "Switchable s = find_nearest(Switchable); s.start(crack(1));", 6, "start needs a method of Switchable"],
	[USED % "Switchable s = find_nearest(Switchable); s.turn_off();", 6, "another enemy runs its methods by itself: s.start(turn_off(...))"],
	[USED % "Switchable s = find_nearest(Switchable); s.start(turn_on());", 6, "turn_on needs times"],
	[USED % "if (one is Guardian) { wait(1f); } one.start(calm());", 6, "say which class it is"],
	[USED % "if (one is Guardian || one.anger > 0) { wait(1f); }", 6, "an enemy has no .anger"],
	[USED % "if (one is Guardian) { one = null; one.start(calm()); }", 6, "say which class it is"],
	[USED % "if (This.x is Door) { }", 6, "is tells what an enemy or an entity is"],
	[USED % "if (one is Color) { }", 6, "is needs a class"],
	[USED % "if (one is) { }", 6, "the class after is needs a name"],
]

# What StgWarnings says: [script, the only warning, "" for none]
const WARNED := [
	["class Door : Entity, Breakable { void crack(int by) { } }\nclass A : Enemy { void main() { summon(Door, at=This); Breakable b = find_nearest(Breakable); b.start(crack(1)); } }", ""],
	["class Door : Entity, Breakable { void crack(int by) { } }", "nothing starts crack()"],
]
const WARNED_BASE := "interface Breakable { void crack(int by); }\n"

# Every problem found
func run() -> PackedStringArray:
	var tools = load("res://tests/visibility_tests.gd")
	var problems := PackedStringArray()
	var before := ScriptFolder.root
	ScriptFolder.root = tools.TEST_ROOT
	for name in WORKING:
		var errors: PackedStringArray = tools.try_script(BASE + WORKING[name])
		if not errors.is_empty():
			problems.append("%s should work, says %s" % [name, errors])
	for refused in REFUSED:
		var errors: PackedStringArray = tools.try_script(BASE + refused[0])
		if errors.size() != 1 or not errors[0].begins_with("mistake:%d:" % refused[1]) or not errors[0].contains(refused[2]):
			problems.append("'%s' should say only '%s' (line %d), says %s" % [refused[0], refused[2], refused[1], errors])
	for script in WARNED:
		var c: StgCompiler = load("res://tests/warning_tests.gd").compile(WARNED_BASE + script[0])
		if not c.errors.is_empty() or c.warnings.size() != int(script[1] != "") or (script[1] != "" and not c.warnings[0].contains(script[1])):
			problems.append("'%s' should warn '%s', says %s %s" % [script[0], script[1], c.errors, c.warnings])
	# An abstract class alone can't be played, and isn't in a pack's list
	if not "".join(tools.try_script(BASE)).contains("nothing to run") or not "".join(tools.try_script(BASE, "mistake", "Guardian")).contains("Guardian is abstract: it can't be played"):
		problems.append("an abstract class shouldn't be played")
	var listed := StgCompiler.pack_classes("deals", StgLibrary.PATTERNS)
	if listed != ["Ring"]:
		problems.append("the list of the pack deals should be Ring, is %s" % [listed])
	ScriptFolder.root = before
	return problems
