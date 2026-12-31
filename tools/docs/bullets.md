# shots

## fire
Fires one bullet.

- angle: the direction it flies. `angle_to_player` aims at the player.
- speed: how far it goes every frame.

```
Rice.fire(angle_to_player, speed=3px);
Rice.fire(Direction.DOWN, 2px, at=This + (30px, 0px), color=Color.GREEN);
```

> Every way of firing also takes `at=`, a point to leave from instead of the enemy. `angle_to_player` written in the same call is then measured from there.
> They also take any setting of a bullet, for this shot only: `color=Color.RED`, `size=2x`, `bounces=1`.

See: fire_ring, fire_fan, Bullet

## fire_ring
Fires a full circle of bullets, evenly spread, all at the same speed.

- amount: how many bullets in the circle.
- start_angle: the direction of the first one. `random_angle()` makes each ring different, and `angle_to_player` makes sure one goes straight at the player.
- speed: how far they go every frame.

```
Orb.fire_ring(24, speed=2px);
Orb.fire_ring(16, random_angle(), speed=1.5px);
Orb.fire_ring(12, angle_to_player, speed=3px, color=Color.RED);
```

> To aim between two bullets, so that standing still is safe, start half a gap further: `angle_to_player + 180deg / 12`.
> It also takes `at=` and the settings of a bullet, like `fire`.

See: fire_layers, fire_fan, circle

## fire_fan
Fires bullets side by side in a fan.

- amount: how many bullets.
- angle: the direction of the middle of the fan.
- spread: how wide the whole fan is, from its first bullet to its last.
- speed: how far they go every frame.

```
Rice.fire_fan(5, angle_to_player, spread=40deg, speed=3px);
```

> With an odd amount, the middle bullet goes exactly at `angle`. With an even amount, it's a gap.
> It also takes `at=` and the settings of a bullet, like `fire`.

See: fire_ring, fire, mirrored

## fire_layers
Fires several rings at once in the same directions, each faster than the one before. They start together and spread into lines.

- amount: how many bullets in each ring.
- layers: how many rings.
- start_angle: the direction of the first bullet of each ring.
- slowest: the speed of the slowest ring.
- fastest: the speed of the fastest one. Those between are evenly spaced.

```
Rice.fire_layers(16, layers=4, start_angle=angle_to_player, slowest=1.5px, fastest=3px);
```

> It fires `amount` times `layers` bullets: 64 here.
> It also takes `at=` and the settings of a bullet, like `fire`.

See: fire_ring

## fire_polygon
Fires a polygon: a triangle, a square... It grows as it flies, and its sides stay straight.

- sides: how many sides. 3 is a triangle.
- per_side: how many bullets on each side.
- start_angle: the direction of one of its corners.
- speed: the speed of the corners, the fastest part.

```
Rice.fire_polygon(4, 8, speed=2px);                          // a square
Rice.fire_polygon(3, 10, angle_to_player, speed=2.5px);      // a corner of the triangle comes at the player
```

> It fires `sides` times `per_side` bullets.
> It also takes `at=` and the settings of a bullet, like `fire`.

See: fire_star, fire_ring, Curve

## fire_star
Fires a star, which grows as it flies.

- points: how many points it has.
- per_side: how many bullets on each of its sides. There are two sides for each point.
- start_angle: the direction of one of its points.
- speed: the speed of the points, the fastest part.
- inner: how far its inner corners are, as a part of its points. If it's not given, it's the usual star with 5 points. 0.8x is nearly round, 0.2x very sharp.

```
Orb.fire_star(5, 4, Direction.UP, speed=2px);
Orb.fire_star(8, 3, random_angle(), speed=2px, inner=0.6x);
```

> It fires 2 times `points` times `per_side` bullets: 40 for the first one.
> It also takes `at=` and the settings of a bullet, like `fire`.

See: fire_polygon, Curve

## fire_wall
Fires a wall: bullets side by side, all in the same direction, with a gap to go through if you want one.

- amount: how many bullets, the ones missing in the gap included.
- angle: the direction they all fly in. Down if it's not given.
- width: how wide the wall is. It's as wide as the field if it's not given. Its middle is where it's fired from.
- gap: how wide the gap is. 0px is no gap.
- gap_at: a point: the gap is in front of it, wherever the wall is. The middle of the wall if it's not given.
- speed: how far they go every frame.

```
Point top = (Field.center.x, 0px);
Orb.fire_wall(24, speed=2px, gap=60px, gap_at=(random(40px, 344px), 0px), at=top);
wait(60f);
Orb.fire_wall(28, Direction.RIGHT, width=448px, speed=2px, gap=70px, gap_at=Player, at=(0px, 224px));
```

> The gap is measured between the middles of the bullets: leave room for their size, and for the player to get there.
> It also takes `at=` and the settings of a bullet, like `fire`.

See: fire_fan, fire_along

## fire_along
Fires bullets placed along a curve, evenly. The points of the curve are measured from the enemy, or from `at=` if it's given.

- curve: a `Bezier`, or a class that extends `Curve`.
- amount: how many bullets on it.
- speed: how far they go every frame. With `Along.EXPAND`, it's the speed of the farthest one.
- direction: where they fly, one of `Along`: off the curve to its side, along it, away from the center...
- angle: added to that direction. With `Along.PARALLEL`, it's the direction itself.
- every: time between two bullets, to draw the curve little by little. 0 places them all at once.

```
Bezier drop = Bezier((0px, -40px), (-140px, 120px), (140px, 120px), (0px, -40px));
Orb.fire_along(drop, 40, speed=2px, direction=Along.EXPAND);
Orb.fire_along(drop, 40, speed=1px, direction=Along.PARALLEL, angle=90deg, every=2f);
Orb.fire_along(Rose(petals=7), 70, speed=1px, direction=Along.EXPAND);   // Rose extends Curve
```

> With `every`, the script waits until the curve is drawn.
> It also takes `at=` and the settings of a bullet, like `fire`.

See: Curve, Bezier, Along, move_along

## fire_beam
Fires a laser that stays attached to the enemy and follows it. It shows as a thin harmless line first, then widens and hurts.

