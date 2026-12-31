# movement

## move_to
Moves the enemy to a place, in a given time. The script goes on meanwhile, so it can shoot while it moves.

- to: the place to go to. `This + (40px, 0px)` is 40px to the right of where it is now.
- over: how long it takes. Its speed follows from that.
- ease: how it speeds up and slows down, one of `Easing`. `LINEAR` keeps the same speed all the way.
- wait: with `true`, the script waits until it arrives.

```
move_to((192px, 100px), 60f);                                         // and shoots meanwhile
Rice.fire_ring(20, speed=2px);

move_to(Field.center, 90f, Easing.OUT_SINE, wait=true);               // arrives first
Rice.fire_ring(20, speed=2px);
```

> A new movement replaces the one before, even if it wasn't done.

See: wait_for_move, move_along, move_randomly, Easing

## move_along
Moves the enemy along a curve, in a given time. The script goes on meanwhile.

- curve: a class that extends `Curve`, shifted to start where the enemy is. Or a `Bezier`, whose points are places on the field and whose first one must be `This`.
- over: how long it takes.
- ease: how it speeds up and slows down, one of `Easing`.
- wait: with `true`, the script waits until it arrives.

```
move_along(Bezier(This, (This.x, 50px), (300px, 50px), (300px, 112px)), 90f, Easing.IN_OUT_SINE);
wait(90f);
move_along(Rose(size=30px), 2s, wait=true);   // Rose extends Curve
```

See: Curve, Bezier, move_to

## move
Makes the enemy fly on and on, straight or in a curve. It's how fairies cross the field.

- angle: the direction.
- speed: how far it goes every frame.
- turn: how much it turns every frame.
- acceleration: how much speed it gains every frame.

```
move(Direction.DOWN, speed=2px);
wait(40f);
move(Direction.RIGHT, speed=1px, acceleration=0.05px);
```

> It starts again with the `acceleration` and the `turn` of its class. The ones given here come on top.
> It never arrives, so there's nothing to wait for. It disappears once it's well off the field.

See: curve, accelerate, stop_moving, move_to

## curve
Turns the enemy a little every frame, on top of what it's doing with `move`.

- turn: how much it turns every frame. 0deg goes straight again.
- time: for how long. Without it, until the next order.
- wait: with `true`, the script waits until the end of `time`.

```
move(Direction.DOWN, speed=2px);
wait(40f);
curve(1.5deg, 60f, wait=true);      // 90deg in all
Rice.fire_ring(12, speed=2px);
```

> In a bullet's `main`, it's a step: it needs its time.

See: move, turn, accelerate, setting.turn

## accelerate
Adds speed every frame.

- by: how much. Negative slows down, to a stop.
- time: for how long. Without it, until the next order.
- wait: with `true`, the script waits until the end of `time`.

```
move(Direction.DOWN, speed=4px);
accelerate(-0.1px, 40f);
```

See: curve, set_speed, setting.acceleration, setting.max_speed

## turn
Turns the enemy at once, by an angle. It keeps its speed.

- by: how much.

```
move(Direction.DOWN, speed=2px);
repeat 4 { wait(30f); turn(-90deg); }      // a square
```

See: curve, set_angle

## set_speed
Changes the speed, and keeps the direction.

- speed: the new one.

```
move(angle_to_player, speed=1px);
wait(40f);
set_speed(5px);
```

> On a path (`move_to`, `move_along`, `orbit`), the enemy leaves it, and goes on the way it was going. `set_angle`, `turn`, `aim_at_player` and `home` do the same.

See: accelerate, move, This.speed

## set_angle
Changes the direction, and keeps the speed.

- angle: the new one.

See: turn, aim_at_player, This.angle

## aim_at_player
Turns the enemy toward the player at once, where they are now.

- speed: its new speed. Without it, it keeps the one it has.

```
move(Direction.DOWN, speed=1px);
wait(60f);
aim_at_player(speed=4px);           // charges
```

See: home, set_angle

## home
Follows the player: the enemy turns toward them a little every frame.

