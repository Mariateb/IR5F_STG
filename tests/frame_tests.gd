extends "res://tests/feature_tests.gd"
# The rules of the chapter "What happens in a frame" of the reference (test
# "frames"): one case per rule, a short script and the lines it must print on
# each frame. Every case is played again from snapshots taken all along it: it
# must end the same.

const Listener := preload("res://tests/damage_tests.gd").Listener
const ROLLBACK_EVERY := 3   # frames between two of the snapshots

# A stage with one enemy, whose code comes first
const ONE_ENEMY := """class One : Enemy { hp = 100; %s }
class Level : Stage { void main() { spawn(One, at=(100px, 100px)); wait(1000f); } }"""

# A stage with a boss, whose attacks come first: their main starts on frame ATTACK
const ONE_BOSS := """%s
class One : Boss { name = 'One'; bars = [[%s]]; }
class Level : Stage { void main() { spawn(One, at=(100px, 100px)); wait(1000f); } }"""
const ATTACK := StgLibrary.ATTACK_INTRO

# What a task is doing when something ends: waiting, in a loop, in a method it called
const TICKING := """int n = 0;
	void count() { repeat 100 { This.tick(); } }
	void tick() { This.n++; print('tick', This.n); wait(2f); }
"""

# [rule, frames, keys, script, lines, damage to the enemies: { before this frame: how much }]
const RULES := [
	# --- What runs first ---
	["the stage runs first, then the enemies by place", 3, [], """
class Low : Enemy { void main() { print('low'); wait(1f); print('low again'); } }
class High : Enemy { void main() { print('high'); wait(1f); print('high again'); } }
class Level : Stage { void main() { spawn(Low, at=(10px, 10px)); spawn(High, at=(50px, 10px)); print('stage'); wait(1f); print('stage again'); wait(100f); } }""",
		["@0 stage", "@0 low", "@0 high", "@1 stage again", "@1 low again", "@1 high again"]],

	["an enemy that takes a place before its summoner's starts on the next frame", 8, [], """
class Gone : Enemy { void main() { wait(2f); disappear(); } }
class New : Enemy { void main() { print('new'); } }
class Caller : Enemy { void main() { wait(4f); print('call'); spawn(New, at=(80px, 10px)); spawn(New, at=(90px, 10px)); wait(100f); } }
class Level : Stage { void main() { spawn(Gone, at=(10px, 10px)); spawn(Caller, at=(50px, 10px)); wait(100f); } }""",
		["@4 call", "@4 new", "@5 new"]],

	["a task starts on the same frame, once the one that started it waits", 3, [], ONE_ENEMY % """
	void main() { start(This.other()); print('main'); wait(1f); print('main again'); wait(100f); }
	void other() { print('other'); wait(1f); print('other again'); }""",
		["@0 main", "@0 other", "@1 main again", "@1 other again"]],

	["a task that takes a place before its starter's starts on the next frame", 5, [], ONE_ENEMY % """
	void main() { start(This.second()); }
	void second() { wait(2f); print('second'); start(This.third()); wait(100f); }
	void third() { print('third'); }""",
		["@2 second", "@3 third"]],

	["an enemy moves after its tasks", 4, [], ONE_ENEMY % """
	void main() { move(0deg, speed=2px); print(This.x); wait(1f); print(This.x); wait(1f); print(This.x); wait(100f); }""",
		["@0 100px", "@1 102px", "@2 104px"]],

	["the player moves before the enemies", 4, [[2, RIGHT]], """
class Level : Stage { void main() { Length x = Player.x; forever { print(Player.x > x); x = Player.x; wait(1f); } } }""",
		["@0 0", "@1 0", "@2 1", "@3 1"]],

	["a new bullet moves on the frame it's fired", 3, [], """
class Level : Stage { void main() { Rice.fire(0deg, speed=10px, at=(100px, 100px)); print(count_bullets(at=(100px, 100px), radius=1px)); wait(1f); print(count_bullets(at=(110px, 100px), radius=1px)); wait(100f); } }""",
		["@0 1", "@1 1"]],

	["on_burst runs on the frame after the burst, after every task", 6, [], """
class Seed : Bullet { shape = Shape.ORB; color = Color.RED; void main() { wait(2f); burst(); } void on_burst() { print('burst'); } }
class Level : Stage { void main() { Seed.fire(0deg, speed=1px, at=(100px, 100px)); forever { print(count_bullets(at=(100px, 100px), radius=50px)); wait(1f); } } }""",
		["@0 1", "@1 1", "@2 1", "@3 0", "@3 burst", "@4 0", "@5 0"]],

	# --- on_ methods ---
	["a message is heard on the next frame, but not by who comes in then", 6, [], """
class Ear : Entity { void main() { on_message('hey') { print('heard'); } wait(100f); } }
class Level : Stage { void main() { spawn(Ear, at=(10px, 10px)); wait(3f); send('hey'); print('sent'); wait(1f); spawn(Ear, at=(50px, 10px)); wait(100f); } }""",
		["@3 sent", "@4 heard"]],

	["the order of the on_ methods of one frame", 40, [[20, BOMB], [21, 0]], """
class All : Enemy { hp = 1000;
	void main() { on_message('m') { print('message'); } forever { print('main'); wait(1000f); } }
	void on_player_bomb() { print('bomb'); }
	void on_shot(int damage) { print('shot', damage); }
}
class Level : Stage { void main() { spawn(All, at=(100px, 100px)); wait(20f); send('m'); wait(1000f); } }""",
		["@0 main", "@20 bomb", "@21 message", "@21 shot 7"], { 21: 7 }],

	# --- Deaths ---
	["a dying enemy's tasks run one last time, then on_death on the next frame", 8, [], ONE_ENEMY % """
	void main() { forever { print('main'); wait(1f); } }
	void on_death() { print('dead'); wait(2f); print('gone'); }""",
		["@0 main", "@1 main", "@2 main", "@3 main", "@4 dead", "@6 gone"], { 3: 100 }],

	["die() stops its method at once, and the others after this frame", 6, [], ONE_ENEMY % """
	void main() { start(This.other()); wait(2f); This.end(); print('never'); }
	void end() { die(); print('never'); }
	void other() { forever { print('other'); wait(1f); } }
	void on_death() { print('dead'); }""",
		["@0 other", "@1 other", "@2 other", "@3 dead"]],

	["die() doesn't stop an on_death, nor who tells another enemy to die", 8, [], """
class Small : Enemy { hp = 5; void main() { wait(100f); } void on_death() { die(); print('small'); } }
class Level : Stage { void main() { Small one = spawn(Small, at=(10px, 10px)); wait(2f); one.die(); print('told'); wait(100f); } }""",
		["@2 told", "@3 small"]],

	["disappear() stops everything at once", 6, [], ONE_ENEMY % """
	void main() { start(This.other()); wait(2f); disappear(); print('never'); }
	void other() { forever { print('other'); wait(1f); } }
	void on_death() { print('never'); }""",
		["@0 other", "@1 other"]],

	# --- What becomes of tasks ---
	["tasks end with their enemy, whatever they're doing", 12, [], ONE_ENEMY % (TICKING + """
	void main() { start(This.count()); start(This.late()); wait(100f); }
	void late() { wait(8f); print('never'); }"""),
		["@0 tick 1", "@2 tick 2", "@4 tick 3"], { 5: 100 }],

	["a familiar is gone when the enemy it belongs to dies, before its on_death", 12, [], """
class Small : Enemy { void main() { forever { print('small'); wait(2f); } } }
class Big : Enemy { hp = 50; void main() { summon(Small, at=(50px, 50px)); wait(5f); die(); wait(100f); } void on_death() { wait(4f); print('dead'); } }
class Level : Stage { void main() { spawn(Big, at=(100px, 100px)); wait(100f); } }""",
		["@0 small", "@2 small", "@4 small", "@10 dead"]],

	["a stopped task is over at once: its turn of this frame too", 6, [], ONE_ENEMY % (TICKING + """
	void main() { Task t = start(This.count()); wait(2f); t.stop(); print(t.is_running); wait(100f); }"""),
		["@0 tick 1", "@2 0"]],

	["a task that had its turn already keeps it", 6, [], ONE_ENEMY % """
	Task first = null;
	void main() { This.first = start(This.ticks()); start(This.stopper()); wait(100f); }
	void ticks() { forever { print('tick'); wait(1f); } }
	void stopper() { wait(2f); This.first.stop(); print('stop'); }""",
		["@0 tick", "@1 tick", "@2 tick", "@2 stop"]],

	["a task can stop itself: nothing after it runs", 6, [], ONE_ENEMY % """
	Task me = null;
	void main() { This.me = start(This.work()); wait(4f); print(This.me.is_running); wait(100f); }
	void work() { wait(2f); print('before'); This.me.stop(); print('never'); }""",
		["@2 before", "@4 0"]],

	["a task goes on when the one that started it ends or is stopped", 9, [], ONE_ENEMY % """
	void main() { Task t = start(This.first()); wait(3f); t.stop(); wait(100f); }
	void first() { start(This.second()); wait(100f); }
	void second() { forever { print('second'); wait(3f); } }""",
		["@0 second", "@3 second", "@6 second"]],

	["the variable of a task that's over never means another one", 10, [], ONE_ENEMY % """
	void main() { Task old = start(This.short()); wait(3f); print(old.is_running); Task late = start(This.long());
		print(old.is_running, late.is_running); old.stop(); wait(2f); print(late.is_running); wait(100f); }
	void short() { wait(1f); }
	void long() { forever { print('long'); wait(2f); } }""",
		["@3 0", "@3 0 1", "@3 long", "@5 1", "@5 long", "@7 long", "@9 long"]],

	["stop_other_tasks leaves the one that calls it", 8, [], ONE_ENEMY % (TICKING + """
	void main() { start(This.count()); wait(3f); stop_other_tasks(); print('alone'); wait(2f); print('still'); }"""),
		["@0 tick 1", "@2 tick 2", "@3 alone", "@5 still"]],

	["on_hp stops the tasks, and its block starts on the next frame", 10, [], ONE_ENEMY % (TICKING + """
	void main() { on_hp(50) { print('half', This.n); } start(This.count()); forever { wait(1f); } }"""),
		["@0 tick 1", "@2 tick 2", "@4 tick 3", "@5 half 3"], { 4: 60 }],

	# --- Stopped time ---
	["stopped time holds the other enemies' tasks, and they take up their wait where it was", 20, [], """
class Clock : Enemy { void main() { forever { print('clock'); wait(4f); } } }
class Stopper : Enemy { void main() { start(This.own()); wait(2f); stop_time { print('stop'); wait(6f); } print('go'); wait(100f); }
	void own() { wait(5f); print('own'); } }
class Level : Stage { void main() { spawn(Clock, at=(10px, 10px)); spawn(Stopper, at=(50px, 10px)); wait(1000f); } }""",
		["@0 clock", "@2 stop", "@5 own", "@8 go", "@10 clock", "@14 clock", "@18 clock"]],

	# --- Sections ---
	["restarting from a section plays what's before it at once, tasks included", 12, [], """
class Level : Stage {
	int n = 0;
	void main() { start(This.count()); wait(4f); section('two'); print('two', This.n); wait(2f);
		if (get_kept_value('again', 0) == 0) { keep_value('again', 1); print('again'); restart_from('two'); print('never'); } wait(100f); }
	void count() { forever { This.n++; wait(1f); } }
}""", ["@4 two 4", "@6 again", "@6 two 4"]],
	# --- The player, seen by the enemies ---
	["what the player touches, grazes or is hit by is told on the next frame", 24, [], """
class Plate : Entity { void main() { wait(100f); } void on_touch() { print('touch'); } }
class Level : Stage { void main() { wait(2f); spawn(Plate, at=Player); wait(2f); Rice.fire(0deg, speed=0px, at=Player + (12px, 0px)); print('near'); wait(2f); Rice.all.clear(); Rice.fire(0deg, speed=0px, at=Player); print('on'); wait(100f); }
	void on_graze() { print('graze'); }
	void on_player_hit() { print('hit'); } }""",
		["@3 touch", "@4 near", "@5 graze", "@6 on", "@15 hit"]],

	# --- Several things at once ---
	["a death comes before on_hp", 6, [], ONE_ENEMY % """
	void main() { on_hp(50) { print('half'); } wait(100f); }
	void on_death() { print('dead'); }""", ["@3 dead"], { 2: 100 }],

	["on_shot runs until its first wait when the shot kills", 6, [], ONE_ENEMY % """
	void main() { wait(100f); }
	void on_shot(int damage) { print('shot', damage); wait(1f); print('never'); }
	void on_death() { print('dead'); }""", ["@2 shot 100", "@3 dead"], { 2: 100 }],

	["on_shot starts before on_touch", 8, [], """
class Plate : Entity { void main() { wait(100f); } void on_touch() { print('touch'); } void on_shot(int damage) { print('shot', damage); } }
class Level : Stage { void main() { spawn(Plate, at=Player); wait(1000f); } }""", ["@1 shot 7", "@1 touch"], { 1: 7 }],

	["with 8 methods running, on_shot doesn't start", 6, [], ONE_ENEMY % """
	void main() { repeat 7 { start(This.one()); } wait(100f); }
	void one() { wait(100f); }
	void on_shot(int damage) { print('never'); }""", [], { 2: 5 }],

	["the ninth task doesn't start", 4, [], ONE_ENEMY % """
	int n = 0;
	void main() { Task t = null; repeat 7 { t = start(This.one()); } print(t.is_running); t = start(This.one()); print(t.is_running); wait(100f); }
	void one() { This.n++; print(This.n); wait(100f); }""", ["@0 1", "@0 0", "@0 1", "@0 2", "@0 3", "@0 4", "@0 5", "@0 6", "@0 7"]],

	["wait(0f), and wait_until something true, don't wait; every waits after its block", 12, [], """
class Level : Stage { void main() { start(This.turns()); wait(3f); wait(0f); print('zero'); wait_until(1 == 1); print('until'); wait(100f); }
	void turns() { every 5f { print('turn'); wait(2f); } } }""", ["@0 turn", "@3 zero", "@3 until", "@7 turn"]],

	["a pattern that's run goes on in the same frame as it ends", 6, [], """
class Two : Pattern { void main() { repeat 2 { print('two'); wait(2f); } } }
class Level : Stage { void main() { run(Two()); print('done'); wait(100f); } }""", ["@0 two", "@2 two", "@4 done"]],

	["who stopped time dies: it goes on", 10, [], """
class Other : Enemy { void main() { forever { print('other'); wait(1f); } } }
class Stopper : Enemy { void main() { wait(2f); start(This.end()); stop_time { wait(50f); } }
	void end() { wait(3f); die(); }
	void on_death() { print('dead'); } }
class Level : Stage { void main() { spawn(Other, at=(10px, 10px)); spawn(Stopper, at=(50px, 10px)); wait(1000f); } }""",
		["@0 other", "@1 other", "@2 other", "@6 other", "@6 dead", "@7 other", "@8 other", "@9 other"]],

	["the task that stopped time is stopped: it goes on", 8, [], """
class Other : Enemy { void main() { forever { print('other'); wait(1f); } } }
class Stopper : Enemy { void main() { wait(1f); Task t = start(This.hold()); wait(3f); t.stop(); print('stopped'); wait(100f); }
	void hold() { stop_time { wait(50f); } } }
class Level : Stage { void main() { spawn(Other, at=(10px, 10px)); spawn(Stopper, at=(50px, 10px)); wait(1000f); } }""",
		["@0 other", "@1 other", "@4 stopped", "@5 other", "@6 other", "@7 other"]],

	["another stage starts on the next frame: the others finish this one", 6, [], """
class Two : Stage { void main() { print('two', enemy_count); } }
class Other : Enemy { void main() { forever { print('other'); wait(1f); } } }
class Level : Stage { void main() { spawn(Other, at=(10px, 10px)); wait(2f); go_to(Two); print('never'); } }""",
		["@0 other", "@1 other", "@2 other", "@3 two 0"]],
]