- angle: the direction it points.
- length: how long it is.
- width: how wide it is once it's on.
- warning: how long the harmless line shows.
- duration: how long it stays on.
- spin: how much it turns every frame.
- grow_time: how long it takes to widen.
- fade_time: how long it takes to thin out at the end.

```
play_sound(Sound.LASER_LONG);
Ray.fire_beam(angle_to_player, length=500px, width=16px, warning=40f, duration=60f);
for (Angle a in circle(4)) {
	Ray.fire_beam(a, length=400px, width=10px, warning=60f, duration=3s, spin=0.3deg);
}
```

> It can't take `at=`, since it follows its enemy.
> Give at least 30 frames of `warning`: less is hard to see coming.
> If the enemy is gone, its beams stay where they were until they end.

See: Laser, fire_laser, fire_curved_laser

## fire_laser
Fires a straight laser that flies like a bullet.

- angle: the direction it flies and points.
- speed: how far it goes every frame.
- length: how long it is.
- width: how wide it is.

```
Ray.fire_laser(angle_to_player, speed=5px, length=80px, width=8px);
```

> It comes out of the enemy little by little, as long as it isn't all out.
> Its class can give it `acceleration`, `turn` and `bounces`. It folds where it bounces.
> It also takes `at=`.

See: Laser, fire_beam, fire_curved_laser

## fire_curved_laser
Fires a laser that bends as it flies, like a ribbon following its head.

- angle: the direction it starts in.
- speed: how far its head goes every frame.
- length: how long a trail it leaves, in time: 48f at most. At 4px a frame, 30f is a ribbon of 120px.
- curve: how much its head turns every frame.
- width: how wide it is. 0px is the usual width.

```
for (Angle a in circle(6)) {
	Ray.fire_curved_laser(a, speed=3px, length=40f, curve=0.8deg);
	Ray.fire_curved_laser(a, speed=3px, length=40f, curve=-0.8deg);
}
```

> It also takes `at=`, and the steps of its class: `curve` and `turn` in its `main` make waves.
> Its class can give it `acceleration`, `turn`, `gravity`, and `bounces` or `wraps`.

See: Laser, fire_laser, step.curve

# steps

## wait
The bullet keeps flying as it is for this long, before its next step.

- time: how long.

```
class Late : Bullet {
	shape = Shape.RICE;
	color = Color.BLUE;
	void main() {
		wait(40f);
		turn(90deg);
	}
}
```

See: step.set_speed, Bullet

## accelerate
Changes the bullet's speed a little every frame, for a while. The next step starts when it's done.

- by: how much speed it gains every frame. Negative slows it down.
- time: how long.

```
accelerate(-0.05px, 40f);      // loses 2px of speed
accelerate(0.1px, 30f);        // then gains 3px
```

> The speed never goes under 0: the bullet stops.

See: step.set_speed, setting.acceleration

## curve
Turns the bullet a little every frame, for a while. It flies an arc.

- turn: how much it turns every frame. Positive is clockwise.
- time: how long.

```
curve(2deg, 90f);        // a half circle
curve(-2deg, 90f);       // and one the other way
```

See: step.turn, setting.turn

## set_speed
Changes the bullet's speed at once.

- speed: the new speed.
- wait: how long to fly like this before the next step.

```
set_speed(0px, wait=30f);      // stops for half a second
set_speed(4px);                // and leaves
```

See: step.accelerate

## turn
Turns the bullet at once.

- by: how much. Positive is clockwise.
- wait: how long to fly like this before the next step.

```
repeat 4 {
	turn(90deg, wait=20f);      // a square
}
```

See: step.set_angle, step.curve

## set_angle
Points the bullet in this direction at once, wherever it was going.

- angle: the new direction.
- wait: how long to fly like this before the next step.

```
set_angle(Direction.DOWN, wait=20f);      // they all fall
```

See: step.turn, step.aim_at_player

## aim_at_player
Points the bullet at the player at once. It's aimed at where the player is now, and doesn't follow them after that.

- speed: its new speed. 0px keeps the one it has.
- wait: how long to fly like this before the next step.

```
wait(30f);
set_speed(0px, wait=20f);
aim_at_player(speed=4px);
```

See: step.home, angle_to_player

## set_look
Turns the bullet into another one: its image, color and hitbox size change. How it flies doesn't.

- shape: what it becomes.
- color: its new color.
- wait: how long to wait before the next step.

```
set_look(Shape.KNIFE, Color.RED);
```

See: Shape, Color

## burst
The bullet runs its class's `on_burst`, and disappears. It's how a bullet becomes others.

- value: a number for `on_burst`, where it's `This.value`.

```
class Seed : Bullet {
	shape = Shape.BIG_ORB;
	color = Color.PURPLE;
	void main() {
		wait(60f);
		burst(value=8);
	}
	void on_burst() {
		Rice.fire_ring(This.value, speed=2px);
	}
}
```

> The class needs an `on_burst`.

See: on_burst, step.burst_repeatedly, setting.burst_near_player

## vanish
The bullet disappears, with nothing else.

```
class Spark : Bullet {
	shape = Shape.SMALL_ORB;
	color = Color.YELLOW;
	void main() {
		wait(30f);
		resize(0.2x, 15f);
		vanish();
	}
}
```

> It's for a class without an `on_burst`. With one, use `burst`.

See: step.burst, setting.trail, group.clear

## burst_repeatedly
The bullet runs its `on_burst` now and then again and again, but stays and keeps flying. Good for trails.

- time: how long it goes on.
- every: time between two bursts.
- value: a number for `on_burst`, where it's `This.value`.

```
class Comet : Bullet {
	shape = Shape.BIG_STAR;
	color = Color.CYAN;
	void main() {
		burst_repeatedly(120f, every=6f);
	}
	void on_burst() {
		Rice.fire(random_angle(), speed=0.5px);
	}
}
```

> Count the bullets: 20 comets with a burst every 6 frames is 200 new bullets a second.

See: step.burst, on_burst

## home
Turns the bullet toward the player every frame, for a while.

- turn: the most it can turn in a frame. Small values make wide turns that can be dodged.
- time: how long it follows.

```
home(1.5deg, 90f);
```

See: step.aim_at_player

## resize
Grows or shrinks the bullet little by little, hitbox included.

- size: the size to reach. 1x is normal.
- time: how long it takes.

