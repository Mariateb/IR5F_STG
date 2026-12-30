# language

## class
`class Name : Parent { }`

Declares a new kind of thing: a bullet, an enemy, an attack, a boss, a pattern... Everything in a script is a class that extends one of the engine's, or another class of yours.

A class has everything its parent has. Inside its `{ }` you can give values to the parent's settings (`hp = 200;`), add fields of your own (`int phase = 0;`), and write methods (`void attack() { }`). A method with the same name as one of the parent's replaces it.

Its methods use its fields and its other methods with `This.`: `This.phase`, `This.attack()`.

```
class Fairy : Enemy {
	look = Look.FAIRY_BLUE;      // a setting: every Enemy has it
	hp = 20;
	Length start_speed = 2px;    // a field: this class's own

	void main() {
		move(Direction.DOWN, This.start_speed);
	}
}

class BigFairy : Fairy {         // a Fairy, with changes
	look = Look.FAIRY_BIG;
	hp = 200;
}
```

> A setting has no type in front of it, a field always has one. That's how you tell a change from something new. A field can't have the name of a setting of the same class.
> The order of the classes in a file doesn't matter, except that the last one is what the file plays.
> Everyone can use a class's fields and methods. To keep some of them for the class, see `private`. For several classes that share something, see `abstract` and `interface`.

See: Enemy, Boss, SpellCard, Bullet, Pattern, super, private

## abstract
`abstract class Name : Parent { }  and, in it,  abstract void method();`

A class that's only there to be extended, with what several classes share. Nothing is one itself: it can't be spawned, fired, run or played.

Its abstract methods have no code, only a `;`. Its other methods can call them, and each class that extends it writes its own.

```
abstract class Guardian : Enemy {
	hp = 300;

	abstract void attack(int strength);      // each guardian has its own

	void main() {
		forever { This.attack(3); wait(60f); }
	}
}

class FireGuardian : Guardian {
	void attack(int strength) { Rice.fire_ring(strength * 4, speed=2px); }
}

class Waves : Stage {
	void main() {
		Guardian one = spawn(FireGuardian, at=(60px, 60px));
		wait(3s);
		one.start(attack(8));
	}
}
```

A class that extends it writes all of its abstract methods, with the same types of parameters and the same value given back. Or it's abstract too, and leaves them to the next ones.

> Any class can be abstract: an enemy, a bullet, a pattern, an attack, a boss...
> As the type of a variable, it holds everything that extends it.
> An abstract method can give back a value: `abstract Color aura();`. It can be `protected`, not `private`.
> The code of an abstract class is only checked with the classes that extend it.

See: interface, class, is, super

## interface
`interface Name { void method(); }  then  class Other : Parent, Name { }`

Something a class can do, whatever it is. An interface only says which methods there are; each class that has it writes them. A script can then find those things and start those methods without knowing what they are.

A class extends one class, first, then has as many interfaces as needed: `class Door : Entity, Switchable, Breakable`.

```
interface Switchable {
	void switch_on(Frames time);
	void switch_off();
}

class Door : Entity, Switchable {
	solid_size = (20px, 60px);
	void switch_on(Frames time) { move_to(This + (0px, 60px), over=time); }
	void switch_off() { disappear(); }
}

class Lever : Entity {
	void on_touch() {
		Switchable thing = find_nearest(Switchable);
		if (thing != null) { thing.start(switch_on(30f)); }
	}
}
```

> Enemies, bosses, entities and items can have interfaces. The language has one for the attacks of a boss: `TeamCard`.
> It has no fields, no settings and no code: for those, use an abstract class. Its methods are `void`, because a method that's started gives its value to nobody, and everyone can use them.
> `find_nearest`, `find_all` and `count_enemies` take an interface. As the type of a variable, it holds everything that has it.
> An interface can extend others: `interface Trap : Switchable, Breakable { void arm(); }`.
> Two interfaces can ask for the same method: the class writes it once. If they ask for it with different parameters, no class can have both.

See: abstract, class, is, Entity, start

## is
`one is Name`

Whether an enemy or an entity is of a class: this one, or one that extends it. It also takes an interface, for whether it has it, and `Enemy`, `Entity`, `Item` or `Boss`.

```
Entity one = find_nearest(Enemy);
if (one is Fairy && one.hp < 10) {
	one.start(attack());         // here, one is a Fairy
}
if (!(one is Boss)) { Rice.fire(angle_to(one), speed=2px); }
```

Where the test is true, the variable has that class: its fields and its methods can be used, in the rest of an `&&` and inside the `if`.

> It's false for `null`, and once the enemy is gone.
> That's for a variable of the method, or a parameter. A field (`This.target is Fairy`) can change at any time: put it in a variable first.
> If the code of the `if` gives the variable another value, it keeps its first type there.

See: interface, abstract, Enemy, null

## public
`public TYPE name = value;  or  public void method() { }`

Everyone can use this field, constant or method. It's what having no word means, so it's only there to say it out loud.

```
class Guardian : Enemy {
	public int phase = 0;        // the same as int phase = 0;

	void main() { This.phase += 1; }
}
```

> The four words, from the most open: `public`, `protected` and `pack_private`, `private`. They go before a field, a constant or a method of a class.
> A setting (`hp = 20;`) and a method that the engine calls (`main`, `on_death`...) take none.

See: private, protected, pack_private

## private
`private TYPE name = value;  or  private void method() { }`

Only the methods of this class can use this field, constant or method. It's for what would break if something else changed it, and for what nobody else needs to know.

```
class Guardian : Enemy {
	private int anger = 0;

	void main() { This.get_angry(); }

	private void get_angry() { This.anger += 1; }
}

class BigGuardian : Guardian {
	int anger = 5;               // its own, not Guardian's
}
```

What counts is where the code is written. A `BigGuardian` still runs the `main` it has from `Guardian`, which uses `Guardian`'s `anger`; a method written in `BigGuardian` can't.

> It's kept for the class, not for the object: a `Guardian` can read the `anger` of another `Guardian`.
> A card isn't a class that extends its boss: a field of the boss that its cards use (`This.boss.phase`) can't be private.
> `Guardian(anger=3)` can't give a private field, except in `Guardian` itself. Without names, `Guardian(3)` skips it.

See: protected, pack_private, public, class

## protected
`protected TYPE name = value;  or  protected void method() { }`

Only this class and the classes that extend it can use this field, constant or method, even when they're in another pack. It's for what a class leaves for others to build on.

```
class Guardian : Enemy {
	protected Length reach = 40px;

	void main() { This.attack(); }

	protected void attack() { Rice.fire_ring(12, speed=2px); }
}

class Archer : Guardian {
	reach = 90px;

	protected void attack() { Rice.fire(angle_to(Player), speed=This.reach / 30); }
}
```

> A method that replaces a parent's can be more visible, never less: here `attack` can be `protected` or `public`, not `private`.

See: private, pack_private, public, class

## pack_private
`pack_private TYPE name = value;  or  pack_private class Name : Parent { }`

Only the scripts of the same pack can use it. It's for the parts of a pack that aren't what it offers: they can change in its next version without breaking anyone's scripts.

It goes before a member of a class like the other words, and also before what's outside the classes: a class, an enum, a struct, a constant or a method.

```text
pack_private const int LAYERS = 3;

class Flower : Pattern {
	int petals = 5;
	pack_private int opened = 0;

	void main() { run(Layer(petals=This.petals)); }
}

pack_private class Layer : Pattern { ... }       // Petals.Layer is an error elsewhere
```

> It only means something in a pack: in a script on its own it's an error.
> The card tester doesn't list a pack's `pack_private` patterns and cards.

See: pack, private, protected, public

## warnings
`// ok: NAME  or  // ok in this file: NAME`

A warning is about something allowed, but probably not meant. It's shown in yellow over the game and in Godot's Output, with its file and its line, and never stops a script. Its name is at the end, between `[ ]`:

- unused: a variable or a parameter never used, a field nothing reads, a method nothing calls, a class, a struct, an enum or an interface nothing else names. The class being played is never one: it's the last one of the file (a stage or a boss goes first).
- unreachable: code after a `return`, a `break`, a `continue`, or a `forever` with no `break`.
- switch: a `switch` on an enum without a case for each of its values, and with no `default`.
- shadow: a variable with the name of a field.
- redundant: `x = x`, the same thing on both sides of a comparison, a condition that's always true or always false.

When it's what you want, say so at the end of the line, or once for the whole file on a line of its own:

```
int seed = random(1, 100);       // ok: unused
```

```text
// ok in this file: shadow, unused
```

> While a script has errors its warnings aren't shown: fix those first.
> The warnings of a pack are for its author. They show when the pack's own patterns and cards are played, not in the scripts that use it.

See: private, switch

## const
`const TYPE NAME = value;`

A value with a name, which never changes during the game. Use one for a number you would otherwise write in several places.

It can go outside the classes (everything in the file sees it) or inside one. Its name is written in capitals, and used without `This.` even in a class: being the same for everyone, it isn't the object's. Its value can be computed from other constants, but not from things that move, like `Player.x`.

```
const int ARMS = 4;
const Length SPEED = 2.5px;
const Point[] CORNERS = [(40px, 40px), (344px, 40px)];
```

