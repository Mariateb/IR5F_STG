extends RefCounted
# The mistakes found while playing (test "errors"): each one is made in a
# script, in a file it uses and in a pack, and must be reported with that file,
# the line marked //! (#! in ECL), the class and the method.

const Listener := preload("res://tests/damage_tests.gd").Listener
const FRAMES := 70   # an attack begins after StgLibrary.ATTACK_INTRO
const MARK := "//!"
const ECL_MARK := "#!"
const COMMON := """class Rice : Bullet { shape = Shape.RICE; color = Color.RED; }
"""

# [what's wrong, the message, the class and method it's in, what the stage does, classes]
const CASES := [
	["a division by zero, in a statement on two lines", "division by zero: the result is 0", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		int zero = 0;
		wait(2f);
		print(7 //!
			/ zero, 1);
	}
}"""],
	["a remainder by zero, in a method called from another one", "division by zero: the result is 0", "Bad, count", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		wait(2f);
		This.count(0);
	}
	void count(int n) {
		wait(1f);
		print(7 % n); //!
	}
}"""],
	["a speed out of range", "the speed of the game goes from 0.1x to 1x, not 2x", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		wait(2f);
		set_game_speed(2x); //!
	}
}"""],
	["a mistake in the parent class", "division by zero: the result is 0", "Base, count", "spawn(Bad, at=(100px, 100px));", """
class Base : Enemy {
	void count(int n) {
		print(7 % n); //!
	}
}
class Bad : Base {
	void main() { This.count(0); }
}"""],
	["a mistake in a field", "division by zero: the result is 0", "Bad", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	hp = 10;
	int share = 100 / (Player.power - Player.power); //!
	void main() { print(This.share); }
}"""],
	["a mistake in a field of an enemy of a map", "division by zero: the result is 0", "Small", "load_map(Bad);", """
class Small : Enemy {
	hp = 10;
	int share = 100 / (Player.power - Player.power); //!
	void main() { wait(100f); }
}
class Bad : Map {
	rows = [
		"......",
		"..S...",
		"......",
	];
	S = Small;
}"""],
	["a mistake in a method outside the classes", "division by zero: the result is 0", "share", "spawn(Bad, at=(100px, 100px));", """
int share(int n) {
	return 100 / n; //!
}
class Bad : Enemy {
	void main() { int zero = 0; print(share(zero)); }
}"""],
	["a mistake where bullets burst", "division by zero: the result is 0", "Seed, on_burst", "spawn(Bad, at=(100px, 100px));", """
class Seed : Bullet {
	shape = Shape.ORB; color = Color.BLUE;
	void main() { wait(5f); burst(); }
	void on_burst() {
		int zero = 0;
		Rice.fire_ring(4 / zero, 0deg, speed=1px); //!
	}
}
class Bad : Enemy {
	void main() { Seed.fire_ring(8, 0deg, speed=1px); wait(100f); }
}"""],
	["a mistake in a curve", "division by zero: the result is 0", "Wave, get_point", "spawn(Bad, at=(100px, 100px));", """
class Wave : Curve {
	int zero = 0;
	Point get_point(Angle t) {
		return (cos(t, 50px), 60px / This.zero); //!
	}
}
class Bad : Enemy {
	void main() { Rice.fire_along(Wave(), 12, speed=1px, direction=Along.EXPAND); wait(100f); }
}"""],
	["a loop that never waits", "this loop never waits: put a wait(...) in it", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		int n = 0;
		repeat 3 { n += 1; }
		while (n < 1000) { //!
			n += 1;
			if (n > 100) {
				n = 0;
			}
		}
	}
}"""],
	["a while that never waits, with others in it", "this loop never waits: put a wait(...) in it", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	int n = 0;
	void count() {
		repeat 5 {
			This.n += 1;
		}
	}
	void main() {
		wait(1f);
		while (This.n >= 0) { //!
			repeat 5 {
				This.count();
			}
		}
	}
}"""],
	["a method that calls itself", "methods calling each other more than 8 deep: it stops here (does one call itself?)", "Bad, dig", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() { This.dig(); }
	void dig() {
		This.dig(); //!
	}
}"""],
	["loops in loops", "loops more than 8 deep in each other: it stops here", "Bad, inside", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		repeat 2 { repeat 2 { repeat 2 { repeat 2 { repeat 2 {
			This.inside();
		} } } } }
	}
	void inside() {
		repeat 2 { repeat 2 { repeat 2 {
			repeat 2 { //!
				wait(1f);
			}
		} } }
	}
}"""],
	["too many methods at once", "this enemy already runs 8 methods: one more doesn't start", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		repeat 9 {
			start(This.sit()); //!
		}
		wait(100f);
	}
	void sit() { wait(100f); }
}"""],
	["no room left for a method the engine starts", "this enemy already runs 8 methods: one more doesn't start", "Bad, main", "spawn(Bad, at=(100px, 100px)); wait(5f); send(\"go\");", """