```
resize(2x, 30f);
```

See: setting.size, setting.final_size

## fade
Makes the bullet see-through or solid little by little.

- opacity: what to reach: 0 is invisible, 1x solid.
- time: how long it takes.

```
fade(0.2x, 40f);
wait(30f);
fade(1x, 10f);
```

> An invisible bullet still hits. Bring it back before it matters.

See: setting.opacity, step.set_ghost

## set_ghost
Makes the bullet a ghost, or solid again. A ghost is see-through and can't hit, be grazed or be shot down. It flies, turns and bounces as usual.

- on: `false` for solid again.
- over: how long the change takes, 511 frames at most. 0 is at once.

```
class Phantom : Bullet {
	shape = Shape.RICE;
	color = Color.PURPLE;
	ghost = true;
	void main() {
		wait(60f);
		set_ghost(false, over=20f);
	}
}
```

All of them at once: `Phantom.all.set_ghost(true)`.

> It's harmless as soon as it starts becoming a ghost. Becoming solid, it only hits once the change is over.
> Bombs and `clear_bullets` remove ghosts too.

See: setting.ghost, step.fade

## move_along
Flies along a curve, from where the bullet is, then goes on straight as before. The curve is turned with the bullet: what goes right in the curve goes ahead of the bullet.

- curve: a `Curve` class with its values, or a `Bezier`.
- time: how long it takes to go through all of it, at an even speed.

```
move_along(Rose(), 2s);
wait(20f);
move_along(Bezier((0px, 0px), (40px, 60px), (80px, 60px), (120px, 0px)), 60f);
```

> Only the form of the curve counts, not where it starts: the bullet never jumps.
> For a path that moves ahead, like a wave, let `get_point` go right as `t` grows: `return (t / 1deg * 0.5px, sin(t * 2, 20px));`.
> Its direction and speed don't change during the curve. They're used again after it.
> In `mirrored`, the curve is flipped too.
> Bullets can follow 64 different curves at the same time, and lasers can't follow one.

See: Curve, Bezier, fire_along, move_to

# groups

## attract
Bends the flight of every bullet of this class toward a point, like gravity, or away from it.

- strength: how much speed they gain each frame. 0.02px is light, 0.1px strong. Less than 0 pushes them away.
- radius: how far it reaches. 0 is the whole field.
- time: how long it lasts. 0 is until the attack ends.
- at: the point they're pulled to. If it's not given, it's the enemy, as it moves.

```
Rice.fire_ring(30, random_angle(), speed=2px);
Rice.all.attract(0.04px, time=3s, at=(Field.center.x, 300px));
```

> Bullets fired later are pulled too, as long as it lasts.
> Lasers aren't, nor are bullets in orbit.

See: attract_bullets, setting.gravity

## place_zone
Makes a zone on the field that changes the bullets of this class when they're in it.

- radius: how far it goes around its middle, for a circle.
- size: its width and height, to make it a box instead: `size=(200px, 40px)`.
- time: how long it stays. 0 is until the attack ends.
- speed: how fast bullets fly inside: `0.5x` is half their speed, `0x` stops them, `2x` is twice. They get their own speed back when they leave.
- color: the color they take in it, and keep. If it's not given, they keep theirs.
- burst: `true` bursts them as they enter: they run their `on_burst`, or are just gone if they have none.
- visible: `false` hides it.
- at: its middle. If it's not given, it stays on the enemy as it moves.

```
Orb.all.place_zone(radius=70px, speed=0.4x, time=5s, at=Field.center);
```

> Bullets fired later are changed too, as long as it's there. Lasers aren't.

See: place_zone, clear_zones

## clear
Removes the bullets of this class from the field, or from a part of it, and gives how many it removed.

- fade: how long they take to fade out, growing a little. 0 removes them at once. `Speed.FAST`, `Speed.NORMAL` and `Speed.SLOW` are usual times.
- radius: only those in a circle this big.
- size: only those in a box this wide and high. With neither, the whole field.
- angle: how much the box is turned around its middle.
- at: the middle of the circle or the box.

```
Orb.all.clear(fade=Speed.NORMAL);
Orb.all.clear(radius=60px, at=This);
```

> A bullet that's fading can't hit anymore.

See: clear_bullets, all

## freeze
Stops every bullet of this class where it is, for a while. Then they go on as before.

- time: how long.

```
Knife.fire_ring(32, speed=3px);
wait(40f);
Knife.all.freeze(60f);
```

> A bullet that's stopped still hits.

See: freeze_bullets, stop_time, all

# event_orders

## disappear
Removes the bullet, which fades out. In an event of a Bullet class: `This` is its own bullet, and in `on_touch` `other` is the one it touched.

- fade: how long it takes to fade. It can't hit anything meanwhile.

```
void on_touch(Bullet other) {
	other.disappear(fade=20f);
}
```

See: on_touch, on_bounce

## set_angle
Gives the bullet another direction, from where it is.

- angle: the direction.

```
void on_touch(Bullet other) {
	This.set_angle(angle_to(other) + 180deg);
	other.set_angle(angle_to(other));
}
```

See: on_touch, do.set_speed

## set_speed
Gives the bullet another speed.

- speed: how far it goes every frame.

```
class Spring : Bullet {
	shape = Shape.ORB;
	color = Color.GREEN;
	bounces = 4;

	void on_bounce() { This.set_speed(This.speed * 1.2x); }
}
```

> Not in `on_burst` or `on_death`: the bullet is already gone.

See: on_touch, do.set_angle

# laser

## turn
Turns the laser by an angle, at once or little by little.

- by: how much, negative for the other way. More than 360deg is several turns.
- over: how long it takes. 0 is at once.

```
Laser beam = Ray.fire_beam(Direction.DOWN, length=400px, width=10px, warning=40f, duration=3s);
wait(40f);
beam.turn(90deg, over=60f);
wait(60f);
beam.turn(-90deg, over=60f);
```

> Giving another `turn`, `set_angle` or `aim_at` before the end replaces this one.
> Its `spin` is added to it.

See: laser.set_angle, laser.set_spin

## set_angle
Turns the laser to an angle, the short way around.

- angle: the direction it points in the end.
- over: how long it takes. 0 is at once.

