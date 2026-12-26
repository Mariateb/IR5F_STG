extends RefCounted
# The stage features of the .ir5f language (test "stg"): each case is a short
# script that prints what happens, the keys held while it plays, and the lines
# it must print. Every case is also played again from a snapshot taken in the
# middle: it must end the same.

const UP := PlayerState.IN_UP
const DOWN := PlayerState.IN_DOWN
const LEFT := PlayerState.IN_LEFT
const RIGHT := PlayerState.IN_RIGHT
const SHOT := PlayerState.IN_SHOT
const BOMB := PlayerState.IN_BOMB
const FOCUS := PlayerState.IN_FOCUS

const COMMON := """class Rice : Bullet { shape = Shape.RICE; color = Color.RED; }
class Orb : Bullet { shape = Shape.ORB; color = Color.BLUE; }
"""

# [title, frames, keys: [[from this frame, keys]...], script, lines to print]
const CASES := [
	["shared stage values", 60, [], """
class Guard : Enemy { hp = 5; void main() { wait(2f); die(); } void on_death() { This.stage.keys += 1; } }
class Level : Stage {
	int keys = 0;
	void main() { spawn(Guard, at=Field.center); spawn(Guard, at=Field.center); wait_until(This.keys == 2); print(This.keys); This.stage.start(more(5)); wait(5f); }
	void more(int n) { This.keys += n; print(This.keys); }
}""", ["2", "7"]],

	["messages", 60, [], """
class Door : Entity { void main() { on_message("open") { print(This.x); } wait_for_message("close"); print(3); } }
class Level : Stage { void main() {
	spawn(Door, at=(10px, 10px)); spawn(Door, at=(20px, 10px)); wait(2f);
	send("open"); wait(5f); send("open"); wait(5f); send("close"); wait(5f); print(9);
} }""", ["10px", "20px", "10px", "20px", "3", "3", "9"]],

	["finding", 60, [], """
class Fairy : Enemy { hp = 50; void main() { wait(1000f); } }
class Red : Fairy { }
class Level : Stage { void main() {
	spawn(Fairy, at=(40px, 40px)); spawn(Red, at=(100px, 40px)); spawn(Red, at=(200px, 40px)); wait(3f);
	print(count_enemies(Fairy), count_enemies(Red));
	Fairy near = find_nearest(Fairy, to=(90px, 40px)); print(near.x);
	Fairy first = find_nearest(Fairy, to=(0px, 40px)); print(first.x);
	int sum = 0; for (Red one in find_all(Red)) { sum += 1; one.die(); } wait(2f);
	print(sum, count_enemies(Fairy));
	for (Fairy one in find_all(Fairy)) { one.disappear(); } wait(2f);
	Fairy left = find_nearest(Fairy); if (left == null) { print(7); }
	Rice.fire_ring(6, speed=0px, at=(50px, 50px)); wait(12f);
	print(count_bullets(at=(50px, 50px), radius=10px), count_bullets(at=(300px, 50px), radius=10px));
} }""", ["3 2", "100px", "40px", "2 1", "7", "6 0"]],

	["clearing a part of the field", 60, [], """
class Seed : Rice { }
class Level : Stage {
	// 9 x 5 bullets that don't move, 10 px apart around (100, 100)
	void rows() {
		clear_bullets();
		for (int y = -2; y < 3; y++) { for (int x = -4; x < 5; x++) { Rice.fire(0deg, 0px, at=(100px + x * 10px, 100px + y * 10px)); } }
	}
	void main() {
		This.rows(); print(clear_bullets(radius=10px, at=(100px, 100px)), count_bullets(at=(100px, 100px), radius=200px));
		This.rows(); print(clear_bullets(size=(40px, 20px), at=(100px, 100px)), count_bullets(at=(100px, 100px), radius=200px));
		This.rows(); print(clear_bullets(size=(40px, 20px), angle=90deg, at=(100px, 100px)));
		This.rows(); print(clear_bullets(size=(80px, 2px), angle=45deg, at=(100px, 100px)), clear_bullets(radius=20px, at=(300px, 300px)));
		print(count_bullets(at=(120px, 120px), radius=1px), count_bullets(at=(120px, 80px), radius=1px));   // 45deg goes down to the right
		This.rows(); print(clear_bullets(size=(30px, 2px), angle=45deg, at=(100px, 100px)));
		This.rows(); Orb.fire(0deg, 0px, at=(100px, 100px)); Seed.fire(0deg, 0px, at=(101px, 100px));
		print(Seed.all.clear(radius=5px, at=(100px, 100px)), Rice.all.clear(Speed.FAST, radius=5px, at=(100px, 100px)), Orb.all.clear());
		int n = clear_bullets(fade=Speed.SLOW); print(n, clear_bullets());
		int no = 0; This.rows(); if (no == 1 && clear_bullets() > 0) { print(-1); } print(count_bullets(at=(100px, 100px), radius=200px));
		Laser beam = Rice.fire_beam(90deg, length=200px, width=10px, warning=1f, duration=40f, at=(100px, 0px));
		clear_bullets(radius=300px, at=(100px, 100px)); print(beam.is_alive); clear_bullets(); print(beam.is_alive);
	}
}""", ["5 40", "15 30", "15", "5 0", "0 1", "3", "1 1 1", "44 0", "45", "1", "0"]],

	["timeline", 80, [], """
class Level : Stage { void main() {
	wait(7f);
	timeline {
		at 10f { print(1); wait(5f); }
		at 20f { print(2); wait(30f); }
		at 40f { print(3); }
	}
	print(4);
} }""", ["@17 1", "@27 2", "@57 3", "@57 4"]],

	["rhythm", 110, [], """
class Level : Stage { void main() {
	set_beat(120); wait(10f);
	wait_for_beat(); print(1); wait_for_beat(0.5); print(2);
	repeat 2 { wait(1beats); } print(3); wait(1f); wait_for_beat(4); print(4);
} }""", ["@30 1", "@45 2", "@105 3"]],

	["sections and checkpoints", 60, [[0, 0]], """
class Level : Stage {
	int tries = 0;
	void main() {
		This.tries = get_kept_value("tries", 0); print(1);
		wait(5f); section("two"); print(2);
		wait(5f); section("three"); print(3);
		if (This.tries < 2) { keep_value("tries", This.tries + 1); if (This.tries == 0) { restart_from("two"); } else { restart_from(); } }
		print(4);
	}
}""", ["1", "2", "3", "2", "3", "3", "4"]],

	["going to another stage", 60, [], """
class Second : Stage { void main() { print(Player.lives, get_kept_value("keys"), get_kept_value("nothing", 8)); print(enemy_count, Rules.can_bomb); } }
class Fairy : Enemy { void main() { wait(1000f); } }
class First : Stage { void main() { Player.lives = 1; Rules.can_bomb = false; keep_value("keys", 3); spawn(Fairy, at=Field.center); wait(3f); go_to(Second); print(99); } }
""", ["1 3 8", "0 1"]],

	["a question", 120, [[20, DOWN], [24, 0], [28, DOWN], [32, 0], [40, SHOT], [44, 0]], """
class Talk : Dialogue { void main() { int answer = Player.ask("Which?", "A", "B", "C"); print(answer); } }
class Level : Stage { void main() { run(Talk); print(5); } }""", ["2", "5"]],

	["rules", 90, [[30, BOMB], [34, 0]], """
class Level : Stage { void main() {
	print(Rules.graze_points, Rules.can_bomb); Rules.graze_points += 100; Rules.can_bomb = false;
	int bombs = Player.bombs; wait(45f); print(Rules.graze_points, bombs - Player.bombs);
	Player.score = 100; Player.score += 50; print(Player.score); Player.power = 300; print(Player.power);
} }""", ["500 1", "600 0", "150", "300"]],

	["control over the player", 90, [[0, RIGHT], [60, 0]], """
class Level : Stage { void main() {
	Player.take_control(20f); Point start = Player; wait(10f); print(Player.x - start.x, Player.input_x);
	Player.move_by((-10px, 0px)); wait(1f); print(Player.x - start.x); wait(15f); Length now = Player.x; wait(5f);
	if (Player.x > now) { print(1); } wait(40f); print(Player.is_held(Key.RIGHT));
} }""", ["0px 1", "-10px", "1", "0"]],

	["keys", 60, [[10, FOCUS], [30, 0]], """
class Level : Stage { void main() {
	int pressed = 0; int held = 0;
	repeat 50 { if (Player.is_pressed(Key.FOCUS)) { pressed += 1; } if (Player.is_held(Key.FOCUS)) { held += 1; } wait(1f); }
	print(pressed, held);
} }""", ["1 20"]],

	["a movement of its own", 120, [], """
class Level : Stage {
	Length fall = 0px;
	void main() { wait(110f); print(Player.is_on_ground); print(This.fall); }
	void on_player_move() {
		if (Player.is_on_ground) { This.fall = 0px; }
		This.fall += 0.5px;
		Player.move_by((0px, This.fall));
	}
}""", ["1", "0.5px"]],

	["walls stop the player", 90, [[0, LEFT]], """
class Level : Stage { void main() {
	place_wall((100px, 0px), (120px, 448px)); wait(80f); print(Player.x); clear_walls(); wait(5f); if (Player.x < 120px) { print(1); }
} }""", ["124px", "1"]],

	["the walls of a map", 90, [[0, LEFT]], """
class Hall : Map { tile = 32px; wall = Surface.BRICK_WALL; W = Surface.WOOD_FLOOR;
	rows = ["...#........", "...#........", "...#........", "...#........", "...#........", "...#........", "...#........", "...#........", "...#........", "...#........", "...#........", "...#........", "...#........", "...W........"]; }
class Level : Stage { void main() { load_map(Hall); wait(80f); print(Player.x > 128px); print(Player.x < 140px); } }""", ["1", "1"]],
	["walls and bullets", 90, [], """
class Level : Stage { void main() {
	place_wall((200px, 0px), (220px, 200px), bullets=WallEffect.BOUNCE);
	place_wall((200px, 200px), (220px, 300px));
	place_wall((200px, 300px), (220px, 448px), bullets=WallEffect.PASS);
	Rice.fire(0deg, 4px, at=(150px, 100px)); Rice.fire(0deg, 4px, at=(150px, 250px)); Rice.fire(0deg, 4px, at=(150px, 350px));
	wait(30f);
	print(count_bullets((150px, 100px), 90px), count_bullets((150px, 250px), 60px), count_bullets((270px, 250px), 49px), count_bullets((270px, 350px), 49px));
} }""", ["1 0 0 1"]],

	["objects", 120, [[0, 0]], """
class Plate : Entity { radius = 10px; void on_touch() { print(1); } }
class Block : Entity { solid_size = (40px, 20px); void main() { wait(1000f); } }
class Level : Stage { void main() {
	Player.take_control(); Player.move_by((200px, 400px) - Player); wait(2f);
	spawn(Plate, at=(200px, 400px)); print(enemy_count); wait(10f);
	Player.move_by((100px, 0px)); wait(5f); Player.move_by((-100px, 0px)); wait(5f);
	spawn(Block, at=(300px, 400px)); wait(2f); repeat 60 { Player.move_by((2px, 0px)); wait(1f); } print(Player.x);
} }""", ["0", "1", "1", "276px"]],

	["what a variable holds", 60, [], """
class Puppet : Enemy { hp = 50; void main() { wait(1000f); } void attack() { print(1); } }
class BigPuppet : Puppet { void attack() { print(2); } }
class Door : Entity { void main() { wait(1000f); } }
class Level : Stage { void main() {
	Puppet left = spawn(BigPuppet, at=(50px, 50px)); Puppet right = spawn(Puppet, at=(90px, 50px));
	Entity any = spawn(Door, at=(130px, 50px)); wait(2f);
	left.start(attack()); right.start(attack()); wait(2f); print(any.x); any = left; print(any.x);
} }""", ["2", "1", "130px", "50px"]],

	["abstract classes and interfaces", 90, [], """
interface Switchable { void turn_on(int n); }
interface Breakable { void crack(); }
abstract class Guardian : Enemy {
	hp = 50; int anger = 1;
	abstract int power();
	void main() { wait(1000f); }
	void strike() { print(This.power() + This.anger); }
}
class Fire : Guardian, Switchable { int power() { return 10; } void turn_on(int n) { print(100 + n); } }
class BigFire : Fire { int power() { return 20; } }
class Ice : Guardian { int power() { return 30; } }
class Lamp : Entity, Switchable, Breakable { void main() { wait(1000f); } void turn_on(int n) { print(200 + n); } void crack() { disappear(); } }
class Level : Stage {
	void tell(Entity one) {
		if (one is Guardian && one.anger > 0) { one.anger = 5; one.start(strike()); }
		else if (one is Breakable) { one.start(crack()); }
		wait(2f);
	}
	void main() {
		Guardian fire = spawn(Fire, at=(50px, 50px)); Guardian big = spawn(BigFire, at=(90px, 50px));
		Guardian ice = spawn(Ice, at=(130px, 50px)); Entity lamp = spawn(Lamp, at=(170px, 50px)); wait(2f);
		fire.start(strike()); wait(2f); big.start(strike()); wait(2f); ice.start(strike()); wait(2f);
		print(count_enemies(Switchable), count_enemies(Guardian), count_enemies(Breakable));
		for (Switchable s in find_all(Switchable)) { s.start(turn_on(1)); wait(2f); }
		Switchable near = find_nearest(Switchable, to=(160px, 50px)); print(near == lamp, near is Lamp, near is Fire, near is Enemy); print(near is Entity);
		This.tell(ice); This.tell(lamp); print(lamp.is_alive, lamp is Breakable, near is Entity);
	}
}""", ["11", "21", "31", "3 3 1", "101", "101", "201", "1 1 0 0", "1", "35", "0 0 0"]],

	["a method that calls one its class replaces", 30, [], """
class Puppet : Enemy { hp = 50; void main() { wait(1000f); } void attack() { This.shoot(); } void shoot() { print(1); } }
class BigPuppet : Puppet { void shoot() { print(2); } }
class Level : Stage { void main() { Puppet left = spawn(BigPuppet, at=(50px, 50px)); wait(2f); left.start(attack()); wait(2f); } }""", ["2"]],

	["a solid enemy that's touched", 60, [[0, 0]], """
class Guard : Enemy { hp = 50; solid_size = (40px, 40px); void main() { wait(1000f); } }
class Ghost : Enemy { hp = 50; radius = 10px; void main() { wait(1000f); } void on_touch() { print(7); disappear(); } }
class Level : Stage { void main() {
	Player.take_control(); Player.move_by((200px, 400px) - Player); wait(2f);
	spawn(Guard, at=(260px, 400px)); wait(2f); repeat 30 { Player.move_by((2px, 0px)); wait(1f); } print(Player.x);
	spawn(Ghost, at=Player); wait(5f);
} }""", ["236px", "7"]],

	["settings of a movement", 80, [], """
class Mover : Enemy { hp = 50; void main() { move(0deg, 1px); wait(20f); print(This.x, This.speed, This.angle); } }
class Fast : Mover { acceleration = 0.5px; acceleration_time = 4f; }
class Capped : Mover { acceleration = 0.5px; max_speed = 2px; }
class Bent : Mover { turn = 9deg; turn_time = 10f; }
class Level : Stage { void main() {
	spawn(Fast, at=(50px, 50px)); wait(21f); spawn(Capped, at=(50px, 50px)); wait(21f); spawn(Bent, at=(50px, 50px)); wait(25f);
} }""", ["107px 3px 0deg", "89.5px 2px 0deg", "55.9px 1px 89.6deg"]],

	["falling and landing", 160, [], """
class Ball : Entity { radius = 10px; gravity = 0.25px; hits_walls = true;
	void main() { wait_until(This.is_on_ground); print(This.y); wait(20f); print(This.y); set_gravity(0.25px, Direction.UP); wait(8f); if (This.y < 285px) { print(1); } disappear(); } }
class Level : Stage { void main() { place_wall((0px, 300px), (384px, 320px)); spawn(Ball, at=(100px, 100px)); wait(120f); clear_walls(); } }""", ["290px", "290px", "1"]],

	["bouncing entities", 200, [], """
class Ball : Entity { radius = 10px; bounces = 2; int n = 0;
	void main() { move(180deg, 4px); wait(150f); print(count_enemies(Ball)); }
	void on_bounce() { This.n += 1; print(This.n, This.angle); } }
class Level : Stage { void main() { spawn(Ball, at=(50px, 100px)); wait(170f); } }""", ["1 0deg", "2 180deg", "1"]],

	["bouncing on a wall", 100, [], """
class Ball : Enemy { hp = 50; radius = 10px; hits_walls = true; bounces = FOREVER;
	void main() { move(0deg, 2px); wait(40f); print(This.angle); }
	void on_bounce() { print(5); } }
class Level : Stage { void main() { place_wall((200px, 0px), (220px, 448px)); spawn(Ball, at=(150px, 100px)); wait(50f); clear_walls(); } }""", ["5", "180deg"]],

	["wrapping entities", 120, [], """
class Star : Entity { radius = 5px; wraps = 1; void main() { move(180deg, 4px); wait(20f); print(This.x); } }
class Level : Stage { void main() { spawn(Star, at=(30px, 100px)); wait(30f); } }""", ["344px"]],

	["a boss's movement and its attacks'", 260, [], """
class Still : NonSpell { hp = 100; time = 20s; gravity = 0px; void main() { Length y = This.y; wait(20f); print(This.y - y); end_attack(); } }
class Falls : NonSpell { hp = 100; time = 20s; void main() { Length y = This.y; wait(10f); if (This.y > y) { print(1); } stop_moving(); y = This.y; wait(10f); print(This.y - y); } }
class Weight : Boss { name = 'Weight'; gravity = 0.1px; bars = [[Still], [Falls]]; }
class Level : Stage { void main() { spawn(Weight); wait(250f); } }""", ["0px", "1", "0px"]],

	["an item that's moved", 60, [], """
class Coin : Item { void main() { move(0deg, 2px); wait(10f); print(This.x, This.y); } }
class Level : Stage { void main() { spawn(Coin, at=(50px, 50px)); wait(30f); } }""", ["70px 50px"]],

	["orders to another enemy", 120, [], """
class Puppet : Enemy { hp = 50; void main() { wait(1000f); } }
class Level : Stage { void main() {
	Puppet p = spawn(Puppet, at=(100px, 100px)); wait(1f);
	p.move(0deg, 2px); wait(5f); print(p.x, p.speed); p.set_speed(4px); wait(5f); print(p.x);
	p.set_angle(180deg); wait(5f); print(p.x); p.turn(90deg); p.accelerate(1px, 2f); wait(2f); print(p.angle, p.speed);
	p.stop_moving(); wait(5f); print(p.speed); p.curve(9deg, 10f); p.set_speed(1px); wait(10f); print(p.angle);
} }""", ["110px 2px", "130px", "110px", "270deg 6px", "0px", "359.6deg"]],

	["waiting for a turn", 60, [], """
class Puppet : Enemy { hp = 50; void main() { move(0deg, 1px); curve(9deg, 10f, wait=true); print(This.angle); accelerate(1px, 5f, wait=true); print(This.speed); } }
class Level : Stage { void main() { spawn(Puppet, at=(100px, 100px)); wait(30f); } }""", ["89.6deg", "6px"]],

	["moving the player along a path", 100, [[0, RIGHT]], """
class Hand : Enemy { hp = 50; void main() {
	Player.move_to((100px, 300px), 30f); wait(15f); if (Player.is_moving) { print(1); } wait_until(!Player.is_moving); print(Player.x, Player.y);
	wait(10f); if (Player.x > 110px) { print(2); } wait(20f); } }
class Level : Stage { void main() { spawn(Hand, at=(100px, 100px)); wait(90f); } }""", ["1", "100px 300px", "2"]],

	["gravity on the player", 200, [], """
class Weight : Enemy { hp = 50; void main() {
	place_wall((0px, 350px), (384px, 360px)); Player.move_to((100px, 200px), 5f); wait(6f);
	Player.set_gravity(0.2px); wait_until(Player.is_on_ground); wait(5f); print(Player.is_on_ground); die(); } }
class Level : Stage { void main() { spawn(Weight, at=(100px, 100px)); wait(100f); Point was = Player; wait(5f); clear_walls(); wait(10f); if (Player.y == was.y) { print(3); } } }""", ["1", "3"]],

	["bouncing the player", 120, [], """
class Pinball : Enemy { hp = 50; void main() { Player.set_bounces(2); Player.move(180deg, 8px); wait(100f); } void on_player_bounce() { print(4); } }
class Level : Stage { void main() { spawn(Pinball, at=(100px, 100px)); wait(110f); } }""", ["4", "4"]],

	["shooting an object", 60, [[0, SHOT]], """
class Bell : Entity { radius = 30px; int hits = 0; void on_shot(int damage) { if (damage > 0 && This.hits == 0) { This.hits = 1; print(1); } } }
class Level : Stage { void main() { spawn(Bell, at=(Player.x, 200px)); wait(50f); } }""", ["1"]],

	["items of its own", 90, [], """
class Coin : Item { int worth = 1; void on_collect() { This.stage.coins += This.worth; print(This.stage.coins); } }
class Level : Stage { int coins = 0; void main() { wait(2f); spawn(Coin(worth=3), at=Player); spawn(Coin(worth=4), at=Player); spawn(Coin, at=(20px, 20px)); wait(60f); print(enemy_count); } }""", ["3", "7", "0"]],

	["a level and its camera", 60, [], """
class Cave : Map {
	rows = [
		"########################",
		"#.F..................S.#",
		"#......................#",
		"########################",
	];
	F = Fairy(number=4);
	S = Fairy(number=5);
}
class Fairy : Enemy { int number = 0; void main() { print(This.number, This.x); wait(1000f); } }
class Level : Stage { void main() {
	load_map(Cave); wait(3f); print(Map.width, Map.height); Point corner = level_point((32px, 32px)); print(corner.x);
	Camera.move_to((384px, 0px), 20f); wait(25f); corner = level_point((32px, 32px)); print(Camera.x, corner.x);
	Fairy last = find_nearest(Fairy, to=(384px, 40px)); print(last.x);
} }""", ["4 80px", "768px 128px", "32px", "5 *", "384px -352px", "304px"]],

	["structs and texts", 30, [], """
struct Wave { int count; Length speed = 2px; Text name = "none"; }
const Wave FIRST = Wave(9);
class Level : Stage {
	Wave now = Wave(3, 1px);
	Wave[] plan = [Wave(5), Wave(6, 3px), Wave(7, speed=4px, name="big")];
	Wave[] later;
	void main() {
		Wave w = This.now; w.count += 2; print(w.count, This.now.count); This.now = FIRST; print(This.now.count, This.now.name);
		for (Wave one in This.plan) { This.show(one); }
		This.later.add(w); This.later.add(Wave(1)); This.later[0] = Wave(8); print(This.later.length, This.later[0].count, This.later[1].speed);
		Text line = w.count > 3 ? "many" : "few"; if (line == "many") { print(line); }
	}
	void show(Wave which) { print(which.name, which.count, which.speed); }
}""", ["5 3", "9 none", "none 5 2px", "none 6 3px", "big 7 4px", "2 8 2px", "many"]],

	["bullets touching bullets", 90, [], """
class Star : Bullet { shape = Shape.STAR; color = Color.YELLOW; int power = 2; }
class BigStar : Star { color = Color.RED; }
class Comet : Bullet { shape = Shape.BIG_ORB; color = Color.BLUE;
	void on_touch(Star other) { This.stage.hits += other.power; other.disappear(); Orb.fire(90deg, 1px); This.set_speed(1px); } }
class Level : Stage { int hits = 0; void main() {
	Star.fire(0deg, 0px, at=(100px, 100px)); BigStar.fire(0deg, 0px, at=(160px, 100px)); Rice.fire(0deg, 0px, at=(130px, 100px));
	Comet.fire(0deg, 3px, at=(40px, 100px)); wait(80f);
	print(This.hits, count_bullets((130px, 100px), 5px), count_bullets((100px, 100px), 3px));
} }""", ["4 1 0"]],

	["bullets bouncing off each other", 60, [], """
class Ball : Bullet { shape = Shape.ORB; color = Color.BLUE; void on_touch(Ball other) { This.set_angle(angle_to(other) + 180deg); } }
class Level : Stage { void main() {
	Ball.fire(0deg, 2px, at=(100px, 100px)); Ball.fire(180deg, 2px, at=(160px, 100px)); wait(50f);
	print(count_bullets((60px, 100px), 40px), count_bullets((200px, 100px), 40px), count_bullets((130px, 100px), 10px));
} }""", ["1 1 0"]],
]