class Bad : Enemy {
	void main() {
		on_message("go") {
			print(1); //!
		}
		repeat 7 { start(This.sit()); }
		wait(100f);
	}
	void sit() { wait(100f); }
}"""],
	["a full list", "a list holds 64 values at most: this one isn't added", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		int[] list;
		for (int i = 0; i < 70; i++) {
			list.add(i); //!
		}
		wait(100f);
	}
}"""],
	["too many on_message", "an enemy has 8 on_message at most: this one is ignored", "Bad, main", "spawn(Bad, at=(100px, 100px)); wait(500f); send(\"go\");", """
class Bad : Enemy {
	void main() {
		repeat 9 {
			on_message("go") { print(1); } //!
		}
		wait(100f);
	}
}"""],
	["too many on_hp", "more than 6 on_hp or on_phase waiting on one health bar, with its next attacks: this one is ignored", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	hp = 100;
	void main() {
		repeat 7 {
			on_hp(50) { print(1); } //!
		}
		wait(100f);
	}
}"""],
	["too many on_time_left", "more than 4 on_time_left waiting: this one is ignored", "Act, main", "spawn(Bad, at=(100px, 100px));", """
class Act : NonSpell {
	hp = 100; time = 20s;
	void main() {
		repeat 5 {
			on_time_left(5s) { print(1); } //!
		}
		wait(100f);
	}
}
class Bad : Boss { name = "Boss"; bars = [[Act]]; }"""],
	["too many walls", "64 walls at most: this one isn't placed", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		repeat 65 {
			place_wall((0px, 200px), (20px, 216px)); //!
		}
		wait(100f);
	}
}"""],
	["too many zones", "64 zones, attractions and warnings at most: this one is ignored", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		repeat 65 {
			Rice.all.place_zone(radius=70px, speed=0.4x, time=5s, at=Field.center); //!
		}
		wait(100f);
	}
}"""],
	["too many enemies", "there are already %d enemies: this one doesn't come in" % GameBoard.MAX_ENEMIES, "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Small : Enemy { void main() { wait(100f); } }
class Bad : Enemy {
	void main() {
		repeat 600 {
			summon(Small, at=This); //!
		}
		wait(100f);
	}
}"""],
	["no boss", "there's no boss: its place and its HP are 0 (check This.boss.is_alive first)", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		print(This.boss.hp); //!
	}
}"""],
	["a second team", "there's already a BossTeam: only one can fight at a time", "Bad", "spawn(Bad); wait(2f); spawn(Bad);", """
class Act : NonSpell { hp = 100; time = 20s; void main() { wait(100f); } }
class Left : Boss { name = "Left"; bars = [[Act]]; }
class Right : Boss { name = "Right"; bars = [[Act]]; }
class Bad : BossTeam { //!
	bosses = [Left, Right];
}"""],
	["too much scenery", "GOB / GBX: more than 64 objects at once", "Bad, main", "spawn(Bad, at=(100px, 100px));", """
class Bad : Enemy {
	void main() {
		repeat 65 {
			Background.add_object(Prop.LANTERN, at=(-120px, 60px)); //!
		}
		wait(100f);
	}
}"""],
]

# [what's wrong, the message, the label it's in, code]
const ECL_CASES := [
	["a division by zero", "division by zero: the result is 0", "main", """