```
Laser beam = Ray.fire_beam(Direction.DOWN, length=400px, width=10px, warning=40f, duration=3s);
beam.set_angle(Direction.LEFT, over=1s);
```

See: laser.turn, laser.aim_at

## aim_at
Turns the laser toward a point, the short way around.

- target: where it points: `Player`, an enemy, a place of the field.
- over: how long it takes. 0 is at once.

```
// A line that follows the player, then stops and turns on
Laser beam = Ray.fire_beam(angle_to_player, length=500px, width=10px, warning=90f, duration=30f);
repeat 6 {
	beam.aim_at(Player, over=10f);
	wait(10f);
}
```

> It goes where the target is now: if it moves, aim again.

See: laser.set_angle, angle_to

## move_to
Moves the point a beam starts from. It stops following its enemy.

- to: where it goes.
- over: how long it takes. 0 is at once.

```
// A wall of light that crosses the field
Laser wall = Ray.fire_beam(Direction.DOWN, length=448px, width=12px, warning=40f, duration=4s, at=(0px, 0px));
wait(40f);
wall.move_to((384px, 0px), over=4s);
```

> For beams only: the lasers that fly go on their own way.

See: fire_beam

## set_spin
Changes how much the laser turns every frame: the `spin` of a beam, the `curve` of a curved laser.

- spin: 0deg stops it.

```
Laser beam = Ray.fire_beam(0deg, length=300px, width=10px, warning=40f, duration=4s, spin=1deg);
wait(2s);
beam.set_spin(-1deg);      // back the other way
```

See: laser.turn, fire_beam, fire_curved_laser

## set_speed
Changes the speed of a laser that flies. A beam has none.

- speed: how far it goes every frame.

```
Laser arrow = Ray.fire_laser(angle_to_player, speed=1px, length=80px, width=8px);
wait(1s);
arrow.set_speed(6px);
```

See: fire_laser

## set_color
Changes its color.

- color: the new one.

```
Laser beam = Ray.fire_beam(Direction.DOWN, length=400px, width=10px, warning=40f, duration=3s);
wait(1s);
beam.set_color(Color.CYAN);
```

See: Color

## resize
Changes its width, as a part of the one it was fired with.

- size: 2x is twice as wide, 0.5x half.
- over: how long it takes. 0 is at once.

```
Laser beam = Ray.fire_beam(Direction.DOWN, length=400px, width=10px, warning=40f, duration=3s);
wait(80f);
beam.resize(3x, over=30f);
```

> It hits as wide as it looks.

## fade
Changes how solid the laser looks.

- opacity: 0 is invisible, 1x solid.
- over: how long it takes. 0 is at once.

```
Laser beam = Ray.fire_beam(Direction.DOWN, length=400px, width=10px, warning=40f, duration=3s);
beam.fade(0.4x, over=30f);
```

> It hurts all the same: to take it away, use `end`. To make it harmless, `set_ghost`.

See: laser.end, laser.set_ghost

## set_ghost
Makes the laser a ghost, or solid again. A ghost is see-through and doesn't hurt. It moves and turns as usual.

- on: `false` for solid again.
- over: how long the change takes, 511 frames at most. 0 is at once.

```
Laser beam = Ray.fire_beam(Direction.DOWN, length=400px, width=10px, warning=40f, duration=5s);
wait(100f);
beam.set_ghost(true, over=10f);
wait(60f);
beam.set_ghost(false, over=30f);
```

> Becoming solid, it only hurts once the change is over.

See: laser.fade, setting.ghost

## freeze
Stops the laser as it is for a while: it stops moving, turning, and getting older.

- time: how long.

```
Laser arrow = Ray.fire_laser(angle_to_player, speed=4px, length=80px, width=8px);
wait(30f);
arrow.freeze(1s);
```

> It still hurts.

See: freeze_bullets

## burst
Ends the laser and runs the `on_burst` of its class, there.

- value: the `This.value` that `on_burst` gets.

```
class Fuse : Bullet {
	shape = Shape.LASER;
	color = Color.RED;
	void on_burst() {
		Rice.fire_ring(16, speed=2px);
	}
}

class Fireworks : NonSpell {
	void main() {
		Laser fuse = Fuse.fire_laser(Direction.DOWN, speed=3px, length=60px, width=8px);
		wait(1s);
		fuse.burst();
	}
}
```

See: on_burst, laser.end

## end
Ends the laser. A beam thins out as it usually does, and no longer hurts. A warning line or a laser that flies is gone at once.

```
Laser beam = Ray.fire_beam(angle_to_player, length=500px, width=12px, warning=40f, duration=10s);
wait_until(This.hp < 1000);
beam.end();
```

See: laser.is_alive, laser.is_on

# laser_values

## x
Where it is, across the field: the point a beam starts from, or the head of a laser that flies.

See: laser.y, laser.tip

## y
Where it is, down the field.

See: laser.x, laser.tip

## tip
Its front, a point: the far end of a beam, or the head of a laser that flies. `beam.tip.x` and `beam.tip.y` work too.

```
Laser beam = Ray.fire_beam(Direction.DOWN, length=400px, width=10px, warning=40f, duration=3s);
wait(40f);
repeat 10 {
	Rice.fire_ring(6, speed=1px, at=beam.tip);
	wait(10f);
}
```

See: laser.x

## angle
The direction it points right now.

See: laser.set_angle

## is_alive
Whether it's still there, its warning and its end included.

See: laser.is_on, laser.end

## is_on
Whether it hurts: false while it's a warning line, and once it thins out.

```
Laser beam = Ray.fire_beam(Direction.DOWN, length=400px, width=10px, warning=40f, duration=3s);
wait_until(beam.is_on);
play_sound(Sound.LASER_LONG);
```

See: laser.is_alive

# bullets

## clear_bullets
Removes every bullet and laser of the enemies, or the bullets in a part of the field, and gives how many bullets it removed.

- fade: how long they take to fade out, growing a little. 0 removes them at once.
- radius: only those in a circle this big.
- size: only those in a box this wide and high. With neither, the whole field.
- angle: how much the box is turned around its middle.
- at: the middle of the circle or the box.

A bullet is in it when its middle is. Lasers are only removed with the whole field.