# Scripts of one card: [title, script, whether the goal is reached, whether the bonus is lost]
const CARDS := [
	["a goal reached", "class C : SpellCard { name = 'C'; goal = 'Wait'; void main() { wait(5f); complete_goal(); forever { wait(1f); } } }", true, false],
	["a goal missed", "class C : SpellCard { name = 'C'; goal = 'Wait'; void main() { forever { wait(1f); } } }", false, false],
	["a bonus taken away", "class C : SpellCard { name = 'C'; void main() { wait(5f); fail_bonus(); forever { wait(1f); } } }", false, true],
]

# on_draw: what's drawn on a frame
const DRAWING := """class Radar : Enemy { void main() { wait(1000f); }
	void on_draw() { for (int i = 0; i < 3; i++) { draw_circle(This, 10px + i * 1px, width=1px); } draw_text('Age {}', This, value=7); } }
class Level : Stage { void main() { spawn(Radar, at=Field.center); wait(1000f); } void on_draw() { draw_line((0px, 0px), Player); draw_box((0px, 0px), (5px, 5px)); draw_sprite(Look.FAIRY_RED, Field.center); } }"""

var problems := PackedStringArray()

# Plays everything; the problems it found, none if it's all right
func run() -> PackedStringArray:
	for case in CASES:
		play_case(case)
	play_cards()
	play_drawing()
	play_skip()
	play_panel()
	play_sounds()
	return problems