> Constants cost nothing: they don't count in the 32 fields and 32 variables.

See: int, Point

## enum
`enum NAME { VALUE, VALUE, VALUE }`

A type of your own, with the list of the values it can have. It says what something is doing, where a number wouldn't mean anything to a reader: `Phase.ANGRY` instead of `2`.

It goes outside the classes. Its name starts with a capital letter and its values are in capitals. A field, a variable, a parameter or a list can then have this type, and only takes these values.

```
enum Phase { CALM, ANGRY, TIRED }

class Moody : Enemy {
	Phase phase = Phase.CALM;

	void main() {
		wait(120f);
		This.phase = Phase.ANGRY;
		print(This.phase);            // Phase.ANGRY
	}
}
```

> Two values are compared with `==` and `!=`. To do something different for each, use `switch`.
> An enum isn't a number: `phase + 1` is an error.

See: switch, const, print

## struct
`struct NAME { type name; type name = value; }`

Several values that go together, under one name: a wave of fairies has a size, a speed and a name, and it's easier to keep one `Wave` than three variables.

It goes outside the classes. A value with a default can be left out; they're given in order, or by name. A struct can be kept in a variable, a field, a list or a constant, and given to a method. Its values are read and changed with a dot.

```
struct Wave { int count; Length speed = 2px; Text name = "Fairies"; }

class Parade : Stage {
	Wave[] plan = [Wave(5), Wave(8, 3px), Wave(12, name="The last ones")];

	void main() {
		for (Wave w in This.plan) {
			print(w.name, w.count);
			This.send_wave(w);
		}
	}

	void send_wave(Wave w) {
		repeat w.count {
			Fairy one = spawn(Fairy, at=(60px, -16px));
			one.move(Direction.DOWN, w.speed);
			wait(18f);
		}
	}
}
```

> Each of its values counts as one variable, one field or one parameter.
> `a = b` copies the values: changing one doesn't change the other. A method can't give back a struct.

See: enum, Text, class

## use
`use "file.ir5f";  or  use pack "name";`

Gives this script what another file declares: its classes, constants and methods. It goes at the top of the script.

With a file, the path starts from the script's own folder, or from the project with `res://`. With `pack`, it's a folder of `ecl/packs/` made to be shared, and its names are written after the pack's: `Petals.Flower`. Two packs can then both have a `Flower`.

```
use "fairies.ir5f";
use pack "petals";

class Garden : SpellCard {
	name = "Flower Sign \"Garden\"";

	void main() {
		run(Petals.Flower(petals=7));
	}
}
```

> A file used twice is only read once.

See: pack, Pattern

## pack
`use pack "name";`

A pack: a folder of `ecl/packs/` with scripts (patterns, cards, whole stages) and a `pack.json` that says its name, author, version, license and what it's for. To install a pack, copy its folder there.

The name in `pack.json` goes before everything that comes from the pack: `Petals.Flower`, `Petals.Petal`. You can run its patterns as they are, give values to their fields, or extend them.

```
use pack "petals";

class BigFlower : Petals.Flower { petals = 12; speed = 3px; }

class Garden : SpellCard {
	name = "Flower Sign \"Garden\"";

	void main() {
		run(BigFlower());
		start(Petals.Rain(drops=100));
		Petals.Petal.fire_ring(12, speed=2px);
	}
}
```

> Inside the pack's own files its name isn't needed: they just say `Flower`.
> The card tester plays the patterns of every installed pack, after the cards.

A pack can bring its own sounds, music, images and bullets: an `assets.json` in its folder, written like the one of the project, with paths that start from the pack's folder. Its own scripts name them as usual (`Sound.BELL`), the others put the pack's name first.

```text
play_sound(Petals.Sound.BELL);
go_to(Petals.GardenStage);
```

> A stage of a pack can be played directly, by giving the stage player `res://ecl/packs/petals#GardenStage`. The card tester lists the cards and patterns of every pack.
> Open the project in Godot once after copying a pack that has images or sounds: it has to import them.
> What the others shouldn't use can be `pack_private`: it stays inside the pack.
> Every name, the packs' ones too, gets a number in the order of the packs' folders: two players (or a replay) need the same packs.

See: use, pack_private, Pattern, run

## void
`void name(type parameter, ...) { }`

Starts a method that does something and gives nothing back. A method that gives back a value starts with the value's type instead: `Length get_height(int i) { }`.

A method takes up to 4 parameters. A parameter with a value after `=` can be left out of the call. Those go last.

```
void fire_spiral(Length speed, Angle turn = 7deg) {
	Angle direction = random_angle();
	repeat 40 {
		Rice.fire_ring(4, direction, speed);
		direction += turn;
		wait(4f);
	}
}
```

Called with `This.`, being the class's:

```
This.fire_spiral(3px);                  // turn is 7deg
This.fire_spiral(3px, turn=-5deg);      // arguments go in order, or by name
start(This.fire_spiral(2px));           // runs it at the same time as what follows
```

> A method can be outside the classes, for what every class needs: small calculations, mostly. That one is called by its name alone: `doubled(3)`.
> A method can't have the name of one of the engine's, like `move_to`.
> By habit a method that does something starts with a verb, and one that gives a value is named after the value.

See: return, start, main

## super
`super.method();`

Runs a method as the parent class wrote it. It's for a method that replaces its parent's but still wants to do what that one did, and something more.

```
class BigFairy : Fairy {
	void attack() {
		super.attack();                        // what Fairy does
		Rice.fire_ring(12, speed=2px);         // and then this
	}
}
```

See: class

## stop_time
`stop_time { }  or  stop_time(player=false) { }`

While the block runs, time stands still for everything except the enemy running it: bullets, lasers, other enemies, the background, the player, their shots and the items. Bullets fired meanwhile hang where they appear, and all leave together when the block ends.

- player: `true` stops the player too, which is what happens if it's not given. With `false` they can still move, and bullets standing still can hurt them.

```
stop_time {
	for (Angle a in circle(12)) {
		Knife.fire(a + 180deg, speed=1.5px, at=Player + offset(a, 90px));
		wait(4f);
	}
}
```

> The background darkens and `Sound.TIME_STOP` plays by themselves.
> The time of the card goes on.
> Time starts again by itself if the attack ends or the enemy dies in the block, or if the block is left with `return` or `break`.

See: wait, group.freeze, freeze_bullets

## mirrored
`mirrored { }`

Every bullet and laser fired in the block is also fired flipped left to right, around the enemy: its direction, the place it leaves from, and the way it turns. You write one side, and get both.

It also applies to the methods the block calls, the patterns it runs, and the ones it starts.

```
mirrored {
	Rice.fire_fan(5, angle=30deg, spread=40deg, speed=2px);      // and one at 150deg
	Orb.fire(Direction.DOWN, speed=1px, at=This + (40px, 0px));  // and one from 40px on the left
}
```

> A bullet fired straight up or down from the enemy itself is fired twice at the same place: keep those out of the block.
> Only shots are flipped. The enemy moves, waits and plays sounds once.

See: Pattern, fire_fan

## every
`every 30f { }`

Repeats the block forever, waiting this long after each turn. It's the same as a `forever` with a `wait` at its end, which can't be forgotten.

```
every 30f {
	play_sound(Sound.ATTACK_MID);
	Orb.fire_ring(16, random_angle(), speed=2px);
}
```

> If the block itself waits, that time is added: `every 30f { wait(10f); }` takes 40 frames a turn.
> `continue;` still waits before the next turn, and `break;` leaves at once.

See: forever, repeat, wait

## if
`if (condition) { } else if (condition) { } else { }`

Runs the block only if the condition is true. `else` is what to do when it isn't, and can be left out.

The comparisons are `==` (the same as), `!=` (different from), `<`, `<=`, `>` and `>=`. They're put together with `&&` (and), `||` (or) and `!` (not).

```
if (distance_to_player < 80px && This.hp < 500) {
	Rice.fire_ring(20, speed=3px);
} else {
	Rice.fire(angle_to_player, speed=2px);
}
```

To choose between two values, `condition ? this_one : or_that_one` is shorter:

```
Angle side = Player.x < This.x ? 180deg : 0deg;
```

> `=` gives a value, `==` compares. `if (a = 3)` is an error.

See: while, bool

## else
`if (condition) { } else { }`

What to do when the condition of the `if` before it is false. `else if (other condition) { }` asks another question first.

```
if (This.hp > 1000) {
	wait(60f);
} else if (This.hp > 500) {
	wait(30f);
} else {
	wait(15f);
}
```

See: if

## switch
`switch (value) { case VALUE: ... case VALUE, VALUE: ... default: ... }`

Compares a value with several others, and runs the code of the one it's equal to. It's clearer than a long row of `else if`, above all with an `enum`.

```
enum Phase { CALM, ANGRY, TIRED }

class Moody : Enemy {
	Phase phase = Phase.CALM;

	void main() {
		forever {
			switch (This.phase) {
				case Phase.CALM:
					Rice.fire_ring(12, speed=1.5px);
					This.phase = Phase.ANGRY;
				case Phase.ANGRY:
					Rice.fire_fan(5, angle_to_player, spread=40deg, speed=3px);
					This.phase = Phase.TIRED;
				default:
					This.phase = Phase.CALM;
			}
			wait(60f);
		}
	}
}
```