```
clear_bullets(fade=Speed.NORMAL);
int taken = clear_bullets(size=(120px, 80px), angle=30deg, at=Player);   // a photo
```

> It's done by itself at the end of each attack of a boss.

See: group.clear, freeze_bullets

## freeze_bullets
Stops every bullet and laser where it is, for a while. Then they go on as before. Enemies and the player still move.

- time: how long.

```
freeze_bullets(1s);
```

> To stop everything, the player included, use `stop_time`.

See: group.freeze, stop_time

## attract_bullets
Bends the flight of every bullet on the field toward a point, like gravity, or away from it. For one class only: `Rice.all.attract`.

- strength: how much speed they gain each frame. 0.02px is light, 0.1px strong. Less than 0 pushes them away.
- radius: how far it reaches. 0 is the whole field.
- time: how long it lasts. 0 is until the attack ends.
- at: the point they're pulled to. If it's not given, it's the enemy, as it moves.

```
attract_bullets(0.03px, time=4s);                  // toward this enemy
attract_bullets(-0.1px, radius=80px, time=1s, at=Player);   // a shield around a place
```

> `at=Player` is where the player is now: it doesn't follow them.
> Bullets keep the speed they gained when it's over.
> Lasers aren't pulled, nor are bullets in orbit.

See: group.attract, place_zone, setting.gravity

## place_zone
Makes a zone, a circle or a box, that changes the bullets in it: slower or faster, another color, or burst. For one class only: `Orb.all.place_zone`.

- radius: how far it goes around its middle, for a circle.
- size: its width and height, to make it a box instead: `size=(200px, 40px)`.
- time: how long it stays. 0 is until the attack ends.
- speed: how fast bullets fly inside: `0.5x` is half their speed, `0x` stops them, `2x` is twice. They get their own speed back when they leave.
- color: the color they take in it, and keep. If it's not given, they keep theirs.
- burst: `true` bursts them as they enter: they run their `on_burst`, or are just gone if they have none.
- visible: `false` hides it.
- at: its middle. If it's not given, it stays on the enemy as it moves.

```
place_zone(radius=80px, speed=0.5x, color=Color.BLUE, time=6s, at=Field.center);   // thick water
place_zone(size=(Field.width, 12px), burst=true, at=(Field.center.x, 400px));      // a floor that breaks them
```

> Lasers go through it unchanged.
> Where two zones overlap, both count: `0.5x` in `0.5x` is a quarter of the speed.
> Every zone is gone when the attack ends. 64 zones, attractions and warnings can be there at once.

See: group.place_zone, clear_zones, attract_bullets

## clear_zones
Removes every zone, attraction and warning before their time.

```
place_zone(radius=60px, speed=0.5x);
wait(3s);
clear_zones();
```

See: place_zone, attract_bullets, show_warning

## show_warning
Shows a red circle or box that blinks, so the player leaves before something dangerous comes there. It does nothing else.

- time: how long it shows. Make the danger come when it ends.
- radius: how far it goes around its middle, for a circle.
- size: its width and height, to make it a box instead.
- at: its middle. If it's not given, it stays on the enemy as it moves.

```
Point target = Player;
show_warning(40f, radius=50px, at=target);
wait(40f);
Orb.fire_ring(30, random_angle(), speed=3px, at=target);
```

See: show_warning_line, fire_beam

## show_warning_line
Shows a red line that blinks, where something is about to go through.

- angle: its direction.
- time: how long it shows.
- length: how long it is. The usual one leaves the field.
- width: how thick it is.
- at: where it starts. If it's not given, it stays on the enemy as it moves.

```
Angle aim = angle_to_player;
show_warning_line(aim, 40f, width=20px);
wait(40f);
Orb.fire_layers(1, 8, aim, slowest=4px, fastest=8px);
```

> A beam has its own warning already: `warning=` in `fire_beam`.

See: show_warning, fire_beam

# settings

## shape
What the bullet is: its image, and the size of its hitbox. One of `Shape`.

Every bullet class needs one, its own or its parent's.

```
shape = Shape.RICE;
```

See: Shape, setting.hitbox

## color
The bullet's color, one of `Color`. Every bullet class needs one.

```
color = Color.CYAN;
```

> To change it for one shot: `Rice.fire(0deg, 2px, color=Color.RED)`.

See: Color

## rotation
How the bullet's image turns, one of `Rotation`. `AIMED`, if it's not given, follows its direction: right for knives and rice. Stars usually `SPIN`.

```
rotation = Rotation.SPIN;
rotation_angle = 4deg;
```

See: Rotation, setting.rotation_angle

## rotation_angle
A number for `rotation`: with `Rotation.FIXED` the angle the image keeps, with `SPIN` and `SPIN_REVERSE` how much it turns every frame.

See: setting.rotation

## hitbox
The radius of the part of the bullet that hurts. 0, if it's not given, is the shape's own, which is right most of the time.

```
hitbox = 3px;
```

> The player's hitbox is a circle of 2.3px. A bullet hits when the two circles touch.
> F11 in the card tester shows every hitbox.

See: setting.shape, setting.size

## start_distance
The bullet appears this far from where it's fired, in its direction. A ring then starts as a circle instead of a point.

```
start_distance = 24px;
```

> Useful to keep a big enemy from hiding the bullets as they appear.

See: fire_ring

## start_delay
How long the bullet stays still where it appears, before it starts flying and doing its `main`.

```
start_delay = 30f;
```

See: setting.spawn_time

## acceleration
Speed added every frame, from the start. Negative slows down, to a stop. For an enemy or another entity, it starts with `move`.

```
acceleration = 0.03px;      // leaves slowly, arrives fast
```

See: setting.acceleration_time, step.accelerate

## acceleration_time
How long `acceleration` lasts. 0, if it's not given, is forever.

```
acceleration = -0.05px;
acceleration_time = 40f;       // loses 2px of speed, then keeps what's left
```

See: setting.acceleration

## turn
How much it turns every frame, from the start: it flies in a curve. For an enemy or another entity, it starts with `move`.

```
turn = 0.5deg;
turn_time = 60f;
```

See: setting.turn_time, step.curve

## turn_time
How long `turn` lasts. 0, if it's not given, is forever: the bullet flies in circles.

See: setting.turn