func fail(text: String) -> void:
	problems.append(text)

func start(title: String, script: String) -> GameState:
	var path := "user://stg_feature_%d_%d.ir5f" % [script.hash(), OS.get_process_id()]   # scripts are kept by path; tests can run side by side
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(COMMON + script)
	file.close()
	var game := GameState.new(12345)
	var ok := game.enemies.start_stage(path)
	DirAccess.remove_absolute(path)
	if not ok:
		fail("%s: it doesn't compile" % title)
		return null
	return game

func keys_at(keys: Array, frame: int) -> int:
	var now := 0
	for k in keys:
		if frame >= k[0]:
			now = k[1]
	return now

# Plays some frames and gives what was printed, "@frame " first
func play(game: GameState, from: int, to: int, keys: Array) -> PackedStringArray:
	var lines := PackedStringArray()
	for n in range(from, to):
		game.step(keys_at(keys, n))
		for p in game.enemies.prints:
			lines.append("@%d %s" % [n, p[1]])
	return lines

func play_case(case: Array) -> void:
	var game := start(case[0], case[3])
	if game == null:
		return
	var frames: int = case[1]
	var lines := play(game, 0, frames / 2, case[2])
	var saved: Dictionary = game.snapshot()
	var rest := play(game, frames / 2, frames, case[2])
	var end: int = game.state_hash()
	game.restore(saved)
	if play(game, frames / 2, frames, case[2]) != rest or game.state_hash() != end:
		fail("%s: a rollback changes it" % case[0])
	lines.append_array(rest)
	var wanted: Array = case[4]
	var ok := lines.size() == wanted.size()
	for k in mini(lines.size(), wanted.size()):   # "@frame " is only compared when it's asked for
		var line := lines[k] if wanted[k].begins_with("@") else lines[k].substr(lines[k].find(" ") + 1)
		ok = ok and line.match(wanted[k])
	if not ok:
		fail("%s: it prints %s, not %s" % [case[0], lines, wanted])