The value is read once, at the start: changing it in a case doesn't run another one.

> A case stops where the next one starts. There's no need for `break;` at its end like in C or Java, but it can be written.
> `break;` in a switch leaves the switch, not the loop around it. `continue;` does start the loop's next turn.
> The values of the cases never change: numbers, constants, or the values of an enum. For the others, use `if`.

See: case, default, enum, if

## case
`case VALUE:  or  case VALUE, VALUE:`

What to do in a `switch` for one value, or for several separated by commas. It ends at the next `case`.

```
switch (random(1, 4)) {
	case 1, 2:
		Rice.fire_ring(20, speed=2px);
	case 3:
		Orb.fire_ring(10, speed=1px);
	default:
		wait(30f);
}
```

> Two cases in a row with nothing between them, `case 1: case 2:`, share what follows.

See: switch, default

## default
`default:`

What to do in a `switch` when no `case` has the value. It can be left out: then nothing happens.

```
switch (random(1, 10)) {
	case 1:
		Orb.fire(angle_to_player, speed=4px);
	default:
		Rice.fire(angle_to_player, speed=2px);
}
```

See: switch, case

## for
`for (start; condition; step) { }  or  for (type name in list) { }`

Repeats a block with a variable that changes at each turn. It has two forms.

The first counts: it does `start` once, then repeats the block as long as the condition is true, and does `step` after each turn.

```
for (int i = 0; i < 6; i++) {
	Rice.fire(90deg, speed=1px + i * 0.3px);
}
```

The second takes values one by one: those of a list, the angles of a `circle`, or the options of the player in a shot type.

```
Color[] rainbow = [Color.RED, Color.YELLOW, Color.BLUE];
for (Color c in rainbow) {
	Orb.fire_ring(12, speed=2px, color=c);
	wait(10f);
}
for (Angle a in circle(8)) {
	Orb.fire(a, speed=2px);
}
```

> A loop that never waits happens entirely in one frame: the 6 bullets of the first example leave together.

See: in, circle, repeat, break

## in
`for (type name in list) { }`

Goes with `for`: the block runs once for each value, in order. The values come from a list, from `circle(amount)`, or from `Player.options` in a shot type or a bomb.

```
const Point[] CORNERS = [(40px, 40px), (344px, 40px)];
for (Point corner in CORNERS) {
	Orb.fire(angle_to_player, speed=2px, at=corner);
}
```

See: for, circle, Option

## circle
`for (Angle a in circle(int amount, Angle start_angle = 0deg)) { }`

Evenly spread angles around a full turn, to use in a `for` loop. It's like `fire_ring`, for when each bullet has to be different.

- amount: how many angles.
- start_angle: the first one.

```
for (Angle a in circle(60)) {
	Orb.fire(a, speed=2px + sin(a * 5, 0.5px));      // a flower with 5 petals
}
```

> Adding `360deg / 60` again and again drifts a little, since angles are rounded. This one always closes the circle.

See: for, fire_ring

## while
`while (condition) { }`

Repeats the block as long as the condition is true, checking it before each turn.

```
while (This.hp > 500) {
	Rice.fire(random_angle(), speed=2px);
	wait(5f);
}
```

> It only checks between two turns. To stop everything the moment the HP gets there, use `on_hp`.
> If the condition can stay true, the block has to wait somewhere, or the game would freeze.

See: forever, wait_until, on_hp

## forever
`forever { }`

Repeats the block without end: until the attack or the enemy is over, or until `break;`. Most attacks are one.

```
forever {
	Orb.fire_ring(16, random_angle(), speed=2px);
	wait(30f);
	move_randomly(60px, 20px, 40f, wait=true);
}
```

> It must wait somewhere. Without it the game would freeze on that frame, so it's reported as an error.

See: every, repeat, break

## repeat
`repeat amount { }`

Repeats the block this many times. The amount is read once, before the first turn.

```
repeat 5 {
	Rice.fire_ring(12, angle_to_player, speed=2px);
	wait(8f);
}
```

> When the number of the turn matters, use `for (int i = 0; i < 5; i++)`.

See: for, every, forever

## break
`break;`

Leaves the loop it's in at once. With loops inside each other, only the closest one is left. In a `switch`, it leaves the switch.

```
forever {
	Rice.fire(angle_to_player, speed=3px);
	wait(10f);
	if (This.hp < 300) { break; }
}
```

See: continue, return

## continue
`continue;`

Skips the rest of the block, and starts the loop's next turn.

```
for (int i = 0; i < 12; i++) {
	if (i == 6) { continue; }          // a gap in the ring
	Orb.fire(i * 30deg, speed=2px);
}
```

See: break

## return
`return;  or  return value;`

Leaves the method at once. In a method that starts with a type, it gives back the value. Such a method must return one in every case.

```
Length get_height(int row) {
	if (row == 0) { return 40px; }
	return 60px + row * 12px;
}
```

See: void

## true
`true`

Yes. The same as the number 1.

See: bool, false

## false
`false`

No. The same as the number 0.

See: bool, true

## null
`null`

Nobody: what a variable for an enemy or a Task holds when there's none yet.

```
Enemy target = null;
if (target != null) { target.disappear(); }
```

> Nothing breaks if you use an enemy that's `null` or gone: orders do nothing and its numbers are 0.

See: Enemy, Task

## int
`int count = 12;`

A whole number: an amount, HP, a counter. It has no unit.

An `int` multiplies and divides anything: `i * 30deg`, `speed / 2`. Between two whole numbers, dividing drops what's after the point (`7 / 2` is 3), and `%` gives the remainder (`7 % 2` is 1).

```
int shots = 0;
shots++;                                  // one more
shots += 5;
if (shots % 2 == 0) { wait(10f); }        // every other one
```

> There are no numbers with a fraction: use a `Scale` (`1.5x`) to multiply by one.

See: Length, Angle, Scale, bool

## bool
`bool ready = true;`

Yes or no: `true` or `false`. It's a whole number underneath (1 or 0), so `int` and `bool` mix.

```
bool is_left = This.x < Field.center.x;
if (is_left) { move_to((300px, 100px), 60f); }
```

See: if, true

## Length
`Length gap = 24px;`

A distance in pixels of the field, which is 384px wide and 448px high. A speed is also a length: how far in one frame, so `2px` is 120 pixels a second. Parts of a pixel are fine: `1.75px`.

Lengths add up, and can be multiplied by an `int` or a `Scale`. Dividing one by another gives a number: `This.x / 1px` is how many pixels.

```
Length speed = 2px;
speed += 0.25px;
Rice.fire(angle_to_player, speed * 1.5x);
```

> Usual bullet speeds go from 1px (slow) to 4px (fast).

See: Point, Scale

## Angle
`Angle turn = 7deg;`

A direction, or how much to turn. `0deg` is right, `90deg` down, `180deg` left and `270deg` up: angles grow clockwise. `Direction.DOWN` and the others are the same in words.

It goes around: aiming at `350deg + 20deg` is aiming at `10deg`. A negative angle turns the other way.

```
Angle aim = angle_to_player;
Rice.fire_fan(3, aim, spread=20deg, speed=3px);
Rice.fire(aim + 180deg, speed=2px);          // the other way
```

> There are 4096 directions in a full turn, so an angle is rounded to about a tenth of a degree.
> `==`, `!=` and `switch` compare directions: `350deg == -10deg` is true, and so is `360deg == 0deg`. Less than a tenth of a degree apart counts as equal, since angles are rounded.
> `<` and `>` compare the angles as they are: `370deg > 350deg`. To count a full turn in a loop, write `turn < 360deg`, not `turn != 360deg`.

See: Direction, angle_to, circle

## Frames
`Frames delay = 30f;`

A time. `30f` is 30 frames, `1.5s` is a second and a half. The game runs 60 frames a second, so `1s` and `60f` are the same.

```
wait(0.5s);
Frames gap = time_left > 10s ? 20f : 10f;
wait(gap);
```

> There are no parts of a frame: `1.5f` is an error.

See: wait

## Scale
`Scale strength = 1.5x;`

A proportion: `1x` is normal, `2x` twice as much, `0.5x` half. It's used for sizes and strengths, and to multiply something by a number with a fraction.

```
Length speed = 2px * 1.25x;
Orb.fire_ring(12, speed=speed, size=1.5x);
```

See: int, Length

## Point
`Point corner = (60px, 100px);`

A place on the field, from its top left corner: first across, then down. The middle is `Field.center`, or `(192px, 224px)`.

`This`, `Player`, `This.boss`, `This.parent` and an enemy kept in a variable are points too. Points add up, which is how to say "a little to the right of". A point variable has an `x` and a `y` that can be changed.

```
Point target = Player + (0px, -60px);
target.x = clamp(target.x, 40px, 344px);
move_to(target, 40f);
Rice.fire(angle_to_player, speed=2px, at=This + (30px, 0px));
```

> A point counts as two variables.

See: offset, Field.center, Length

## Text
`Text line = "Hello";`