## gravity
Pulls a bullet, a player's shot, an enemy or another entity every frame, toward `gravity_angle`. What was fired up slows down, stops, and falls.

```
gravity = 0.05px;
```

> Usual values are small, from 0.02px to 0.1px: it adds up every frame.
> A straight laser (`fire_laser`) and a beam can't fall. A curved one can.
> An enemy on a path (`move_to`, `orbit`) doesn't fall until the end of it.

See: setting.gravity_angle

## gravity_angle
Where `gravity` pulls. It's down if it's not given.

```
gravity = 0.03px;
gravity_angle = Direction.LEFT;      // wind
```

See: setting.gravity

## bounces
How many times it bounces off the sides of the field given in `walls`, `FOREVER` for no end. After that it leaves the field as usual.

```
bounces = 1;
walls = Wall.SIDES;
```

> `on_bounce` runs each time.
> A straight laser (`fire_laser`) folds at the side: its head leaves in the new direction, and its body follows through the corner. A beam can't bounce.
> A bullet bounces with its middle, or with the edge of its picture (`bounce_from`); an enemy or another entity with its edge (its `radius`). With `hits_walls`, those bounce off walls too.

See: setting.bounce_from, setting.walls, on_bounce, setting.wraps

## bounce_from
What part of a bullet bounces off the sides of the field. With `BounceFrom.CENTER`, which it has without it, it turns when its middle gets there: half of it goes out. With `BounceFrom.EDGE` it turns when the edge of its picture does, and stays inside.

```
shape = Shape.HUGE_ORB;
bounces = 3;
bounce_from = BounceFrom.EDGE;
```

> It follows `size`. A long bullet, like a knife, counts half of its length on every side: it turns a little early when it isn't straight at the wall.
> One fired nearer to a side than its edge bounces only if it goes toward it.
> A laser always bounces with its tip.

See: setting.bounces, BounceFrom

## wraps
How many times it, when it leaves by one side of the field, comes back from the opposite one. `walls` says which sides.

```
wraps = 1;
walls = Wall.SIDES;
```

> It's this or `bounces`, not both.

See: setting.bounces, setting.walls

## walls
The sides of the field that `bounces` and `wraps` are about, one of `Wall`. All of them if it's not given.

See: Wall, setting.bounces

## hits_walls
Whether walls, maps and solid entities stop this enemy or entity. With `gravity`, it lands on them; with `bounces`, it bounces off them. Without it, it goes through.

```
gravity = 0.15px;
hits_walls = true;
```

> On a path (`move_to`, `move_along`, `orbit`), it goes through all the same.

See: place_wall, This.is_on_ground, setting.solid_size, setting.bounces

## random_turn
Each bullet leaves up to this much off its direction, on one side or the other, at random.

```
random_turn = 5deg;
```

See: setting.random_speed

## random_speed
Each bullet is up to this much slower or faster, at random. With `random_turn`, a ring becomes a cloud.

```
random_turn = 180deg;
random_speed = 0.8px;
```

See: setting.random_turn

## orbit_spin
The bullet circles instead of flying straight, turning this much every frame around `orbit_around`. Its speed then widens the circle.

```
orbit_spin = 2deg;
orbit_around = Around.ENEMY;
start_distance = 40px;
```

> With a speed of 0px the circle keeps its size.

See: setting.orbit_around

## orbit_around
What `orbit_spin` circles around, one of `Around`: the point it was fired from, the enemy as it moves, or, in an `on_burst`, the bullet that burst.

See: Around, setting.orbit_spin

## touch
What the bullet reacts to when it touches it, one of `Touch`: the enemies' lasers or their bullets. `reaction` says what it does then.

```
class Mirror : Bullet {
	shape = Shape.ORB;
	color = Color.WHITE;
	touch = Touch.LASERS;
	touch_class = Ray;
	reaction = Reaction.REFLECT;
}
```

See: setting.touch_class, setting.reaction, setting.touch_value

## touch_class
The bullet only reacts to bullets or lasers of this class.

See: setting.touch

## reaction
What the bullet does when it touches what `touch` says, one of `Reaction`: it bounces off, or it bursts.

See: setting.touch, on_burst

## touch_value
When touching something makes the bullet burst, the `This.value` its `on_burst` gets.

See: setting.reaction

## size
How big the bullet is, hitbox included. 1x is normal.

```
size = 1.5x;
```

See: setting.final_size, step.resize

## final_size
The bullet grows or shrinks from `size` to this, over `size_time`.

```
size = 0.5x;
final_size = 2x;
size_time = 60f;
```

See: setting.size, setting.size_time

## size_time
How long the bullet takes to go from `size` to `final_size`.

See: setting.final_size

## opacity
How solid the bullet looks when it's fired: 0 is invisible, 1x solid.

```
opacity = 0.4x;
```

> It hits just the same: don't hide what can hurt.

See: setting.final_opacity, step.fade

## final_opacity
The bullet fades from `opacity` to this, over `opacity_time`.

```
opacity = 0x;
final_opacity = 1x;
opacity_time = 30f;
```

See: setting.opacity, setting.opacity_time

## opacity_time
How long the bullet takes to go from `opacity` to `final_opacity`.

See: setting.final_opacity

## ghost
Fired as a ghost: see-through, it can't hit, be grazed or be shot down, until `set_ghost(false)`. For lasers too.

```
ghost = true;
```

> A ghost has no `spawn_time`: it's there at once.

See: step.set_ghost, laser.set_ghost

## spawn_time
The bullet shrinks in from twice its size over this time, and can't hit meanwhile. It flies as usual. `Speed.FAST`, `Speed.NORMAL` and `Speed.SLOW` are usual times.

```
spawn_time = Speed.FAST;
```

> It makes new bullets easier to notice, and protects a player who is right on the enemy.

See: Speed, setting.start_delay

## group
The `Group` the bullet goes into, to command it with the others later. Most often it's given when firing.

```
Group left;
Rice.fire_ring(12, speed=2px, group=left);
wait(30f);
left.freeze(60f);
```

See: Group

## burst_near_player
The bullet bursts by itself when the player comes this close, as with `burst()`. 0px, if it's not given, is never.

