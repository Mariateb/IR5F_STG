extends "res://tests/test_group.gd"
# The .ir5f language: what every feature does, and what every mistake says.

# Mistakes, put inside an attack's void main() { }, and words their message must have
const STG_MISTAKES := [
	["rice.fire_ring(12, speed=2);", "speed needs a length"],
	["fire_ring(12, speed=2px);", "fired from their class: Rice.fire_ring"],
	["rice.fire_ring(12, sped=2px, speed=2px);", "did you mean speed"],
	["rice.fire_rign(12, speed=2px);", "did you mean fire_ring"],
	["rcie.fire_ring(12, speed=2px);", "unknown function rcie.fire_ring"],
	["int side = 1; sdie = 2;", "did you mean side"],
	["forever { rice.fire_ring(12, speed=2px); }", "never waits"],
	["while (true) { }", "never waits"],
	["forever { stop_time { play_sound(Sound.CHARGE); } }", "never waits"],
	["wait(30);", "time needs a duration"],
	["wait(30f)", "missing ;"],
	["wait(1.5f);", "no parts of a frame"],
	["play_sound(CHARGE);", "Sound.CHARGE"],
	["play_sound(Sound.CHARG);", "did you mean CHARGE"],
	["play_sound(Color.RED);", "sound needs a Sound"],
	["rice.fire(0deg, 2px, color=Shape.RICE);", "color needs a Color"],
	["Length a = 2px + 3deg;", "can't add a length and an angle"],
	["move_along(Bezier(Player, This, This, This), 60f);", "first point must be This"],
	["This.boss.hp = 3;", "can only be read"],
	["start(spiral);", "start needs a method of this class"],
	["helper;", "call it with helper()"],
	["int a = This.helper(1, 2);", "doesn't give back a value"],
	["int a = play_sound(Sound.HORN);", "play_sound() doesn't give back a value"],
	["int a = count_everything(3);", "unknown function count_everything()"],
	["return 3;", "a void method doesn't give back a value"],
	["Angle a = This.twice(3);", "90deg"],
	["int a = This.twice();", "x"],
	["steps[1].x = 3;", "put it in a variable first"],
	["This.steps = 3;", "can't change: it's a list"],
	["This.r = This.steps;", "take one of its values"],
	["This.r = This.steps[1deg];", "the number of a value"],
	["This.r = This.r[2];", "r isn't a list"],
	["const int[] A = [];", "a list needs its values"],
	["int[] a = [1, This.r];", "can't depend on things that change"],
	["int[] a = [1, 2deg];", "a needs a whole number"],
	["This.r = [1, 2];", "has to be declared first"],
	["Enemy e = 3;", "an enemy"],
	["Fairy e = summon(Other, at=This);", "a Fairy"],
	["Enemy e = summon(Fairy, at=This); This.r = e.charges;", "say which one it is"],
	["Fairy e = summon(Fairy, at=This); This.r = e.charge;", "did you mean charges"],
	["Fairy e = summon(Fairy, at=This); e.grow(1);", "start(grow(...))"],
	["Fairy e = summon(Fairy, at=This); e.fire(1);", "can't be told to fire"],
	["Fairy e = summon(Fairy, at=This); e.hp = 3;", "use e.set_hp"],
	["Fairy e = summon(Fairy, at=This); e.x = 3px;", "can only be read"],
	["Fairy e = none;", "nobody is null"],
	["Fairy e = summon(Fairy, at=This); if (e) { }", "is_alive, or != null"],
	["Fairy e = summon(Fairy, at=This); This.r = e + 1;", "can't add a Fairy"],
	["Enemy[] all = [null];", "enemies can't go in it"],
	["play_music(Music.NOPE);", "assets.json"],
	["This.helper(1);", "needs y: a whole number"],
	["angle turn = 3deg;", "written Angle, not angle"],
	["wait(This.length);", "only exists in a bullet's on_burst"],
	["break;", "only works inside a loop"],
	["switch (This.r) { case 1: continue; }", "only works inside a loop"],
	["switch (This.r) { case 1: This.r = 2; case 1: This.r = 3; }", "already has a case"],
	["Angle a = 90deg * This.r; switch (a) { case 0deg: This.r = 2; case 360deg: This.r = 3; }", "already has a case"],
	["switch (This.r) { case This.r: This.r = 2; }", "a fixed value"],
	["switch (r) { r = 2; }", "a switch holds cases"],
	["switch (r) { default: r = 1; default: r = 2; }", "two defaults"],
	["switch (This.r) { case 1px: This.r = 2; }", "can't compare"],
	["case 1: r = 2;", "goes directly in a switch"],
	["forever { switch (This.r) { case 1: break; } }", "never waits"],
	["Mood m = Mood.ANGYR;", "did you mean ANGRY"],
	["Mood m = 1;", "needs a Mood"],
	["This.r = Mood.ANGRY;", "not a Mood"],
	["Mood m = Mood.CALM + 1;", "Mood"],
	["Mood m = ANGRY;", "did you mean Mood.ANGRY"],
	["Mood m = Mood;", "use one of its values"],
	["int Mood = 1;", "is an enum"],
	["# comment", "comments start with //"],
	["int boss = 3;", "built-in name"],
	["int rice = 3;", "is a class"],
	["if (Player.x) { }", "a condition compares"],
	["wait(5px / 0);", "division by zero"],
	["spawn(Fairy);", "spawn needs at"],
	["spawn(Fairy(trun=3deg), at=This);", "did you mean turn"],
	["spawn(rice, at=This);", "extends Enemy or Boss"],
	["stop_time { stop_time { wait(1f); } }", "already stopped"],
	["super.helper(1, 2);", "extends SpellCard, which has no helper"],
	["clear_bullets(width=3px);", "has no width"],
	["clear_bullets(radius=3px);", "needs the place of its middle"],
	["clear_bullets(at=Player);", "needs a radius or a size"],
	["clear_bullets(radius=3px, size=(3px, 3px), at=Player);", "not both"],
	["clear_bullets(radius=3px, angle=3deg, at=Player);", "a circle has no angle"],
	["int n = Probe.all.clear(size=3px, at=Player);", "size"],
	["if (Player.option_count > 2) { }", "is for shot types and bombs"],
	["rice.fire(0deg, 1px, at=player);", "did you mean Player"],
	["Seed.fire(0deg, 1px, petal=3);", "did you mean petals"],
	["Seed.fire(0deg, 1px, petals=3px);", "petals needs a whole number"],
	["Seed.fire_laser(0deg, 1px, 30px, 4px);", "a laser can't carry values"],
	["Group left; left.freeze(30f);", "nothing is ever fired into left"],
	["Group left; left.freze(30f); rice.fire(0deg, 1px, group=left);", "did you mean freeze"],
	["Group left = 3;", "a group has no value"],
	["rice.fire(0deg, 1px, group=3);", "group needs a group of bullets"],
	["Fairy f = Fairy();", "but summon(Fairy, at=...) is one"],
	["new Fairy();", "new isn't needed"],
	["r = 1 | 2 | 3;", "needs 4 of them"],
	["wait(50%);", "only goes in on_hp(50%)"],
	["every 30 { }", "every needs a duration"],
	["every 0f { }", "1f or more"],
	["for (Angle a in 60) { }", "goes over a list, circle(60)"],
	["for (Color c in This.steps) { }", "c needs a Color"],
	["run(This.helper);", "a method is just called, This.helper();"],
	["run(Blom());", "did you mean Bloom"],
	["run(Bloom(petal=3));", "did you mean petals"],
	["run(Bloom(speed=3));", "speed needs a length"],
	["Bloom();", "run(Bloom()), or start(Bloom())"],
	["Task t = start(This.helper(1, 2)); t.pause();", "it has stop() and is_running"],
	["Task t = 3;", "t needs a running method"],
	["Laser l = 3;", "l needs a laser"],
	["Laser l = Seed.fire(0deg, 2px);", "fire them into a Group"],
	["Laser l = null; l.trun(3deg);", "did you mean turn"],
	["Laser l = null; l.turn(3px);", "by needs an angle"],
	["Laser l = null; This.r = l.hp;", "a Laser has no .hp"],
	["Laser l = null; This.r = l < null ? 1 : 0;", "only be compared with == and !="],
	["Laser[] l = [null];", "a Laser can't go in it"],
	["This.r = random_from(3);", "needs a list, like random_from"],
	["This.r = random_from(stpes);", "needs a list, like random_from"],
	["move_to((0px, 0px), 10f, wait=2deg);", "wait needs true or false"],
	["Fairy e = summon(Fairy, at=This); e.move_to((0px, 0px), 10f, wait=true);", "wait_until(!e.is_moving)"],
	["print('a # b');", "can't contain #"],
	["print(This.r, This.r, This.r, This.r, This.r);", "4 values at most"],
	["This.r = doubled(); ", "doubled needs n"],
]