A text kept in a variable, a field, a parameter or a list. It can be said, drawn, printed, compared with `==` and chosen with `? :`.

```
class Guide : Dialogue {
	void main() {
		const Text[] LINES = ["Wait.", "You came back?", "Then let's begin."];
		for (Text line in LINES) { This.boss.say(line); }
		Text last = Player.lives == 0 ? "Be careful." : "Show me.";
		This.boss.say(last);
	}
}
```

> Texts can't be put together or cut: they're all written in the script. A number goes in a drawn text with `{}`.
> The names of sections, messages and cards are written in quotes, not kept in a variable.

See: say, draw_text, struct

## This.bosses
`This.bosses[0].name`

A boss of the team, in the attacks and the methods of its bosses, and in the `BossTeam` itself. The number is its place in `bosses`, from 0. Each one is of its own class: its fields can be read and changed, its methods started, and it can be given orders like any enemy kept in a variable.

```
class Moon : Boss {
	int anger = 0;
	bars = [[Duet]];
}

class Sun : Boss {
	bars = [[Duet]];
}

class Sisters : BossTeam {
	bosses = [Moon, Sun];
}

class Duet : SpellCard, TeamCard {
	name = "Duet";
	void main() {
		Sun sun = This.bosses[1];
		This.bosses[0].anger += 1;
		every 30f {
			Orb.fire(angle_to_player, speed=2px, at=sun);
		}
	}
}
```

> The number is written there, not kept in a variable: the class depends on it.
> A boss that left has `is_alive` false. If one of them is fought without the team, it's the only one there.

See: BossTeam, TeamCard, This.boss

## This.stage
`This.stage.name`

The stage being played, from anywhere: its fields are shared by every enemy, object, boss and card of the script. `This.stage.start(...)` starts one of its methods.

```
class Vault : Stage {
	int keys = 0;
	void main() { wait_until(This.keys >= 3); spawn(Fairy, at=Field.center); }
}

class Guard : Enemy {
	void on_death() { This.stage.keys += 1; }
}
```

> When a card is tested alone there's no stage: its fields are 0 and changing them does nothing.

See: Stage, send, keep_value

## timeline
`timeline { at 2s { } at 5s { } }`

What happens when, counted from the start of the timeline. It replaces waits that have to be added up: moving one event doesn't move the others.

```
class Morning : Stage {
	void main() {
		timeline {
			at 1s { spawn_row(Fairy, 5, from=(60px, -16px), to=(60px, -16px), every=18f); }
			at 4s { spawn_row(Fairy, 5, from=(320px, -16px), to=(320px, -16px), every=18f); }
			at 8s { play_sound(Sound.CAUTION); }
		}
	}
}
```

> The times go up. If what's in an `at` takes longer than the time left before the next one, the next one starts right after.

See: wait, every, set_beat

## at
`at 2s { }`

A moment of a `timeline`, and what happens then.

See: timeline

## beat
`every beat { }  or  wait(2beats);`

A time counted in beats of the music, once `set_beat` has said how fast it is. `every beat { }` and `every 4beats { }` wait for the music; `2beats` is a time like `30f`.

```
set_beat(120);
every beat { Rice.fire_ring(16, random_angle(), speed=2px); }
```

See: set_beat, wait_for_beat, every

## on_message
`on_message("message") { }`

Runs the block each time somebody sends this message, at the same time as the rest.

- message: the same text as in `send`.

```
class Door : Entity {
	solid_size = (64px, 16px);
	void main() {
		on_message("open") { move_to(This + (0px, -64px), 60f); }
	}
}

class Lever : Entity {
	void on_touch() { send("open"); }
}
```

> Write it first in `main`: it has to be reached to be ready.

See: send, wait_for_message, This.stage

## on_hp
`on_hp(int hp) { }  or  on_hp(50%) { }`

Changes what the enemy or the attack does when its HP falls to this amount. Everything else it was doing stops, and it goes on with the block.

With a percentage, it's a share of the full HP, so the card's `hp` can be changed without changing this too.

- hp: the HP to reach, or a percentage. In an attack of a boss it's the attack's own HP, even when several share a health bar.

```
on_hp(50%) {
	play_sound(Sound.CHARGE);
	every 20f { Rice.fire_ring(24, random_angle(), speed=3px); }
}
every 40f { Rice.fire_ring(12, random_angle(), speed=2px); }
```

> Write it first in `main`: it has to be reached to be ready. The rest of `main` goes on after it.
> The block sees the fields of the class, but not the variables around it.
> It's still the same card: its time goes on, and no items drop.
> Up to 6 can be waiting on one health bar, counting the bar's next attacks. If one hit goes past several, only the last one runs.
> A timeout card can't have one, since its boss can't be shot.

See: on_phase, on_time_left, This.hp, set_hp

## on_phase
`on_phase(int hp) { }  or  on_phase(50%) { }`

Starts the next phase of a `FinalCard` when its HP falls to this amount. The health bar shows it, by a notch or another color (`bar_style`).

When the HP gets there, everything the card was doing stops, the bullets and lasers go, and so do the enemies it summoned. The boss can't be hurt for one second, then the block runs.

- hp: the HP to reach, or a percentage of the card's `hp`.

```
class Finale : FinalCard {
	name = 'Final Sign "Finale"';
	hp = 6000;

	void main() {
		on_phase(50%) {
			every 20f { Rice.fire_ring(24, random_angle(), speed=3px); }
		}
		every 40f { Orb.fire_ring(16, random_angle(), speed=2px); }
	}
}
```

> Write it first in `main`, as `on_hp`. The block sees fields, not the variables around it.
> The HP stops there: however strong a hit is, no phase can be skipped.
> A card has 5 phases at most, its `main` included.
> No items drop, and it's still the same card, with the same bonus.
> What the attack did with zones, walls, effects on the player and the game's speed ends too.

See: FinalCard, on_hp, setting.bar_style

## on_time_left
`on_time_left(Frames time) { }`

Changes what an attack does when its timer falls to this time: a last, harder part, usually. It works like `on_hp`: everything else stops, and the attack goes on with the block.

- time: how much time is left when it happens.

```
on_time_left(10s) {
	play_sound(Sound.CAUTION);
	every 10f { Rice.fire_ring(24, random_angle(), speed=3px); }
}
every 30f { Rice.fire_ring(16, random_angle(), speed=2px); }
```

> Write it first in `main`, as `on_hp`. The block sees fields, not the variables around it.
> Up to 4 can be waiting at once.
> It's for attacks with a time: not for a Last Word, a final card, an enemy or a stage.

See: on_hp, time_left

# engine_methods

## main
`void main() { }`

What the class does. The engine calls it by itself: when the enemy appears, when the attack starts (one second after its name is shown, once the boss is in place), when the stage starts, or when a pattern is run.

In a `ShotType` it runs again and again while the shot button is held. In a `Bullet` it's only a fixed list of steps (`wait`, `turn`, `burst`...), with no variables and no `if`.

```
class Opening : NonSpell {
	hp = 1500;
	time = 25s;

	void main() {
		every 40f {
			Orb.fire_ring(20, random_angle(), speed=2px);
		}
	}
}
```

> An attack isn't over when `main` ends, but when the boss is shot down or its time runs out. A stage is.

See: on_end, start, every

## on_burst
`void on_burst() { }`

What a bullet does when it bursts, because of `burst()`, `burst_repeatedly()`, `burst_near_player` or a `reaction`. There, `This` is the bullet: shots leave from it, and `angle_to_player` is measured from it.

```
class Seed : Bullet {
	shape = Shape.BIG_ORB;
	color = Color.PURPLE;

	void main() {
		wait(60f);
		burst();
	}

	void on_burst() {
		Rice.fire_ring(8, This.angle, speed=2px, color=This.color);
	}
}
```

> `This.angle`, `This.speed`, `This.color` and `This.value` say how the bullet was.

See: step.burst, step.burst_repeatedly, setting.burst_near_player, on_bounce

## on_bounce
`void on_bounce() { }`

Runs each time a bullet, an enemy or another entity bounces, and it goes on. In a bullet or a laser, `This` is the bullet, and `This.value` is how many bounces it has left. A bullet's class needs `bounces`.

```
class Marble : Bullet {
	shape = Shape.ORB;
	color = Color.RED;
	bounces = 3;

	void on_bounce() {
		Rice.fire_fan(3, This.angle, spread=40deg, speed=1.5px);
	}
}
```

See: setting.bounces, on_burst

## on_touch
`void on_touch() { }  or  void on_touch(Star other) { }`

In an `Entity`, an `Enemy` or a `Boss`, it runs when the player starts touching it: once each time, not every frame. Touching an enemy still hurts.

```
class Plate : Entity {
	bool is_down = false;

	void on_touch() {
		if (!This.is_down) { This.is_down = true; play_sound(Sound.BONUS); }
	}
}
```

In a `Bullet` class, it runs when the bullet touches another one, and says which class it reacts to: that one and the classes that extend it, or `Bullet` for all of them. `This` is the bullet and `other` the one it touched, with its `x`, `y`, `angle`, `speed`, `color`, and the fields of its class.