- turn: how much it can turn every frame.
- time: for how long. Without it, until the next order.
- wait: with `true`, the script waits until the end of `time`.

```
move(Direction.DOWN, speed=2px);
home(1.5deg, 2s);
```

See: aim_at_player, curve

## set_gravity
Pulls the enemy every frame, like the setting `gravity`.

- strength: how much. 0px, and it stops falling faster.
- angle: where to. It's down if it's not given.

```
move(-60deg, speed=4px);
set_gravity(0.1px);                 // a jump
```

> It waits while the enemy is on a path (`move_to`, `move_along`, `orbit`), and starts again from nothing after it. `stop_moving` stops it.

See: setting.gravity, setting.hits_walls, This.is_on_ground

## set_bounces
Makes the enemy bounce off the sides of the field, like the setting `bounces`.

- bounces: how many times. `FOREVER` for no end, 0 for no more.
- walls: which sides, one of `Wall`. All of them if it's not given.

```
set_bounces(FOREVER, Wall.SIDES);
move(30deg, speed=3px);
```

See: setting.bounces, on_bounce

## move_randomly
Moves the enemy to a random place nearby. Bosses do it between two volleys.

- x: how far at most to the left or the right.
- y: how far at most up or down.
- over: how long it takes.
- ease: how it speeds up and slows down, one of `Easing`.
- wait: with `true`, the script waits until it arrives.

```
every 2s {
	Rice.fire_ring(24, random_angle(), speed=2px);
	move_randomly(80px, 20px, 60f, Easing.IN_OUT_SINE);
}
```

> It stays in the top part of the field: `set_move_area` changes where.

See: set_move_area, move_to

## set_move_area
The rectangle that `move_randomly` stays in.

- from: its top left corner.
- to: its bottom right corner.

```
set_move_area((60px, 60px), (324px, 140px));
```

See: move_randomly

## orbit
Circles around a fixed point, on and on.

- center: the point to circle around.
- radius: how far from it.
- angle: where on the circle it starts. It goes there at once.
- spin: how much it turns every frame. Negative is the other way.
- grow: how much the circle widens every frame.

```
orbit(Field.center, radius=80px, angle=0deg, spin=1.5deg);
```

See: orbit_parent

## orbit_parent
Circles around the enemy that summoned this one, following it as it moves. It's what familiars do.

- radius: how far from it.
- angle: where on the circle it starts.
- spin: how much it turns every frame.
- grow: how much the circle widens every frame.

```
class Familiar : Enemy {
	hp = 60;
	Angle place = 0deg;

	void main() {
		orbit_parent(60px, This.place, spin=2deg);
		every 30f { Rice.fire(angle_to_player, speed=2px); }
	}
}
```

Summoned in a circle:

```
for (Angle a in circle(4)) {
	summon(Spinner(place=a), at=This);
}
```

See: summon, orbit, This.parent

## stop_moving
Stops the enemy where it is, whatever movement it was doing. Gravity stops too, until it's told to move again.

```
move(Direction.DOWN, speed=3px);
wait(30f);
stop_moving();
```

See: move

# flow

## wait
Stops this method for a while. Everything written between two waits happens on the same frame.

- time: how long. `60f` and `1s` are the same.

```
Rice.fire_ring(12, speed=2px);
wait(30f);
Rice.fire_ring(12, speed=3px);
```

> Only this method waits. The enemy keeps moving, and the methods running at the same time go on.

See: wait_until, every, start

## wait_until
Waits until something is true. It checks at every frame, and goes on at once if it already is.

- condition: what to wait for.

```
wait_until(enemy_count == 0);
wait_until(distance_to_player < 100px || time_left < 10s);
```

> If it never becomes true, what follows never runs.

See: wait, while

## wait_for_move
Waits until the enemy arrives where `move_to`, `move_along` or `move_randomly` is taking it.

```
move_to((192px, 100px), 60f);
Rice.fire_ring(12, speed=2px);       // as it leaves
wait_for_move();
Rice.fire_ring(12, speed=2px);       // as it arrives
```