main:
	SET $0 0
	PAU 2
	SET $1 (7 / $0) #!
	PAU 100"""],
	["a loop without PAU", "more than 10000 instructions in one frame (a loop without PAU?), stopped", "spin", """
main:
	SET $0 0
spin:
	REP #!
		SET $0 ($0 + 1)
	END"""],
	["RET without CAL", "RET without CAL", "main", """
main:
	PAU 1
	RET #!"""],
	["CTY without a card", "CTY goes right after a spell card (CRD)", "main", """
main:
	CTY TIMEOUT #!
	PAU 100"""],
	["an unknown sound", "SFX: unknown sound 999", "main", """
main:
	SFX 999 #!
	PAU 100"""],
	["MCR without a curve", "MCR needs a CRV before it", "main", """
main:
	MCR 60 #!
	PAU 100"""],
]

# [what's wrong, the message, the class and method, is it the bomb, classes with a Shot and a Blast]
const PLAYER_CASES := [
	["a division by zero in a shot", "division by zero: the result is 0", "Shot, main", false, """
class Needle : PlayerShot { sprite = Sprite.NEEDLE; damage = 2; }
class Shot : ShotType {
	name = "Shot"; bomb = Blast;
	void main() {
		int zero = 0;
		wait(2f);
		Needle.fire(-90deg, speed=10px / zero); //!
	}
}
class Blast : Bomb { duration = 60f; void main() { wait(10f); } }"""],
	["a loop that never waits in a shot", "this loop never waits: put a wait(...) in it", "Shot, main", false, """
class Needle : PlayerShot { sprite = Sprite.NEEDLE; damage = 2; }
class Shot : ShotType {
	name = "Shot"; bomb = Blast;
	void main() {
		int n = 0;
		while (n >= 0) { //!
			n = 1;
			n = n * 2;
			n = n + 3;
			if (n == 2) {
				wait(1f);
			}
		}
	}
}
class Blast : Bomb { duration = 60f; void main() { wait(10f); } }"""],
	["a division by zero in a bomb", "division by zero: the result is 0", "Blast, main", true, """
class Needle : PlayerShot { sprite = Sprite.NEEDLE; damage = 2; }
class Shot : ShotType {
	name = "Shot"; bomb = Blast;
	void main() { wait(10f); }
}
class Blast : Bomb {
	duration = 60f;
	void main() {
		int zero = 0;
		wait(5f);
		clear_bullets(50px / zero); //!
		wait(10f);
	}
}"""],
]

var problems := PackedStringArray()
var listener := Listener.new()
var folder := "user://errors_%d" % OS.get_process_id()   # tests can run side by side
var checked := 0

# Runs everything; the problems it found
func run() -> PackedStringArray:
	var root := ScriptFolder.root
	OS.add_logger(listener)
	ScriptFolder.root = folder   # its packs are the test's
	DirAccess.make_dir_recursive_absolute(folder + "/packs/broken")
	write("packs/broken/pack.json", "{ \"name\": \"Broken\" }")
	for case in CASES:
		in_script(case)
		in_used_file(case)
		in_pack(case)
	for case in ECL_CASES:
		in_ecl(case)
	for case in PLAYER_CASES:
		in_player_script(case)
	repeats_are_counted()
	ScriptFolder.root = root
	OS.remove_logger(listener)
	ECLScripts.clear()
	for file in ["packs/broken/pack.json", "packs/broken/bad.ir5f", "packs/broken", "packs", "main.ir5f", "used.ir5f", "main.txt", "used.txt", ""]:
		DirAccess.remove_absolute(folder.path_join(file))
	return problems

func write(file: String, text: String) -> String:
	var path := folder.path_join(file)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	return path

# The line with the mark
func marked(text: String, mark := MARK) -> int:
	return text.left(text.find(mark)).count("\n") + 1

func stage(calls: String) -> String:
	return "class Level : Stage { void main() { %s wait(1000f); } }\n" % calls