func play_cards() -> void:
	for card in CARDS:
		var game := start(card[0], card[1] + "\nclass B : Boss { name = 'B'; bars = [[C]]; }\nclass Level : Stage { void main() { spawn(B); wait(1000f); } }")
		if game == null:
			continue
		play(game, 0, 200, [])
		var e := game.enemies
		if not e.spell_active[0] or bool(e.goal_reached[0]) != card[2] or bool(e.is_bonus_lost[0]) != card[3]:
			fail("%s: active %s, goal reached %s, bonus lost %s" % [card[0], e.spell_active[0], e.goal_reached[0], e.is_bonus_lost[0]])
			continue
		var score := game.player.score
		e.damage(e.is_boss.find(1), 5000)
		play(game, 200, 203, [])
		var is_captured: bool = game.player.score - score > 500000
		if is_captured != card[2]:
			fail("%s: the bonus is %s" % [card[0], "given" if is_captured else "refused"])

func play_drawing() -> void:
	var game := start("drawing", DRAWING)
	if game == null:
		return
	play(game, 0, 10, [])
	var before := game.enemies.variables.duplicate()
	var many: int = game.enemies.drawings.size()
	game.enemies.run_drawings()
	if many != 7 or game.enemies.drawings.size() != 7 or game.enemies.variables != before:
		fail("drawing: %d drawings, then %d; the values changed: %s" % [many, game.enemies.drawings.size(), game.enemies.variables != before])