# The same for classes: whole scripts (the mistake on line 3)
const STG_CLASS_MISTAKES := [
	# This: fields, methods and relatives
	["class E : Enemy { int anger = 0; void main() {\n\nanger += 1; } }", "anger is a field of E: write This.anger"],
	["class E : Enemy { void main() {\n\nspiral(); } void spiral() { } }", "spiral is a method of E: write This.spiral(...)"],
	["class E : Enemy { void main() {\n\nstart(spiral); } void spiral() { } }", "write This.spiral"],
	["class E : Enemy { void main() {\n\nmove_to(boss, 60f); } }", "write This.boss"],
	["class E : Enemy { void main() {\n\nint boss = 2; } }", "boss is a built-in name"],
	["class E : Enemy { void main() {\n\nthis.x; } }", "This is written with a capital T"],
	["\n\nconst int arms = 4;", "written in capitals: ARMS"],
	["class E : Enemy {\n\nint hp = 3; hp = 20; void main() { } }", "is a field and a setting of E"],
	["class A : Stage {\nvoid main() {\nsay('Hello'); } }", "a stage isn't on the field"],
	["class R : Bullet { shape = Shape.RICE; color = Color.RED; void on_burst() {\n\nThis.say('Hello'); } }\nclass A : SpellCard { name = 'A'; void main() { R.fire(0deg, 1px); } }", "is for enemies"],
	["\n\nclass D : Dialogue { void talk() { } }", "needs a void main()"],
	["class A : TimeoutCard { name = 'A';\nvoid main() {\non_hp(100) { }\n} }", "that can be shot"],
	["class A : SpellCard { name = 'A';\nvoid main() { }\nint f(int x) { if (x > 1) { return 2; } } }", "in every case"],
	["class A : SpellCard { name = 'A';\nvoid main() { }\nint on_end() { return 2; } }", "which needs no value"],
	["class R : Bullet { shape = Shape.RICE; color = Color.RED;\n\nvoid on_bounce() { } }\nclass A : SpellCard { name = 'A'; void main() { R.fire(0deg, 1px); } }", "bounces = 1"],
	["class A : Enemy {\n\n\tpseed = 3px;\n}", "Enemy has no setting pseed"],
	["\n\nclass A : Enmy { }", "did you mean Enemy"],
	["\n\nclass A : Object { }", "write class A : Entity"],
	["\n\nclass A : Laser { }", "Laser"],
	["\n\nclass A : Player { }", "no class can extend Player"],
	["class E : Entity { }\nclass A : Enemy { void main() {\nEnemy e = summon(E, at=This); } }", "e needs an enemy"],
	["class E : Enemy { void main() {\n\ncurve_path(1deg); } }", "now called curve"],
	["class B : Bullet { shape = Shape.RICE; color = Color.RED; void main() {\n\nfollow(Bezier(This, This, This, This), 2s); } }\nclass A : Enemy { void main() { B.fire(0deg, 1px); } }", "now called move_along"],
	["\n\nclass E : Enemy { bounces = 1; wraps = 1; void main() { } }", "bounces and wraps"],
	["class B : Bullet { shape = Shape.ORB; color = Color.RED; bounces = 1; }\nclass E : Enemy { void main() {\nB.fire_beam(0deg, 300px, 8px); } }", "a beam can't bounce: use fire_laser"],
	["class B : Bullet { shape = Shape.ORB; color = Color.RED; gravity = 1px; }\nclass E : Enemy { void main() {\nB.fire_laser(0deg, 2px, 80px, 8px); } }", "a straight laser can't fall"],
	["class E : Enemy { void main() {\n\nPlayer.home(1deg); } }", "home"],
	["class E : Enemy { void main() {\n\nPlayer.move_to(This, 20f, wait=true); } }", "wait_until(!Player.is_moving)"],
	["class E : Enemy { void main() {\n\ncurve(1deg, wait=true); } }", "without a time"],
	["\n\nclass A { }", "needs a parent"],
	["\n\nenum Phase { }", "an enum needs values"],
	["\n\nenum Phase { CALM, CALM }", "two values called CALM"],
	["\n\nenum Phase { CALM = 2 }", "have no number"],
	["\n\nenum Color { CALM }\nclass A : Enemy { }", "built-in name"],
	["class A : Enemy {\n\nenum Phase { CALM }\n}", "outside the classes"],
	["class A : SpellCard { name = 'A';\nvoid main() { }\nint f(int x) { switch (x) { case 1: return 2; } } }", "in every case"],
	["\n\nfunc main() { }", "a method of a class"],
	["\n\nvoid main() { }\nclass A : Enemy { }", "main goes in a class"],
	["class P : Pattern { int n = 1; void main() {\n\nstart(This.side());\n}\nvoid side() { } }", "a Pattern of its own"],
	["class P : Pattern {\nvoid main() {\non_hp(50%) { }\n} }", "leaves that to what runs it"],
	["\n\nclass P : Pattern { }", "needs a void main()"],
	["\n\nclass W : Curve { }\nclass A : Enemy { }", "needs a Point get_point(Angle t)"],
	["class W : Curve {\n\nvoid get_point() { } }\nclass A : Enemy { }", "is written Point get_point(Angle t)"],
	["class W : Curve { Point get_point(Angle t) {\n\nreturn (cos(t, This.hp * 1px), 0px); } }\nclass A : Enemy { }", "only knows t and its settings"],
	["class W : Curve { Point get_point(Angle t) {\n\nwait(1f); return (0px, 0px); } }\nclass A : Enemy { }", "it can't wait"],
	["class W : Curve { Point get_point(Angle t) {\n\nreturn (random(0px, 3px), 0px); } }\nclass A : Enemy { }", "only knows t and its settings"],
	["class W : Curve { Point get_point(Angle t) { return (0px, 0px); } }\nclass A : Enemy { void main() {\nW w = W(); } }", "a curve's type is Curve"],
	["class W : Curve { Point get_point(Angle t) { return (0px, 0px); } }\nclass A : Enemy { void main() {\nmove_along(W, 3f); } }", "but W() is a curve"],
	["class W : Curve { Point get_point(Angle t) { return (0px, 0px); } }\nclass A : Enemy { void main() {\nmove_along(W(size=3), 3f); } }", "has no size="],
	["class P : Pattern { void main() { } }\nclass Q : Enemy { void main() {\nforever { run(P()); }\n} }", "never waits"],
	["class A : LastWord { name = 'A';\nvoid main() {\non_time_left(5s) { }\n} }", "that have a time"],
	["class A : Enemy {\n\nvoid f(int a = 1, int b) { }\n}", "b needs a value too"],
	["\n\nuse pack \"nothing\";\nclass A : Enemy { }", "there's no pack 'nothing'"],
	["use pack \"petals\"; class A : Enemy { void main() {\n\nrun(Petals.Flwer());\n} }", "did you mean Petals.Flower"],
	["\n\nint count = 0;", "a field of its class"],
	["class D : Bullet { shape = Shape.ORB; color = Color.RED;\n\ntrail = D; }\nclass A : Enemy { void main() { D.fire(0deg, 1px); } }", "leave itself behind"],
	["class D : Bullet { shape = Shape.ORB; color = Color.RED;\n\ntrail = Nope; }\nclass A : Enemy { void main() { D.fire(0deg, 1px); } }", "trail needs a Bullet class"],
	["class D : Bullet { shape = Shape.ORB; color = Color.RED; void on_burst() { }\nvoid main() {\nvanish(); } }\nclass A : Enemy { void main() { D.fire(0deg, 1px); } }", "has an on_burst"],
	["class A : Enemy {\n\n\tcount = 3;\n}", "a new field needs its type"],
	["class A : Enemy {\n\n\tint hp = 3;\n}\n", "hp is a setting of every Enemy"],
	["class A : Enemy {\n\n\tmain() { }\n}", "a method starts with void"],
	["\n\nclass Angle : Enemy { void main() { wait(1f); } }", "is a built-in name"],
	["class A : Enemy {\n\n\tvoid wait() { }\n}", "already a built-in function"],
	["class A : Enemy {\n\n\tvoid on_deth() { }\n}", "did you mean on_death"],
	["class B : Bullet { shape = Shape.RICE; color = Color.RED;\nvoid main() {\nif (1) { }\n} }\nclass A : Enemy { }", "fixed list of steps"],
	["class B : Bullet { shape = Shape.RICE; color = Color.RED;\nvoid main() {\nburst();\n} }\nclass A : Enemy { }", "give B a void on_burst"],
	["\n\nclass B : Bullet { color = Color.RED; }\nclass A : Enemy { }", "needs a shape and a color"],
	["\n\nclass A : SpellCard { }", "needs a name"],
	["\n\nclass Player : Enemy { }", "is a built-in name"],
	["class B : Bullet {\n\nint speed = 3; shape = Shape.RICE; color = Color.RED; }\nclass A : Enemy { }", "already something of every bullet"],
	["class B : Bullet { int a = 1; int b = 1; int c = 1; int d = 1;\n\nint e = 1; shape = Shape.RICE; color = Color.RED; }\nclass A : Enemy { }", "carries 4 values at most"],
	["class A : LastWord {\nname = 'A';\ntime = 3s;\n}", "a Last Word has no time"],
	["\n\nclass A : Boss { }", "bars = "],
	["\n\nclass A : B { }\nclass B : A { }", "extends itself"],
	["class A : Enemy { const int[] L = [1, 2]; void main() {\n\nL.add(3); } }", "is const"],
	["class A : Enemy { const int[] L = [1, 2]; void main() {\n\nL[0] = 3; } }", "is const"],
	["class A : Enemy { int[] list; void main() {\n\nThis.list.add(3px); } }", "needs a whole number"],
	["class A : Enemy { int[] list; void main() {\n\nThis.list.push(3); } }", "a list has no push()"],
	["class A : Enemy { void main() { int[] list;\non_hp(5) {\nlist.add(3); } } }", "list"],
	["class A : Enemy { void main() { Point[] list;\n\nlist.remove((1px, 1px)); } }", "remove_at"],
	["class A : Enemy { void main() { A[] list;\n\nlist[0].die(); } }", "put it in a variable first"],
	["class B : Bullet { shape = Shape.RICE; color = Color.RED;\n\nint[] list; }\nclass A : Enemy { }", "can't have a list that changes"],
	["class A : Enemy { void main() {\n\nsummon_row(A, 3, from=This); } }", "needs to"],
	["class A : Enemy { void main() { int[] list;\n\nsummon_ring(A, 3, radius=3px, into=list); } }", "a list of enemies"],
	["class B : Bullet { shape = Shape.RICE; color = Color.RED; void main() {\n\nmove_along(3, 2s); } }\nclass A : Enemy { void main() { B.fire(0deg, 1px); } }", "curve needs"],
	["class B : Bullet { shape = Shape.RICE; color = Color.RED; }\nclass A : Enemy { void main() {\nB.all.move_along(Bezier(This, This, This, This), 2s); } }", "for a bullet's main"],
	["struct Wave { int count; Length speed = 2px; }\nclass L : Stage { void main() {\nWave w = Wave(); } }", "Wave needs count"],
	["struct Wave { int count; Length speed = 2px; }\nclass L : Stage { void main() {\nWave w = 3; } }", "a Wave is needed here"],
	["struct Wave { int count; Length speed = 2px; }\nclass L : Stage { void main() {\nWave w = Wave(1, 2px, 3); } }", "Wave has 2 value(s)"],
	["struct Wave { int count; Length speed = 2px; }\nclass L : Stage { void main() { Wave w = Wave(1);\nw += w; } }", "w is a struct"],
	["struct Wave { int count; Length speed = 2px; }\nclass L : Stage { void main() { Wave w = Wave(1);\nprint(w.size); } }", "Wave has no size"],
	["struct Wave { int count; Length speed = 2px; }\nclass L : Stage { void main() { }\nWave give() { return Wave(1); } }", "can't give back a struct"],
	["struct A { int a; }\n\nstruct A { int b; }", "two structs called A"],
	["\n\nstruct A { }", "a struct needs values"],
	["class L : Stage { void main() {\n\nText t = 4; } }", "a text in quotes"],
	["class L : Stage { void main() { Text t = 'a';\n\nsection(t); } }", "its name in quotes"],
	["class M : Bullet { shape = Shape.RICE; color = Color.RED;\n\nvoid on_touch(Fairy f) { } }\nclass Fairy : Enemy { void main() { M.fire(0deg, 1px); } }", "says which bullets"],
	["class M : Bullet { shape = Shape.RICE; color = Color.RED;\nvoid on_touch(M m) {\nm.jump(); } }\nclass L : Stage { void main() { M.fire(0deg, 1px); } }", "here a bullet has no jump()"],
	["class M : Bullet { shape = Shape.RICE; color = Color.RED;\nvoid on_touch(M m) {\nprint(m.weight); } }\nclass L : Stage { void main() { M.fire(0deg, 1px); } }", "the other bullet has no .weight"],
	["class L : Stage { void main() {\n\nwait_for_message('nevr'); send('never'); } }", "nothing sends"],
	["class L : Stage { void main() {\n\nint a = ask('Q', 'A', 'B'); } }", "ask() goes in a Dialogue"],
	["class T : Dialogue { void main() {\n\nint a = This.boss.ask('Q', 'A'); } }\nclass L : Stage { void main() { run(T); } }", "2 to 4 answers"],
	["class E : Enemy { }\nclass L : Stage { void main() {\ngo_to(E); } }", "go_to needs a class that extends Stage"],
	["class L : Stage { void main() { section('one');\n\nrestart_from('two'); } }", "no section \"two\""],
	["class E : Enemy { void main() {\n\nsection('a'); } }", "section() is for a stage"],
	["class L : Stage { void main() {\n\nload_map(Nope); } }", "load_map needs a class that extends Map"],
	["class M : Map {\n\nrows = ['#Q#']; }\nclass L : Stage { void main() { load_map(M); } }", "the map has a letter Q"],
	["class M : Map {\n\nrows = ['##', '###']; }\nclass L : Stage { void main() { load_map(M); } }", "the same length"],
	["class M : Map { rows = ['#F#'];\n\nF = 3; }\nclass L : Stage { void main() { load_map(M); } }", "F needs a Surface"],
	["class L : Stage { void main() {\n\nint a = find_all(Enemy); } }", "find_all goes in a for"],
	["class C : SpellCard { name = 'C'; void main() {\n\ncomplete_goal(); } }", "a card with a goal"],
	["class E : Enemy {\n\nvoid on_player_move() { wait(1f); } }", "it can't wait"],
	["class E : Enemy { void main() {\n\nScreen.blur(3px, Layer.NOPE); } }", "Layer has no NOPE"],
	["class L : Stage { void main() {\n\ntimeline { at 2s { } at 1s { } } } }", "go up"],
	["class E : Enemy { void main() {\n\nint x = This.stage.nothing; } }", "there's no stage in this script"],
	["class E : Enemy { void main() {\n\nplace_wall((0px, 0px), (10px, 10px), bullets=3); } }", "bullets needs a WallEffect"],
	["class E : Enemy {\n\nvoid on_draw() { wait(1f); } }", "on_draw only draws"],
	["class E : Enemy { int a = 0;\n\nvoid on_draw() { This.a = 2; } }", "can't change the game"],
	["class E : Enemy { void main() {\n\ndraw_box((0px, 0px), (2px, 2px)); } }", "goes in void on_draw()"],
]

# In a shot type's main() (line 3)
const STG_PLAYER_FRAME := """class Shot : ShotType {
void main() {
%s
} }

class Needle : PlayerShot { sprite = Sprite.NEEDLE; }

class Seal : PlayerShot { sprite = Sprite.NEEDLE; clear_radius = 9px; }
Bullet rice = Bullet(Shape.RICE, Color.RED);
"""

const STG_PLAYER_MISTAKES := [
	["Needle.fire(0deg);", "needs speed"],
	["Needle.fire(0deg, 3px, at=(3px, 4px));", "at needs a place"],
	["Needle.fire(0deg, 3px, sprite=Sprite.NEDLE);", "did you mean NEEDLE"],
	["Needle.fire_ring(3);", "only has fire()"],
	["Seal.fire(0deg, 3px);", "for the shots of a bomb"],
	["rice.fire(0deg, 3px);", "fires PlayerShot classes"],
	["clear_bullets();", "is for bombs"],
	["spawn(Needle);", "isn't for shot types"],
	["Angle a = random_angle();", "isn't for shot types"],
	["if (Player.x > 3px) { }", "can't be read by a shot"],
	["stop_time { }", "can't stop time"],
]