> When there's nothing to do on the way, `move_to(..., wait=true)` is shorter.

See: move_to, This.is_moving

## run
Runs a pattern, and goes on when it's done.

- pattern: a `Pattern` class, with the values of its fields that should change.

```
run(Flower());
run(Flower(petals=8, speed=3px));
wait(30f);
```

> Up to 4 values given to it can be ones that change during the game, like `angle_to_player`. There's no limit for the others.
> A pattern that never ends never gives its turn back: `start` it instead.

See: Pattern, start

## start
Runs a method of this class or a pattern at the same time as what follows, instead of waiting for it. It gives back a `Task`, which can stop it.

- what: the method or the pattern, with its values: `start(This.fire_spiral(3px))`.

```
start(This.fire_spiral(3px, turn=7deg));
start(This.fire_spiral(3px, turn=-7deg));          // both at once
Task rain = start(Flower(petals=3));
wait(3s);
rain.stop();
```

> Everything started stops by itself when the attack is over or the enemy is gone.
> 8 can run at once for one enemy, counting `main` and the timer of an attack. One more doesn't start, and it's reported as an error.
> What was started goes on when the method that started it ends.

See: Task, run, stop_other_tasks

## send
Sends a message to everybody: every `on_message` with the same text runs, and every `wait_for_message` goes on.

- message: any text. Who sends and who hears must write it the same way.

```
send("door_open");
```

> It's heard on the next frame. A message that's waited for and that nothing sends is reported as an error, since it's usually a typing mistake.

See: on_message, wait_for_message, This.stage

## wait_for_message
Waits until somebody sends this message.

- message: the text given to `send`.

```
class Gate : Enemy {
	void main() {
		wait_for_message("door_open");
		play_sound(Sound.BONUS);
	}
}
class Guard : Enemy { void on_death() { send("door_open"); } }
```

See: send, on_message, wait_until

## wait_for_beat
Waits for the next beat of the music, so that what comes after is on it.

- beats: `4` waits for the next group of 4 beats, `0.5` for the next half beat.

```
set_beat(140);
wait_for_beat(4);
Rice.fire_ring(32, speed=3px);
```

See: set_beat, beat

## section
Marks a place of the stage, with a name. The menu's page of a stage can start there, to practise it (so can the stage player, its `start_section`), and `restart_from` goes back to it.

- name: its name, in quotes.

```
class LongStage : Stage {
	void main() {
		repeat 5 { spawn(Fairy, at=(60px, -16px)); wait(1s); }
		section("second half");
		repeat 5 { spawn(Fairy, at=(320px, -16px)); wait(1s); }
	}
}
```

> To start at a section, the engine runs what's before it at once without showing it, and without its enemies: the background, the music and the fields are as they should be.

See: restart_from, Stage

## show_title
Shows the stage's title over the field, with the small lines above and under it. The script goes on meanwhile.

- time: how long it stays. Half a second to come and half a second to go are added.

```
class MistyLake : Stage {
	label = "Stage 2";
	title = "Misty Lake";
	subtitle = "Nobody finds this place in the mist";

	void main() {
		show_title(time=3s);
		wait(2s);
		repeat 5 { spawn(Fairy, at=(60px, -16px)); wait(1s); }
	}
}
```

> The stage needs a `title`. A line too long for the field is drawn smaller.
> Starting from a section after it, it isn't shown.

See: setting.title, setting.label, setting.subtitle, Stage

## restart_from
Starts the stage again from one of its sections: a checkpoint. The player keeps their lives, their score and the kept values; the fields of the stage are as if it had just been played until there.

- section: the name of the section. Without it, the last one the stage went past.

```
class Hard : Stage {
	void main() {
		section("start");
		wait(30s);
		section("bridge");
		wait(30s);
	}
	void on_player_hit() { restart_from(); }
}
```

See: section, keep_value, go_to

## go_to
Leaves this stage for another one: a route, a secret stage, an ending. The player goes on as they are.

- stage: its class.