# Starting a stage in the middle
func play_skip() -> void:
	var game := start("starting in the middle", """class Fairy : Enemy { void main() { Rice.fire(0deg, 1px); wait(1000f); } }
class Level : Stage { int n = 0; void main() {
	repeat 5 { This.n += 1; spawn(Fairy, at=Field.center); wait(60f); } wait_until(enemy_count == 0);
	section('boss'); print(This.n, enemy_count); wait(100f); } }""")
	if game == null:
		return
	if not game.skip_to("boss"):
		fail("starting in the middle: it isn't reached")
	var lines := PackedStringArray(game.enemies.prints.map(func(p): return "@0 " + p[1]))   # what follows the section ran on the frame it was reached
	lines.append_array(play(game, 0, 3, []))
	if lines.size() != 1 or not lines[0].ends_with(" 5 0") or game.bullets.is_used.count(1) != 0:
		fail("starting in the middle: it prints %s" % lines)

# play_sound's volume, pitch and speed: in scripts, bombs' scripts, and what's played
func play_sounds() -> void:
	var game := start("sounds", """class Level : Stage { void main() {
	Scale pitch = 1.5x;
	play_sound(Sound.CHARGE); play_sound(Sound.CHARGE, pitch=2x);
	play_sound(Sound.HORN, volume=0.5x, pitch=pitch, speed=0.75x);
	play_sound(Sound.BONUS, volume=9x, pitch=0x, speed=9x);
	wait(1000f); } }""")
	if game == null:
		return
	var e := game.enemies
	play(game, 0, 1, [])
	var asked := PackedInt32Array([ECLNames.Sounds.CHARGE, ECLNames.Sounds.HORN, ECLNames.Sounds.BONUS])
	var settings := PackedInt32Array([256, 256, 256, 128, 384, 192, EnemyControl.MAX_VOLUME, EnemyControl.SLOWEST_SOUND, EnemyControl.FASTEST_SOUND])
	if e.sounds != asked or e.sound_settings != settings:
		fail("sounds: asked for %s with %s" % [e.sounds, e.sound_settings])
	var script := PlayerScript.compile("sounds", "SFX CHARGE\nSFX HORN 128 (256 + 128)", {}, PlayerScript.Kind.BOMB)
	if script == null or script.code.slice(1, 5) != PackedInt32Array([ECLNames.Sounds.CHARGE, 256, 256, 256]) or script.code.slice(6, 10) != PackedInt32Array([ECLNames.Sounds.HORN, 128, 384, 256]):
		fail("sounds: a bomb's SFX compiles to %s" % [script.code if script != null else null])

	var player := SoundPlayer.new()
	player._ready()   # not in the tree: nothing is heard, only the settings are read
	var plain := player.make_ready(ECLNames.Sounds.CHARGE, 1.0, 1.0, 1.0)
	if plain.bus != SoundPlayer.BUS or plain.pitch_scale != 1.0 or plain.volume_db != SoundPlayer.VOLUME_DB:
		fail("sounds: one without settings isn't played as it is")
	var tape := player.make_ready(ECLNames.Sounds.CHARGE, 0.5, 1.5, 1.5)
	if tape.bus != SoundPlayer.BUS or tape.pitch_scale != 1.5 or absf(tape.volume_db - SoundPlayer.VOLUME_DB + 6.02) > 0.01:
		fail("sounds: volume 0.5x, pitch and speed 1.5x: %s %s %s" % [tape.bus, tape.pitch_scale, tape.volume_db])
	var shifted := player.make_ready(ECLNames.Sounds.HORN, 1.0, 1.5, 0.75)
	var bus := AudioServer.get_bus_index(shifted.bus)
	if bus <= 0 or shifted.pitch_scale != 0.75 or AudioServer.get_bus_effect(bus, 0).pitch_scale != 2.0:
		fail("sounds: pitch 1.5x, speed 0.75x isn't shifted by 2")
	if player.pitch_bus(2.0) != shifted.bus or player.pitch_bus(3.0) == shifted.bus:
		fail("sounds: the pitch buses are mixed up")
	for k in SoundPlayer.PITCH_BUSES * 2:
		player.frame += 1
		player.pitch_bus(1.1 + k * 0.1)
	if AudioServer.bus_count > SoundPlayer.PITCH_BUSES + 3:   # and Master, Music, Sounds
		fail("sounds: %d buses" % AudioServer.bus_count)
	player.free()