```
class Star : Bullet { shape = Shape.STAR; color = Color.YELLOW; }

class Comet : Bullet {
	shape = Shape.BIG_ORB;
	color = Color.BLUE;

	void on_touch(Star other) {
		other.disappear();
		Rice.fire_ring(8, speed=2px, start_angle=other.angle);
		This.set_angle(angle_to(other) + 180deg);    // bounces back
	}
}
```

> Both bullets can react: each class runs its own `on_touch`. If one makes the other disappear, the other one's still runs.
> It runs once per contact, for one bullet at a time, and only on the field.

See: Entity, do.disappear, do.set_angle, setting.touch

## on_shot
`void on_shot(int damage) { }`

Runs after each frame the player's shots hit this enemy or entity, with the damage they did. An `Entity` with it can be shot even if it has no `hp`.

```
class Bell : Entity {
	look = Look.FAIRY_RED;
	void on_shot(int damage) {
		if (damage > 5) { play_sound(Sound.TWINKLE); }
	}
}
```

See: on_death, on_touch, Entity

## on_collect
`void on_collect() { }`

Runs when the player picks up this `Item`. The item is already off the screen, and is gone when this ends.

See: Item

## on_player_move
`void on_player_move() { }`

Moves the player, every frame, instead of the usual movement: gravity, a grid, rails. It works as long as the enemy, the attack or the stage that has it.

```
class Cliffs : Stage {
	Length fall = 0px;

	void main() { wait(60s); }

	void on_player_move() {
		if (Player.is_on_ground) {
			This.fall = Player.is_pressed(Key.UP) ? -6px : 0px;
		}
		This.fall += 0.2px;
		Player.move_by((Player.input_x * Player.speed, This.fall));
	}
}
```

> It can't wait: it runs again on the next frame.

See: Player.move_by, Player.input_x, Player.take_control

## on_player_bounce
`void on_player_bounce() { }`

Runs when the player bounces, after `Player.set_bounces`, at the same time as the rest of what the enemy, the attack or the stage is doing.

```
class Pinball : Enemy {
	void main() {
		Player.set_bounces(FOREVER);
		Player.move(-60deg, speed=5px);
	}

	void on_player_bounce() { play_sound(Sound.BONUS); }
}
```

See: Player, set_bounces, on_bounce

## on_draw
`void on_draw() { }`

Draws on the field, every frame, with `draw_line`, `draw_circle`, `draw_box`, `draw_sprite` and `draw_text`. Nothing stays: what it doesn't draw again is gone.

```
class Radar : Enemy {
	void on_draw() {
		draw_circle(This, 50px, width=1px, opacity=0.5x);
		draw_line(This, Player, opacity=0.3x);
	}
}
```

> It reads the game and can't change it: no fields, no random numbers, no waiting, no calls to other methods.
> 1000 drawings a frame at most, all together.

See: draw_line, draw_text, draw_sprite

## on_player_hit
`void on_player_hit() { }`

Runs when the player loses a life. It runs at the same time as the rest of what the enemy, the attack or the stage is doing.

```
class Trickster : Enemy {
	hp = 80;

	void on_player_hit() {       // it laughs
		play_sound(Sound.TWINKLE);
		Rice.fire_ring(12, random_angle(), speed=1px);
	}
}
```

> A hit saved by a bomb isn't one, `on_player_bomb` runs instead. Nor is one that ends a `LastWord`.
> While time is stopped, it waits for time to go on.

See: on_player_bomb, on_graze, Player.lives

## on_player_bomb
`void on_player_bomb() { }`

Runs when the player starts a bomb, at the same time as the rest of what the enemy, the attack or the stage is doing.

```
class ProudCard : SpellCard {
	name = 'Pride Sign "No Shortcuts"';
	int anger = 0;

	void main() {
		every 40f {
			Orb.fire_ring(10 + This.anger * 4, random_angle(), speed=1.5px);
		}
	}

	void on_player_bomb() {
		This.anger++;                 // from now on, bigger rings
	}
}
```

> Bullets fired while the bomb is still clearing the field vanish like the others. Wait for its end with `wait_until(!Player.is_bombing);`.

See: on_player_hit, Player.is_bombing, Player.bombs

## on_graze
`void on_graze() { }`

Runs when bullets graze the player, once a frame at most. It isn't started again while it's still running, so a `wait` at its end limits how often it can happen.

```
class Moth : Enemy {
	hp = 60;

	void on_graze() {
		Rice.fire(angle_to_player, speed=2px);
		wait(20f);               // 3 times a second at most
	}
}
```

See: on_player_hit, Player.graze

## on_death
`void on_death() { }`

Runs when the enemy's HP reaches 0. Its other methods have stopped, it can't be shot anymore, and it disappears when this ends.

In a `Bullet` class that has an `hp`, it runs when the player shoots the bullet down. The bullet is already gone, and `This` is where it was.

```
class Lantern : Enemy {
	hp = 30;

	void on_death() {
		play_sound(Sound.TWINKLE);
		Rice.fire_ring(16, angle_to_player, speed=2px);
	}
}
```

> It doesn't run when the enemy leaves the field or is removed with `disappear()`, nor when a bullet bursts, leaves the field or is cleared.

See: Enemy, die, setting.Bullet.hp

## on_end
`void on_end() { }`

Runs when the attack is over, shot down or out of time. Its methods have stopped and its bullets are cleared. For a `Bomb`, it runs when its `duration` is over.

```
class Finale : SpellCard {
	name = "Final Sign \"Finale\"";

	void on_end() {
		Screen.shake(6px, 40f);
		Screen.darken(0px, over=20f);      // the light comes back
	}
}
```

> Put back here what the attack changed and that outlives it: the screen, the background.

See: main, end_attack

## on_start
`void on_start() { }`

Runs before the boss's first attack. Good for an entrance, the music, or familiars it keeps during the whole fight. A `BossTeam` has one too: the fight starts when it's over, and the one of each boss.

```
class Clockmaker : Boss {
	name = "Clockmaker";
	bars = [[Opening]];

	void on_start() {
		play_sound(Sound.HORN);
		wait(60f);
	}
}
```

See: Boss, on_defeat

## on_defeat
`void on_defeat() { }`

Runs after the boss's last attack, before it leaves. The one of a `BossTeam` runs once all its bosses are gone.

```
class Clockmaker : Boss {
	name = "Clockmaker";
	bars = [[Opening]];

	void on_defeat() {
		play_sound(Sound.DEFEATED);
		Screen.shake(8px, 60f);
		stop_music();
	}
}
```

See: Boss, on_start

## get_point
`Point get_point(Angle t) { }`

Gives a point of a `Curve`, measured from its middle. The engine calls it for each place it needs, with `t` going from `start` to `end`.

```
class Star : Curve {
	Point get_point(Angle t) {
		Length r = 60px + cos(t * 5, 20px);
		return (cos(t, r), sin(t, r));
	}
}
```

> It can only use `t`, the fields of the class and its other methods. The rest of the game comes in as a setting.

See: Curve

# list

## add
Adds a value at the end of the list.

- value: what to add, of the list's type.

```
Point[] marks;
marks.add(This);
marks.add((Player.x, 60px));
```

> 64 values at most.

See: list.remove_at, list.clear, random_from

## remove
Removes a value from the list, wherever it is. The ones after it move one place up.

- value: what to remove. If it's there several times, only the first one goes. If it isn't there, nothing happens.

```
int[] left_to_do = [1, 2, 3];
int now = random_from(left_to_do);
left_to_do.remove(now);       // not twice the same
```

> Points are removed by their number, with `remove_at`.

See: list.remove_at, random_from

## remove_at
Removes the value with this number. The ones after it move one place up.

- index: its number. 0 is the first one. If there's none, nothing happens.

```
Point[] marks = [(60px, 80px), (320px, 80px)];
marks.remove_at(0);
```

See: list.remove, list.clear

## clear
Empties the list.

```
Fairy[] guards;
guards.add(summon(Fairy, at=This));
guards.clear();
```

> It only forgets its enemies, lasers or tasks: they go on.

See: list.add, list.remove

# classes

## Enemy
`class Name : Enemy { }  or  Enemy name = null;`

A fairy, a familiar, anything that can be shot and isn't a boss. Give it a `look` and `hp`, and write what it does in `main`. It appears with `spawn` or `summon`.

It leaves when its HP reaches 0 (after its `on_death`), or when it goes well off the field.

As the type of a variable, it's any enemy or boss: `Enemy left = spawn(...)`. With the enemy's own class (`Fairy left`), its fields and methods can be used too.

```
class Fairy : Enemy {
	look = Look.FAIRY_BLUE;
	hp = 20;

	void main() {
		move(Direction.DOWN, speed=2px);
		wait(40f);
		Rice.fire_fan(3, angle_to_player, spread=30deg, speed=2.5px);
	}
}
```

See: spawn, summon, on_death, Boss

## Entity
`class Name : Entity { }  or  Entity name = null;`

A thing that isn't an enemy: a switch, a door, a platform. It has no look, no HP and drops nothing unless you give it some; it doesn't hurt the player, and isn't counted in `enemy_count`. It appears with `spawn`, or from a letter of a map.

Give it a `solid_size` and the player can't walk through it. `on_touch` runs when the player touches it, `on_shot` when they shoot it. Everything an enemy does, it can do: move, fall, bounce, fire, wait for a message.