# The .ir5f language: every example works, mistakes are explained
func test_stg(_cards: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(STG_DIR):
		if f.get_extension() != "ir5f":
			continue
		var is_stage := f == "stage.ir5f"
		var game = Scenario.create_stage(STG_DIR + "/" + f) if is_stage else Scenario.create(STG_DIR + "/" + f)
		if game == null:
			fail("stg: %s doesn't compile" % f)
			continue
		var most := 0
		var names := PackedStringArray()
		for n in 2000:
			game.play()
			most = maxi(most, game.bullets.is_used.count(1))
			var now: String = game.enemies.spell_name[0]
			if now != "" and not names.has(now):
				names.append(now)
		if most == 0:
			fail("stg: %s never fires" % f)
		if f in ["boss.ir5f", "stage.ir5f"] and names.size() != 2:
			fail("stg: %s: both cards should play, got %s" % [f, names])
		if is_stage and not game.enemies.stage_finished():
			fail("stg: stage.ir5f never ends")
		print("  ok %s (at most %d bullets%s)" % [f, most, "" if names.is_empty() else ", cards: " + ", ".join(names)])

	test_stg_flow()
	test_stg_logic()
	test_shot_moves()
	test_same_movement()
	test_stg_library()
	test_stg_triggers()
	test_stg_carried()
	test_stg_reactions()
	test_stg_lasers()
	test_stg_shapes()
	test_stg_trails()
	test_stg_paths_and_areas()
	test_stg_touching_zones()
	test_stg_bullet_hp()
	test_stg_player_effects()
	test_stg_dialogue()
	test_stg_lists()
	var stage_problems: PackedStringArray = load("res://tests/feature_tests.gd").new().run()
	for problem in stage_problems:
		fail("stg: " + problem)
	if stage_problems.is_empty():
		print("  ok %d stage features" % load("res://tests/feature_tests.gd").CASES.size())
	for part in ["visibility", "warning", "contract", "boss"]:   # who can use a class's members; StgWarnings; StgContracts; health bars and boss teams
		var problems: PackedStringArray = load("res://tests/%s_tests.gd" % part).new().run()
		for problem in problems:
			fail("stg: " + problem)
		if problems.is_empty():
			print("  ok %s rules" % part)
	test_patterns()
	test_curves()
	test_packs()
	test_assets()
	test_own_bullets()
	var missed := 0
	var scripts := STG_MISTAKES.map(func(m): return [STG_FRAME % m[0], m[1]]) + STG_CLASS_MISTAKES
	for mistake in scripts:
		var compiler := StgCompiler.new()
		compiler.quiet = true
		compiler.compile("mistake", mistake[0])
		if not "\n".join(compiler.errors).contains(mistake[1]) or not compiler.errors[0].begins_with("mistake:3:"):
			fail("stg: '%s' should say '%s', says %s" % [mistake[0], mistake[1], compiler.errors])
			missed += 1
		elif compiler.errors.size() > 1:
			print("  -- '%s' gives %d messages: %s" % [mistake[0], compiler.errors.size(), compiler.errors])
	for mistake in STG_PLAYER_MISTAKES:
		var compiler := StgCompiler.new()
		compiler.quiet = true
		compiler.compile_player("mistake", STG_PLAYER_FRAME % mistake[0], ["NEEDLE"])
		if not "\n".join(compiler.errors).contains(mistake[1]) or not compiler.errors[0].begins_with("mistake:3:"):
			fail("stg: '%s' should say '%s', says %s" % [mistake[0], mistake[1], compiler.errors])
			missed += 1
	if missed == 0:
		print("  ok %d mistakes explained" % (scripts.size() + STG_PLAYER_MISTAKES.size()))

# The script around each piece of code of the tests, which goes on its line 3
const STG_FRAME := """class Test : SpellCard { name = 'Test'; int r = 0;
void main() {
%s
}
void helper(int x, int y) {
	int a = 100;
	This.r = a + x + y;
}
int[] steps = [4, 5, 6];
int twice(int x) { return x * 2; }
bool is_even(int x) { if (x %% 2 == 0) { return true; } else { return false; } }
int count_up() { This.r++; return This.r; }
Length slow_height() { wait(1f); return 7px; }
Point corner(int i) { return (i * 1px, 5px); }
Fairy make(int n) { return summon(Fairy(charges=n), at=This); }
void count_slowly() { wait(3f); This.r += 1000; }
void optional(int a = 10, int b = 1) { This.r += a + b; }
int deep(int n) { if (n == 0) { return 0; } return n + This.deep(n - 1); }
}

const Point[] SPOTS = [(10px, 20px), (30px, 40px)];
Bullet rice = Bullet(Shape.RICE, Color.RED);

class Fairy : Enemy { int charges = 2; hp = 50; void grow(int by) { This.charges += by; } }

class Other : Enemy { }
int doubled(int n) { return n * 2; }
enum Mood { CALM, ANGRY }
int name_mood(Mood m) { switch (m) { case Mood.CALM: return 1; default: return 2; } }

class Bloom : Pattern { int petals = 5; Length speed = 2px; int made = 0;
	void main() { This.grow(This.petals); This.grow(1); wait(1f); int kept = This.made; This.grow(This.made); Probe.fire_ring(This.made, speed=This.speed); }
	void grow(int by) { int twice_by = by * 2; This.made += twice_by / 2; } }

class Probe : Bullet { shape = Shape.RICE; color = Color.RED; }

class Seed : Bullet { shape = Shape.RICE; color = Color.RED; int petals = 5; }
"""

# The rules of "What happens in a frame" in the reference
func test_frames(_cards: PackedStringArray) -> void:
	var rules: GDScript = load("res://tests/frame_tests.gd")
	var found: PackedStringArray = rules.new().run()
	for problem in found:
		fail("frames: " + problem)
	if found.is_empty():
		print("  ok %d rules of what happens in a frame" % rules.count_rules())

func test_errors(_cards: PackedStringArray) -> void:
	var tests: RefCounted = load("res://tests/error_tests.gd").new()
	var found: PackedStringArray = tests.run()
	for problem in found:
		fail("errors: " + problem)
	if found.is_empty():
		print("  ok %d mistakes say where they are" % tests.checked)

# A whole boss (tests/stg/flow.ir5f): its attacks follow each other by
# themselves when their time is over
func test_stg_flow() -> void:
	var game = Scenario.create(STG_DIR + "/flow.ir5f")
	if game == null:
		fail("stg: flow.ir5f doesn't compile")
		return
	var e: EnemyManager = game.enemies
	var b: int = e.is_boss.find(1)
	var seen := []
	var last := ""
	for f in 1500:
		game.play()
		if not e.is_used[b]:
			break
		var now := "%s %d" % [e.spell_name[0] if e.spell_active[0] else ("timer" if e.spell_timer[0] > 0 else ""), e.boss_bars[0]]
		if now != last and (e.spell_active[0] or e.spell_timer[0] > 0):
			seen.append("%s %d" % [now, e.hp[b]])
		last = now
		if e.is_last_word() and e.spell_frames[0] == 0 and e.t_active.slice(b * EnemyState.MAX_THREADS, (b + 1) * EnemyState.MAX_THREADS).count(1) == 0:
			e.damage(b, 5000)   # no timer: shot down
	var wanted := ["timer 3 1800", "Red Sign \"One\" 3 1300", "Blue Sign \"Two\" 3 700", "Timeout Sign \"Three\" 2 1000", "Sign \"Four\" 1 2000", "\"Five\" 0 900"]
	var values := e.variables.slice(b * EnemyState.SHARED_VARS, b * EnemyState.SHARED_VARS + 2)
	if seen != wanted or values != PackedInt32Array([3, 1]) or e.is_used[b]:
		fail("stg: flow.ir5f: saw %s; ended, defeated = %s; still there: %s" % [seen, values, e.is_used[b] == 1])
	else:
		print("  ok flow.ir5f: 6 attacks on 4 bars, in order")

# A value of each type, to try every function
func stg_sample(type: String) -> String:
	if StgLibrary.NAMES.has(type):
		return "%s.%s" % [type, StgCompiler.names_of(type)[0]]
	return { "bool": "true", "Enemy": "null", "null": "null", "int": "3", "T": "3", "Length": "2px", "Angle": "90deg", "Frames": "30f", "Scale": "1.5x", "Point": "This",
		"Bezier": "Bezier(This, This, This, This)", "Curve": "Bezier(This, This, This, This)", "class": "B", "Group": "some_bullets", "text": "'Name'", "Sprite": "Sprite.A" }[type]

# A call with every parameter of a signature, by name
func stg_sample_call(name: String, signature: String, extra := "") -> String:
	var args := PackedStringArray()
	for p in StgLibrary.signature(signature):
		if signature == StgLibrary.CLEAR and p.name == "radius":   # it's this or a size
			continue
		args.append("%s=%s" % [p.name, stg_sample(p.type)])
	if extra != "":
		args.append(extra)
	return "%s(%s)" % [name, ", ".join(args)]

# Every setting of a built-in class, with a value
func stg_sample_settings(cls: String, without := []) -> String:
	var text := ""
	for p in StgLibrary.signature(StgLibrary.CLASSES[cls]):
		if not p.name in without and (p.name != "wraps" or cls == "Bullet"):   # it's this or bounces
			text += "%s = %s;\n" % [p.name, stg_sample(p.type).replace("This", "Field.center")]
	return text

# Everything in StgLibrary compiles: a mistake in its tables shows here
func test_stg_library() -> void:
	AssetList.load_text('{ "music": { "TEST": "sfx/horn.wav" }, "portraits": { "TEST": { "color": "#ffffff" }, "PLACEHOLDER_RED": { "color": "#c8505a" } } }')   # so there's a Music and a Portrait (and Reimu's)
	var lines := PackedStringArray()
	for f in StgLibrary.TALK:
		if f == "ask":   # only in a Dialogue (test_stg_features)
			continue
		for who in StgLibrary.SPEAKERS:
			lines.append(stg_sample_call(f if who == "" else StgLibrary.written(who) + "." + f, StgLibrary.TALK[f][0]) + ";")
		lines.append("{ Enemy other = null; %s; }" % stg_sample_call("other." + f, StgLibrary.TALK[f][0]))
	var drawing := PackedStringArray()
	for f in StgLibrary.FUNCTIONS:
		(drawing if f in StgLibrary.DRAWING else lines).append(stg_sample_call(f, StgLibrary.FUNCTIONS[f][0]) + ";")
	for f in StgLibrary.SHOTS:
		lines.append(stg_sample_call(("Ray." if f in StgLibrary.LASERS else "B.") + f, StgLibrary.SHOTS[f][0], "at=Player, size=2x") + ";")
	lines.append("C.fire(0deg, 2px, group=some_bullets);")
	for f in StgLibrary.GROUP_METHODS:
		lines.append(stg_sample_call("some_bullets." + f, StgLibrary.GROUP_METHODS[f][0]) + ";")
		lines.append(stg_sample_call("B.all." + f, StgLibrary.GROUP_METHODS[f][0]) + ";")
	var steps := PackedStringArray()
	for f in StgLibrary.STEPS:
		if f in ["vanish", "move_along"]:   # for a bullet without an on_burst; only in a main
			continue
		steps.append(stg_sample_call(f, StgLibrary.STEPS[f][0]) + ";")
		lines.append("B.all." + steps[-1])
	for f in StgLibrary.LASER_METHODS:
		lines.append("{ Laser l = null; %s; }" % stg_sample_call("l." + f, StgLibrary.LASER_METHODS[f][0]))
	for v in StgLibrary.LASER_VALUES:
		lines.append("{ Laser l = Ray.fire_beam(0deg, 9px, 9px, 9f, 9f); %s v = l.%s; }" % [StgLibrary.LASER_VALUES[v][0], v])
	for f in StgLibrary.MATH:
		lines.append("{ %s v = %s; }" % [StgLibrary.MATH[f][1].replace("T", "int"), stg_sample_call(f, StgLibrary.MATH[f][0])])
	lines.append("{ Angle v = angle_to(Player); Length d = distance_to(Player + offset(90deg, 3px)); }")
	for v in StgLibrary.ENEMY_VALUES:
		lines.append("{ E e = summon(E, at=This); %s v = e.%s; }" % [StgLibrary.ENEMY_VALUES[v][0], v])
	for f in StgLibrary.ENEMY_ORDERS:
		lines.append("{ E e = summon(E, at=This); e.%s; }" % stg_sample_call(f, StgLibrary.FUNCTIONS[f][0].replace(", bool wait=0", "")).replace("Bezier(This", "Bezier(e"))
	for v in StgLibrary.VALUES:
		var rule: Array = StgLibrary.VALUES[v]
		if rule[0] == "null":
			continue
		lines.append("B.fire(0deg, 2px, at=%s);" % StgLibrary.written(v) if rule[0] == "Point" else "{ %s v = %s; }" % [rule[0], StgLibrary.written(v)])
	for v in ["on_hp"]:
		lines.append("%s { }" % stg_sample_call(v, StgLibrary.HOOKS[v][0]))
	for prefix in StgLibrary.NAMES:
		var type: String = StgLibrary.NAMES[prefix][2] if StgLibrary.NAMES[prefix].size() > 2 else prefix
		for n in StgCompiler.names_of(prefix):
			lines.append("{ %s v = %s.%s; }" % [type, prefix, n])
	var event := PackedStringArray()
	for v in StgLibrary.BULLET_VALUES:
		var rule: Array = StgLibrary.BULLET_VALUES[v]
		event.append("B.fire(0deg, 2px, at=%s);" % StgLibrary.written(v) if rule[0] == "Point" else "{ %s v = %s; }" % [rule[0], StgLibrary.written(v)])
	for f in StgLibrary.PLAYER_ORDERS:
		lines.append(stg_sample_call("Player." + f, StgLibrary.FUNCTIONS[f][0].replace(", bool wait=0", "")).replace("Bezier(This", "Bezier(Player") + ";")
	var text := "Group some_bullets;\nclass Ray : Bullet { shape = Shape.ORB; color = Color.RED; }\n"
	text += "class B : Bullet {\n%s\nvoid on_burst() {\n%s\n}\nvoid on_bounce() {\n%s\n}\n}\n" % [stg_sample_settings("Bullet", ["wraps", "group", "trail", "hp"]), "\n".join(event), "\n".join(event)]
	text += "class C : B { void main() {\n%s\n} }\n" % "\n".join(steps)
	text += "class E : Enemy {\n%s\nvoid main() {\n%s\n}\nvoid on_death() { }\nvoid on_draw() {\n%s\n}\n}\n" % [stg_sample_settings("Enemy"), "\n".join(lines), "\n".join(drawing)]
	for kind in StgLibrary.ATTACKS:
		text += "class A%s : %s {\n%s\nvoid main() { %s }\nvoid on_end() { }\n}\n" % [kind, kind, stg_sample_settings(kind),
				"on_time_left(3s) { }" if not kind in StgLibrary.UNTIMED else "on_phase(50%) { }" if kind == "FinalCard" else ""]
	text += "class Z : Boss {\n%s\nbars = [[%s]];\nvoid on_start() { }\nvoid on_defeat() { }\n}\n" % [stg_sample_settings("Boss"),
			"], [".join(StgLibrary.ATTACKS.map(func(k): return "A" + k))]
	text += "class S : Stage { void main() { spawn(Z); spawn(E(hp=3), at=This); summon(E, at=This); } }\n"
	var compiler := StgCompiler.new()
	var ok := compiler.compile("stg_library_test", text) \
			and ECLParser.compile_file("stg_library_test", compiler.ecl_text(), compiler.source_lines()) != -1

	# Shot types and bombs
	var player_lines := PackedStringArray()
	for v in StgLibrary.PLAYER_VALUES:
		player_lines.append("{ %s v = %s; }" % [StgLibrary.PLAYER_VALUES[v][0], StgLibrary.written(v)])
	for f in StgLibrary.PLAYER_FUNCTIONS:
		player_lines.append(stg_sample_call(f, StgLibrary.PLAYER_FUNCTIONS[f][0]) + ";")
	for f in StgLibrary.MATH:
		if not f in StgLibrary.ENEMY_MATH:
			player_lines.append("{ %s v = %s; }" % [StgLibrary.MATH[f][1].replace("T", "int"), stg_sample_call(f, StgLibrary.MATH[f][0])])
	player_lines.append("P.fire(0deg, speed=3px, at=Player + (1px, 2px));")
	player_lines.append("for (Option o in Player.options) { P.fire(0deg, speed=3px, at=o - (1px, 2px), damage=3); }")
	var bomb_lines := player_lines.duplicate()
	for f in StgLibrary.BOMB_FUNCTIONS:
		bomb_lines.append(stg_sample_call(f, StgLibrary.BOMB_FUNCTIONS[f][0]) + ";")
	bomb_lines.append("Q.fire(0deg, speed=3px);")
	var player_text := "class P : PlayerShot {\n%s\n}\nclass Q : PlayerShot {\n%s\n}\n" % [stg_sample_settings("PlayerShot", StgLibrary.BOMB_SETTINGS), stg_sample_settings("PlayerShot")]
	player_text += "class B : Bomb {\n%s\nvoid main() {\n%s\n}\nvoid on_end() { clear_bullets(); }\n}\n" % [stg_sample_settings("Bomb"), "\n".join(bomb_lines)]
	player_text += "class T : ShotType {\nname = 'T'; bomb = B;\nvoid main() {\n%s\n}\n}\n" % "\n".join(player_lines)
	var compiled := StgCompiler.new().compile_player("stg_player_test", player_text, ["A"])
	ok = ok and not compiled.is_empty() \
			and PlayerScript.compile("stg_player_test", compiled.shot, { "A": 0 }, PlayerScript.Kind.SHOT) != null \
			and PlayerScript.compile("stg_player_test", compiled.bomb, { "A": 0 }, PlayerScript.Kind.BOMB) != null
	if ok:
		print("  ok StgLibrary: %d lines, everything compiles" % (text + player_text).count("\n"))
	else:
		fail("stg: StgLibrary has mistakes (see above)")
	AssetList._static_init()

# A game running a script written here
func stg_game(text: String) -> GameState:
	var path := "user://stg_text_%d.ir5f" % text.hash()   # scripts are kept by path
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var game = Scenario.create(path)
	DirAccess.remove_absolute(path)
	return game

# on_hp in a card, bullets that react to walls and to the player
func test_stg_triggers() -> void:
	# Two cards on a bar: each on_hp counts in its card's own HP, the timer goes on
	var game = stg_game("""class One : SpellCard { name = 'One'; hp = 100; time = 5s; int r = 0; Fairy pet = null;
		void main() { This.pet = summon(Fairy, at=This); on_hp(60) { This.r = This.hp; on_hp(20) { This.r += 1000; forever { wait(1f); } } forever { wait(1f); } } forever { wait(1f); } } }
		class Two : SpellCard { name = 'Two'; hp = 200; time = 5s; int s = 0; void main() { on_hp(150) { This.s = 7; } } }
		class Fairy : Enemy { hp = 9999; }
		class Boss1 : Boss { name = 'B'; bars = [[One, Two]]; }""")
	var e: EnemyManager = game.enemies
	var b: int = e.is_boss.find(1)
	var seen := []
	var play := func(damage: int, count: int):
		if damage > 0:
			e.damage(b, damage)
		for n in count:
			game.play()
		seen.append([e.spell_name[0], e.hp[b], e.variables[b * EnemyState.SHARED_VARS], e.is_used.count(1)])
	play.call(0, 120)
	var timer: int = e.spell_timer[0]
	play.call(45, 3)     # One at 55
	play.call(40, 3)     # One at 15
	if timer - e.spell_timer[0] != 6:
		fail("stg: on_hp: the card's timer should go on, it went from %d to %d" % [timer, e.spell_timer[0]])
	play.call(20, 120)   # Two
	play.call(60, 3)     # Two under 150
	if seen.map(func(s): return s[1]) != [300, 255, 215, 200, 140] or seen[1][2] != 55 or seen[2][2] != 1055 \
			or seen[1][3] != 2 or seen[2][3] != 2 or seen[3][3] != 1 or seen[4][0] != seen[3][0] or seen[3][0] == seen[2][0]:
		fail("stg: on_hp in cards: saw %s" % [seen])
	else:
		print("  ok on_hp in the cards of a bar")

	# C++ and GDScript agree on bounce events and bursts near the player
	var states := []
	for core in [true, false]:
		game = stg_game("""class Ball : Bullet { shape = Shape.ORB; color = Color.RED; bounces = 3;
			void on_bounce() { Spark.fire(This.angle, 2px); } }
			class Mine : Bullet { shape = Shape.ORB; color = Color.BLUE; burst_near_player = 40px; spawn_time = 8f;
			void on_burst() { Spark.fire_ring(6, speed=1px); } }
			class Spark : Bullet { shape = Shape.RICE; color = Color.GREEN; }
			class C : SpellCard { name = 'C'; time = 20s; void main() { Ball.fire_ring(9, speed=4px); Mine.fire(angle_to(Player), 2px); } }""")
		game.bullets.use_core = core
		var sparks := [0, 0]
		for n in 300:
			game.play()
			sparks[int(n >= 150)] = maxi(sparks[int(n >= 150)], game.bullets.is_used.count(1))
			states.append(game.bullets.x_pos.duplicate())
		if core:
			print("  bullets seen: %s" % [sparks])
		if sparks[0] <= 10:
			fail("stg: on_bounce / burst_near_player: no new bullets (%s)" % [sparks])
	if states.slice(0, 300) != states.slice(300):
		fail("stg: on_bounce / burst_near_player: C++ and GDScript differ")
	else:
		print("  ok bounce and near player events, the same in C++ and GDScript")

	check_edge_bounces()

# Bouncing with the edge of the picture: never out of the field, at the right
# place, the same in C++ and GDScript
func check_edge_bounces() -> void:
	var states := [[], []]
	var stays_in := true
	var bounces := 0
	for core in [true, false]:
		var game = stg_game("""class Ball : Bullet { shape = Shape.HUGE_ORB; color = Color.RED; bounces = FOREVER; bounce_from = BounceFrom.EDGE; hitbox = 1px; }
			class Falls : Ball { shape = Shape.KNIFE; size = 0.5x; gravity = 0.05px; void on_bounce() { This.hit = This.hit + 1; } int hit = 0; }
			class Grows : Ball { shape = Shape.ORB; final_size = 3x; size_time = 200f; }
			class C : SpellCard { name = 'C'; time = 90s; void main() { Ball.fire_ring(20, 7deg, speed=3.3px); Falls.fire_ring(20, 3deg, speed=2.1px); Grows.fire_ring(20, 5deg, speed=2.7px);
				Ball.fire(Direction.RIGHT, 1px, at=(4px, 200px)); wait(2000f); } }""")
		if game == null:
			return
		game.bullets.use_core = core
		var b = game.bullets
		for n in 700:
			var turned: PackedInt32Array = b.wall_count.duplicate()
			game.play()
			for i in 60:
				if b.is_used[i] == 0:
					continue
				var r: int = BulletCatalog.EDGE[b.type[i]] * b.scale[i] / 256
				# (it grows: up to what it grew since it bounced)
				if b.type[i] != ECLNames.BulletTypes.ORB and (b.x_pos[i] < r or b.x_pos[i] > GameBoard.FIELD_WIDTH - r or b.y_pos[i] < r or b.y_pos[i] > GameBoard.FIELD_HEIGHT - r):
					stays_in = false
				bounces += int(b.wall_count[i] < turned[i])
			states[int(core)].append([b.x_pos.slice(0, 70), b.y_pos.slice(0, 70), b.angle.slice(0, 70), b.wall_count.slice(0, 70)])
			if n == 80 and b.wall_count[60] != 1000000000:
				fail("bounce_from: a bullet fired next to a wall, away from it, bounces")
	if states[0] != states[1]:
		fail("bounce_from: C++ and GDScript differ")
	if not stays_in or bounces < 500:
		fail("bounce_from: stays in the field: %s, %d bounces" % [stays_in, bounces])
	else:
		print("  ok bounces with the edge (%d), the same in C++ and GDScript" % bounces)

# The fields of bullets and the Groups: the same in C++ and GDScript, through a
# rollback too
func test_stg_carried() -> void:
	var states := []
	for core in [true, false]:
		var game = stg_game("""class Seed : Bullet { shape = Shape.ORB; color = This.tint; int petals = 5; Frames fuse = 20f; Color tint = Color.RED; int count = 0;
			void main() { wait(This.fuse); burst_repeatedly(10f, every=5f); burst(); }
			void on_burst() { This.count++; Petal.fire_ring(This.petals * 10 + This.count, speed=1px, color=This.tint, group=late); } }
			class BigSeed : Seed { petals = 2; }
			class Petal : Bullet { shape = Shape.RICE; color = Color.PINK; }
			Group late;
			class C : SpellCard { name = 'C'; time = 20s; Group left; void main() {
				Seed.fire(0deg, 1px, petals=random(3, 3), fuse=10f);
				BigSeed.fire_ring(20, speed=1px, tint=Color.BLUE, group=This.left);
				Petal.fire_ring(7, speed=1px);
				wait(5f); This.left.set_speed(0px); wait(45f); late.clear(); wait(10f); BigSeed.all.clear(); } }""")
		if game == null:
			fail("stg: the fields of bullets don't compile")
			return
		game.bullets.use_core = core
		var b: BulletManager = game.bullets
		var counts := []
		var still := 0
		var saved := {}
		var hashes := []
		for n in 140:
			if n == 80:
				saved = game.snapshot()
			game.play()
			states.append([b.is_used.duplicate(), b.x_pos.duplicate(), b.color.duplicate(), b.values.duplicate()])
			counts.append(b.is_used.count(1))
			if n >= 80:
				hashes.append(game.state_hash())
			if n == 70:   # the card began at 60: the 20 seeds of left are stopped
				for i in GameBoard.MAX_BULLETS:
					still += int(b.is_used[i] == 1 and b.speed[i] == 0)
		game.restore(saved)
		for n in hashes.size():
			game.play()
			if game.state_hash() != hashes[n]:
				fail("stg: the fields of bullets: a rollback differs (frame %d)" % n)
				return
		if core:
			# One seed of 3 petals: 31 + 32, then its burst makes 33; 20 seeds of 2: 21 + 22 + 23 each; and 7
			var most: int = counts.max()
			var wanted := (31 + 32 + 33) + 20 * (21 + 22 + 23) + 7
			if most != wanted or still != 20 or counts[-1] != 7:
				fail("stg: the fields of bullets and groups: %d bullets at most (%d wanted), %d stopped, %d left" % [most, wanted, still, counts[-1]])
				return
	if states.slice(0, 140) != states.slice(140):
		fail("stg: the fields of bullets: C++ and GDScript differ")
	else:
		print("  ok bullets carry values, Groups take orders, the same in C++ and GDScript")

# fire_polygon, fire_star, fire_wall
func test_stg_shapes() -> void:
	var offsets := func(shot: String) -> Array:   # where its bullets are, 50 frames later
		var game = stg_game("""class Dot : Bullet { shape = Shape.ORB; color = Color.RED; }
			class C : SpellCard { name = 'C'; time = 60s; position = (192px, 224px); void main() { Dot.%s; } }""" % shot)
		if game == null:
			return []
		for n in 200:
			game.play()
			if game.bullets.is_used.count(1) > 0:
				break
		for n in 49:
			game.play()
		var list := []
		for i in GameBoard.MAX_BULLETS:
			if game.bullets.is_used[i] == 1:
				list.append(Vector2(game.bullets.x_pos[i], game.bullets.y_pos[i]) / GameBoard.UNIT - Vector2(192, 224))
		return list
	var right := true
	# A square standing on a corner: |x| + |y| is the same everywhere on it
	var square: Array = offsets.call("fire_polygon(4, 6, speed=2px)")
	right = right and square.size() == 24 and square.all(func(p): return absf(absf(p.x) + absf(p.y) - 100) < 2)
	var star: Array = offsets.call("fire_star(5, 4, Direction.UP, speed=2px, inner=0.5x)")
	var far := star.map(func(p): return p.length())
	right = right and star.size() == 40 and far.count(far.max()) >= 1 and absf(far.max() - 100) < 1 and absf(far.min() - 50) < 1
	right = right and star.any(func(p): return p.distance_to(Vector2(0, -100)) < 1)
	var wall: Array = offsets.call("fire_wall(25, width=240px, speed=2px, gap=45px, gap_at=(222px, 0px))")
	var xs := wall.map(func(p): return roundi(p.x))
	right = right and wall.all(func(p): return absf(p.y - 100) < 1) and xs.min() == -120 and xs.max() == 120
	right = right and xs.size() == 20 and xs.all(func(x): return absi(x - 30) > 22)   # none at 10, 20, 30, 40, 50
	var sideways: Array = offsets.call("fire_wall(5, Direction.RIGHT, width=100px, speed=2px)")
	right = right and sideways.size() == 5 and sideways.all(func(p): return absf(p.x - 100) < 1)
	if right:
		print("  ok polygons, stars, walls")
	else:
		fail("stg: shapes: %s\n%s\n%s\n%s" % [square, star, wall, sideways])

# Trails: how many, where they go, the same in C++ and GDScript, nothing left
# by a bullet that takes the slot of one with a trail
func test_stg_trails() -> void:
	var histories := []
	for core in [true, false]:
		var game = stg_game("""class Comet : Bullet { shape = Shape.ORB; color = Color.RED; trail = Dust; trail_every = 10f; trail_angle = 90deg; trail_speed = 1px; }
			class Dust : Bullet { shape = Shape.RICE; color = Color.BLUE; }
			class Brief : Dust { void main() { wait(10f); vanish(); } }
			class Mixed : Comet { trail = Confetti; }
			class Confetti : Bullet { shape = Shape.RICE; color = random(0, 1) == 0 ? Color.GREEN : Color.PINK; }
			class C : SpellCard { name = 'C'; time = 60s; position = (192px, 224px); void main() {
				mirrored { Comet.fire_ring(20, speed=0px); }
				wait(35f);                                  // 3 each
				Comet.all.clear();
				Dust.fire_ring(20, speed=0px, color=Color.WHITE);  // in their slots
				wait(30f);
				clear_bullets();
				Mixed.fire_ring(30, speed=0px);
				Brief.fire_ring(9, speed=0px);      // gone by the end
				wait(15f);
			} }""")
		if game == null:
			fail("stg: trails don't compile")
			return
		var b: BulletManager = game.bullets
		b.use_core = core
		var count := func(color: int) -> int:
			var found := 0
			for i in GameBoard.MAX_BULLETS:
				found += int(b.is_used[i] == 1 and b.color[i] == color)
			return found
		while b.is_used.count(1) == 0:
			game.play()
		var history := []
		var saved := {}
		var seen := []
		for n in 84:
			if n == 14:
				saved = game.snapshot()
			game.play()
			if n >= 14:
				history.append(game.state_hash())
			if n == 33:
				seen.append(count.call(ECLNames.BulletColors.BLUE))
				# Half of them, the flipped ones, turn the other way
				var up := 0
				for i in GameBoard.MAX_BULLETS:
					up += int(b.is_used[i] == 1 and b.color[i] == ECLNames.BulletColors.BLUE and b.angle[i] == 3072)
				seen.append(up)
			elif n == 60:
				seen.append(count.call(ECLNames.BulletColors.BLUE))
		seen.append(count.call(ECLNames.BulletColors.BLUE))
		seen.append(count.call(ECLNames.BulletColors.GREEN) + count.call(ECLNames.BulletColors.PINK))
		var mixed: bool = count.call(ECLNames.BulletColors.GREEN) > 0 and count.call(ECLNames.BulletColors.PINK) > 0
		if seen != [120, 6, 120, 0, 30] or not mixed:
			fail("stg: trails: saw %s, random ones mixed: %s" % [seen, mixed])
			return
		game.restore(saved)
		for n in history.size():
			game.play()
			if game.state_hash() != history[n]:
				fail("stg: trails: a rollback differs (frame %d)" % n)
				return
		histories.append(history)
	if histories[0] != histories[1]:
		fail("stg: trails: C++ and GDScript differ")
	else:
		print("  ok trails, the same in C++ and GDScript")

# follow, attraction, zones, warnings: what they do, the same in C++ and
# GDScript, and after a rollback
func test_stg_paths_and_areas() -> void:
	if BulletManager.HAS_CORE and BulletManager.CORE_VERSION < BulletManager.CORE_PATHS:
		print("  (BulletCore is too old for paths and areas: GDScript only)")
	var histories := []
	for core in [true, false]:
		var game = stg_game("""class Hook : Curve { Point get_point(Angle t) { return (10px + t / 36deg * 8px, sin(t / 2, 30px)); } }
			class Dot : Bullet { shape = Shape.ORB; color = Color.RED; }
			class Fish : Dot { void main() { wait(5f); move_along(Hook(), 40f); } }
			class Bent : Dot { color = Color.BLUE; void main() { move_along(Bezier((0px, 0px), (0px, 30px), (0px, 60px), (30px, 90px)), 30f); } }
			class Falling : Dot { color = Color.GREEN; }
			class Slow : Dot { color = Color.YELLOW; }
			class Bomb1 : Dot { color = Color.PINK; void on_burst() { Dot.fire_ring(4, speed=0px, color=Color.WHITE); } }
			class C : SpellCard { name = 'C'; time = 60s; position = (192px, 224px); void main() {
				Fish.fire(0deg, 1px); Fish.fire(90deg, 1px);
				mirrored { Bent.fire(0deg, 0px); }
				Falling.fire(0deg, 0px, at=(192px, 124px));
				Falling.fire(0deg, 0px, at=(20px, 20px));
				Falling.all.attract(0.1px, radius=150px, time=20f);
				Slow.fire(Direction.LEFT, 2px, at=(340px, 400px));
				Slow.all.place_zone(at=(340px, 400px), size=(400px, 10px), speed=0.25x, color=Color.CYAN, time=20f);
				Bomb1.fire_ring(5, speed=0px, at=(60px, 300px));
				wait(10f);
				place_zone(at=(60px, 300px), radius=20px, burst=true, visible=false, time=1f);
				show_warning(5f);
				show_warning_line(45deg, 5f);
			} }""")
		if game == null:
			fail("stg: paths and areas don't compile")
			return
		var b: BulletManager = game.bullets
		b.use_core = core
		var where := func(color: int) -> Array:   # from the enemy, in px, rounded
			var list := []
			for i in GameBoard.MAX_BULLETS:
				if b.is_used[i] == 1 and b.color[i] == color:
					list.append(Vector2i((Vector2(b.x_pos[i], b.y_pos[i]) / GameBoard.UNIT - Vector2(192, 224)).round()))
			return list
		while b.is_used.count(1) == 0:
			game.play()
		var history := []
		var saved := {}
		var seen := {}
		for n in 70:
			if n == 8:
				saved = game.snapshot()
			game.play()
			if n >= 8:
				history.append(game.state_hash())
			match n + 2:   # frames flown
				14:
					seen.warnings = game.enemies.areas.is_used.count(1)
				20:
					seen.slow = where.call(ECLNames.BulletColors.CYAN)
				45:
					seen.fish = where.call(ECLNames.BulletColors.RED)
					seen.bent = where.call(ECLNames.BulletColors.BLUE)
					seen.burst = where.call(ECLNames.BulletColors.WHITE).size()
					seen.areas = game.enemies.areas.is_used.count(1)
				55:
					seen.fish_later = where.call(ECLNames.BulletColors.RED)
		seen.fall = where.call(ECLNames.BulletColors.GREEN)
		# 5 px ahead, then the hook (80 px ahead, back to the same side), then ahead again
		var right: bool = seen.fish == [Vector2i(85, 0), Vector2i(0, 85)] and seen.fish_later == [Vector2i(95, 0), Vector2i(0, 95)]
		right = right and seen.bent.size() == 2 and seen.bent.has(Vector2i(30, 90)) and seen.bent.has(Vector2i(-30, 90))
		right = right and seen.slow.size() == 1 and absi(seen.slow[0].x - (148 - 10)) <= 1
		right = right and seen.burst == 20 and seen.warnings == 4 and seen.areas == 0
		right = right and seen.fall.has(Vector2i(-172, -204)) and seen.fall.any(func(p): return p.x == 0 and p.y > 0)
		if not right:
			fail("stg: paths and areas: %s" % seen)
			return
		game.restore(saved)
		for n in history.size():
			game.play()
			if game.state_hash() != history[n]:
				fail("stg: paths and areas: a rollback differs (frame %d)" % n)
				return
		histories.append(history)
	if histories[0] != histories[1]:
		fail("stg: paths and areas: C++ and GDScript differ")
		return
	print("  ok bullets on curves, attraction, zones, warnings, the same in C++ and GDScript")

# A bullet goes through zones that touch, at their speed
func test_stg_touching_zones() -> void:
	for core in [true, false]:
		var game = stg_game("""class Dot : Bullet { shape = Shape.ORB; color = Color.RED; }
			class C : SpellCard { name = 'C'; time = 60s; void main() {
				for (int i = 0; i < 4; i++) { place_zone(size=(384px, 20px), speed=0.5x, at=(192px, 210px + i * 20px)); }
				Dot.fire(Direction.DOWN, 2px, at=(40px, 150px));
			} }""")
		game.bullets.use_core = core
		while game.bullets.is_used.count(1) == 0:
			game.play()
		for n in 120:   # 50 px at 2 a frame, 80 at 1, the rest at 2
			game.play()
		var y: int = game.bullets.y_pos[game.bullets.is_used.find(1)] / GameBoard.UNIT
		if absi(y - 310) > 4:
			fail("stg: touching zones: the bullet is at %d, not 310 (C++ %s)" % [y, core])
			return
	print("  ok zones that touch")

# Bullets the player shoots down: their HP, on_death, the shot that stops there
func test_stg_bullet_hp() -> void:
	var histories := []
	for core in [true, false]:
		var game = stg_game("""class Egg : Bullet { shape = Shape.BIG_ORB; color = Color.YELLOW; hp = 10; int n = 0; void on_death() { Dot.fire_ring(This.n, speed=0px); } }
			class Dot : Bullet { shape = Shape.ORB; color = Color.RED; }
			class Plain : Bullet { shape = Shape.BIG_ORB; color = Color.BLUE; }
			class C : SpellCard { name = 'C'; hp = 5000; time = 60s; position = (192px, 60px); void main() {
				Egg.fire(0deg, 0px, at=(192px, 200px), n=3); Plain.fire(0deg, 0px, at=(192px, 250px));
				Egg.fire_ring(20, speed=0px, at=(60px, 200px), hp=500, n=1);
			} }""")
		if game == null:
			fail("stg: bullets with HP don't compile")
			return
		game.bullets.use_core = core
		game.player.never_hit = true
		var b: BulletManager = game.bullets
		var count := func(color: int) -> int:
			var found := 0
			for i in GameBoard.MAX_BULLETS:
				found += int(b.is_used[i] == 1 and b.color[i] == color)
			return found
		while b.is_used.count(1) == 0:
			game.step(0)
		var boss: int = game.enemies.is_boss.find(1)
		var boss_hp: int = game.enemies.hp[boss]
		var saved: Dictionary = game.snapshot()
		# One shot straight up at a time, through the plain one, into the egg
		var shoot := func(damage: int):
			var s: PlayerShots = game.shots
			s.spawn(game.player.character, PlayerShots.SHOT_THREAD, 0, 192 * GameBoard.UNIT, 400 * GameBoard.UNIT, 3072, 40 * GameBoard.UNIT, damage, GameBoard.UNIT)
			for n in 15:
				game.step(0)
		var history := []
		for attempt in 2:
			shoot.call(4)
			var after_one: int = count.call(ECLNames.BulletColors.YELLOW)
			shoot.call(6)
			var eggs: int = count.call(ECLNames.BulletColors.YELLOW)
			var dots: int = count.call(ECLNames.BulletColors.RED)
			var plain: int = count.call(ECLNames.BulletColors.BLUE)
			if [after_one, eggs, dots, plain] != [21, 20, 3, 1] or game.enemies.hp[boss] != boss_hp:
				fail("stg: bullets with HP: eggs %d then %d, dots %d, plain %d, boss %d of %d (C++ %s)" % [after_one, eggs, dots, plain, game.enemies.hp[boss], boss_hp, core])
				return
			shoot.call(7)   # nothing in the way: the boss
			if game.enemies.hp[boss] != boss_hp - 7:
				fail("stg: bullets with HP: the boss has %d, not %d" % [game.enemies.hp[boss], boss_hp - 7])
				return
			history.append(game.state_hash())
			game.restore(saved)
		if history[0] != history[1]:
			fail("stg: bullets with HP: a rollback differs")
			return
		histories.append(history[0])
	if histories[0] != histories[1]:
		fail("stg: bullets with HP: C++ and GDScript differ")
		return
	for text in ["class D : Bullet { shape = Shape.ORB; color = Color.RED; void on_death() { } } class C : SpellCard { name = 'C'; void main() { D.fire(0deg, 1px); } }",
			"class D : Bullet { shape = Shape.ORB; color = Color.RED; hp = 5; } class C : SpellCard { name = 'C'; void main() { D.fire_laser(0deg, 1px, 50px, 5px); } }"]:
		var c := StgCompiler.new()
		c.quiet = true
		c.compile("mistake", text)
		if c.errors.is_empty():
			fail("stg: bullets with HP: no message for: %s" % text)
	print("  ok bullets with HP: shot down, on_death, a shield for the boss")

# Dialogues: the lines wait for the shoot key, nobody is hit or shot meanwhile,
# and a line outside of one doesn't stop anything
func test_stg_dialogue() -> void:
	AssetList.load_text('{ "portraits": { "TEST": { "color": "#ffffff" }, "PLACEHOLDER_RED": { "color": "#c8505a" } } }')   # and Reimu's
	var game = stg_game("""class R : Bullet { shape = Shape.RICE; color = Color.RED; }
		class Talk : Dialogue { void main() {
			This.boss.say("One"); Player.say("Two", face=Face.ANGRY); This.boss.show_portrait(); This.boss.say("Three", face=Face.SAD); } }
		class C : SpellCard { name = 'C'; hp = 100; time = 60s; void main() {
			R.fire_ring(8, speed=1px); wait(2f);
			run(Talk());
			This.say("Four", time=30f, offset=(20px, -5px));
			forever { wait(1f); } } }
		class B : Boss { name = 'B'; portrait = Portrait.TEST; bars = [[C]]; }""")
	AssetList._static_init()
	if game == null:
		fail("stg: a dialogue doesn't compile")
		return
	var e: EnemyManager = game.enemies
	var d := e.dialogue
	for n in 200:
		if not d.stops_game():
			game.step(0)
	var said := func(): return Array(d.text).filter(func(t): return t != "")
	var boss: int = e.is_boss.find(1)
	if not d.stops_game() or said.call() != ["One"]:
		fail("stg: dialogue: it didn't start (%s)" % [said.call()])
		return
	var timer: int = e.spell_timer[0]
	for n in 900:
		game.step(0)
	if said.call() != ["One"] or e.spell_timer[0] != timer or game.bullets.is_used.count(1) != 0 or e.can_be_shot(boss):
		fail("stg: dialogue: the game didn't wait for the first line")
		return
	var saved: Dictionary = game.snapshot()
	var press := func():
		game.step(PlayerState.IN_SHOT)
		for n in 15:
			game.step(0)
	press.call()
	if said.call() != ["Two"] or d.speaker[d.text.find("Two")] != DialogueState.PLAYER:
		fail("stg: dialogue: the second line is wrong (%s)" % [said.call()])
		return
	press.call()
	if said.call() != ["Three"] or d.portrait[1] != 0 or d.portrait_face[1] != AssetList.FACES.SAD:
		fail("stg: dialogue: the third line or the portrait is wrong (%s)" % [said.call()])
		return
	press.call()
	if d.stops_game() or said.call() != ["Four"] or d.offset_x[d.text.find("Four")] != 20 * GameBoard.UNIT or d.offset_y[d.text.find("Four")] != -5 * GameBoard.UNIT or d.portrait[1] != -1 or not e.can_be_shot(boss):
		fail("stg: dialogue: it didn't end (%s)" % [said.call()])
		return
	for n in 30:
		game.step(0)
	if not said.call().is_empty():
		fail("stg: dialogue: the line during the fight stays")
		return
	# Holding shoot passes every line, and a rollback says the same thing
	game.restore(saved)
	for n in 90:
		game.step(PlayerState.IN_SHOT)
	var end: int = game.state_hash()
	if d.stops_game():
		fail("stg: dialogue: holding shoot doesn't pass the lines")
		return
	game.restore(saved)
	for n in 90:
		game.step(PlayerState.IN_SHOT)
	if game.state_hash() != end:
		fail("stg: dialogue: a rollback changes it")
		return
	# Lines that pass by themselves, and a dialogue over the game
	game = stg_game("""class Slow : Dialogue { line_time = 20f; void main() { This.boss.say("One"); This.boss.say("Two", time=40f); } }
		class Chatter : Dialogue { is_interactive = false; line_time = 20f; void main() { This.boss.say("Three"); This.boss.say("Four"); } }
		class C : SpellCard { name = 'C'; hp = 100; time = 60s; int done = 0; void main() {
			run(Slow()); start(Chatter()); This.done = 1; forever { wait(1f); } } }""")
	e = game.enemies
	var seen := []   # [text, frames it stays]
	for n in 400:
		game.step(PlayerState.IN_SHOT if e.dialogue.mode == DialogueState.Mode.ON_ITS_OWN and n % 4 == 0 else 0)
		var now: Array = Array(e.dialogue.text).filter(func(t): return t != "")
		if now.is_empty():
			continue
		if seen.is_empty() or seen[-1][0] != now[0]:
			seen.append([now[0], 0, e.can_be_shot(e.is_boss.find(1))])
		seen[-1][1] += 1
	if seen.map(func(s): return s[0]) != ["One", "Two", "Three", "Four"] or seen.any(func(s): return absi(s[1] - (40 if s[0] == "Two" else 20)) > 2) \
			or seen.map(func(s): return s[2]) != [false, false, true, true]:
		fail("stg: dialogue: timed lines are wrong: %s" % [seen])
		return
	print("  ok dialogue: lines, portraits, skipping, rollback, timed lines, over the game")

# What a script does to the player: push, pull, speed, area, and their end
func test_stg_player_effects() -> void:
	var game = stg_game("""class Wind : Enemy { hp = 10; void main() { Player.push(Direction.LEFT, 1px); forever { wait(1f); } } }
		class C : SpellCard { name = 'C'; hp = 100; time = 60s; position = (192px, 60px); void main() {
			Player.push(Direction.RIGHT, 1px, time=20f);
			wait(40f);
			Player.pull((100px, 300px), 2px, time=2s);
			wait(2s);
			Player.set_speed(0.5x, time=10f);
			wait(20f);
			Player.set_area((300px, 0px), (340px, 200px), over=10f);
			wait(20f);
			Player.set_area((0px, 0px), (Field.width, Field.height));
			Wind gust = summon(Wind, at=This);
			wait(10f);
			gust.die();
			wait(20f);
			Player.set_area((300px, 0px), (340px, 200px));
			Player.set_speed(0.5x);
			forever { wait(1f); }
		} }""")
	if game == null:
		fail("stg: effects on the player don't compile")
		return
	var p: PlayerState = game.player
	var unit := GameBoard.UNIT
	p.never_hit = true
	var play := func(frames: int, input := 0):
		for n in frames:
			game.step(input)
	while p.effect_on[PlayerState.Effect.PUSH] == 0:
		game.step(0)
	var start := p.x_pos
	var saved: Dictionary = game.snapshot()
	play.call(30)
	if p.x_pos != start + 20 * unit:
		fail("stg: effects on the player: pushed by %d units, not %d" % [p.x_pos - start, 20 * unit])
		return
	play.call(120)
	if Vector2i(p.x_pos, p.y_pos) != Vector2i(100, 300) * unit:
		fail("stg: effects on the player: pulled to %s" % (Vector2(p.x_pos, p.y_pos) / unit))
		return
	while p.effect_on[PlayerState.Effect.SPEED] == 0:
		game.step(0)
	start = p.x_pos
	play.call(1, PlayerState.IN_RIGHT)
	if p.x_pos - start != p.normal_speed / 2:
		fail("stg: effects on the player: at half speed it moves %d units of %d" % [p.x_pos - start, p.normal_speed])
		return
	play.call(30)
	if p.x_pos != 300 * unit or p.y_pos != 200 * unit or p.speed_share != 256:
		fail("stg: effects on the player: the area leaves it at %s" % (Vector2(p.x_pos, p.y_pos) / unit))
		return
	# The summoned enemy's push stops when it's gone
	while p.effect_on[PlayerState.Effect.PUSH] == 0:
		game.step(0)
	play.call(16)
	if p.effect_on[PlayerState.Effect.PUSH] != 0:
		fail("stg: effects on the player: the push outlives its enemy")
		return
	play.call(30)
	if p.effect_on[PlayerState.Effect.AREA] != 1 or p.speed_share != 128:
		fail("stg: effects on the player: the last ones didn't start")
		return
	game.enemies.damage(game.enemies.is_boss.find(1), 1000)   # the end of the card
	play.call(5)
	if p.effect_on.count(1) != 0 or p.speed_share != 256 or Array(p.area) != PlayerState.WHOLE_FIELD:
		fail("stg: effects on the player: they outlive the card (%s)" % p.effect_on)
		return
	var end: int = game.state_hash()
	var frames: int = game.frame
	game.restore(saved)
	if game.frame >= frames or p.effect_on[PlayerState.Effect.PUSH] != 1 or game.state_hash() == end:
		fail("stg: effects on the player: a snapshot doesn't bring them back")
		return
	print("  ok push, pull, speed and area of the player, and their end")

# Lists that change, formations, sqrt, lerp, ease
func test_stg_lists() -> void:
	var game = stg_game("""class Puppet : Enemy { hp = 50; int number = 0; void main() { wait(40f); die(); } }
		class C : SpellCard { name = 'C'; time = 60s;
			Puppet[] puppets;
			int[] list = [3, 1, 2];
			int a = 0; int b = 0; int c = 0; int d = 0; int e = 0; Length f = 0px; Scale g = 0x; int h = 0; int i = 0;
			void main() {
				This.list[1] = 9; This.list[0] += 4; This.list.remove(2); This.list.add(sqrt(50)); This.list[-1]++;     // 7, 9, 8
				This.a = This.list[0] * 100 + This.list[1] * 10 + This.list[2];
				start(This.other());
				for (int n in This.list) { This.b += n; }
				Point[] spots;
				repeat 3 { spots.add((random(1px, 5px), 7px)); }
				spots.remove_at(0); spots[0] = (20px, 30px);
				Point first = spots[0];
				This.c = spots.length * 100 + (first.y + spots[0].x) / 1px;                         // 250
				summon_row(Puppet, 4, from=(60px, 60px), to=(330px, 90px), every=5f, into=This.puppets);
				This.f = This.puppets[3].x - This.puppets[2].x;
				summon_ring(Puppet(number=2), 6, radius=50px, at=(192px, 100px), start_angle=90deg, into=This.puppets);
				This.h = This.puppets[4].y / 1px;                                                        // 150
				for (Puppet p in This.puppets) { if (p.number == 2) { This.d++; } }
				This.g = ease(lerp(0x, 1x, 0.5x), Easing.IN);
				This.e = This.puppets.length;
				wait(32f);                                                                     // two of the row are gone
				This.i = This.puppets.length;
				This.puppets.clear();
				This.i = This.i * 10 + This.puppets.length;
				This.b += This.list.length * 100;                                                        // other() added one
			}
			void other() { This.list.add(1); }
		}""")
	if game == null:
		fail("stg: lists don't compile")
		return
	var saved := {}
	var history := []
	for n in 150:
		if n == 75:
			saved = game.snapshot()
		game.play()
		if n >= 75:
			history.append(game.state_hash())
	var e: EnemyManager = game.enemies
	var v := e.variables.slice(0, 9)
	var expected := PackedInt32Array([798, 424, 250, 6, 10, 90 * 256, 64, 150, 80])
	if v != expected:
		fail("stg: lists: %s instead of %s" % [v, expected])
		return
	game.restore(saved)
	for n in history.size():
		game.play()
		if game.state_hash() != history[n]:
			fail("stg: lists: a rollback differs (frame %d)" % n)
			return
	print("  ok lists that change, formations, more math")

# Orders to a laser kept in a variable
func test_stg_lasers() -> void:
	var histories := []
	for core in [true, false]:
		var game = stg_game("""class Ray : Bullet { shape = Shape.LASER; color = Color.RED; void on_burst() { Dot.fire_ring(5, speed=0px); } }
			class Dot : Bullet { shape = Shape.ORB; color = Color.RED; }
			class C : SpellCard { name = 'C'; time = 60s; Laser a = null; Laser b = null; Angle turned = 0deg; int hurts = 0; Length end_x = 0px; int left = 9; Length beam_x = 0px; int color_is = 0;
				Laser fire_one(Angle to) { Laser one = Ray.fire_beam(to, 100px, 10px, warning=10f, duration=500f); return one; }
				void slant(Laser which) { which.set_angle(10deg, over=20f); }
				void main() {
					This.a.turn(5deg);      // none yet: nothing happens
					This.a = This.fire_one(350deg);
					This.slant(This.a);
					This.hurts = This.a.is_on ? 1 : 0;
					wait(20f);
					This.turned = This.a.angle;
					This.hurts += This.a.is_on ? 10 : 0;
					This.a.turn(-370deg, over=30f);
					wait(30f);
					This.end_x = This.a.tip.x - This.a.x;
					This.a.move_to((20px, 30px), over=10f);
					wait(10f);
					This.beam_x = This.a.x;
					This.b = Ray.fire_laser(0deg, 1px, 50px, 8px);
					This.b.freeze(15f);
					wait(10f);
					This.b.aim_at((This.b.x, 400px));
					This.b.burst(); This.b.burst();
					This.a.set_color(Color.BLUE); This.a.resize(2x, over=5f); This.a.set_spin(1deg);
					wait(5f);
					This.a.end();
					This.left = This.a.is_alive ? 1 : 0;
					wait(2f);
					This.left += This.a.is_on ? 10 : 0;
					wait(30f);
					This.left += This.a.is_alive ? 100 : 0;
					This.left += This.b.is_alive ? 1000 : 0;
					This.left += This.a == null ? 10000 : 0;
				} }""")
		if game == null:
			fail("stg: lasers in variables don't compile")
			return
		game.lasers.use_core = core
		game.bullets.use_core = core
		var history := []
		var saved := {}
		for n in 220:
			if n == 75:   # a laser is turning
				saved = game.snapshot()
			game.play()
			if n >= 75:
				history.append(game.state_hash())
		var e: EnemyManager = game.enemies
		var base: int = e.is_boss.find(1) * EnemyState.SHARED_VARS
		var seen := [e.variables[base + 2], e.variables[base + 3], e.variables[base + 4], e.variables[base + 5], e.variables[base + 6], game.bullets.is_used.count(1)]
		# 10deg, then -10deg more than a turn: 0deg
		if absi(seen[0] - 113) > 2 or seen[1] != 10 or absi(seen[2] - 100 * GameBoard.UNIT) > 8 or seen[3] != 1 or seen[4] != 20 * GameBoard.UNIT or seen[5] != 5:
			fail("stg: lasers in variables: saw %s" % [seen])
			return
		game.restore(saved)
		for n in history.size():
			game.play()
			if game.state_hash() != history[n]:
				fail("stg: lasers in variables: a rollback differs (frame %d)" % n)
				return
		histories.append(history)
	if histories[0] != histories[1]:
		fail("stg: lasers in variables: C++ and GDScript differ")
	else:
		print("  ok lasers take orders, the same in C++ and GDScript")

# on_player_hit, on_player_bomb, on_graze and the values of the player
func test_stg_reactions() -> void:
	var game = stg_game("""class Dot : Bullet { shape = Shape.ORB; color = Color.RED; }
		class C : SpellCard { name = 'C'; hp = 90000; time = 20s; int hits = 0; int bombs = 0; int grazes = 0; int seen = 0; int calls = 0;
			void main() { forever { This.seen = Player.bombs * 100 + Player.lives * 10; if (Player.is_bombing) { This.seen += 1; } if (Player.is_focused) { This.seen += 2; } wait(1f); } }
			void on_player_hit() { This.hits++; } void on_player_bomb() { This.bombs++; }
			void on_graze() { This.grazes++; wait(5f); }
			void shoot(Length x) { Dot.fire(Direction.DOWN, 0px, at=Player + (x, 0px)); } }
		class D : SpellCard { name = 'D'; hp = 90000; time = 20s; int hits = 7; void main() { } }
		class Z : Boss { name = 'Z'; bars = [[C, D]]; }""")
	var e: EnemyManager = game.enemies
	var b: int = e.is_boss.find(1)
	var p: PlayerState = game.player
	p.bombs = 2
	p.lives = 3
	var base: int = b * EnemyState.SHARED_VARS
	var fire := func(x: int):
		game.bullets.spawn(Vector2i(p.x_pos + x * GameBoard.UNIT, p.y_pos), 0, 0)
	var play := func(frames_count: int, input: int):
		for n in frames_count:
			game.step(input)
	play.call(70, 0)
	var seen := [e.variables[base + 3]]
	p.invincible = 0
	# Three grazes in a row: on_graze still runs at the second, not at the third
	for n in 3:
		fire.call(12)
		play.call(4, 0)
	seen.append(e.variables[base + 2])
	game.bullets.group_clear(-1)
	play.call(2, PlayerState.IN_BOMB | PlayerState.IN_FOCUS)
	seen.append_array([e.variables[base + 1], e.variables[base + 3]])
	play.call(300, 0)
	p.invincible = 0
	fire.call(0)
	play.call(30, 0)
	seen.append_array([e.variables[base], p.lives])
	e.damage(b, 90000)  # the next card reacts to nothing
	play.call(120, 0)
	p.bombs = 1
	play.call(3, PlayerState.IN_BOMB)
	seen.append_array([e.spell_name[0], e.variables[base], p.bombs])
	if seen != [230, 2, 1, 133, 1, 2, "D", 7, 0]:
		fail("stg: what happens to the player: saw %s" % [seen])
	else:
		print("  ok on_player_hit, on_player_bomb, on_graze")

# assets/assets.json: new names, replaced files, and mistakes
func test_assets() -> void:
	var ok := AssetList.load_text('''{ "_note": "x",
		"sounds": { "BELL": { "file": "sfx/horn.wav", "volume": -6 }, "GRAZE": "sfx/item.wav" },
		"music": { "THEME": { "file": "sfx/horn.wav", "loop_start": 0.5 } },
		"looks": { "GHOST": { "color": "#c080ff" }, "PUPPET": "sfx/../../icon.svg" },
		"portraits": { "PLACEHOLDER_RED": { "color": "#c8505a" } } }''')   # Reimu's portrait
	var bell: int = AssetList.sounds.get("BELL", -1)
	var game = stg_game("""class G : Enemy { look = Look.GHOST; }
		class C : SpellCard { name = 'C'; void main() { play_music(Music.THEME, fade=30f); summon(G, at=This); forever { play_sound(Sound.BELL); wait(1f); } } }""")
	if not ok or game == null:
		fail("assets: a right list doesn't work")
	else:
		for n in 120:
			game.play()
		var e: EnemyManager = game.enemies
		if e.music != 0 or e.music_serial != 1 or e.music_fade != 30 or not bell in e.sounds \
				or not e.sprite.has(AssetList.looks.GHOST) or bell != ECLNames.Sounds.size() \
				or SoundPlayer.file_of(bell) != ["res://assets/sfx/horn.wav", -6.0] \
				or SoundPlayer.file_of(ECLNames.Sounds.GRAZE)[0] != "res://assets/sfx/item.wav" \
				or FieldRenderer.enemy_color(AssetList.looks.GHOST) != Color("#c080ff") \
				or FieldRenderer.enemy_image(AssetList.looks.PUPPET) == null:
			fail("assets: wrong: music %d %d %d, sounds %s, looks %s" % [e.music, e.music_serial, e.music_fade, e.sounds, AssetList.looks])
		else:
			print("  ok assets.json: sounds, music, looks")
	AssetList._static_init()

# The project's own bullets: their sheet, hitbox and colors, drawn the same in
# C++ and GDScript, and what's refused
func test_own_bullets() -> void:
	var built_in := BulletCatalog.TYPES.size()
	var ok := AssetList.load_text('''{ "bullets": {
		"LEAF": { "image": "res://tests/art/leaf.png", "hitbox": 3, "tint": true },
		"BLADE": { "image": "res://tests/art/blade.png", "hitbox": 2.5 } },
		"portraits": { "PLACEHOLDER_RED": { "color": "#c8505a" } } }''')
	ok = AssetList.add_text('{ "bullets": { "LEAF": { "image": "leaf.png", "hitbox": 5 } } }', "res://tests/art/assets.json", "PETALS__") and ok
	BulletCatalog.build()
	var shapes := AssetList.bullets
	var numbers := [shapes.get("LEAF"), shapes.get("BLADE"), shapes.get("PETALS__LEAF"), shapes.ORB]
	if not ok or numbers != [built_in, built_in + 1, built_in + 2, ECLNames.BulletTypes.ORB]:
		fail("own bullets: the list gives %s, %s" % [ok, numbers])
	elif BulletCatalog.CELL.slice(built_in) != PackedInt32Array([16, 32, 16]) \
			or BulletCatalog.HITBOX.slice(built_in) != PackedInt32Array([768, 640, 1280]) \
			or BulletCatalog.EDGE.slice(built_in) != PackedInt32Array([6 * 256, 14 * 256, 6 * 256]):
		fail("own bullets: cells %s, hitboxes %s, edges %s" % [BulletCatalog.CELL.slice(built_in), BulletCatalog.HITBOX.slice(built_in), BulletCatalog.EDGE.slice(built_in)])
	else:
		# On the sheets: LEAF takes the bullet's color, PETALS__LEAF stays gray, BLADE has a picture per color
		var pixel := func(type: int, color: int, x: int, y: int) -> Color:
			var at := Vector2i(BulletCatalog.get_region(type, color).position)
			return BulletCatalog.get_texture(type).get_image().get_pixel(at.x + x, at.y + y)
		var red := ECLNames.BulletColors.RED
		var seen := [pixel.call(built_in, red, 7, 3).to_html(false), pixel.call(built_in, red, 7, 7).to_html(false), pixel.call(built_in, red, 0, 0).a,
				pixel.call(built_in + 1, red, 15, 15).r8, pixel.call(built_in + 1, 9, 15, 15).r8, pixel.call(built_in + 2, red, 7, 3).to_html(false)]
		if absf(Color(seen[0]).r - Color(BulletCatalog.TINTS[red]).r) > 0.02 or absf(Color(seen[0]).b - Color(BulletCatalog.TINTS[red]).b) > 0.02 \
				or seen.slice(1) != ["ffffff", 0.0, 60, 200, "808080"]:
			fail("own bullets: wrong pictures on the sheets: %s" % [seen])
		var orb := ECLNames.BulletTypes.ORB
		var built := BulletCatalog.SHEET_16.get_image().get_region(Rect2i(red * 16, orb * 16, 16, 16))
		var copied := BulletCatalog.get_texture(orb).get_image().get_region(Rect2i(BulletCatalog.get_region(orb, red)))
		for x in 16:
			for y in 16:
				if built.get_pixel(x, y) != copied.get_pixel(x, y):
					fail("own bullets: the built-in ones changed at %d, %d" % [x, y])
					x = 16
					break
		check_own_fight()
	Engine.print_error_messages = false
	for mistake in ['{ "image": "res://tests/art/wrong_size.png", "hitbox": 3 }', '{ "image": "res://tests/art/leaf.png" }',
			'{ "image": "res://tests/art/leaf.png", "hitbox": 9 }', '{ "image": "res://tests/art/blade.png", "hitbox": 3, "tint": true }',
			'{ "hitbox": 3 }', '{ "image": "res://tests/art/none.png", "hitbox": 3 }', '"res://tests/art/leaf.png"']:
		if AssetList.load_text('{ "bullets": { "LEAF": %s } }' % mistake) or AssetList.bullets.has("LEAF") or BulletCatalog.CELL.size() != built_in:
			fail("own bullets: accepted %s" % mistake)
	if AssetList.load_text('{ "bullets": { "ORB": { "image": "res://tests/art/leaf.png", "hitbox": 3 } } }'):
		fail("own bullets: took the name of a built-in one")
	Engine.print_error_messages = true
	AssetList._static_init()
	if BulletCatalog.CELL.size() != built_in + AssetList.entries.bullets.size():
		fail("own bullets: some are left after the test")
	print("  ok own bullets")

# A card that fires them, in C++ and in GDScript
func check_own_fight() -> void:
	var code := """class A : Bullet { shape = Shape.LEAF; color = Color.RED; }
		class B : Bullet { shape = Shape.BLADE; color = Color.BLUE; }
		class D : Bullet { shape = Shape.HUGE_ORB; color = Color.RED; }
		class C : SpellCard { name = 'C'; void main() { forever {
			A.fire_ring(9, 0deg, speed=2px); B.fire_ring(7, 0deg, speed=3px); D.fire_ring(3, 0deg, speed=1px); wait(20f); } } }"""
	var games := [stg_game(code), stg_game(code)]
	if games[0] == null or games[1] == null:
		fail("own bullets: a card can't use them")
		return
	games[1].bullets.use_core = false
	for n in 100:
		games[0].play()
		games[1].play()
	var b: BulletManager = games[0].bullets
	var leaf := b.type.find(AssetList.bullets.LEAF)
	if leaf == -1 or b.radius[leaf] != 768 or games[0].state_hash() != games[1].state_hash():
		fail("own bullets: in a fight: slot %d, the same without C++: %s" % [leaf, games[0].state_hash() == games[1].state_hash()])
	b.group_cancel(-1, 20)
	games[0].play()
	for with_fades in [false, true]:
		var fight: BulletManager = b if with_fades else games[1].bullets
		var r := BulletRenderer.new(fight)
		var drawn := []
		for core in [true, false]:
			r.use_core = core
			r.draw()
			drawn.append([r.body_nodes.map(func(node): return node.multimesh.visible_instance_count), r.buffer_big.slice(0, 640), r.buffer_small.slice(0, 640), r.buffer_huge.slice(0, 160)])
		if drawn[0] != drawn[1] or drawn[0][0].min() == 0:
			fail("own bullets: drawn differently in C++ and GDScript, or not at all: %s, %s" % [drawn[0][0], drawn[1][0]])
		for node in r.body_nodes + r.core_nodes:
			node.free()

# Loops, conditions, math and methods: [code, the value r must have after it]
const STG_LOGIC := [
	["for (int i = 0; i < 5; i++) { if (i == 3) { break; } This.r += 10; }", 30],
	["for (int i = 0; i < 5; i++) { if (i % 2 == 0) { continue; } This.r += i; }", 4],
	["repeat 3 { repeat 5 { This.r++; if (This.r % 4 == 0) { break; } } }", 12],
	["repeat 3 { for (int i = 0; i < 9; i++) { if (i == 2) { break; } This.r++; } This.r += 10; }", 36],
	["repeat 4 { This.r++; if (This.r == 2) { continue; } This.r += 10; }", 44],
	["repeat 0 { This.r = 5; } repeat 0 { This.r = 6; break; }", 0],
	["int i = 10; while (i > 0) { i -= 3; This.r++; }", 4],
	["forever { This.r++; if (This.r == 7) { break; } wait(0f); }", 7],
	["if (This.r == 1) { This.r = 5; } else if (This.r == 0) { This.r = 6; } else { This.r = 7; }", 6],
	["int a = 3; int b = 4; This.r = a > b ? 1 : a == 3 && !(b == 5) ? 2 : 3;", 2],
	["int a = 1; This.helper(5, 6); This.r += a;", 112],
	["{ int a = 1; } { int b = 2; This.r = b; }", 2],
	["This.r = 2; switch (This.r) { case 1: This.r = 10; case 2: This.r = 20; case 3: This.r = 30; default: This.r = 40; }", 20],
	["This.r = 9; switch (This.r) { case 1, 2: This.r = 10; default: This.r = 40; }", 40],
	["This.r = 9; switch (This.r) { case 1: This.r = 10; }", 9],
	["for (int i = 0; i < 6; i++) { switch (i) { case 0: case 1: This.r += 1; case 2, 3: This.r += 10; default: if (i == 5) { break; } This.r += 100; } }", 122],
	["for (int i = 0; i < 5; i++) { switch (i) { case 1: continue; case 2: break; } This.r += 1; }", 4],
	["switch (This.count_up()) { case 3: This.r = 50; case 1: This.r += 5; }", 6],
	["This.r = name_mood(Mood.CALM) + name_mood(Mood.ANGRY) * 10;", 21],
	["Mood m = Mood.CALM; repeat 2 { switch (m) { case Mood.CALM: m = Mood.ANGRY; This.r++; case Mood.ANGRY: m = Mood.CALM; This.r += 10; } }", 11],
	["Mood[] moods = [Mood.ANGRY, Mood.CALM]; for (Mood m in moods) { This.r = This.r * 10 + (m == Mood.ANGRY ? 7 : 3); }", 73],
	["switch (1) { case 1: { int a = 3; This.r = a; } wait(1f); This.r++; }", 4],
	["This.r = (10px * 1.5x) / 1px;", 15],
	["This.r = (3s - 30f) / 1f + 2 * (3 + 4) - -1;", 165],
	["Length a = 5px; a -= 2px; This.r = a / 1px;", 3],
	["This.r = 360deg / 90deg + max(2, 5) + abs(-3) + choose_by_difficulty(1, 2, 3, 4);", 13],
	["This.r = 1; This.r *= 6; This.r /= 2; This.r--;", 2],
	["repeat 2 { if (This.r == 0) { This.r = 1; return; } } This.r = 9;", 1],
	["This.r = 4; This.helper(1, 2); This.r += 1;", 104],
	["This.r = (5px * 30f) / 1px;", 150],
	["start(This.helper(y=1, x=2)); wait(1f); This.r *= 2;", 206],
	["stop_time { This.r = 3; }", 3],
	# Methods that give back a value
	["This.r = This.twice(3) + This.twice(This.twice(2));", 14],
	["int a = 5; This.r = This.twice(a) + a;", 15],
	["if (This.is_even(4) && !This.is_even(3)) { This.r = 8; }", 8],
	["bool a = false && This.count_up() > 0; This.r += 10;", 10],
	["bool a = true || This.count_up() > 0; This.r += 10;", 10],
	["bool a = true && This.count_up() > 0; This.r += a ? 10 : 20;", 11],
	["int a = This.r == 1 ? This.count_up() : 40; This.r += a;", 40],
	["int a = This.r == 0 ? This.count_up() : 40; This.r += a;", 2],
	["while (This.count_up() < 5) { } This.r *= 2;", 10],
	["for (int i = 0; i < This.twice(3); i += This.twice(1)) { This.r++; }", 3],
	["repeat This.twice(4) { This.r++; }", 8],
	["wait_until(This.count_up() > 2);", 3],
	["This.r = This.slow_height() / 1px;", 7],
	["Point p = This.corner(3); This.r = (p.x + p.y) / 1px;", 8],
	["Point p = This.r == 0 ? This.corner(3) : This; This.r = (p.x + p.y) / 1px;", 8],
	["This.r = This.deep(3);", 6],
	["rice.fire_ring(This.twice(2), speed=This.twice(2) * 1px, start_angle=90deg * This.twice(1)); This.r = This.count_up();", 1],
	["This.helper(This.twice(1), This.twice(2));", 106],
	["Point p = (1px, 2px); p = (p.y, p.x); p.x += 10px; p += (100px, 0px); This.r = (p.x * 10) / 1px + p.y / 1px;", 1121],
	["const Point P = (3px, 4px); This.r = (P.x + P.y) / 1px;", 7],
	# Lists
	["This.r = This.steps[0] * 100 + This.steps[1] * 10 + This.steps[2];", 456],
	["for (int i = -1; i < 4; i++) { This.r = This.r * 10 + This.steps[i]; }", 64564],
	["This.r = This.steps.length; This.r += This.steps[This.steps.length];", 7],
	["int i = 1; This.r = (SPOTS[i].x + SPOTS[i].y + SPOTS[0].y) / 1px;", 90],
	["int i = 1; Point p = SPOTS[i]; This.r = (p.x + p.y) / 1px;", 70],
	["Color[] c = [Color.RED, Color.ORANGE]; int i = 3; rice.fire(0deg, 1px, color=c[i]); This.r = 1;", 1],
	# Enemies in variables
	["Fairy a = This.make(7); This.r = a.charges * 100 + a.hp;", 750],
	["Fairy a = This.make(7); a.charges += 2; a.start(grow(5)); wait(2f); This.r = a.charges;", 14],
	["Fairy a = This.make(1); Fairy b = This.make(2); a.set_hp(8); This.r = a.hp + b.hp + (a == b ? 1000 : 0);", 58],
	["Enemy a = spawn(Fairy, at=This); a.disappear(); This.r = a.is_alive ? 1 : 2; a.move_to((0px, 0px), 10f); This.r += a.hp;", 2],
	["Enemy a = null; This.r = a == null ? 5 : 6; This.r += a.is_alive ? 10 : 0;", 5],
	["Fairy a = spawn(Fairy, at=(50px, 60px)); This.r = (a.x + a.y) / 1px; a = null; This.r += a == null ? 1 : 0;", 111],
	["Fairy a = This.make(1); a.move_to(This + (30px, 0px), 2f); This.r = a.is_moving; wait(3f); This.r += distance_to(a) / 1px;", 31],
	["Fairy a = summon(Fairy, at=This + (0px, 9px)); rice.fire(angle_to(a), 1px, at=a); This.r = angle_to(a) / 90deg;", 1],
	["Enemy a = summon(Fairy, at=This); for (int i = 0; i < 2; i++) { a = summon(Fairy, at=This); } This.r = a != null ? 1 : 0;", 1],
]

# The shorter syntax, the patterns and the limits
const STG_LOGIC_2 := [
	["This.r = 5 | 6 | 7 | 8;", 5],
	["This.r = 1 + (2 | 3 | 4 | 5) * 10;", 21],
	["This.r = doubled(doubled(4));", 16],
	["for (int s in This.steps) { This.r = This.r * 10 + s; }", 456],
	["for (Point p in SPOTS) { This.r += p.x / 1px; }", 40],
	["Angle a = -90deg; switch (a) { case 90deg: This.r = 1; case 270deg: This.r = 2; }", 2],
	["for (Angle a in circle(7)) { This.r = This.r + 1; if (a == 0deg) { This.r += 100; } }", 107],
	["for (Angle a in circle(4, 90deg)) { This.r += a / 90deg; }", 10],
	["for (Angle a in circle(This.twice(2), start_angle=90deg)) { if (a > 200deg) { break; } This.r += a / 90deg; }", 3],
	["for (int s in This.steps) { if (s == 5) { continue; } for (int t in This.steps) { This.r += t; } }", 30],
	["every 1f { This.r++; if (This.r == 3) { break; } }", 3],
	["int a = random_from(This.steps); This.r = a >= 4 && a <= 6 ? 1 : 0;", 1],
	["Point p = random_from(SPOTS); This.r = p.y - p.x == 10px ? 1 : 0;", 1],
	["move_to(This + (12px, 0px), 3f, wait=true); This.r = This.x > 200px ? 1 : 2;", 1],
	["print('r', This.r, speed=2px, Color.RED); This.r = 1;", 1],
	["Task t = start(This.helper(1, 2)); This.r = t.is_running ? 1 : 0; wait(2f); This.r += t.is_running ? 1000 : 0;", 103],
	["Task t = start(This.count_slowly()); wait(1f); t.stop(); This.r = t.is_running ? 50 : 60; wait(3f);", 60],
	["Task t = null; t.stop(); This.r = t.is_running ? 5 : 6; t = start(This.count_slowly()); t.stop(); This.r += t == null ? 1 : 0;", 6],
	["This.optional(); This.optional(2); This.optional(b=5);", 29],
	# More than 10 variables
	["int a = 1; int b = 2; int c = 3; int d = 4; int e = 5; int f = 6; int g = 7; int h = 8; int i = 9; int j = 10; int k = 11; int l = 12; int m = 13; int n = 14; This.r = This.twice(a) + b + c + d + e + f + g + h + i + j + k + l + m + n;", 106],
]

# The same, with how many bullets there are after it
const STG_FIRED := [
	["run(Bloom());", 12],
	["run(Bloom(petals=2));", 6],
	["int n = 3; run(Bloom(n, speed=1px * n));", 8],
	["start(Bloom(petals=1)); start(Bloom(petals=2)); wait(2f);", 10],
	["Task t = start(Bloom()); t.stop(); wait(2f);", 0],
	["mirrored { rice.fire(0deg, 1px, at=This + (10px, 0px)); } rice.fire(90deg, 1px);", 3],
	["mirrored { for (int s in This.steps) { if (s == 5) { break; } rice.fire(0deg, 1px); } }", 2],
	["forever { mirrored { rice.fire(0deg, 1px); break; } } rice.fire(0deg, 1px);", 3],
	["mirrored { run(Bloom(petals=1)); }", 8],
]

# Classes that extend Curve: where the bullets and the enemies go, settings,
# and a rollback in the middle (with the measured curves forgotten)
func test_curves() -> void:
	var script := """class Round : Curve { Length size = 50px; int half = 2; Length twice(Length l) { Length r = 0px; repeat 2 { r += l; } return r; }
			Point get_point(Angle t) { return (cos(t, This.twice(This.size / This.half)), sin(t, This.twice(This.size / This.half))); } }
		class Quarter : Round { end = 90deg; Point get_point(Angle t) { Point p = super.get_point(t); return (p.x, p.y); } }
		class Still : Bullet { shape = Shape.ORB; color = Color.RED; }
		class Helper : Enemy { hp = 100; void main() { forever { wait(1f); } } }
		class C : SpellCard { name = 'C'; time = 60s; Curve path = Quarter(size=40px); int n = 3;
			void main() {
				Still.fire_along(Round(), 4, speed=0px);
				wait(1f);
				Still.fire_along(Round(size=This.n * 10px, start=0deg, end=180deg), 3, speed=0px, at=(100px, 200px));
				Helper left = summon(Helper, at=(60px, 60px));
				left.move_along(This.path, 30f);
				move_along(This.path, 30f, wait=true);
				Still.fire_along(Quarter(), 30, speed=1px, every=1f);
				forever { wait(1f); } } }"""
	for core in [true, false]:
		var game = stg_game(script)
		game.bullets.use_core = core
		var e: EnemyManager = game.enemies
		var b: int = e.is_boss.find(1)
		while game.bullets.is_used.count(1) < 4:
			game.play()
		var px := GameBoard.UNIT
		var home := Vector2i(e.x_pos[b], e.y_pos[b])
		var wrong := curve_misses(game, 0, [Vector2i(50, 0) * px + home, Vector2i(0, 50) * px + home, Vector2i(-50, 0) * px + home, Vector2i(0, -50) * px + home])
		game.play()
		wrong += curve_misses(game, 4, [Vector2i(130, 200) * px, Vector2i(100, 230) * px, Vector2i(70, 200) * px])
		for n in 15:
			game.play()
		var saved: Dictionary = game.snapshot()
		var hashes := []
		for turn in 2:
			for n in 40:
				game.play()
			hashes.append(game.state_hash())
			if turn == 0:
				var helper := e.x_pos.find(20 * px)
				if absi(e.x_pos[b] - home.x + 40 * px) > 2 or absi(e.y_pos[b] - home.y - 40 * px) > 2 or helper == -1 or absi(e.y_pos[helper] - 100 * px) > 2:
					wrong += " moved to %s from %s, helper %d" % [Vector2i(e.x_pos[b], e.y_pos[b]), home, helper]
				game.restore(saved)
				e.shape_samples.clear()
		if hashes[0] != hashes[1]:
			wrong += " a rollback changes the game"
		if wrong != "":
			fail("stg: curves (C++: %s):%s" % [core, wrong])
			return
	print("  ok curves: fired along, moved along, rolled back")

# The bullets from a slot that aren't where they should be
func curve_misses(game: GameState, first: int, places: Array) -> String:
	var text := ""
	for k in places.size():
		var at := Vector2i(game.bullets.x_pos[first + k], game.bullets.y_pos[first + k])
		if (at - places[k]).length() > GameBoard.UNIT / 2.0:
			text += " bullet %d at %s, not %s" % [first + k, at, places[k]]
	return text

# Patterns in an attack: its HP, its end, values kept by a Task in a field, 32 fields
func test_patterns() -> void:
	var fields := ""
	var total := PackedStringArray()
	for i in 25:
		fields += "int f%d = %d; " % [i, i]
		total.append("This.f%d" % i)
	var game = stg_game("""class One : SpellCard { name = 'One'; hp = 100; time = 9s; int r = 0; Task side = null; %s
		void main() {
			This.side = start(Count());
			on_hp(50%%) { This.r = This.hp; on_time_left(5s) { This.r = %s; run(Finish()); } forever { wait(1f); } }
			forever { wait(1f); } } }
		class Count : Pattern { int n = 0; void main() { every 1f { This.n++; print(This.n); } } }
		class Finish : Pattern { void main() { wait(2f); end_attack(); wait(60f); Rice.fire(0deg, 1px); } }
		class Two : SpellCard { name = 'Two'; hp = 200; time = 5s; }
		class Rice : Bullet { shape = Shape.RICE; color = Color.RED; }
		class Boss1 : Boss { name = 'B'; bars = [[One, Two]]; }""" % [fields, " + ".join(total)])
	var e: EnemyManager = game.enemies
	var b: int = e.is_boss.find(1)
	var seen := []
	for n in 120:
		game.play()
	seen.append(e.prints.size())
	e.damage(b, 55)
	game.play()
	game.play()
	seen.append_array([e.variables[b * EnemyState.SHARED_VARS], e.prints.size()])   # under half, the Task was stopped
	while e.spell_timer[0] > 300 and e.spell_name[0] == 'One':
		game.play()
	for n in 2:
		game.play()
	seen.append(e.variables[b * EnemyState.SHARED_VARS])   # the timer's block
	for n in 60:
		game.play()
	seen.append_array([e.spell_name[0], e.hp[b], game.bullets.is_used.count(1)])
	if seen.slice(0, 4) != [1, 45, 0, 300] or seen[4] == "One" or seen[5] != 200 or seen[6] != 0:
		fail("stg: patterns in a card: saw %s" % [seen])
	else:
		print("  ok patterns, tasks, on_hp(50%) and on_time_left in a card")

	# mirrored: as many bullets on both sides, at the same places
	game = stg_game("""class C : SpellCard { name = 'C'; time = 20s; void main() { mirrored { Rice.fire_fan(5, 20deg, 60deg, 2px); Rice.fire(70deg, 1px, at=This + (30px, 5px)); } } }
		class Rice : Bullet { shape = Shape.RICE; color = Color.RED; void main() { wait(5f); turn(30deg); } }""")
	for n in 100:
		game.play()
	var middle: int = game.enemies.x_pos[game.enemies.is_boss.find(1)]
	var sides := [[], []]
	for i in GameBoard.MAX_BULLETS:
		if game.bullets.is_used[i]:
			var dx: int = game.bullets.x_pos[i] - middle
			sides[int(dx > 0)].append([roundi(absi(dx) / 512.0), roundi(game.bullets.y_pos[i] / 512.0)])
	sides[0].sort()
	sides[1].sort()
	if sides[0].size() != 6 or sides[0] != sides[1]:
		fail("stg: mirrored: %s" % [sides])
	else:
		print("  ok mirrored shots")

# Every pack compiles, and its patterns play alone
func test_packs() -> void:
	for pack in StgCompiler.list_packs():
		var patterns := StgCompiler.pack_patterns(pack)
		if patterns.is_empty():
			fail("packs: %s has no pattern" % pack)
		for pattern in patterns:
			var game = Scenario.create("%s/%s#%s" % [StgCompiler.PACKS_DIR, pack, pattern])
			if game == null:
				fail("packs: %s.%s doesn't compile" % [pack, pattern])
				continue
			var most := 0
			for n in 400:
				game.play()
				most = maxi(most, game.bullets.is_used.count(1) + game.lasers.is_used.count(1))
			if most == 0:
				fail("packs: %s.%s never fires" % [pack, pattern])
		print("  ok pack %s: %s" % [pack, ", ".join(patterns)])

# What the language computes
func test_stg_logic() -> void:
	var wrong := 0
	var all := STG_LOGIC + STG_LOGIC_2 + STG_FIRED
	for i in all.size():
		var path := "user://stg_logic_%d.ir5f" % i
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(STG_FRAME % all[i][0])
		file.close()
		var game = Scenario.create(path)
		DirAccess.remove_absolute(path)
		if game == null:
			fail("stg: '%s' doesn't compile" % all[i][0])
			wrong += 1
			continue
		for n in StgLibrary.ATTACK_INTRO + 4:
			game.play()
		var result: int = game.enemies.variables[game.enemies.is_boss.find(1) * EnemyState.SHARED_VARS]
		if i >= all.size() - STG_FIRED.size():
			result = game.bullets.is_used.count(1)
		# helper's own variables don't touch main's: 100 + 5 + 6, + 1
		if result != all[i][1]:
			fail("stg: '%s' gives %d, not %d" % [all[i][0], result, all[i][1]])
			wrong += 1
	if wrong == 0:
		print("  ok %d pieces of logic" % all.size())

# ---------------------------------------------------------------------------
# Stopped time (STP)
# ---------------------------------------------------------------------------

# How the player's shots move: acceleration, turn, gravity, bounces, wraps
func test_shot_moves() -> void:
	var game: GameState = stg_game("class E : Enemy { hp = 9; void main() { disappear(); } }")
	var shots: PlayerShots = game.shots
	var enemies: EnemyManager = game.enemies
	var px := GameBoard.UNIT
	# What the shot's settings are, where it goes (angle, speed), how long, then where it must be
	var cases := [
		["acceleration for a time", { 3: px, 7: 4 }, 0, px, 10, Vector2i(100 + 2 + 3 + 4 + 5 * 7, 100)],
		["max speed", { 3: px, 4: 3 * px }, 0, px, 10, Vector2i(100 + 2 + 3 * 9, 100)],
		["a quarter turn", { 8: 1024, 9: 1 }, 0, px, 10, Vector2i(100, 110)],
		["gravity", { 10: px, 11: 1024 }, 0, px, 4, Vector2i(104, 100 + 1 + 2 + 3 + 4)],
		["one bounce", { 12: 15, 13: 1 }, 2048, 10 * px, 15, Vector2i(50, 100)],
		["one wrap", { 12: 15, 14: 1 }, 2048, 10 * px, 11, Vector2i(-1, 100)],
	]
	var bad := 0
	for c in cases:
		shots.is_used.fill(0)
		for k in PlayerShots.LOOK_SIZE:
			shots.script_look[k] = c[1].get(k, PlayerShots.LOOK_DEFAULT[k])
		var i := shots.spawn(game.player.character, 0, 0, 100 * px, 100 * px, c[2], c[3], 1, 0)
		for f in c[4]:
			shots.step(enemies, game.player)
		var goal: Vector2i = c[5] * px
		if c[0] == "one wrap":
			goal.x = -10 * px + GameBoard.FIELD_WIDTH + 2 * mini(shots.radius[i], PlayerShots.MARGIN)
		if shots.is_used[i] == 0 or Vector2i(shots.x_pos[i], shots.y_pos[i]) != goal:
			fail("stg: a shot with %s is at %s, not %s" % [c[0], Vector2i(shots.x_pos[i], shots.y_pos[i]), goal])
			bad += 1
	shots.is_used.fill(0)
	if bad == 0:
		print("  ok %d ways a shot moves" % cases.size())

# A bullet (C++ and GDScript), an entity, the player and a shot with the same
# acceleration, turn, gravity and bounces go through the same places
func test_same_movement() -> void:
	const FRAMES := 200
	var px := GameBoard.UNIT
	var paths := {}
	for use_core in [true, false]:
		var game: GameState = stg_game("""class B : Bullet { shape = Shape.RICE; color = Color.RED; acceleration = 0.1px; acceleration_time = 20f; turn = 1deg; turn_time = 50f; gravity = 0.02px; bounces = 9; }
			class E : Enemy { hp = 9; void main() { wait(5f); B.fire(200deg, 2px, at=(100px, 100px)); wait(1000f); } }""")
		game.bullets.use_core = use_core and BulletManager.HAS_CORE
		var path := []
		for f in FRAMES + 20:
			game.play()
			var b := game.bullets.is_used.find(1)
			if b != -1:
				path.append(Vector2i(game.bullets.x_pos[b], game.bullets.y_pos[b]))
		paths["a bullet in C++" if use_core else "a bullet"] = path

	# (as the compiler: angles are cut down, lengths rounded)
	var turn := roundi(GameBoard.ANGLE_UNIT / 360.0)
	var from: int = 200 * GameBoard.ANGLE_UNIT / 360
	var world: GameState = stg_game("class E : Enemy { hp = 9; void main() { wait(1000f); } }")
	var e: EnemyManager = world.enemies
	world.player.area = PackedInt32Array([0, 0, GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT])
	for who in { "an entity": 7, "the player": EnemyState.PLAYER_SLOT }:
		var i: int = { "an entity": 7, "the player": EnemyState.PLAYER_SLOT }[who]
		e.reset_movement(i)
		e.radius[i] = 0
		e.x_pos[i] = 100 * px
		e.y_pos[i] = 100 * px
		e.set_velocity(i, from, 2 * px)
		e.accel[i] = roundi(px * 0.1)
		e.accel_frames[i] = 20
		e.turn[i] = turn
		e.turn_frames[i] = 50
		e.set_gravity(i, roundi(px * 0.02), GameBoard.QUARTER_TURN)
		e.set_edges(i, BulletState.WallMode.BOUNCE, ECLNames.Walls.ALL, 9)
		var path := [Vector2i(100 * px, 100 * px)]
		for f in FRAMES:
			e.update_movement(i)
			path.append(Vector2i(e.x_pos[i], e.y_pos[i]))
		paths[who] = path

	var shots: PlayerShots = world.shots
	for k in PlayerShots.LOOK_SIZE:
		shots.script_look[k] = { 3: roundi(px * 0.1), 7: 20, 8: turn, 9: 50, 10: roundi(px * 0.02), 11: GameBoard.QUARTER_TURN, 12: 15, 13: 9 }.get(k, PlayerShots.LOOK_DEFAULT[k])
	e.is_used.fill(0)
	var s := shots.spawn(world.player.character, 0, 0, 100 * px, 100 * px, from, 2 * px, 1, 0)
	var shot_path := [Vector2i(100 * px, 100 * px)]
	for f in FRAMES:
		shots.step(e, world.player)
		shot_path.append(Vector2i(shots.x_pos[s], shots.y_pos[s]))
	paths["a shot"] = shot_path

	# From the first move on (a bullet may be seen before it)
	var expected := []
	for who in paths:
		var path: Array = paths[who]
		while path.size() > 1 and path[0] == Vector2i(100 * px, 100 * px):
			path.pop_front()
		path = path.slice(0, FRAMES - 5)
		if expected.is_empty():
			expected = path
		elif path != expected:
			var at := 0
			while at < mini(path.size(), expected.size()) and path[at] == expected[at]:
				at += 1
			fail("stg: %s doesn't move like a bullet: %s after %d frames, not %s" % [who, path[at] if at < path.size() else "gone", at + 1, expected[at] if at < expected.size() else "gone"])
			return
	print("  ok a bullet, an entity, the player and a shot move the same")