```
class Garden : Stage { void main() { wait(10s); } }

class Entrance : Stage {
	void main() {
		wait(10s);
		if (Player.lives >= 3) { go_to(Garden); }
	}
}
```

> With several stages in a script, the last one is the one that starts.

See: keep_value, restart_from, ask

## keep_value
Keeps a number under a name, for the next stages. The fields of a stage are gone when it's left; this isn't.

- name: a name, in quotes.
- value: the number.

```
keep_value("keys", 3);
```

See: get_kept_value, go_to, This.stage

## stop_other_tasks
Stops every other method this enemy is running, and goes on with this one alone.

```
start(This.fire_spiral(3px));
wait(5s);
stop_other_tasks();
Rice.fire_ring(40, speed=2px);
```

> The time of an attack still runs out. `on_hp` and `on_time_left` do this by themselves.

See: task.stop, start

## print
Shows texts and values while you work on a script: in the card tester, under the card's name, with the latest values. Nothing shows in the game itself.

- values: texts in quotes and values, as many as you like, separated by commas. 4 values at most (a point is two).

```
int phase = 2;
print("phase", phase);
print("speed", This.hp * 1px / 100, "at", This);
print(left=time_left);           // left = 600f
```

> Values are written as in a script: `2px`, `90deg`, `Color.RED`.

See: Pattern

## set_game_speed
Slow motion: everything goes slower, the bullets, the enemies and their methods, the background, the time of the card, the player and their shots.

- speed: from `0.1x` to `1x`, the normal speed.
- over: how long it takes to get there, in frames that aren't slowed.
- player: with `false`, the player and their shots keep their speed.

```
void on_player_hit() {
	set_game_speed(0.3x, over=10f);
	wait(20f);                       // about a second
	set_game_speed(1x, over=30f);
}
```

> A `wait` counts slowed frames: `wait(60f)` lasts 2 seconds at half speed.
> The speed is normal again when the attack that changed it ends, or when its enemy is gone.
> The music isn't slowed, and dialogues aren't either.

See: wait, stop_time

# spawning

## spawn
Makes a new enemy or boss appear, and gives it back. It's on its own: it stays when the enemy that spawned it is gone.

- who: its class. The values of its fields and settings can be changed: `Fairy(hp=40)`.
- at: where it appears. Just over the top of the field is usual for fairies. A boss can do without, and comes from above.

```
spawn(Fairy, at=(60px, -16px));
spawn(Fairy(turn=0.5deg, hp=40), at=(324px, -16px));

Fairy friend = spawn(Fairy, at=(192px, -16px));
wait_until(!friend.is_alive);
```

> Up to 4 values given to it can be ones that change during the game.

See: summon, Enemy, Stage

## summon
Makes an enemy appear that belongs to this one, and gives it back. It's what familiars are: it disappears with the enemy that summoned it, which is its `This.parent`.

- who: its class, with the values that should change.
- at: where it appears. `This` is on the enemy itself.

```
Fairy left = summon(Fairy(hp=200), at=This + (-60px, 0px));
left.move_to((80px, 120px), 60f);
```

> When an attack is over, what it summoned goes away too.

See: spawn, This.parent, orbit_parent

## spawn_row
Makes several enemies appear in a row, one after the other or all at once.

- who: their class, with the values that should change.
- amount: how many.
- from: where the first one appears.
- to: where the last one does. The others are evenly spaced between.
- every: how long between two of them. They all come at once with 0, and the script waits if it's more.
- into: a list of enemies that can change, where each of them is added.

```
spawn_row(Fairy, 6, from=(40px, 60px), to=(344px, 60px), every=18f);
```

> The values in `who` are worked out again for each enemy, so a `random` gives each its own.

See: spawn, spawn_ring, summon_row

## spawn_ring
Makes several enemies appear in a circle.

- who: their class, with the values that should change.
- amount: how many.
- radius: how far from the middle.
- at: the middle of the circle. If it's not given, it's this enemy.
- start_angle: where the first one is on the circle.
- every: how long between two of them. They all come at once with 0, and the script waits if it's more.
- into: a list of enemies that can change, where each of them is added.