# Rows of the info panel (Panel.show / Panel.hide): 2 at most, by name
const PANEL := """class Level : Stage {
	int medals = 0;
	void main() {
		Panel.show("Medals", This.medals, out_of=20); wait(2f);
		This.medals = 5;
		Panel.show("Medals", This.medals, out_of=20);
		Panel.show("Keys", 1);
		Panel.show("Extra", 9);
		wait(2f);
		Panel.hide("Keys");
		Panel.show("Gems", 3);
		wait(1000f);
	}
}"""
func play_panel() -> void:
	var game := start("panel rows", PANEL)
	if game == null:
		return
	var e := game.enemies
	play(game, 0, 3, [])
	if e.panel_labels != PackedStringArray(["Medals", "Keys"]) or e.panel_values != PackedInt32Array([5, 1]) or e.panel_out_of != PackedInt32Array([20, 0]):
		fail("panel rows: %s %s %s after 3 frames" % [e.panel_labels, e.panel_values, e.panel_out_of])
	play(game, 3, 10, [])
	if e.panel_labels != PackedStringArray(["Medals", "Gems"]) or e.panel_values != PackedInt32Array([5, 3]):
		fail("panel rows: %s %s after 10 frames" % [e.panel_labels, e.panel_values])
	var tops := GameScreen.row_tops(6)
	if tops != [20.0, 44.0, 80.0, 104.0, 140.0, 164.0]:
		fail("panel rows: the usual rows moved to %s" % [tops])
	var with_more := GameScreen.row_tops(8)
	if with_more[7] + GameScreen.ROW_HEIGHT + GameScreen.SHADE_PAD > GameScreen.ROWS_HEIGHT:
		fail("panel rows: 8 rows go past the info box (%s)" % [with_more])