As the type of a variable, it holds anything that stands on the field: an entity, an enemy, a boss or an item. `Enemy` only holds enemies and bosses.

```
class Platform : Entity {
	look = Look.FAIRY_BIG;
	solid_size = (80px, 12px);

	void main() {
		forever {
			move_to(This + (100px, 0px), 90f, Easing.IN_OUT_SINE, wait=true);
			move_to(This - (100px, 0px), 90f, Easing.IN_OUT_SINE, wait=true);
		}
	}
}
```

> How the classes of the engine are related: an `Object` is a `Bullet`, a `Laser`, a `PlayerShot` or an `Entity`; an `Entity` is an `Enemy` (and a `Boss` is an `Enemy`), an `Item` or the `Player`. They all move with the same settings (`acceleration`, `turn`, `gravity`, `bounces`...). `Object`, `Laser` and `Player` can't be extended.

See: Item, Enemy, on_touch, on_shot, setting.solid_size, Map

## Item
`class Name : Item { }`

Something the player picks up by touching it. It pops up and falls like the usual items, and `on_collect` says what it does. It appears with `spawn`, or from a letter of a map.

```
class Coin : Item {
	look = Look.FAIRY_BLUE;

	void on_collect() {
		Player.score += 5000;
		play_sound(Sound.BONUS);
	}
}
```

See: on_collect, Entity, set_drops

## Map
`class Name : Map { }`

A level drawn as text: each letter of `rows` is a square of the level, `tile` wide. `#` is a wall, `.` is empty. Any other letter needs a line that says what it is: a class that extends `Enemy`, `Entity` or `Item`, with values if it needs some, or a `Surface`, for a wall that looks different.

`load_map` starts it. What its letters are comes in when the camera gets close.

```
class Cellar : Map {
	tile = 32px;
	wall = Surface.BRICK_WALL;
	rows = [
		"############",
		"#..F....F..#",
		"#..........#",
		"#WW......WW#",
	];
	F = Fairy(hp=40);
	W = Surface.WOOD_FLOOR;
}
```

> The field shows 12 squares of `32px` across, and 14 down.

See: load_map, Camera.follow_player, setting.tile, setting.wall

## Boss
`class Name : Boss { }`

A boss: a name, a look, and the list of its attacks in `bars`. The engine goes from one attack to the next by itself, with the health bar, the timer, the card's name and the bonus.

Its fields can be read by its attacks: `This.boss.rage`.

```
class Clockmaker : Boss {
	name = "Clockmaker";
	look = Look.FAIRY_BIG;
	bars = [
		[Opening, SilverClockwork],     // these two share a health bar
		[LastBell],
	];
	int rage = 0;
}
```

> A file with attacks and no boss can be played too: one is made for the last attack.

See: bars, SpellCard, on_start, on_defeat

## BossTeam
`class Name : BossTeam { }`

Two or three bosses who fight together. Each is a `Boss` like any other, with its own health bars, cards, timers and bonuses. Their first attacks start together, then their second ones, and so on. `next_attack` says when.

A boss whose attack is over waits where it is, half transparent, and can't be shot. The bullets, zones and walls stay until all the attacks are over. A boss with no attack left leaves, and the others go on.

A hit or a bomb loses the bonus of every card going on.

```
class Sisters : BossTeam {
	bosses = [Clockmaker, LanternKeeper];
	next_attack = NextAttack.ALL_DOWN;

	void on_defeat() {
		play_sound(Sound.TWINKLE);     // once, when they are all gone
	}
}

class LanternKeeper : Boss {
	name = "Lantern Keeper";
	position = (280px, 110px);
	bars = [[Opening]];
}
```

> Give them different positions: they both go to the middle otherwise. Their attacks reach each other with `This.bosses[1]`.

> For an attack they do together, with one name, one timer and one health bar, see `TeamCard`.

> Only one team can fight at a time.

See: Boss, bosses, TeamCard, This.bosses, setting.next_attack, NextAttack, spawn, on_start, on_defeat

## TeamCard
`class Name : SpellCard, TeamCard { }`

An attack that all the bosses of a `BossTeam` do together. It goes after the type of the attack, which can be any of them: `NonSpell`, `SpellCard`, `TimeoutCard`, `LastWord` or `FinalCard`. It has one `main`, one name, one timer, one bonus and one health bar. Shooting any of the bosses lowers that bar, and they all go down with it, whatever `next_attack` says.

Every boss of the team has it in its `bars`, at the same place, on a bar of its own.

```
class Eclipse : SpellCard, TeamCard {
	name = 'Eclipse "Two Lights"';
	hp = 3000;
	time = 50s;

	void main() {
		This.bosses[0].move_to((100px, 80px), 60f);
		every 40f {
			Orb.fire_ring(16, random_angle(), speed=2px, at=This.bosses[1]);
		}
	}
}

class Moon : Boss {
	position = (100px, 100px);
	bars = [[Opening], [Eclipse]];
}

class Sun : Boss {
	position = (280px, 100px);
	bars = [[Opening], [Eclipse]];
}

class Sisters : BossTeam {
	bosses = [Moon, Sun];
}
```

> In it, `This` is the point midway between the bosses: what's fired without `at` starts there, and its items drop there.
> It has no `position`: each boss goes to its own. How it moves (`gravity`, `bounces`...) is for each of them.
> A boss with a `TeamCard` can't be fought without its team.

See: BossTeam, This.bosses, bars, SpellCard, NonSpell, TimeoutCard, LastWord, FinalCard

## NonSpell
`class Name : NonSpell { }`

An attack of a boss that isn't a spell card: no name, no bonus. It usually comes before a card, on the same health bar.

```
class Opening : NonSpell {
	hp = 1500;
	time = 25s;

	void main() {
		every 40f { Orb.fire_ring(20, random_angle(), speed=2px); }
	}
}
```

See: SpellCard, Boss, on_hp

## SpellCard
`class Name : SpellCard { }`

A spell card of a boss. Its `name` slides in, and the player captures it, for a bonus, by shooting its `hp` down before its `time` is over, without being hit and without bombing.

The boss goes to its `position`, and `main` starts after one second. When the card is over its methods stop, its bullets are cleared, and `on_end` runs.

```
class SpiralGarden : SpellCard {
	name = "Petal Sign \"Spiral Garden\"";
	hp = 2500;
	time = 40s;

	void main() {
		Angle direction = 0deg;
		every 4f {
			Rice.fire_ring(5, direction, speed=2px);
			direction += 7deg;
		}
	}
}
```

> In it, `This` is the boss, and `This.hp` the card's own HP.

See: TimeoutCard, LastWord, FinalCard, NonSpell, on_hp

## TimeoutCard
`class Name : TimeoutCard { }`

A spell card to survive: the boss can't be shot, and it's captured by lasting until the end of its `time` without being hit or bombing. A big timer at the top replaces the health bar.

```
class LongNight : TimeoutCard {
	name = "Night Sign \"Long Night\"";
	time = 45s;

	void main() {
		every 15f { Orb.fire_ring(12, random_angle(), speed=1.5px); }
	}
}
```

> It has no `hp`, and `on_hp` can't be used. `on_time_left` can.

See: SpellCard, on_time_left

## LastWord
`class Name : LastWord { }`

A last card with special rules: no time limit and no bombs. It's captured by shooting the boss down. The first hit causes a Dissolve Spell: the card ends with no bonus, but no life is lost.

```
class FarewellBell : LastWord {
	name = "\"Farewell Bell\"";
	hp = 4000;

	void main() {
		every 12f { Orb.fire_ring(24, random_angle(), speed=2.5px); }
	}
}
```

> It has no `time`, so `time_left` and `on_time_left` mean nothing in it.

See: SpellCard, FinalCard

## FinalCard
`class Name : FinalCard { }`

A spell card in several phases, and with no time limit. Each `on_phase` is a notch on its health bar: when the HP gets there, the bullets are cleared and another pattern starts, without the card ending. Only its HP changes the phase, and only its HP ends it.

It's captured, for a fixed bonus, by shooting the boss down without being hit and without bombing in any of its phases. A hit costs a life and the bonus, as in a `SpellCard`, and the card goes on.

```
class ThreeSeasons : FinalCard {
	name = "Three Seasons";
	hp = 6000;

	void main() {
		on_phase(66%) { This.leaves(); }
		on_phase(33%) { This.snow(); }
		every 30f { Orb.fire_ring(16, random_angle(), speed=2px); }
	}

	void leaves() { every 20f { Rice.fire_ring(20, random_angle(), speed=2.5px); } }
	void snow() { every 6f { Orb.fire(random_angle(), speed=2px); } }
}
```

> It needs a health bar to itself: `bars = [[Opening], [ThreeSeasons]];`
> It has no `time`, so `time_left` and `on_time_left` mean nothing in it.
> Its items drop once, at its end.

See: on_phase, SpellCard, LastWord

## Stage
`class Name : Stage { }`

A stage: who comes and when, the background and the music. It's over when its `main` ends.