```
spawn_ring(Fairy(hp=60), 8, radius=70px, at=Field.center);
```

See: spawn, spawn_row, summon_ring

## summon_row
The same as `spawn_row`, with enemies that belong to this one, as with `summon`.

- who: their class, with the values that should change.
- amount: how many.
- from: where the first one appears.
- to: where the last one does. The others are evenly spaced between.
- every: how long between two of them. They all come at once with 0, and the script waits if it's more.
- into: a list of enemies that can change, where each of them is added.

```
Fairy[] guards;
summon_row(Fairy, 4, from=(60px, 80px), to=(324px, 80px), every=10f, into=guards);
```

See: summon, spawn_row, summon_ring

## summon_ring
The same as `spawn_ring`, with enemies that belong to this one, as with `summon`.

- who: their class, with the values that should change.
- amount: how many.
- radius: how far from the middle.
- at: the middle of the circle. If it's not given, it's this enemy.
- start_angle: where the first one is on the circle.
- every: how long between two of them. They all come at once with 0, and the script waits if it's more.
- into: a list of enemies that can change, where each of them is added.

```
Fairy[] guards;
summon_ring(Fairy, 6, radius=60px, into=guards);
wait_until(guards.length == 0);      // all shot down
```

See: summon, spawn_ring, summon_row

# enemies

## set_look
Changes what the enemy looks like, and its hitbox if `radius` is given.

- look: its new look, one of `Look`.
- radius: the radius of its hitbox. 0px can't be hit. If it's not given, it doesn't change.

```
set_look(Look.FAIRY_BIG);
set_look(Look.INVISIBLE, radius=0px);      // hides, and can't be shot
```

See: Look, setting.look

## set_drops
Changes the items the enemy drops when it's beaten.

- power_items: each makes the player's shots a little stronger.
- point_items: points, more when they're picked up high on the field.
- life_pieces: two make a life.

```
set_drops(power_items=5, point_items=8);
```

See: setting.power_items

## set_hp
Changes the enemy's HP at once. The health bar moves, but doesn't start over.

- hp: the new amount. In an attack of a boss, the attack's own HP.

```
if (This.hp < 500) { set_hp(This.hp + 200); }      // heals
```

See: This.hp, on_hp

## die
The enemy's HP falls to 0, as if it had been shot: its `on_death` runs, and it drops its items.

```
wait(10s);
die();
```

> The method stops there: nothing after it runs. The enemy's other methods have their turn of this frame.
> In `on_death`, or for an enemy without `hp`, it does nothing.
> In an attack of a boss, `end_attack()` is what you want.

See: disappear, on_death, end_attack

## disappear
The enemy is gone at once, with the ones it summoned: no `on_death`, no items.

```
move(Direction.UP, speed=3px);
wait(60f);
disappear();
```

See: die

# dialogue

## say
Says something in a speech bubble. In a `Dialogue` the line waits for the player to press shoot. Anywhere else (a stage, an attack, an enemy) it can't be passed and stops nothing: the script goes on at once, and the bubble goes away by itself after a few seconds.

- text: what is said, 140 letters at most. The lines are cut by themselves.
- face: the face on their portrait, if it's shown.
- time: how long the line stays. If it isn't given: in a dialogue, until shoot is pressed, and otherwise a time that goes with its length.
- offset: moves the bubble from its usual place, like `(20px, -10px)` for right and up. It never leaves the field.

```
on_hp(50%) {
	This.say("Now you've done it!");
}
```

> Who speaks goes before the dot: `Player`, `This.boss`, `This.parent`, `This` (or nothing), or an enemy kept in a variable: `left.say("...")`.
> The bubble follows them, and goes away if they do. If they aren't there, nothing is said.
> A new line takes the place of their last one.

See: Dialogue, show_portrait, Face

## show_portrait
Shows the portrait of a character: the player's on the left, the others' on the right, one at a time. Their bubbles are then next to it. The one who isn't speaking is darker.