# Attacks of a boss: [rule, frames, the attacks, the ones of the bar, lines, damage].
# A main starts on frame 60 (StgLibrary.ATTACK_INTRO)
const ATTACKS := [
	["a card shot down ends its tasks, then on_end runs on the next frame", 75, """
class A : SpellCard { name = 'A'; hp = 100; time = 20s;
	void main() { start(This.count()); wait(1000f); }
	void on_end() { print('end', This.n); wait(3f); print('ended'); } %s }""" % TICKING, "A",
		["@60 tick 1", "@62 tick 2", "@64 tick 3", "@66 end 3", "@69 ended"], { 65: 100 }],

	["an attack's time starts with its main; its tasks have one last turn when it's over", 156, """
class A : SpellCard { name = 'A'; hp = 100; time = 90f;
	void main() { start(This.count()); wait(1000f); }
	void count() { print(time_left); wait(88f); forever { print(time_left); wait(1f); } }
	void on_end() { print('end'); } }""", "A", ["@60 90f", "@148 2f", "@149 1f", "@150 0f", "@151 end"]],

	["a non-spell's time starts with its main too", 156, """
class A : NonSpell { hp = 100; time = 90f;
	void main() { print(time_left); wait(89f); print(time_left); wait(1000f); }
	void on_end() { print('end'); } }""", "A", ["@60 90f", "@149 1f", "@151 end"]],

	["a card replaced by the next one ends its tasks", 160, """
class A : SpellCard { name = 'A'; hp = 100; time = 20s; void main() { start(This.count()); wait(1000f); } %s }
class C : SpellCard { name = 'C'; hp = 100; time = 20s; void main() { forever { print('next'); wait(3f); } } }""" % TICKING, "A, C",
		["@60 tick 1", "@62 tick 2", "@64 tick 3", "@156 next", "@159 next"], { 65: 100 }],

	["on_time_left stops the tasks, and its block starts on the next frame", 75, """
class A : SpellCard { name = 'A'; hp = 100; time = 65f;
	void main() { on_time_left(60f) { print('late', This.n, time_left); } start(This.count()); wait(1000f); } %s }""" % TICKING, "A",
		["@60 tick 1", "@62 tick 2", "@64 tick 3", "@66 late 3 59f"]],

	["on_hp comes before on_time_left", 75, """
class A : SpellCard { name = 'A'; hp = 100; time = 65f;
	void main() { on_time_left(60f) { print('late'); } on_hp(50) { print('half'); wait(1f); print('never'); } wait(1000f); } }""", "A",
		["@66 half", "@67 late"], { 65: 60 }],

	["end_attack() stops its method at once, and the others after this frame", 70, """
class A : SpellCard { name = 'A'; hp = 100; time = 20s;
	void main() { start(This.count()); wait(2f); end_attack(); print('never'); }
	void on_end() { print('end'); } %s }""" % TICKING, "A", ["@60 tick 1", "@62 tick 2", "@63 end"]],
]