```
class Mine : Bullet {
	shape = Shape.BIG_STAR;
	color = Color.PINK;
	burst_near_player = 60px;
	void on_burst() {
		Rice.fire_ring(12, speed=1.5px);
	}
}
```

See: on_burst, step.burst

## Bullet.hp
The player can shoot the bullet down: it takes this much damage, then it's gone, and its `on_death` runs if it has one. If it's not given, shots go through the bullet.

```
class Egg : Bullet {
	shape = Shape.BIG_ORB;
	color = Color.YELLOW;
	hp = 30;

	void main() {
		wait(2s);
		burst();              // too late: it hatches
	}
	void on_burst() { Rice.fire_ring(24, speed=1.5px); }
	void on_death() { Rice.fire_ring(5, speed=1px); }
}
```

> A shot that hits a bullet doesn't go further, unless it has a `pierce_interval`: bullets with HP can be a shield.
> Homing shots don't look for bullets. Bombs clear them as any other, without `on_death`.
> A laser can't have any.

See: on_death, setting.burst_near_player

## trail
A `Bullet` class: the bullet leaves one of these behind it, again and again, as it flies.

```
class Comet : Bullet {
	shape = Shape.BIG_STAR;
	color = Color.CYAN;
	trail = Dust;
	trail_every = 5f;
}

class Dust : Bullet {
	shape = Shape.SMALL_ORB;
	color = Color.BLUE;
	void main() {
		wait(40f);
		vanish();      // or they'd stay there forever
	}
}
```

> What it leaves doesn't move, unless `trail_speed` or its own `main` says so.
> `trail = null;` takes it away, in a class that extends one with a trail.
> Count them: 20 comets that leave one every 5f, each lasting 40f, are 160 more bullets.
> It leaves nothing outside the field, or once the enemy that fired it is gone. A laser can't have one.

See: setting.trail_every, setting.trail_speed, step.vanish

## trail_every
How long between two bullets of the `trail`.

```
trail_every = 4f;
```

> The faster the bullet, the shorter it should be to look like a line.

See: setting.trail

## trail_angle
The direction the bullets of the `trail` fly in, from the direction of the one that leaves them: 180deg is backward, 90deg to its side.

See: setting.trail_speed

## trail_speed
The speed of the bullets of the `trail`. 0px, if it's not given: they stay where they're left.

```
trail_angle = 180deg;
trail_speed = 0.5px;
```

See: setting.trail_angle

## look
What the enemy looks like, one of `Look`. If it's not given, a boss is `FAIRY_BIG`, any other enemy `FAIRY_BLUE`.

```
look = Look.FAIRY_RED;
```

See: Look, set_look, setting.radius

## portrait
The portrait of this enemy or boss in a dialogue, one of `Portrait`.

```text
portrait = Portrait.CLOCKMAKER;
```

See: show_portrait, Portrait

## health_bar
Where the health bar of this enemy, boss or entity is, one of `HealthBar`. Without it, a boss has `TOP`, and an enemy or an entity `HIDDEN`.

```
class Crate : Entity {
	hp = 200;
	solid_size = (40px, 40px);
	health_bar = HealthBar.ABOVE;
}
```

> An entity has no HP unless you give it some, and without HP there's no bar.
> A boss shows no bar during a `TimeoutCard`: there's nothing to shoot down.

See: HealthBar, setting.bar_style, setting.hp

## bar_style
How the health bar of a boss shows where its next attacks start, when several share it. One of `BarStyle`. Without it, it's `COLORS`.

```
class Clockmaker : Boss {
	health_bar = HealthBar.AROUND;
	bar_style = BarStyle.NOTCHES;
	bars = [[Opening, SilverClockwork]];
}
```

See: BarStyle, setting.health_bar, bars

## next_attack
A setting of `BossTeam`: when its bosses go to their next attacks. With `NextAttack.ALL_DOWN`, which it has without it, the ones still fighting go on until they are all down, and no bullet is cleared before that. With `NextAttack.ONE_DOWN`, one boss down ends the attacks of all of them, and only its card gives a bonus.

```
class Sisters : BossTeam {
	bosses = [Clockmaker, Clockmaker];
	next_attack = NextAttack.ONE_DOWN;
}
```

See: BossTeam, NextAttack

## is_interactive
Whether a dialogue stops the game and waits for the shoot key. With `false` it plays over the game: nobody stops shooting, no key passes the lines, and each one goes away by itself, after `line_time` or a time that goes with its length.

```
class Chatter : Dialogue {
	is_interactive = false;

	void main() {
		This.boss.say("Is that all you've got?");
		This.boss.say("I haven't even started!");
	}
}
```

> `run(Chatter())` goes on when they're done talking, `start(Chatter())` at once.

See: Dialogue, setting.line_time, start

## line_time
How long each line of a dialogue stays before it goes by itself. If it isn't given, a line waits for the shoot key for as long as it takes (or, if the dialogue isn't interactive, for a time that goes with its length). A `say` with its own `time` keeps it.

```
line_time = 4s;
```

See: Dialogue, say, setting.is_interactive

## offset
Moves every bubble of a dialogue from its usual place: right and down, or left and up with negative lengths. A `say` with its own `offset` uses that one instead.

```
offset = (0px, 24px);
```

See: Dialogue, say

## radius
The radius of the enemy's hitbox, for the player's shots and for touching the player. If it's not given, it's 16px, whatever the look. 0px can't be hit at all.

```
radius = 20px;
```

See: setting.look

## hp
How much damage it takes before it's beaten. A card's is its own, even when it shares a health bar.

```
hp = 2500;
```

> At full power a player does a few hundred damage a second: 2000 to 3000 is a usual card.

See: This.hp, on_hp, set_hp

## time
How long the attack lasts at most. When it's over, so is the attack, and the card isn't captured (a `TimeoutCard` is).

```
time = 40s;
```

> It starts with the attack's `main`. During the second before, while the name is shown and the boss goes to its place, the timer stays full.

See: time_left, on_time_left

## position
Where the boss stands. In an attack, the boss goes there before it starts. If an attack doesn't give one, it's the boss's own.

```
position = (192px, 120px);
```

See: move_to, Field.center

## name
The name shown on the screen. For a card, it's usually written `Sign "Name"`.

```
name = "Petal Sign \"Spiral Garden\"";
```