- face: the face to start with. Each `say` can change it.

```
Player.show_portrait();
This.boss.show_portrait(face=Face.ANGRY);
```

> An enemy or a boss needs `portrait = Portrait.NAME;` in its class. The player's is in the character's file (`character/reimu.json`, `"portrait"`). Without one, nothing is shown and the bubbles stay on the field.

See: hide_portrait, setting.portrait, Portrait

## hide_portrait
Hides the portrait of a character. What they say next is in a bubble on the field.

See: show_portrait

## ask
Asks the player a question, with 2 to 4 answers. The arrows choose one and the shoot key takes it. It gives back the number of the answer: `0` for the first.

- question: what is asked.
- answers...: the answers, in order.

```
class Meeting : Dialogue {
	void main() {
		int answer = This.boss.ask("Will you fight?", "Yes", "No");
		if (answer == 1) { This.boss.say("A pity."); }
	}
}
```

> It goes in a `Dialogue`, where the game waits for the player.

See: say, Dialogue, go_to

# attacks

## end_attack
Ends the attack now, as if the boss had been shot down, and the next one starts. Nothing after it runs. A card the player hasn't failed is captured.

```
repeat 3 { run(Flower()); wait(60f); }
end_attack();
```

See: on_end, time_left

## fail_bonus
The player loses the bonus of this card, as if they had been hit. The card goes on.

```
on_time_left(10s) { fail_bonus(); }
```

See: setting.goal, complete_goal

## complete_goal
The goal of the card is reached: the bonus can be won. Only for a card with a `goal`.

```
class Daring : SpellCard {
	name = "Risk Sign \"Daring\"";
	goal = "Graze 100 bullets";

	void main() {
		start(This.watch());
		every 20f { Rice.fire_ring(24, random_angle(), speed=2px); }
	}

	void watch() {
		int first = Player.graze;
		wait_until(Player.graze - first >= 100);
		complete_goal();
	}
}
```

See: setting.goal, fail_bonus

# order

## start
Makes an enemy kept in a variable run one of its own methods, beside what it's already doing.

- what: the method, with its values: `left.start(attack(3))`.

```
Fairy left = summon(Fairy, at=This);
left.start(attack());
```

> The variable needs the enemy's class as its type: with `Enemy`, its methods aren't known.
> The variable of a class holds the classes that extend it too, and each runs its own version of the method.

See: start, Enemy

# enemy_values

## x
Where the enemy is across the field. 0px is the left side.

```
Enemy left = summon(Fairy, at=This);
if (left.x < 100px) { left.move_to(Field.center, 60f); }
```

See: enemy.y, Point

## y
Where the enemy is down the field. 0px is the top.

See: enemy.x, Point

## hp
The HP the enemy has left, 0 if it's gone. `left.set_hp(...)` changes it.

```
Enemy left = summon(Fairy(hp=100), at=This);
wait_until(left.hp < 50);
```

See: set_hp, enemy.is_alive

## is_alive
Whether the enemy is still there. It's the safe way to know: once it's gone, everything else about it reads 0.

```
Enemy left = summon(Fairy, at=This);
wait_until(!left.is_alive);
Rice.fire_ring(30, speed=2px);
```

See: null, wait_until

## is_moving
Whether the enemy is still on its way, with `move_to`, `move_along` or `move_randomly`.

```
Enemy left = summon(Fairy, at=This);
left.move_to((80px, 120px), 60f);
wait_until(!left.is_moving);
```

See: wait_for_move

## angle
The direction the enemy is going, without its gravity.

See: enemy.speed, This.angle

## speed
How far the enemy goes every frame, without its gravity.

```
Enemy left = summon(Fairy, at=This);
left.move(Direction.LEFT, speed=1px);
wait(30f);
left.set_speed(left.speed * 3);
```

See: enemy.angle, set_speed

## is_on_ground
Whether the enemy stands on something solid.

See: This.is_on_ground, setting.hits_walls

## age
How long the enemy has been there.

See: This.age