# Numbers: [rule, what's printed, the values, before them]
const NUMBERS := [
	["a division drops what's after the point", "7 / 2, -7 / 2, seven / 2, minus / 2", "3 -3 3 -3"],
	["the remainder by a positive number is never negative", "7 % 3, -7 % 3, seven % 3, minus % 3", "1 2 1 2"],
	["a division by zero gives 0", "seven / zero, seven % zero", "0 0"],
	["a length is rounded to 1/256 of a pixel", "1px / 3 * 3 == 1px, 256px / 256 == 1px, 1px / 256 > 0px, 1px / 257 > 0px", "0 1 1 0"],
	["== and != see two angles of the same direction as equal", "350deg + 20deg == 10deg, turn + 160deg == 0deg, turn == -160deg, turn != -160deg", "1 1 1 0"],
	["and so are two angles one rounding apart, but no more", "350deg == -10deg, turn == -160deg && -160deg == turn, 10deg == 10.2deg, turn == 199.8deg", "1 1 0 0"],
	["a full turn is the same direction", "turn - 200deg == 360deg, 360deg != turn - 200deg, turn == 201deg", "1 0 0"],
	["< and > compare angles as they are", "turn * 3 > 360deg, -turn < 0deg, 350deg < 370deg", "1 1 1"],
	["numbers past 32 bits come around", "big + 1, minus - big", "-2147483648 2147483642"],
	["both sides of && and || are only done when they count", "zero != 0 && This.tell(2) == 2, zero == 0 || This.tell(2) == 2", "0 1"],
	["the right side of && and || only divides when it counts", "zero != 0 && 10 / zero > 1, zero == 0 || 10 % zero > 1", "0 1"],
	["? : only computes the one it chooses", "zero == 0 ? 5 : 10 / zero, zero == 0 ? This.tell(3) : This.tell(4)", "5 3", ["tell 3"]],
	["values are computed from left to right", "This.tell(5) - This.tell(6)", "-1", ["tell 5", "tell 6"]],
]
const NUMBER_SCRIPT := """class Level : Stage {
	int tell(int n) { print('tell', n); return n; }
	void main() { int seven = 7; int minus = -7; int zero = 0; int big = 2147483647; Angle turn = 200deg; print(%s); wait(100f); } }"""