> Between single quotes, the double ones need no `\`: `name = 'Petal Sign "Spiral Garden"';`.

See: SpellCard, Boss

## goal
What has to be done during the card to win its bonus, shown under its name. The card calls `complete_goal()` when it's done. Without a goal, shooting the boss down is enough.

See: complete_goal, fail_bonus

## label
The small line above a stage's title, like `"Stage 2"`. It can be left out.

See: show_title, setting.title

## title
The stage's title, for `show_title()`.

```
class MistyLake : Stage {
	title = "Misty Lake";
	void main() { show_title(); wait(5s); }
}
```

See: show_title, setting.label, setting.subtitle

## subtitle
The small line under a stage's title. It can be left out.

See: show_title, setting.title

## has_difficulty
Whether the stage changes with the difficulty. `false` is for an Extra stage: the menu doesn't ask for the difficulty, and keeps one best score.

```
class NightStorm : Stage {
	has_difficulty = false;
	full_power = true;
	void main() { wait(5s); }
}
```

> `difficulty` is `Difficulty.NORMAL` in a stage started from the menu without one.
> It has to be `true` or `false`: it's read before the stage starts.

See: difficulty, setting.full_power

## full_power
Whether the player starts the stage at full power. It's `false` if it's not given: they start with their character's own.

> Only for the stage the game starts with: `go_to` keeps the power the player has.
> It has to be `true` or `false`: it's read before the stage starts.

See: Player.power, setting.has_difficulty

## solid_size
The width and height of an entity or an enemy the player can't walk through, around its middle. Without it, it isn't solid.

> It isn't what the entity itself bumps into: that's `hits_walls`.

See: set_solid, setting.hits_walls, Entity

## tile
How wide and high a letter of the map is.

See: Map

## wall
How the `#` of the map look, one of `Surface`. Without it, plain blocks.

See: Map, Surface

## bullets
What the walls of the map do to the enemies' bullets, one of `WallEffect`.

See: Map, WallEffect

## power_items
How many power items it drops when it's beaten. Each makes the player's shots a little stronger.

See: set_drops

## point_items
How many point items it drops when it's beaten. They're worth more when they're picked up high on the field.

See: set_drops

## life_pieces
How many life pieces it drops when it's beaten. Two make a life, so keep them rare.

```
life_pieces = 1;
```

See: set_drops

## sprite
What the shot looks like: one of the sprites named in the character's JSON file.

```
sprite = Sprite.NEEDLE;
```

See: Sprite

## damage
How much HP the shot takes from what it hits.

```
damage = 2;
```

See: setting.pierce_interval

## homing_delay
The shot flies straight for this long, then turns toward the nearest enemy. If it's not given, it always flies straight.

```
homing_delay = 6f;
```

See: setting.homing_ease, setting.homing_turn

## homing_ease
How gently a homing shot turns: every frame it does 1 over this of the turn it still has to do. 1 aims at once, 6 (if it's not given) curves.

See: setting.homing_turn, setting.homing_ramp_time

## homing_turn
The most a homing shot can turn in one frame.

See: setting.homing_growth

## homing_growth
How much `homing_turn` grows every frame, so the shot aims better and better.

See: setting.homing_turn

## homing_ramp_time
`homing_ease` falls by 1 every time this long goes by, so a shot that misses never circles its target.

See: setting.homing_ease

## max_speed
Where `acceleration` stops, for a player's shot, an enemy or another entity. 0px, if it's not given, is no limit.

See: setting.acceleration

## pierce_interval
The shot goes through enemies instead of disappearing, and hits at most once every this long. 0, if it's not given: it's gone on its first hit.

```
pierce_interval = 6f;
```

See: setting.damage

## clear_radius
For the shots of a bomb: they clear the enemies' bullets this close as they fly.

```
clear_radius = 36px;
```

See: bomb.clear_bullets

## explosion_radius
The shot doesn't hurt what it touches, but explodes, and hurts every enemy this close. A bomb's shots also clear the bullets there, and the ones left when the bomb is over explode then.

```
explosion_radius = 72px;
damage = 24;
```

See: setting.explosion_distance

## explosion_distance
How close to the center of an enemy the shot explodes.

See: setting.explosion_radius

## beam_time
Makes the shot a beam, for this long: it stays on the player or the option it's fired from, and goes to the edge of the field, or to the first wall. It hurts everything in it, once every `pierce_interval` (every frame, if it's not given).

```
beam_time = 2s;
pierce_interval = 4f;
```

> Its sprite's middle is stretched along the beam. Its `speed` does nothing (write 0px), nor do homing, bounces and the other ways to move.
> A shot type's beams stop when the shot button is released. A bomb's go through walls, and with `clear_radius` they clear the bullets all along them.

See: setting.pierce_interval, setting.clear_radius

## duration
How long the bomb lasts. Then its shots vanish, and its `on_end` runs.

```
duration = 3s;
```

See: setting.invincibility, on_end

## invincibility
How long the player can't be hit, from the start of the bomb. Usually a little more than its `duration`.

```
invincibility = 4s;
```

See: bomb.protect_player

## player_speed
The player's speed while the bomb lasts: `0.5x` is half as fast. As usual, if it's not given.

```
player_speed = 0.3x;
```

See: setting.duration

## PlayerShot.hitbox
The radius of the part of the shot that hits enemies. 0, if it's not given, is the sprite's own, from the character's JSON file.

See: Sprite

## PlayerShot.acceleration
Speed added every frame. A homing shot only speeds up while it chases an enemy, and waits when there's none.

```
acceleration = 0.07px;
max_speed = 8px;
```

See: setting.max_speed

## Bomb.name
The bomb's name. It's for you: nothing shows it on the screen yet.

See: Bomb

## start
What `t` starts from in a `Curve`'s `get_point`.

```
Orb.fire_along(Rose(start=180deg, end=360deg), 30, speed=1px);   // half of it
```

## end
What `t` goes up to in a `Curve`'s `get_point`: `360deg`, a full turn, if it isn't given. A spiral needs more than one.

```
class Coil : Curve {
	end = 1080deg;   // three turns

	Point get_point(Angle t) {
		Length r = t / 1deg * 0.1px;
		return (cos(t, r), sin(t, r));
	}
}
```