```
class ClockHall : Stage {
	void main() {
		Background.set_texture(Side.FLOOR, Surface.STONE_FLOOR);
		Background.set_speed(2px);
		repeat 6 {
			spawn(Fairy, at=(60px, -16px));
			wait(18f);
		}
		wait_until(enemy_count == 0);
	}
}
```

> To wait for a boss: `spawn(Clockmaker); wait_until(!This.boss.is_alive);`.

See: spawn, enemy_count, Background

## Pattern
`class Name : Pattern { }`

A piece of an attack to use again: a flower, a spiral, a rain. Any enemy, attack or stage can run it, and `This` is whoever does.

Its fields are its settings: the values written in the class are used unless the call gives others. Each time it's run it has its own, so the same pattern can run twice at once with different values.

`run(Flower())` waits until it's done. `start(Flower())` runs it at the same time as what follows.

```
class Flower : Pattern {
	int petals = 5;
	Length speed = 2px;
	Color color = Color.PINK;

	void main() {
		for (Angle a in circle(60)) {
			Orb.fire(a, This.speed + sin(a * This.petals, 0.6px), color=This.color);
		}
	}
}

class Garden : SpellCard {
	name = "Flower Sign \"Garden\"";

	void main() {
		run(Flower());
		run(Flower(petals=8, color=Color.YELLOW));
	}
}
```

> Its fields and the variables of its methods share the same 32 places.
> In an attack, `This.hp` and `end_attack()` are the attack's. `on_hp` is for the attack itself, not for a pattern.
> A file with only patterns can be played too: its last one runs again and again.

## Dialogue
`class Name : Dialogue { }`

A conversation. It's a `Pattern` in which the game waits for the characters to finish talking: each `say` waits for the player to press the shoot key, then its bubble goes away.

While it runs, the bullets are gone, nobody can shoot or be hit, and the timer of the attack stands still. The player can still move. Everything else goes on: an enemy can move in the middle of a line.

`run(Intro())` waits until it's over: before a boss's first attack (in its `on_start`), after the last one (`on_defeat`), or in a stage. Its bubbles and portraits go away at the end.

```
class Intro : Dialogue {
	void main() {
		This.boss.say("Who's there?");                 // a bubble on the field
		Player.show_portrait();
		This.boss.show_portrait();
		Player.say("Are you the one making all this noise?", face=Face.ANGRY);
		This.boss.say("It's called music!", face=Face.HAPPY);
		wait(30f);                                // anything else a pattern can do
	}
}
```

> The bubble is next to the portrait of whoever speaks if it's shown, and otherwise on the field, pointing at them.
> Holding shoot makes the lines go by quickly.
> With `line_time = 4s;`, a line nobody passes goes by itself after 4 seconds. `say(..., time=2s)` sets it for one line.
> `offset = (0px, 20px);` moves all its bubbles, `say(..., offset=(20px, 0px))` one of them.
> With `is_interactive = false;`, the conversation plays over the game instead: nothing stops, no key passes the lines, and each one goes away by itself. `start(Chatter())` lets the script go on at the same time.
> A dialogue can have fields and methods, like a pattern, and run other ones.

See: say, show_portrait, run, start, setting.is_interactive, setting.line_time, setting.offset

See: run, start, pack, Task

## Player
`Player`

The player, whoever the character is. `Player` alone is where they are, and the rest of what can be read starts with `Player.`.

```
Rice.fire(angle_to(Player), speed=2px);
Orb.fire_ring(12, speed=1px, at=Player + (0px, -120px));
if (Player.bombs == 0) {
	play_sound(Sound.TWINKLE);
}
```

> Its place, lives and power can only be read. What a script can do to the player: `Player.push`, `Player.pull`, `Player.set_speed`, `Player.set_area`. To react when something happens to them: `on_player_hit`, `on_player_bomb`, `on_graze`.

See: angle_to_player, Player.lives, Player.is_focused, on_player_hit

## Group
`Group name;`

Some bullets to command together, whatever their class. They go in when they're fired, with `group=`, and the group takes the same orders as `Rice.all`.

```
class TwoWaves : SpellCard {
	name = 'Tide Sign "Two Waves"';
	Group first;
	Group second;

	void main() {
		Rice.fire_ring(24, speed=2px, group=This.first);
		Rice.fire_ring(24, 8deg, speed=1px, group=This.second);
		wait(40f);
		This.first.freeze(60f);           // only the first ring stops
		wait(60f);
		This.first.aim_at_player(speed=3px);
		This.second.clear(Speed.FAST);
	}
}
```

> It's declared outside the classes, in one, or in a method. Every enemy of a class shares its groups: `freeze` stops the bullets of all of them.
> A bullet is in one group at most. `Rice.all` still reaches the bullets that are in one.
> A class fired into a group can't be the `touch_class` of another.

See: setting.group, group.freeze, group.clear, Bullet

## Laser
`Laser name = Light.fire_beam(...);`

A laser kept in a variable or a field, so it can be commanded after it's fired. `fire_beam`, `fire_laser` and `fire_curved_laser` give it back.

```
Laser beam = Ray.fire_beam(Direction.DOWN, length=400px, width=10px, warning=40f, duration=5s);
wait_until(beam.is_on);
beam.turn(90deg, over=60f);
wait(60f);
beam.end();
```

> Once the laser is gone, its methods do nothing: no need to check. `beam.is_alive` says if it's there.
> Use `Laser name = null;` for a field that will hold one later.
> A `mirrored` shot fires two, and this is the first. For several lasers at once, fire them into a `Group`.

See: fire_beam, laser.turn, laser.end, Group

## Plane
`Plane name = Background.add_floor(...);`

A flat surface of the background, kept in a variable or a field so it can be changed later. `Background.add_floor`, `add_ceiling`, `add_wall` and `add_plane` give it back, and `Background.get_side` gives a side of the corridor.

```
Plane water = Background.add_floor(Surface.WATER, y=-200px, texture_size=320px);
water.set_scroll((0px, 1px));
wait(5s);
water.remove(over=2s);
```

> A plane goes along the whole corridor. For something that ends, like a platform, use `Background.add_box`.
> There can be 12 at once, besides the corridor's sides.
> Once it's removed, its methods do nothing: no need to check.
> See-through planes are drawn in the order they were added, and the flat objects (`Prop.LANTERN`...) after them.
> Use `Plane name = null;` for a field that will hold one later.

See: Background.add_floor, Background.get_side, plane.set_opacity, plane.remove

## Decoration
`Decoration name = Background.add_object(...);`

An object of the background, kept in a variable or a field so it can be changed later. `Background.add_object`, `add_box`, `add_object_row`, `add_box_row` and `scatter` give it back. For a row or a scatter, it's all of its objects at once.

```
Decoration lantern = Background.add_object(Prop.LANTERN, at=(0px, 60px), distance=700px);
lantern.move_to((0px, 0px), over=3s);
wait(3s);
lantern.remove(over=1s);
```

> An object is gone once it's behind the camera. After that, its methods do nothing: no need to check.
> There can be 64 objects and boxes at once, and 16 rows and scatters.
> Use `Decoration name = null;` for a field that will hold one later.

See: Background.add_object, Background.scatter, decoration.move_to, decoration.remove

## StageEffect
`StageEffect name = Background.add_effect(...);`

Mist, rain, snow, petals or fireflies in the background, kept in a variable or a field so they can be changed later.

```
StageEffect rain = Background.add_effect(Effect.RAIN, amount=0.5x, over=2s);
wait(10s);
rain.set_amount(1.5x, over=4s);
rain.set_wind((-3px, 0px), over=4s);
wait(10s);
rain.remove(over=3s);
```

> Once it's removed, its methods do nothing: no need to check.
> Use `StageEffect name = null;` for a field that will hold one later.

See: Background.add_effect, Effect, stageeffect.set_amount, stageeffect.remove

## Task
`Task name = start(...);`

A method or a pattern that's running, kept in a variable or a field so it can be stopped. `start` gives it back.

```
Task spiral = start(This.fire_spiral(3px));
wait(5s);
spiral.stop();
```

> Use `Task name = null;` for a field that will hold one later.

See: start, task.stop, task.is_running

## Bullet
`class Name : Bullet { }  or  Bullet name = Bullet(Shape.RICE, Color.BLUE);`

A bullet or laser of the enemies: how it looks and how it behaves. It needs a `shape` and a `color`, and everything else has a default. It's fired with its methods: `Rice.fire_ring(12, speed=2px)`.

Its `main` is a list of steps done in flight: `wait`, `turn`, `aim_at_player`, `burst`... Thousands of bullets do it at once, so it's only that: no variables and no `if`.

Its fields are values each bullet carries. Give them when firing, and its `main`, its settings, `on_burst` and `on_bounce` can use them:

```
class Seed : Bullet {
	shape = Shape.ORB;
	color = Color.GREEN;
	int petals = 5;              // unless the shot says otherwise
	Frames fuse = 40f;

	void main() {
		wait(This.fuse);
		burst();
	}

	void on_burst() {
		Rice.fire_ring(This.petals, This.angle, speed=1.5px);
	}
}

class Garden : SpellCard {
	name = 'Seed Sign "Garden"';

	void main() {
		Seed.fire(angle_to_player, speed=2px, petals=12);
		Seed.fire_ring(8, speed=1px, fuse=1s);
	}
}
```