# The rules that also report a mistake, and how many times (in each playthrough)
const MISTAKES := { "a division by zero gives 0": 2, "the ninth task doesn't start": 1, "with 8 methods running, on_shot doesn't start": 1 }

var listener := Listener.new()

func run() -> PackedStringArray:
	OS.add_logger(listener)
	for case in RULES:
		play_rule(case)
	for case in ATTACKS:
		play_rule([case[0], case[1], [], ONE_BOSS % [case[2], case[3]], case[4], case[5] if case.size() > 5 else {}])
	for case in NUMBERS:
		play_rule([case[0], 3, [], NUMBER_SCRIPT % case[1], (case[3] if case.size() > 3 else []).map(func(l): return "@0 " + l) + ["@0 " + case[2]]])
	play_player_side()
	play_drawing_last()
	OS.remove_logger(listener)
	return problems

static func count_rules() -> int:
	return RULES.size() + ATTACKS.size() + NUMBERS.size() + 5   # 5: play_player_side and play_drawing_last

# What the scripts don't see at once: the shots, the hits and the items come
# after the enemies and the bullets
func play_player_side() -> void:
	var title := "the player's side of a frame"
	var game := start(title, """class Target : Enemy { hp = 1000; void main() { wait(1000f); } void on_shot(int damage) { print('shot', damage); } void on_draw() { draw_text('{}', This, value=This.hp); } }
class Level : Stage { void main() { spawn(Target, at=Player - (0px, 60px)); wait(1000f); } }""")
	if game == null:
		return
	var e := game.enemies
	var hurt := -1
	var told := -1
	for n in 40:
		var lines := play(game, n, n + 1, [[0, SHOT]])
		if told == -1 and not lines.is_empty():
			told = n
		if hurt == -1 and e.hp[1] < 1000:
			hurt = n
			if e.drawings[0].text != "1000":
				fail("on_draw comes after the player's shots: it draws %s, the HP is %d" % [e.drawings[0], e.hp[1]])
	if hurt == -1 or told != hurt + 1:
		fail("a shot hits on frame %d, and on_shot runs on frame %d, not the next one" % [hurt, told])
	var hp: int = e.hp[1]
	e.damage(1, hp)
	if e.is_used[1] == 0:
		fail("an enemy dies as soon as it's hurt, not on its turn")
	var had := game.items.is_used.count(1)
	play(game, 40, 41, [])
	if e.is_used[1] == 1 or game.items.is_used.count(1) <= had:
		fail("what an enemy drops doesn't come on the frame it dies")
	game = start(title, "class Level : Stage { void main() { wait(2f); Rice.fire(0deg, speed=0px, at=Player); wait(100f); } }")
	play(game, 0, 2, [])
	var before: int = game.player.state
	play(game, 2, 3, [])
	if before != PlayerState.State.ALIVE or game.player.state != PlayerState.State.HIT:
		fail("a bullet fired on the player doesn't hit on the same frame")