func in_script(case: Array) -> void:
	var text: String = COMMON + case[4] + "\n" + stage(case[3])
	var path := write("main.ir5f", text)
	expect(case[0] + ", in a script", play(path), "STG %s:%d: %s (%s)" % [path, marked(text), case[1], case[2]])

func in_used_file(case: Array) -> void:
	var text: String = COMMON + "\n\n\n" + case[4]
	var used := write("used.ir5f", text)
	var path := write("main.ir5f", "use \"used.ir5f\";\n" + stage(case[3]))
	expect(case[0] + ", in a file it uses", play(path), "STG %s:%d: %s (%s)" % [used, marked(text), case[1], case[2]])

func in_pack(case: Array) -> void:
	var text: String = "\n\n\n\n\n" + COMMON + case[4]
	var used := write("packs/broken/bad.ir5f", text)
	var path := write("main.ir5f", "use pack \"broken\";\n" + stage(case[3].replace("(Bad", "(Broken.Bad")))
	expect(case[0] + ", in a pack", play(path), "STG %s:%d: %s (Broken.%s)" % [used, marked(text), case[1], case[2]])

func in_ecl(case: Array) -> void:
	var path := write("main.txt", case[3])
	expect(case[0] + ", in ECL", play(path), "ECL %s:%d: %s (%s)" % [path, marked(case[3], ECL_MARK), case[1], case[2]])
	var used := write("used.txt", "\n\n" + case[3])
	path = write("main.txt", "USE Used used.txt\nmain:\n\tESP Used px(100) px(100) 10\n\tPAU 1000")
	expect(case[0] + ", in an ECL file it uses", play(path), "ECL %s:%d: %s (%s)" % [used, marked(case[3], ECL_MARK) + 2, case[1], case[2]])

func in_player_script(case: Array) -> void:
	for is_used in [false, true]:
		var text: String = "\n\n" + case[4]
		var at := write("used.ir5f" if is_used else "main.ir5f", text)
		var path := write("main.ir5f", "use \"used.ir5f\";\nclass Mine : Shot { }\n") if is_used else at
		listener.forget()
		ECLScripts.clear()
		var character := Character.new()
		character.sprite_names = { "NEEDLE": 0 }
		character._path = folder + "/character.json"
		character.script_path = path
		var compiled := character.compile_script(path.get_file(), false)
		if compiled.is_empty():
			problems.append("%s: it doesn't compile: %s" % [case[0], listener.ours])
			return
		character.use_script(compiled)
		var game := GameState.new(12345, PlayerState.new(character))
		for n in FRAMES:
			game.step(PlayerState.IN_BOMB if case[3] and n == 5 else (0 if case[3] else PlayerState.IN_SHOT))
		expect(case[0] + (", in a file it uses" if is_used else ""), true, "STG %s:%d: %s (%s)" % [at, marked(text), case[1], case[2]])

# Plays a stage. False if it doesn't compile
func play(path: String) -> bool:
	ECLScripts.clear()
	listener.forget()
	var game := GameState.new(12345)
	if not game.enemies.start_stage(path):
		return false
	for n in FRAMES:
		game.step(0)
	return true

# One message, and that one
func expect(title: String, is_played: bool, message: String) -> void:
	checked += 1
	if not is_played:
		problems.append("%s: it doesn't compile: %s" % [title, listener.ours])
	elif Array(listener.ours) != [message] or not listener.internal.is_empty():
		problems.append("%s:\n    it says %s\n    not     %s" % [title, listener.ours + listener.internal, [message]])

# The same mistake again: said once, counted, and said again once the scripts are loaded again
func repeats_are_counted() -> void:
	var path := write("main.ir5f", """class Level : Stage {
	void main() { int zero = 0;
		repeat 5 { print(1 / zero); wait(1f); }
	}
}""")
	for time in 2:
		var message := "STG %s:3: division by zero: the result is 0 (Level, main)" % path
		expect("the same mistake 5 times", play(path), message)
		if ScriptReport.counts != { message: 5 }:
			problems.append("the same mistake 5 times: it counts %s" % ScriptReport.counts)