Changing one in `on_burst` or `on_bounce` (`petals++;`) lasts until the bullet's next bounce or burst.

```
class Turncoat : Bullet {
	shape = Shape.RICE;
	color = Color.GREEN;

	void main() {
		wait(40f);
		set_speed(0px, wait=30f);      // stops for half a second
		aim_at_player(speed=3px);
	}
}

Bullet dot = Bullet(Shape.SMALL_ORB, Color.WHITE);      // a simple one, in one line
```

> 20 steps at most. A `repeat` with a fixed number works, and counts for all its turns.
> 4 fields at most, and none for a class fired as a laser.

See: fire, setting.shape, on_burst, all, Group

## PlayerShot
`class Name : PlayerShot { }`

A shot of the player's: its `sprite`, named in the character's JSON file, and its `damage`. With `homing_delay` it chases enemies, and with `pierce_interval` it goes through them.

```
class Amulet : PlayerShot {
	sprite = Sprite.AMULET;
	damage = 1;
	homing_delay = 6f;
}
```

See: ShotType, Bomb, shot.fire

## ShotType
`class Name : ShotType { }`

How a character shoots. `main` runs again and again while the shot button is held, so it fires one volley and waits. When the button is released it starts over next time, but a `wait` still has to finish: tapping is never faster than holding.

```
class Needles : ShotType {
	name = "Needles";
	bomb = Blast;

	void main() {
		Needle.fire(Direction.UP, speed=20px, at=Player + (-6px, -16px));
		Needle.fire(Direction.UP, speed=20px, at=Player + (6px, -16px));
		for (Option option in Player.options) {
			Needle.fire(Direction.UP, speed=20px, at=option);
		}
		wait(4f);
	}
}
```

> There are no random numbers here: a player's shots are the same every time.

See: bomb, PlayerShot, Option, Player.is_focused

## Bomb
`class Name : Bomb { }`

What a bomb does. `main` runs once. When `duration` is over the bomb's shots vanish, and `on_end` runs. What a bomb looks like is its shots.

```
class Blast : Bomb {
	duration = 2s;
	invincibility = 3s;

	void main() {
		play_sound(Sound.SPELL_CARD);
		repeat 10 {
			clear_bullets();
			damage_enemies(20, boss_damage=10);
			wait(10f);
		}
	}
}
```

See: ShotType, bomb.damage_enemies, bomb.clear_bullets

## Curve
`class Name : Curve { }`

A shape drawn by a formula: a rose, a heart, a spiral, a star. `fire_along` places bullets on it, and `move_along` makes an enemy follow it.

Its `get_point` gives the point for each angle `t`, which goes from `start` to `end`: a full turn unless the class says otherwise. Its other fields are its settings, like a `Pattern`'s, and the call can change them.

```
class Rose : Curve {
	int petals = 5;
	Length size = 60px;

	Point get_point(Angle t) {
		Length r = This.size + cos(t * This.petals, This.size / 3);
		return (cos(t, r), sin(t, r));
	}
}

class Garden : SpellCard {
	name = "Flower Sign \"Garden\"";

	void main() {
		Orb.fire_along(Rose(), 60, speed=1px, direction=Along.EXPAND);
		Orb.fire_along(Rose(petals=8, size=90px), 90, speed=1px, at=Player);
		move_along(Rose(size=30px), 2s);
	}
}
```

> `(0px, 0px)` is the enemy for `fire_along`, or `at=` if it's given. `move_along` shifts the whole curve so that it starts where the enemy is.
> `get_point` only knows `t` and the settings. It can call methods of its class, but not wait, fire or read the game: give it what it needs, like `Rose(size=distance_to_player)`.
> If the curve goes over itself, bullets end up on top of each other. `cos(t * 3, size)` alone does: it's drawn twice in a full turn, so it needs `end = 180deg;`.
> With `Along.EXPAND`, a bullet placed right on the enemy doesn't move. Keep the curve away from its middle.
> Use `Curve path = Rose();` to keep one in a variable or a field.

See: Bezier, fire_along, move_along, Pattern

## Bezier
`Bezier(Point start, Point pull, Point pull, Point end)`

A curve from the first point to the last, pulled toward the two in the middle without reaching them. It's used by `fire_along`, with points measured from the enemy, and by `move_along`, with places on the field.

```
Bezier drop = Bezier((0px, -40px), (-140px, 120px), (140px, 120px), (0px, -40px));
Orb.fire_along(drop, 40, speed=2px, direction=Along.EXPAND);

move_along(Bezier(This, (This.x, 50px), (300px, 50px), (300px, 112px)), 90f);
```

> The same point at both ends makes a closed shape, like the drop above.

See: Curve, fire_along, move_along

## Field
`Field.center, Field.width, Field.height`

The part of the screen where the game is played, 384px wide and 448px high. Places are measured from its top left corner.

```
Orb.fire(Direction.DOWN, speed=2px, at=(random(0px, Field.width), 0px));
```

See: Field.center, Point

## Screen
`Screen.shake(...), Screen.darken(...), Screen.rotate(...)`

Effects on the whole field: shaking it, darkening it around the player, turning or flipping it. They stay until they're changed back, even after the attack.

```
Screen.shake(5px, 30f);
```

See: Screen.shake, Screen.darken, Screen.rotate, Screen.flip_horizontally

## Panel
`Panel.show(...), Panel.hide(...)`

The information panel on the right of the field. Under Graze, it has room for 2 rows of the scripts' own numbers, like medals collected or keys found.

```
Panel.show("Keys", 2, out_of=3);
```

See: Panel.show, Panel.hide

## Rules
`Rules.can_bomb, Rules.graze_points, ...`

The rules of the game for this stage, which a script can change: `Rules.can_bomb`, `Rules.can_shoot`, `Rules.can_focus`, `Rules.graze_points`, `Rules.collect_line`, `Rules.death_power_loss`. They go back to normal with the next stage.

```
Rules.can_focus = false;
Rules.death_power_loss = 50;
```

See: Rules.can_bomb, go_to

## Background
`Background.set_speed(...), Background.add_object(...), ...`

The background of the stage: a corridor in 3D the camera goes through, or a still image, with effects over it. Only the background changes: bullets, enemies and the player are drawn above it.

Most of these take `over=`, a time to change little by little, and `ease=`, how the change speeds up and slows down.

```
Background.set_texture(Side.FLOOR, Surface.STONE_FLOOR);
Background.set_speed(3px, over=2s, ease=Easing.IN_OUT);
Background.set_fog(near=200px, far=900px);
```

See: Background.set_speed, Background.set_texture, Background.show_image, Background.set_glow

## Option
`for (Option option in Player.options) { }`

One of the player's options, the small orbs beside them that shoot too. There's one for each full 1.00 of power. It's a place, so shots can leave from it.

```
for (Option option in Player.options) {
	Needle.fire(Direction.UP, speed=20px, at=option);
}
```

See: Player.option_count, ShotType

## Sprite
`Sprite.NAME`

A picture of the player's shots, named in the character's JSON file (see `character/README.md`).

See: PlayerShot

## bars
`bars = [[Attack, Attack], [Attack]];`

A setting of `Boss`: the whole fight. It's a list of health bars, each with the attacks it holds, 4 at most. Attacks on the same bar share it, and the bar is cut in as many parts.

```
class Clockmaker : Boss {
	name = "Clockmaker";
	bars = [
		[Opening, SilverClockwork],      // first bar: a non-spell, then a card
		[LastBell],                      // last bar
	];
}
```

> The stars under the boss's name are the bars left after this one.

See: Boss, NonSpell, SpellCard, TeamCard

## bosses
`bosses = [Boss, Boss];`

A setting of `BossTeam`: the bosses who fight together, 2 or 3 classes that extend `Boss`.

```
class Sisters : BossTeam {
	bosses = [Clockmaker, Clockmaker];
}
```

See: BossTeam, Boss, This.bosses

## bomb
`bomb = BombClass;`

A setting of `ShotType`: the `Bomb` class that goes with this shot type.

```
class Needles : ShotType {
	name = "Needles";
	bomb = Blast;
	void main() { wait(4f); }
}
```

See: Bomb, ShotType

## all
`Rice.all.method(...)`

Every bullet of this class that's on the field, with those of the classes that extend it. It takes the steps of a bullet's `main`, done at once, and `clear` and `freeze`.

```
Knife.fire_ring(32, speed=3px);
wait(40f);
Knife.all.freeze(60f);
wait(60f);
Knife.all.aim_at_player(speed=3px);
```

> Up to 15 bullet classes of a script can be used this way.

See: group.clear, group.freeze, Bullet

# task

## stop
Stops the method or the pattern now, wherever it is. What it already fired goes on. If it's already over, nothing happens.

```
Task rain = start(This.fire_spiral(2px));
wait(3s);
rain.stop();
```

> It doesn't stop what the method itself had started with `start`.
> A method can stop itself: it goes no further.

See: start, stop_other_tasks

## is_running
Whether it's still going: false once it ended or was stopped.

```
Task spiral = start(This.fire_spiral(3px));
wait_until(!spiral.is_running);
```

See: Task, start