# on_draw: once everything has moved
func play_drawing_last() -> void:
	var game := start("on_draw comes last", """class Mover : Enemy { void main() { move(0deg, speed=2px); wait(100f); } void on_draw() { draw_circle(This, 5px); } }
class Level : Stage { void main() { spawn(Mover, at=(100px, 100px)); wait(100f); } }""")
	if game == null:
		return
	for n in 3:
		play(game, n, n + 1, [])
		var x := game.enemies.x_pos[1] / float(GameBoard.UNIT)
		if game.enemies.drawings.size() != 1 or not is_equal_approx(game.enemies.drawings[0].values[0], x):
			fail("on_draw comes last: on frame %d it draws %s, the enemy is at %s" % [n, game.enemies.drawings, x])
			return

func play_rule(case: Array) -> void:
	var game := start(case[0], case[3])
	if game == null:
		return
	var damage: Dictionary = case[5] if case.size() > 5 else {}
	listener.forget()
	var had := ScriptReport.total
	var lines := []      # of each frame
	var snapshots := {}  # frame -> the game before it
	for n: int in case[1]:
		if n % ROLLBACK_EVERY == 1:
			snapshots[n] = game.snapshot()
		lines.append(play_frame(game, n, case[2], damage))
	if maxi(ScriptReport.total - had, listener.ours.size()) != MISTAKES.get(case[0], 0):   # the same one twice is only said once
		fail("%s: it reports %s, %d in all" % [case[0], listener.ours, ScriptReport.total - had])
	var end := game.state_hash()
	for from: int in snapshots:
		game.restore(snapshots[from])
		var again := range(from, case[1]).map(func(n): return play_frame(game, n, case[2], damage))
		if again != lines.slice(from) or game.state_hash() != end:
			fail("%s: going back to frame %d changes it" % [case[0], from])
			break
	var printed := []
	for frame in lines:
		printed.append_array(Array(frame))
	if printed != case[4]:
		fail("%s:\n    it prints %s\n    not       %s" % [case[0], printed, case[4]])

func play_frame(game: GameState, n: int, keys: Array, damage: Dictionary) -> PackedStringArray:
	if damage.has(n):
		var e := game.enemies
		for i in GameBoard.MAX_ENEMIES:
			if e.is_used[i] == 1 and e.is_stage[i] == 0:
				e.damage(i, damage[n])
	return play(game, n, n + 1, keys)
