// The bullet and laser loops in C++, bit for bit like GDScript

#include "bullet_core.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/string_name.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/color.hpp>
#include <godot_cpp/variant/vector2.hpp>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <unordered_map>
#include <vector>

using namespace godot;

typedef int64_t i64;

// ---------------------------------------------------------------------------
// Constants, read from BulletManager.CORE_CONSTANTS (same order)
// ---------------------------------------------------------------------------
enum ConstantIndex {
	C_MAX_BULLETS, C_ANGLE_UNIT, C_ANGLE_MASK, C_QUARTER_TURN, C_TRIG_SCALE,
	C_FIELD_WIDTH, C_FIELD_HEIGHT, C_DESPAWN_MARGIN,
	C_NORMAL_SCALE, C_OPAQUE, C_GRAVITY_SHIFT, C_MAX_STEPS, C_STEP_SIZE, C_MAX_GROUPS,
	C_WALL_LEFT, C_WALL_RIGHT, C_WALL_TOP, C_WALL_BOTTOM,
	C_WM_BOUNCE, C_WM_WRAP,
	C_OM_NONE, C_OM_FOLLOW, C_OM_FOLLOW_BULLET,
	C_S_ACCEL, C_S_CURVE, C_S_SPEED, C_S_TURN, C_S_ANGLE, C_S_AIM, C_S_LOOK, C_S_EMIT,
	C_S_POP, C_S_HOME, C_S_SIZE, C_S_FADE,
	C_T_LASERS, C_R_BURST,
	C_L_MAX, C_L_MAX_POINTS, C_LK_FIXED, C_LK_SHOT, C_LK_CURVE,
	C_ROT_FIXED, C_ROT_AIMED, C_ROT_SPIN, C_ROT_SPIN_R,
	C_ATAN_SIZE, C_COLOR_COUNT, C_UNIT,
	// spawn_many: the configuration row layout (BulletState.CFG_*) and a few values
	C_CFG_TYPE, C_CFG_COLOR, C_CFG_ROT_MODE, C_CFG_ROT_VALUE, C_CFG_RADIUS, C_CFG_GROUP,
	C_CFG_SCALE, C_CFG_SCALE_TARGET, C_CFG_SCALE_FRAMES, C_CFG_ALPHA, C_CFG_ALPHA_TARGET, C_CFG_ALPHA_FRAMES,
	C_CFG_OFFSET, C_CFG_DELAY, C_CFG_ACCEL, C_CFG_ACCEL_FRAMES, C_CFG_TURN, C_CFG_TURN_FRAMES,
	C_CFG_GRAVITY, C_CFG_GRAVITY_ANGLE, C_CFG_WALL_MODE, C_CFG_WALLS, C_CFG_WALL_COUNT,
	C_CFG_EVENT, C_CFG_ORBIT_MODE, C_CFG_ORBIT_SPIN,
	C_CFG_REACT_KIND, C_CFG_REACT_TARGET, C_CFG_REACT_GROUP, C_CFG_REACT_VALUE,
	C_CFG_STEP_COUNT, C_CFG_STEPS,
	C_T_BULLETS, C_OM_FIXED, C_DEFAULT_RADIUS,
	C_WM_BOUNCE_EDGE,
	C_S_FOLLOW, C_S_GHOST, C_LK_FOLDED, C_PATH_STEPS, C_FOLD_ANGLE,
	C_CFG_SPAWN, C_CFG_BOUNCE_EVENT, C_CFG_NEAR,
	C_EVENT_SIZE, C_AREA_PARAMS,   // only checked: has_all_constants
	C_TYPE_COUNT,
	C_EDGES   // the last ones: BulletCatalog.EDGE, HITBOX, then CELL, one of each per bullet type
};

// PlayerShots.Found: what shots_step gives back
enum ShotEvent { SHOT_HIT, SHOT_BEAM, SHOT_BURST, SHOT_EXPLOSION };

// BulletState.EVENT_SIZE
static const int EVENT_SIZE = 12;

static const int EV_BULLET = 9, EV_LENGTH = 11;   // BulletState.EV_*

// BulletManager.find_touches: the cells of the field
static const int CELL_SHIFT = 13, CELLS_X = 12, CELLS_Y = 14;
static const int TOUCH_EVENT = -2;

// BulletAreas.Param
enum AreaParam { A_KIND, A_X, A_Y, A_RADIUS, A_WIDTH, A_HEIGHT, A_GROUP, A_STRENGTH, A_SPEED, A_COLOR, A_BURST, A_COUNT };

// Test for a list of constants with everything in it, and the layouts written in this file
static inline bool has_all_constants(const PackedInt32Array &constants) {
	return constants.size() > C_EDGES && constants.size() == (int64_t)C_EDGES + 3 * (int64_t)constants[C_TYPE_COUNT]
			&& constants[C_EVENT_SIZE] == EVENT_SIZE && constants[C_AREA_PARAMS] == A_COUNT;
}

// Version of this build
static const int64_t CORE_VERSION = 15;

// Spawn effect drawing (same as BulletRenderer.SPAWN_SCALE): a bullet starts
// this many times its size and shrinks to normal while fading in
static const double SPAWN_SCALE = 2.0;

// Hitbox of a bullet type (BulletCatalog.hitbox_of)
static inline int32_t type_hitbox(const int32_t *K, i64 type) {
	return type >= 0 && type < K[C_TYPE_COUNT] ? K[C_EDGES + K[C_TYPE_COUNT] + type] : K[C_DEFAULT_RADIUS];
}

// The sheet a bullet type is drawn from (BulletCatalog.CELL): 16, 32 or 64 px cells
static inline int32_t type_cell(const int32_t *K, i64 type) {
	return type >= 0 && type < K[C_TYPE_COUNT] ? K[C_EDGES + 2 * K[C_TYPE_COUNT] + type] : 16;
}

// Integer helpers
static inline i64 imax(i64 a, i64 b) { return a > b ? a : b; }
static inline i64 imin(i64 a, i64 b) { return a < b ? a : b; }
static inline i64 iclamp(i64 v, i64 lo, i64 hi) { return v < lo ? lo : (v > hi ? hi : v); }
static inline i64 iabs(i64 v) { return v < 0 ? -v : v; }

// ---------------------------------------------------------------------------
// Ghosts (ghosts.gd): a bullet's spawn_frames, a laser's ghost
// ---------------------------------------------------------------------------
static const i64 GHOST = (i64)1 << 29, SOLID = (i64)1 << 30, GHOST_AGE = ((i64)1 << 20) - 1;
static const i64 GHOST_LENGTH_SHIFT = 20, GHOST_LONGEST = 511, GHOST_OPACITY = 102;

// Test for a bullet or a laser that can hit
static inline bool can_hit(i64 age, i64 value) {
	if (value < GHOST) {
		return age >= value;
	}
	return value >= SOLID && age >= (value & GHOST_AGE);
}
// How much of a ghost it is now, from 0 (solid) to 256
static inline i64 ghost_share(i64 age, i64 value) {
	if (value < GHOST) {
		return 0;
	}
	const i64 length = (value >> GHOST_LENGTH_SHIFT) & GHOST_LONGEST;
	const i64 left = length > 0 ? 256 * iclamp((value & GHOST_AGE) - age, 0, length) / length : 0;
	return value >= SOLID ? left : 256 - left;
}
// How solid it's drawn, of 256
static inline i64 ghost_opacity(i64 age, i64 value) {
	return 256 - (256 - GHOST_OPACITY) * ghost_share(age, value) / 256;
}
// The number of one that becomes a ghost, or solid again, over some frames
static inline int32_t change_ghost(i64 age, i64 value, bool on, i64 frames) {
	if (on == (value >= GHOST && value < SOLID) || (!on && value < GHOST)) {
		return (int32_t)value;   // it already is
	}
	frames = iclamp(frames, 0, GHOST_LONGEST);
	i64 left = frames;
	const i64 length = (value >> GHOST_LENGTH_SHIFT) & GHOST_LONGEST;
	if (value >= GHOST && length > 0) {
		left = frames * (length - iclamp((value & GHOST_AGE) - age, 0, length)) / length;
	}
	return (int32_t)((on ? GHOST : SOLID) | (frames << GHOST_LENGTH_SHIFT) | imin(age + left, GHOST_AGE));
}

// ---------------------------------------------------------------------------
// Laser geometry (LaserState), on values: shared by the bullets' read-only view
// of the lasers (BRC reactions, the player check) and by the laser simulation.
// ---------------------------------------------------------------------------
// Test for a laser that can hurt
static inline bool laser_is_harmful(const int32_t *K, i64 kind, i64 age, i64 warn, i64 active, i64 ghost) {
	if (!can_hit(age, ghost)) {
		return false;
	}
	if (kind != K[C_LK_FIXED]) {
		return true;
	}
	return age >= warn && age < warn + active;
}
// Width of a laser right now
static inline i64 laser_current_width(const int32_t *K, i64 kind, i64 width, i64 scale, i64 grow, i64 age, i64 warn) {
	i64 w = width * scale / K[C_NORMAL_SCALE];
	if (kind == K[C_LK_FIXED] && grow > 0) {
		i64 t = age - warn + 1;
		if (t < grow) {
			w = w * imax(t, 0) / grow;
		}
	}
	return w;
}
// Far end of a straight laser
static inline void laser_end_point(const int32_t *K, const int32_t *sin_t, i64 kind, i64 x, i64 y, i64 angle,
		i64 length, i64 travelled, i64 &ex, i64 &ey) {
	i64 len = length;
	if (kind == K[C_LK_SHOT]) {
		len = -imin(len, travelled);
	}
	const i64 mask = K[C_ANGLE_MASK];
	ex = x + (i64)sin_t[(angle + K[C_QUARTER_TURN]) & mask] * len / K[C_TRIG_SCALE];
	ey = y + (i64)sin_t[angle & mask] * len / K[C_TRIG_SCALE];
}
// Point of a curvy laser's body
static inline i64 laser_point_index(const int32_t *K, i64 l, i64 head, i64 k) {
	const i64 mp = K[C_L_MAX_POINTS];
	return l * mp + (head - k + mp) % mp;
}
// A straight laser that bounced (LaserState.Kind.FOLDED): its body is its points too
static inline bool laser_has_points(const int32_t *K, i64 kind) {
	return kind == K[C_LK_CURVE] || kind == K[C_LK_FOLDED];
}
// Test for a curvy laser that went around the field between two points (LaserState.is_gap)
static inline bool laser_is_gap(const int32_t *K, i64 kind, i64 ax, i64 ay, i64 bx, i64 by) {
	return kind == K[C_LK_CURVE] && (iabs(bx - ax) > K[C_FIELD_WIDTH] / 2 || iabs(by - ay) > K[C_FIELD_HEIGHT] / 2);
}

// Reads / writes a GDScript variable
// The names of the variables read and written here, kept: making a StringName each
// time was most of the cost of a small call. One thread only, like the whole simulation
static std::unordered_map<const char *, StringName> kept_names;
static inline const StringName &name_of(const char *name) {
	auto found = kept_names.find(name);
	return found != kept_names.end() ? found->second : kept_names.emplace(name, StringName(name)).first->second;
}
void BulletCore::forget_names() {
	kept_names.clear();
}

static inline Variant vget(const Variant &object, const char *name) {
	return object.get(name_of(name));
}
static inline void vset(Variant &object, const char *name, const Variant &value) {
	object.set(name_of(name), value);
}

// Takes an array out of an object (no copy), puts it back after
template <typename T>
struct Taken {
	Variant &object;
	const char *name;
	T array;
	Taken(Variant &p_object, const char *p_name) :
			object(p_object), name(p_name) {
		array = vget(object, name);
		vset(object, name, T());
	}
	~Taken() { vset(object, name, array); }
};

// Read-only view of an int array
struct IntView {
	PackedInt32Array ints;
	PackedByteArray bytes;
	const int32_t *ip = nullptr;
	const uint8_t *bp = nullptr;
	void load(const Variant &object, const char *name) {
		Variant v = vget(object, name);
		if (v.get_type() == Variant::PACKED_BYTE_ARRAY) {
			bytes = v;
			bp = bytes.ptr();
		} else {
			ints = v;
			ip = ints.ptr();
		}
	}
	inline i64 operator[](i64 i) const { return ip ? (i64)ip[i] : (i64)bp[i]; }
};

// ---------------------------------------------------------------------------
// Every bullet array
// ---------------------------------------------------------------------------
struct Sim {
	const int32_t *K;
	const int32_t *sin_t;
	const int32_t *atan_t;

	uint8_t *is_used; int32_t *x_pos; int32_t *y_pos; int32_t *radius; int32_t *age;
	int32_t *type; int32_t *color; uint8_t *rot_mode; int32_t *rot_value;
	int32_t *angle; int32_t *speed; int32_t *dx; int32_t *dy;
	int32_t *gx; int32_t *gy; int32_t *gvx; int32_t *gvy;
	int32_t *delay; int32_t *accel; int32_t *accel_frames; int32_t *turn; int32_t *turn_frames;
	uint8_t *wall_mode; uint8_t *walls; int32_t *wall_count;
	int32_t *scale; int32_t *scale_target; int32_t *scale_frames;
	int32_t *alpha; int32_t *alpha_target; int32_t *alpha_frames; int32_t *spawn_frames;
	int32_t *generation; int32_t *parent_bullet; int32_t *parent_bullet_gen;
	uint8_t *react_kind; uint8_t *react_target; int32_t *react_group; int32_t *react_value;
	uint8_t *group; int32_t *freeze; int32_t *owner; int32_t *owner_gen;
	int32_t *event_address; int32_t *emit_timer; int32_t *bounce_event; int32_t *near_player;
	uint8_t *orbit_mode; int32_t *orbit_cx; int32_t *orbit_cy; int32_t *orbit_r; int32_t *orbit_spin;
	uint8_t *step_count; uint8_t *step_index; int32_t *step_timer; int32_t *step_list;
	const int32_t *steps;   // BulletState.step_lists

	const int32_t *paths = nullptr;
	PackedInt32Array *events;
	bool has_player = false;
	i64 player_x = 0, player_y = 0;

	bool has_enemies = false;
	IntView e_used, e_gen, e_x, e_y;

	Variant lasers_obj;
	bool lasers_loaded = false;
	IntView l_used, l_kind, l_group, l_age, l_warn, l_active, l_x, l_y, l_angle, l_length,
			l_travelled, l_width, l_scale, l_px, l_py, l_count, l_head, l_grow, l_ghost;

	// The lasers that can be touched, with a box around each one (list_boxes)
	struct LaserBox {
		i64 laser, group, half_width, left, top, right, bottom;
	};
	std::vector<LaserBox> laser_boxes;
	bool boxes_listed = false;

	std::vector<std::vector<int32_t>> group_members;

	// --- Math (same as math.gd) ---
	inline i64 isin(i64 a) const { return sin_t[a & K[C_ANGLE_MASK]]; }
	inline i64 icos(i64 a) const { return sin_t[(a + K[C_QUARTER_TURN]) & K[C_ANGLE_MASK]]; }
	// Angle of a vector
	i64 iatan2(i64 x, i64 y) const {
		if (x == 0 && y == 0) {
			return K[C_QUARTER_TURN];
		}
		i64 ax = iabs(x), ay = iabs(y), a;
		if (ax >= ay) {
			a = atan_t[ay * K[C_ATAN_SIZE] / ax];
		} else {
			a = K[C_QUARTER_TURN] - atan_t[ax * K[C_ATAN_SIZE] / ay];
		}
		if (x < 0) {
			a = K[C_ANGLE_UNIT] / 2 - a;
		}
		if (y < 0) {
			a = K[C_ANGLE_UNIT] - a;
		}
		return a & K[C_ANGLE_MASK];
	}
	// Integer square root
	static i64 isqrt(i64 n) {
		if (n <= 0) {
			return 0;
		}
		i64 x = n;
		i64 y = (x + 1) / 2;
		while (y < x) {
			x = y;
			y = (x + n / x) / 2;
		}
		return x;
	}

	// Velocity from angle and speed
	inline void calc_velocity(i64 i) {
		dx[i] = (int32_t)((icos(angle[i]) * (i64)speed[i]) / K[C_TRIG_SCALE]);
		dy[i] = (int32_t)((isin(angle[i]) * (i64)speed[i]) / K[C_TRIG_SCALE]);
	}
	// Place of a bullet's current step
	inline i64 step_place(i64 i) const { return ((i64)step_list[i] * K[C_MAX_STEPS] + step_index[i]) * K[C_STEP_SIZE]; }
	// Turns a bullet into another one, with the hitbox of its new type
	inline void set_look(i64 i, i64 p_type, i64 p_color) {
		type[i] = (int32_t)p_type;
		color[i] = (int32_t)p_color;
		radius[i] = type_hitbox(K, type[i]);
	}
	inline i64 hit_radius(i64 i) const { return (i64)radius[i] * scale[i] / K[C_NORMAL_SCALE]; }

	// Queues a bullet event
	void queue_event(i64 i, i64 param) { queue_event_at(i, event_address[i], param); }
	// Queues an event of a bullet at a label (address + 1, 0 = none)
	void queue_event_at(i64 i, int32_t address, i64 param) {
		if (address == 0 || owner[i] == -1) {
			return;
		}
		const int32_t values[EVENT_SIZE] = { owner[i], owner_gen[i], address - 1, x_pos[i], y_pos[i],
			angle[i], speed[i], (int32_t)param, color[i], (int32_t)i, generation[i], 0 };
		const i64 size = events->size();
		events->resize(size + EVENT_SIZE);   // once: push_back would do it for each value
		std::copy(values, values + EVENT_SIZE, events->ptrw() + size);
	}

	// Stops orbiting
	void detach_orbit(i64 i) {
		if (orbit_mode[i] == K[C_OM_NONE]) {
			return;
		}
		orbit_mode[i] = (uint8_t)K[C_OM_NONE];
		if (dx[i] != 0 || dy[i] != 0) {
			angle[i] = (int32_t)iatan2(dx[i], dy[i]);
			speed[i] = (int32_t)isqrt((i64)dx[i] * dx[i] + (i64)dy[i] * dy[i]);
		}
	}

	// Moves an orbiting bullet
	void move_orbit(i64 i) {
		if (orbit_mode[i] == K[C_OM_FOLLOW] && has_enemies && owner[i] != -1) {
			i64 o = owner[i];
			if (e_used[o] && e_gen[o] == owner_gen[i]) {
				orbit_cx[i] = (int32_t)e_x[o];
				orbit_cy[i] = (int32_t)e_y[o];
			}
		} else if (orbit_mode[i] == K[C_OM_FOLLOW_BULLET]) {
			i64 p = parent_bullet[i];
			if (is_used[p] && generation[p] == parent_bullet_gen[i]) {
				orbit_cx[i] = x_pos[p];
				orbit_cy[i] = y_pos[p];
			} else {
				detach_orbit(i);
				x_pos[i] += dx[i];
				y_pos[i] += dy[i];
				return;
			}
		}
		orbit_r[i] = (int32_t)imax((i64)orbit_r[i] + speed[i], 0);
		angle[i] = (int32_t)(((i64)angle[i] + orbit_spin[i]) & K[C_ANGLE_MASK]);
		i64 new_x = orbit_cx[i] + icos(angle[i]) * (i64)orbit_r[i] / K[C_TRIG_SCALE];
		i64 new_y = orbit_cy[i] + isin(angle[i]) * (i64)orbit_r[i] / K[C_TRIG_SCALE];
		dx[i] = (int32_t)(new_x - x_pos[i]);
		dy[i] = (int32_t)(new_y - y_pos[i]);
		x_pos[i] = (int32_t)new_x;
		y_pos[i] = (int32_t)new_y;
	}

	// Changes the size over some frames
	void start_tween_scale(i64 i, i64 target, i64 frames) {
		target = imax(target, 0);
		if (frames <= 0) {
			scale[i] = (int32_t)target;
			scale_frames[i] = 0;
		} else {
			scale_target[i] = (int32_t)target;
			scale_frames[i] = (int32_t)frames;
		}
	}
	// Changes the opacity over some frames
	void start_tween_alpha(i64 i, i64 target, i64 frames) {
		target = iclamp(target, 0, K[C_OPAQUE]);
		if (frames <= 0) {
			alpha[i] = (int32_t)target;
			alpha_frames[i] = 0;
		} else {
			alpha_target[i] = (int32_t)target;
			alpha_frames[i] = (int32_t)frames;
		}
	}

	// Test for a bullet on a path this frame
	inline bool is_following(i64 i) const {
		return step_index[i] < step_count[i] && step_timer[i] > 0
				&& steps[step_place(i)] == K[C_S_FOLLOW];
	}
	// Where a path is, n frames out of `frames` along it
	void path_point(i64 path, i64 n, i64 frames, i64 &px, i64 &py) const {
		const i64 count = K[C_PATH_STEPS];
		const i64 k = n * count / frames, rest = n * count % frames;
		const int32_t *p = paths + path * (count + 1) * 2 + 2 * k;
		px = p[0];
		py = p[1];
		if (rest != 0) {
			px += ((i64)p[2] - p[0]) * rest / frames;
			py += ((i64)p[3] - p[1]) * rest / frames;
		}
	}
	// Velocity of a bullet for one frame of a path, turned to its direction
	void follow_path(i64 i, i64 path, i64 side, i64 frames) {
		i64 fx, fy, tx, ty;
		path_point(path, step_timer[i], frames, fx, fy);
		path_point(path, (i64)step_timer[i] + 1, frames, tx, ty);
		const i64 c = icos(angle[i]), s = isin(angle[i]), unit = K[C_TRIG_SCALE];
		dx[i] = (int32_t)((c * tx - s * ty * side) / unit - (c * fx - s * fy * side) / unit);
		dy[i] = (int32_t)((s * tx + c * ty * side) / unit - (s * fx + c * fy * side) / unit);
	}

	// What the areas do to the bullets in one frame, before they move. All of
	// them are tested where the bullet is, then it's moved once
	void apply_areas(const int32_t *rows, i64 size) {
		const i64 normal = K[C_NORMAL_SCALE], shift = K[C_GRAVITY_SHIFT];
		for (i64 i = 0; i < K[C_MAX_BULLETS]; i++) {
			if (is_used[i] == 0 || freeze[i] != 0 || delay[i] != 0) {
				continue;
			}
			const bool orbits = orbit_mode[i] != K[C_OM_NONE];
			i64 share = normal;
			for (const int32_t *p = rows; p < rows + size; p += A_COUNT) {
				if (p[A_GROUP] != -1 && group[i] != p[A_GROUP]) {
					continue;
				}
				const i64 to_x = (i64)p[A_X] - x_pos[i], to_y = (i64)p[A_Y] - y_pos[i];
				const i64 reach = p[A_RADIUS], d2 = to_x * to_x + to_y * to_y;
				if (p[A_KIND] == 0) {   // ATTRACT
					if (d2 > 0 && (reach <= 0 || d2 <= reach * reach) && !orbits) {
						const i64 d = isqrt(d2);
						gvx[i] = (int32_t)(gvx[i] + to_x * p[A_STRENGTH] * shift / d);
						gvy[i] = (int32_t)(gvy[i] + to_y * p[A_STRENGTH] * shift / d);
					}
					continue;
				}
				if (p[A_WIDTH] > 0 ? (iabs(to_x) * 2 > p[A_WIDTH] || iabs(to_y) * 2 > p[A_HEIGHT]) : d2 > reach * reach) {
					continue;
				}
				if (p[A_COLOR] >= 0) {
					color[i] = p[A_COLOR];
				}
				if (p[A_BURST] != 0 && can_hit(age[i], spawn_frames[i])) {
					queue_event(i, 0);
					is_used[i] = 0;
					break;
				}
				share = share * p[A_SPEED] / normal;
			}
			if (is_used[i] != 0 && share != normal && !orbits) {
				x_pos[i] = (int32_t)(x_pos[i] + ((i64)dx[i] + (i64)gvx[i] / shift) * (share - normal) / normal);
				y_pos[i] = (int32_t)(y_pos[i] + ((i64)dy[i] + (i64)gvy[i] / shift) * (share - normal) / normal);
			}
		}
	}

	// Runs the bullet's steps
	bool run_steps(i64 i) {
		bool changed = false;
		while (step_index[i] < step_count[i]) {
			i64 base = step_place(i);
			i64 kind = steps[base];
			i64 frames = steps[base + 1];
			i64 a = steps[base + 2];
			i64 b = steps[base + 3];

			if (kind == K[C_S_FOLLOW] && frames > 0) {
				if (step_timer[i] < frames) {
					if (step_timer[i] == 0) {
						detach_orbit(i);
					}
					follow_path(i, a, b, frames);
					step_timer[i] += 1;
					break;
				}
				step_index[i] = (uint8_t)(step_index[i] + 1);
				step_timer[i] = 0;
				changed = true;
				continue;
			}

			if (step_timer[i] == 0) {
				if (kind == K[C_S_SPEED]) {
					speed[i] = (int32_t)imax(a, 0);
					changed = true;
				} else if (kind == K[C_S_TURN]) {
					angle[i] = (int32_t)(((i64)angle[i] + a) & K[C_ANGLE_MASK]);
					changed = true;
				} else if (kind == K[C_S_ANGLE]) {
					angle[i] = (int32_t)(a & K[C_ANGLE_MASK]);
					changed = true;
				} else if (kind == K[C_S_AIM]) {
					detach_orbit(i);
					angle[i] = (int32_t)iatan2(player_x - x_pos[i], player_y - y_pos[i]);
					if (a > 0) {
						speed[i] = (int32_t)a;
					}
					changed = true;
				} else if (kind == K[C_S_LOOK]) {
					set_look(i, a, b);
				} else if (kind == K[C_S_POP]) {
					queue_event(i, a);
					is_used[i] = 0;
					return changed;
				} else if (kind == K[C_S_SIZE]) {
					start_tween_scale(i, a, frames);
				} else if (kind == K[C_S_FADE]) {
					start_tween_alpha(i, a, frames);
				} else if (kind == K[C_S_GHOST]) {
					spawn_frames[i] = change_ghost(age[i], spawn_frames[i], a != 0, frames);
				}
			}

			if (frames > 0) {
				if (kind == K[C_S_ACCEL]) {
					speed[i] = (int32_t)imax((i64)speed[i] + a, 0);
					changed = true;
				} else if (kind == K[C_S_CURVE]) {
					angle[i] = (int32_t)(((i64)angle[i] + a) & K[C_ANGLE_MASK]);
					changed = true;
				} else if (kind == K[C_S_HOME]) {
					detach_orbit(i);
					i64 target = iatan2(player_x - x_pos[i], player_y - y_pos[i]);
					i64 half = K[C_ANGLE_UNIT] / 2;
					i64 diff = ((target - angle[i] + half) & K[C_ANGLE_MASK]) - half;
					angle[i] = (int32_t)(((i64)angle[i] + iclamp(diff, -a, a)) & K[C_ANGLE_MASK]);
					changed = true;
				}
			}

			if (kind == K[C_S_EMIT]) {
				if (step_timer[i] == 0 || (a > 0 && step_timer[i] % a == 0)) {
					queue_event(i, b);
				}
			}

			step_timer[i] += 1;
			if (step_timer[i] < frames) {
				break;
			}
			step_index[i] = (uint8_t)(step_index[i] + 1);
			step_timer[i] = 0;
			if (frames > 0) {
				break;
			}
		}
		return changed;
	}

	// Where a bullet is after bouncing at `limit` (BulletSimulation.mirror_edge)
	static i64 mirror_edge(i64 at, i64 move, i64 limit) {
		const bool was_past = move < 0 ? at - move < limit : at - move > limit;
		return was_past ? at : 2 * limit - at;
	}

	// Bounces when the edge of its picture reaches a wall, on its way out: true if it did
	bool bounce_with_edge(i64 i) {
		const i64 w = walls[i], mask = K[C_ANGLE_MASK];
		const i64 r = (i64)K[C_EDGES + iclamp(type[i], 0, K[C_TYPE_COUNT] - 1)] * scale[i] / K[C_NORMAL_SCALE];
		const i64 move_x = (i64)dx[i] + (i64)gvx[i] / K[C_GRAVITY_SHIFT];
		const i64 move_y = (i64)dy[i] + (i64)gvy[i] / K[C_GRAVITY_SHIFT];
		const i64 far_x = K[C_FIELD_WIDTH] - r, far_y = K[C_FIELD_HEIGHT] - r;
		const bool hit_x = ((w & K[C_WALL_LEFT]) && move_x < 0 && x_pos[i] < r) || ((w & K[C_WALL_RIGHT]) && move_x > 0 && x_pos[i] > far_x);
		const bool hit_y = ((w & K[C_WALL_TOP]) && move_y < 0 && y_pos[i] < r) || ((w & K[C_WALL_BOTTOM]) && move_y > 0 && y_pos[i] > far_y);
		if (hit_x) {
			x_pos[i] = (int32_t)mirror_edge(x_pos[i], move_x, move_x < 0 ? r : far_x);
			angle[i] = (int32_t)((K[C_ANGLE_UNIT] / 2 - (i64)angle[i]) & mask);
			gvx[i] = (int32_t)(-(i64)gvx[i]);
		}
		if (hit_y) {
			y_pos[i] = (int32_t)mirror_edge(y_pos[i], move_y, move_y < 0 ? r : far_y);
			angle[i] = (int32_t)((-(i64)angle[i]) & mask);
			gvy[i] = (int32_t)(-(i64)gvy[i]);
		}
		if (hit_x || hit_y) {
			calc_velocity(i);
		}
		return hit_x || hit_y;
	}

	// Bounces or wraps on walls
	void handle_walls(i64 i) {
		i64 w = walls[i];
		bool hit = false;
		const i64 fw = K[C_FIELD_WIDTH], fh = K[C_FIELD_HEIGHT], mask = K[C_ANGLE_MASK];
		if (wall_mode[i] == K[C_WM_BOUNCE]) {
			if ((w & K[C_WALL_LEFT]) && x_pos[i] < 0) {
				x_pos[i] = -x_pos[i];
				angle[i] = (int32_t)((K[C_ANGLE_UNIT] / 2 - (i64)angle[i]) & mask);
				gvx[i] = (int32_t)(-(i64)gvx[i]);
				hit = true;
			} else if ((w & K[C_WALL_RIGHT]) && x_pos[i] > fw) {
				x_pos[i] = (int32_t)(2 * fw - x_pos[i]);
				angle[i] = (int32_t)((K[C_ANGLE_UNIT] / 2 - (i64)angle[i]) & mask);
				gvx[i] = (int32_t)(-(i64)gvx[i]);
				hit = true;
			}
			if ((w & K[C_WALL_TOP]) && y_pos[i] < 0) {
				y_pos[i] = -y_pos[i];
				angle[i] = (int32_t)((-(i64)angle[i]) & mask);
				gvy[i] = (int32_t)(-(i64)gvy[i]);
				hit = true;
			} else if ((w & K[C_WALL_BOTTOM]) && y_pos[i] > fh) {
				y_pos[i] = (int32_t)(2 * fh - y_pos[i]);
				angle[i] = (int32_t)((-(i64)angle[i]) & mask);
				gvy[i] = (int32_t)(-(i64)gvy[i]);
				hit = true;
			}
			if (hit) {
				calc_velocity(i);
			}
		} else if (wall_mode[i] == K[C_WM_BOUNCE_EDGE]) {
			hit = bounce_with_edge(i);
		} else if (wall_mode[i] == K[C_WM_WRAP]) {
			i64 r = hit_radius(i);
			if ((w & K[C_WALL_LEFT]) && x_pos[i] < -r) {
				x_pos[i] = (int32_t)(x_pos[i] + fw + 2 * r);
				hit = true;
			} else if ((w & K[C_WALL_RIGHT]) && x_pos[i] > fw + r) {
				x_pos[i] = (int32_t)(x_pos[i] - (fw + 2 * r));
				hit = true;
			}
			if ((w & K[C_WALL_TOP]) && y_pos[i] < -r) {
				y_pos[i] = (int32_t)(y_pos[i] + fh + 2 * r);
				hit = true;
			} else if ((w & K[C_WALL_BOTTOM]) && y_pos[i] > fh + r) {
				y_pos[i] = (int32_t)(y_pos[i] - (fh + 2 * r));
				hit = true;
			}
		}
		if (hit) {
			wall_count[i] -= 1;
			if (wall_mode[i] != K[C_WM_WRAP]) {
				queue_event_at(i, bounce_event[i], wall_count[i]);
			}
		}
	}

	// Bursts a bullet that's close enough to the player (BNP)
	bool burst_near_player(i64 i) {
		const i64 to_x = player_x - x_pos[i], to_y = player_y - y_pos[i];
		if (to_x * to_x + to_y * to_y > (i64)near_player[i] * near_player[i]) {
			return false;
		}
		queue_event(i, 0);
		is_used[i] = 0;
		return true;
	}

	// Loads the lasers (read only)
	void load_lasers() {
		if (lasers_loaded) {
			return;
		}
		lasers_loaded = true;
		l_used.load(lasers_obj, "is_used");
		l_kind.load(lasers_obj, "kind");
		l_group.load(lasers_obj, "group");
		l_age.load(lasers_obj, "age");
		l_warn.load(lasers_obj, "warn");
		l_active.load(lasers_obj, "active");
		l_x.load(lasers_obj, "x_pos");
		l_y.load(lasers_obj, "y_pos");
		l_angle.load(lasers_obj, "angle");
		l_length.load(lasers_obj, "length");
		l_travelled.load(lasers_obj, "travelled");
		l_width.load(lasers_obj, "width");
		l_scale.load(lasers_obj, "scale");
		l_px.load(lasers_obj, "points_x");
		l_py.load(lasers_obj, "points_y");
		l_count.load(lasers_obj, "point_count");
		l_head.load(lasers_obj, "point_head");
		l_grow.load(lasers_obj, "grow_frames");
		l_ghost.load(lasers_obj, "ghost");
	}
	// Laser geometry
	bool laser_harmful(i64 l) const {
		return laser_is_harmful(K, l_kind[l], l_age[l], l_warn[l], l_active[l], l_ghost[l]);
	}
	i64 laser_width(i64 l) const {
		return laser_current_width(K, l_kind[l], l_width[l], l_scale[l], l_grow[l], l_age[l], l_warn[l]);
	}
	void laser_end(i64 l, i64 &ex, i64 &ey) const {
		laser_end_point(K, sin_t, l_kind[l], l_x[l], l_y[l], l_angle[l], l_length[l], l_travelled[l], ex, ey);
	}
	void laser_point(i64 l, i64 k, i64 &px, i64 &py) const {
		i64 index = laser_point_index(K, l, l_head[l], k);
		px = l_px[index];
		py = l_py[index];
	}
	// Closest point of a segment
	static void closest_on_segment(i64 ax, i64 ay, i64 bx, i64 by, i64 px, i64 py, i64 &cx, i64 &cy) {
		i64 abx = bx - ax, aby = by - ay;
		i64 apx = px - ax, apy = py - ay;
		i64 len2 = abx * abx + aby * aby;
		cx = ax;
		cy = ay;
		if (len2 > 0) {
			i64 t = iclamp(apx * abx + apy * aby, 0, len2);
			cx += abx * t / len2;
			cy += aby * t / len2;
		}
	}
	// Closest point of a laser
	void laser_nearest(i64 l, i64 px, i64 py, i64 &nx, i64 &ny) const {
		if (!laser_has_points(K, l_kind[l])) {
			i64 ex, ey;
			laser_end(l, ex, ey);
			closest_on_segment(l_x[l], l_y[l], ex, ey, px, py, nx, ny);
			return;
		}
		laser_point(l, 0, nx, ny);
		i64 best_d2 = -1;
		for (i64 k = 0; k < l_count[l] - 1; k++) {
			i64 ax, ay, bx, by, cx, cy;
			laser_point(l, k, ax, ay);
			laser_point(l, k + 1, bx, by);
			if (laser_is_gap(K, l_kind[l], ax, ay, bx, by)) {
				continue;
			}
			closest_on_segment(ax, ay, bx, by, px, py, cx, cy);
			i64 d2 = (cx - px) * (cx - px) + (cy - py) * (cy - py);
			if (best_d2 == -1 || d2 < best_d2) {
				nx = cx;
				ny = cy;
				best_d2 = d2;
			}
		}
	}

	// Lists the harmful lasers. A laser's nearest point is always in its box, so a
	// bullet too far from the box can't touch it
	void list_boxes() {
		if (boxes_listed) {
			return;
		}
		boxes_listed = true;
		load_lasers();
		for (i64 l = 0; l < K[C_L_MAX]; l++) {
			if (l_used[l] == 0 || !laser_harmful(l)) {
				continue;
			}
			LaserBox box = { l, l_group[l], laser_width(l) / 2, 0, 0, 0, 0 };
			i64 x, y;
			if (laser_has_points(K, l_kind[l])) {
				laser_point(l, 0, x, y);
			} else {
				laser_end(l, x, y);
			}
			box.left = box.right = x;
			box.top = box.bottom = y;
			const i64 count = laser_has_points(K, l_kind[l]) ? l_count[l] : 0;
			for (i64 k = 0; k <= count; k++) {
				if (k < count) {
					laser_point(l, k, x, y);
				} else if (count == 0) {
					x = l_x[l];
					y = l_y[l];
				}
				box.left = std::min(box.left, x);
				box.right = std::max(box.right, x);
				box.top = std::min(box.top, y);
				box.bottom = std::max(box.bottom, y);
			}
			laser_boxes.push_back(box);
		}
	}

	// Reflects or bursts a bullet on contact
	bool touch(i64 i, i64 px, i64 py, i64 reach) {
		i64 ddx = x_pos[i] - px;
		i64 ddy = y_pos[i] - py;
		i64 d2 = ddx * ddx + ddy * ddy;
		if (d2 > reach * reach) {
			return false;
		}
		if ((i64)react_kind[i] - 1 == K[C_R_BURST]) {
			queue_event(i, react_value[i]);
			is_used[i] = 0;
			return true;
		}
		detach_orbit(i);
		i64 dot = (i64)dx[i] * ddx + (i64)dy[i] * ddy;
		if (dot >= 0 || d2 == 0) {
			return false;
		}
		i64 new_dx = dx[i] - 2 * dot * ddx / d2;
		i64 new_dy = dy[i] - 2 * dot * ddy / d2;
		angle[i] = (int32_t)iatan2(new_dx, new_dy);
		calc_velocity(i);
		return true;
	}

	// Checks a bullet against lasers or bullets
	void react(i64 i) {
		i64 g = react_group[i];
		if (react_target[i] == K[C_T_LASERS]) {
			if (lasers_obj.get_type() != Variant::OBJECT) {
				return;
			}
			list_boxes();
			for (const LaserBox &box : laser_boxes) {
				if (g != -1 && box.group != g) {
					continue;
				}
				const i64 reach = hit_radius(i) + box.half_width, far = iabs(reach);
				if (x_pos[i] < box.left - far || x_pos[i] > box.right + far || y_pos[i] < box.top - far || y_pos[i] > box.bottom + far) {
					continue;
				}
				i64 nx, ny;
				laser_nearest(box.laser, x_pos[i], y_pos[i], nx, ny);
				if (touch(i, nx, ny, reach)) {
					return;
				}
			}
		} else {
			i64 first = g == -1 ? 0 : g;
			i64 last = g == -1 ? K[C_MAX_GROUPS] - 1 : g;
			for (i64 gg = first; gg <= last; gg++) {
				for (int32_t j : group_members[gg]) {
					if (j == i || is_used[j] == 0) {
						continue;
					}
					if (touch(i, x_pos[j], y_pos[j], hit_radius(i) + hit_radius(j))) {
						return;
					}
				}
			}
		}
	}

	// Test for a bullet outside the field
	inline bool out_of_field(i64 i) const {
		i64 r = hit_radius(i) + K[C_DESPAWN_MARGIN];
		return x_pos[i] < -r || x_pos[i] > K[C_FIELD_WIDTH] + r || y_pos[i] < -r || y_pos[i] > K[C_FIELD_HEIGHT] + r;
	}

	// Fires one bullet
	i64 spawn(i64 &search_from, i64 px, i64 py, i64 p_angle, i64 p_speed, const int32_t *cfg,
			i64 p_owner, i64 p_owner_gen, i64 p_source, i64 p_source_gen, i64 p_step_list, bool &reactions) {
		const i64 n = K[C_MAX_BULLETS];
		i64 slot = -1;
		if (search_from < n) {
			const void *free = std::memchr(is_used + search_from, 0, (size_t)(n - search_from));
			if (free != nullptr) {
				slot = (const uint8_t *)free - is_used;
			}
		}
		if (slot == -1) {
			search_from = n;
			return -1;
		}
		search_from = slot + 1;

		const i64 a = p_angle & K[C_ANGLE_MASK];
		const i64 offset = cfg[K[C_CFG_OFFSET]];
		is_used[slot] = 1;
		x_pos[slot] = (int32_t)(px + icos(a) * offset / K[C_TRIG_SCALE]);
		y_pos[slot] = (int32_t)(py + isin(a) * offset / K[C_TRIG_SCALE]);
		const i64 t = cfg[K[C_CFG_TYPE]];
		const i64 r = cfg[K[C_CFG_RADIUS]];
		radius[slot] = (int32_t)(r > 0 ? r : (i64)type_hitbox(K, t));
		age[slot] = 0;

		type[slot] = (int32_t)t;
		color[slot] = cfg[K[C_CFG_COLOR]];
		rot_mode[slot] = (uint8_t)cfg[K[C_CFG_ROT_MODE]];
		rot_value[slot] = cfg[K[C_CFG_ROT_VALUE]];

		angle[slot] = (int32_t)a;
		speed[slot] = (int32_t)p_speed;
		calc_velocity(slot);

		const i64 g = cfg[K[C_CFG_GRAVITY]];
		const i64 ga = cfg[K[C_CFG_GRAVITY_ANGLE]];
		gx[slot] = (int32_t)(icos(ga) * g / K[C_GRAVITY_SHIFT]);
		gy[slot] = (int32_t)(isin(ga) * g / K[C_GRAVITY_SHIFT]);
		gvx[slot] = 0;
		gvy[slot] = 0;

		delay[slot] = cfg[K[C_CFG_DELAY]];
		accel[slot] = cfg[K[C_CFG_ACCEL]];
		accel_frames[slot] = cfg[K[C_CFG_ACCEL_FRAMES]];
		turn[slot] = cfg[K[C_CFG_TURN]];
		turn_frames[slot] = cfg[K[C_CFG_TURN_FRAMES]];
		wall_mode[slot] = (uint8_t)cfg[K[C_CFG_WALL_MODE]];
		walls[slot] = (uint8_t)cfg[K[C_CFG_WALLS]];
		wall_count[slot] = cfg[K[C_CFG_WALL_COUNT]];
		react_kind[slot] = (uint8_t)cfg[K[C_CFG_REACT_KIND]];
		react_target[slot] = (uint8_t)cfg[K[C_CFG_REACT_TARGET]];
		react_group[slot] = cfg[K[C_CFG_REACT_GROUP]];
		react_value[slot] = cfg[K[C_CFG_REACT_VALUE]];
		if (react_kind[slot] != 0 && react_target[slot] == K[C_T_BULLETS]) {
			reactions = true;
		}

		generation[slot] += 1;
		scale[slot] = cfg[K[C_CFG_SCALE]];
		scale_target[slot] = cfg[K[C_CFG_SCALE_TARGET]];
		scale_frames[slot] = cfg[K[C_CFG_SCALE_FRAMES]];
		alpha[slot] = cfg[K[C_CFG_ALPHA]];
		alpha_target[slot] = cfg[K[C_CFG_ALPHA_TARGET]];
		alpha_frames[slot] = cfg[K[C_CFG_ALPHA_FRAMES]];
		spawn_frames[slot] = (int32_t)imax(cfg[K[C_CFG_SPAWN]], 0);
		group[slot] = (uint8_t)cfg[K[C_CFG_GROUP]];
		freeze[slot] = 0;
		owner[slot] = (int32_t)p_owner;
		owner_gen[slot] = (int32_t)p_owner_gen;
		event_address[slot] = cfg[K[C_CFG_EVENT]];
		emit_timer[slot] = 0;
		bounce_event[slot] = cfg[K[C_CFG_BOUNCE_EVENT]];
		near_player[slot] = cfg[K[C_CFG_NEAR]];
		orbit_mode[slot] = (uint8_t)cfg[K[C_CFG_ORBIT_MODE]];
		parent_bullet[slot] = (int32_t)p_source;
		parent_bullet_gen[slot] = (int32_t)p_source_gen;
		if (orbit_mode[slot] == K[C_OM_FOLLOW_BULLET] && p_source == -1) {
			orbit_mode[slot] = (uint8_t)K[C_OM_FIXED];   // no bullet to follow: orbit the firing point
		}
		orbit_spin[slot] = cfg[K[C_CFG_ORBIT_SPIN]];
		orbit_cx[slot] = (int32_t)px;
		orbit_cy[slot] = (int32_t)py;
		orbit_r[slot] = (int32_t)offset;

		step_count[slot] = (uint8_t)iclamp(cfg[K[C_CFG_STEP_COUNT]], 0, K[C_MAX_STEPS]);
		step_index[slot] = 0;
		step_timer[slot] = 0;
		step_list[slot] = (int32_t)p_step_list;
		return slot;
	}

	// Simulates one frame of the bullets
	void run(bool bullet_reactions) {
		const i64 n = K[C_MAX_BULLETS];
		std::vector<int32_t> deferred;
		if (bullet_reactions) {
			group_members.assign(K[C_MAX_GROUPS], std::vector<int32_t>());
			for (i64 i = 0; i < n; i++) {
				if (is_used[i]) {
					group_members[group[i]].push_back((int32_t)i);
				}
			}
		}
		for (i64 i = 0; i < n; i++) {
			if (is_used[i] == 0) {
				continue;
			}
			if (freeze[i] > 0) {
				freeze[i] -= 1;
				continue;
			}
			age[i] += 1;

			if (scale_frames[i] > 0) {
				scale[i] = (int32_t)(scale[i] + ((i64)scale_target[i] - scale[i]) / scale_frames[i]);
				scale_frames[i] -= 1;
			}
			if (alpha_frames[i] > 0) {
				alpha[i] = (int32_t)(alpha[i] + ((i64)alpha_target[i] - alpha[i]) / alpha_frames[i]);
				alpha_frames[i] -= 1;
			}

			if (delay[i] > 0) {
				delay[i] -= 1;
				continue;
			}

			bool changed = false;
			if (accel_frames[i] != 0) {
				speed[i] = (int32_t)((i64)speed[i] + accel[i]);
				if (accel[i] < 0 && speed[i] <= 0) {
					speed[i] = 0;
					accel_frames[i] = 0;
				} else if (accel_frames[i] > 0) {
					accel_frames[i] -= 1;
				}
				changed = true;
			}
			if (turn_frames[i] != 0) {
				angle[i] = (int32_t)(((i64)angle[i] + turn[i]) & K[C_ANGLE_MASK]);
				if (turn_frames[i] > 0) {
					turn_frames[i] -= 1;
				}
				changed = true;
			}
			if (step_index[i] < step_count[i]) {
				if (run_steps(i)) {
					changed = true;
				}
				if (is_used[i] == 0) {
					continue;
				}
			}
			if (changed && !is_following(i)) {
				calc_velocity(i);
			}

			if (orbit_mode[i] == K[C_OM_FOLLOW_BULLET]) {
				deferred.push_back((int32_t)i);
				continue;
			} else if (orbit_mode[i] != K[C_OM_NONE]) {
				move_orbit(i);
			} else {
				if (gx[i] != 0 || gy[i] != 0) {
					gvx[i] = (int32_t)((i64)gvx[i] + gx[i]);   // past 32 bits, it wraps as in GDScript
					gvy[i] = (int32_t)((i64)gvy[i] + gy[i]);
				}
				x_pos[i] = (int32_t)(x_pos[i] + (i64)dx[i] + (i64)gvx[i] / K[C_GRAVITY_SHIFT]);
				y_pos[i] = (int32_t)(y_pos[i] + (i64)dy[i] + (i64)gvy[i] / K[C_GRAVITY_SHIFT]);
				if (wall_count[i] > 0) {
					handle_walls(i);
				}
			}

			if (near_player[i] > 0 && can_hit(age[i], spawn_frames[i]) && burst_near_player(i)) {
				continue;
			}
			if (react_kind[i] != 0) {
				react(i);
				if (is_used[i] == 0) {
					continue;
				}
			}
			if (out_of_field(i)) {
				is_used[i] = 0;
			}
		}

		for (int32_t i : deferred) {
			move_orbit(i);
			if (out_of_field(i)) {
				is_used[i] = 0;
			}
		}
	}

	// Applies a step to a group
	void group_step(i64 g, i64 kind, i64 frames, i64 a, i64 b) {
		const i64 n = K[C_MAX_BULLETS];
		for (i64 i = 0; i < n; i++) {
			if (is_used[i] == 0 || (g != -1 && group[i] != g)) {
				continue;
			}
			if (kind == K[C_S_SPEED]) {
				speed[i] = (int32_t)imax(a, 0);
				accel_frames[i] = 0;
			} else if (kind == K[C_S_TURN]) {
				angle[i] = (int32_t)(((i64)angle[i] + a) & K[C_ANGLE_MASK]);
			} else if (kind == K[C_S_ANGLE]) {
				angle[i] = (int32_t)(a & K[C_ANGLE_MASK]);
			} else if (kind == K[C_S_AIM]) {
				detach_orbit(i);
				angle[i] = (int32_t)iatan2(player_x - x_pos[i], player_y - y_pos[i]);
				if (a > 0) {
					speed[i] = (int32_t)a;
				}
				accel_frames[i] = 0;
			} else if (kind == K[C_S_LOOK]) {
				set_look(i, a, b);
			} else if (kind == K[C_S_POP]) {
				queue_event(i, a);
				is_used[i] = 0;
				continue;
			} else if (kind == K[C_S_EMIT]) {
				queue_event(i, a);
			} else if (kind == K[C_S_SIZE]) {
				start_tween_scale(i, a, frames);
			} else if (kind == K[C_S_FADE]) {
				start_tween_alpha(i, a, frames);
			} else if (kind == K[C_S_GHOST]) {
				spawn_frames[i] = change_ghost(age[i], spawn_frames[i], a != 0, frames);
			} else if (kind == K[C_S_ACCEL]) {
				accel[i] = (int32_t)a;
				accel_frames[i] = (int32_t)(frames > 0 ? frames : -1);
			} else if (kind == K[C_S_CURVE]) {
				turn[i] = (int32_t)a;
				turn_frames[i] = (int32_t)(frames > 0 ? frames : -1);
			}
			calc_velocity(i);
		}
	}

	// Test for a point near a segment
	static bool segment_hit(i64 ax, i64 ay, i64 bx, i64 by, i64 px, i64 py, i64 reach) {
		i64 cx, cy;
		closest_on_segment(ax, ay, bx, by, px, py, cx, cy);
		i64 ddx = px - cx, ddy = py - cy;
		return ddx * ddx + ddy * ddy <= reach * reach;
	}
	// Test for a circle touching a laser
	bool lasers_hit(i64 px, i64 py, i64 r) {
		load_lasers();
		for (i64 l = 0; l < K[C_L_MAX]; l++) {
			if (l_used[l] == 0 || !laser_harmful(l)) {
				continue;
			}
			i64 reach = r + laser_width(l) / 2;
			if (laser_has_points(K, l_kind[l])) {
				for (i64 k = 0; k < l_count[l] - 1; k++) {
					i64 ax, ay, bx, by;
					laser_point(l, k, ax, ay);
					laser_point(l, k + 1, bx, by);
					if (!laser_is_gap(K, l_kind[l], ax, ay, bx, by) && segment_hit(ax, ay, bx, by, px, py, reach)) {
						return true;
					}
				}
			} else {
				i64 ex, ey;
				laser_end(l, ex, ey);
				if (segment_hit(l_x[l], l_y[l], ex, ey, px, py, reach)) {
					return true;
				}
			}
		}
		return false;
	}
};

// Takes every bullet array
#define TAKE(T, field) Taken<T> t_##field(bullets, #field); sim.field = t_##field.array.ptrw();
// Every array of the BulletManager, taken out while C++ works on it
#define TAKE_ALL \
TAKE(PackedByteArray, is_used) \
TAKE(PackedInt32Array, x_pos) \
TAKE(PackedInt32Array, y_pos) \
TAKE(PackedInt32Array, radius) \
TAKE(PackedInt32Array, age) \
TAKE(PackedInt32Array, type) \
TAKE(PackedInt32Array, color) \
TAKE(PackedByteArray, rot_mode) \
TAKE(PackedInt32Array, rot_value) \
TAKE(PackedInt32Array, angle) \
TAKE(PackedInt32Array, speed) \
TAKE(PackedInt32Array, dx) \
TAKE(PackedInt32Array, dy) \
TAKE(PackedInt32Array, gx) \
TAKE(PackedInt32Array, gy) \
TAKE(PackedInt32Array, gvx) \
TAKE(PackedInt32Array, gvy) \
TAKE(PackedInt32Array, delay) \
TAKE(PackedInt32Array, accel) \
TAKE(PackedInt32Array, accel_frames) \
TAKE(PackedInt32Array, turn) \
TAKE(PackedInt32Array, turn_frames) \
TAKE(PackedByteArray, wall_mode) \
TAKE(PackedByteArray, walls) \
TAKE(PackedInt32Array, wall_count) \
TAKE(PackedInt32Array, scale) \
TAKE(PackedInt32Array, scale_target) \
TAKE(PackedInt32Array, scale_frames) \
TAKE(PackedInt32Array, alpha) \
TAKE(PackedInt32Array, alpha_target) \
TAKE(PackedInt32Array, alpha_frames) \
TAKE(PackedInt32Array, spawn_frames) \
TAKE(PackedInt32Array, generation) \
TAKE(PackedInt32Array, parent_bullet) \
TAKE(PackedInt32Array, parent_bullet_gen) \
TAKE(PackedByteArray, react_kind) \
TAKE(PackedByteArray, react_target) \
TAKE(PackedInt32Array, react_group) \
TAKE(PackedInt32Array, react_value) \
TAKE(PackedByteArray, group) \
TAKE(PackedInt32Array, freeze) \
TAKE(PackedInt32Array, owner) \
TAKE(PackedInt32Array, owner_gen) \
TAKE(PackedInt32Array, event_address) \
TAKE(PackedInt32Array, emit_timer) \
TAKE(PackedInt32Array, bounce_event) \
Taken<PackedInt32Array> t_near_player(bullets, "near"); sim.near_player = t_near_player.array.ptrw(); \
TAKE(PackedByteArray, orbit_mode) \
TAKE(PackedInt32Array, orbit_cx) \
TAKE(PackedInt32Array, orbit_cy) \
TAKE(PackedInt32Array, orbit_r) \
TAKE(PackedInt32Array, orbit_spin) \
TAKE(PackedByteArray, step_count) \
TAKE(PackedByteArray, step_index) \
TAKE(PackedInt32Array, step_timer) \
TAKE(PackedInt32Array, step_list) \
const PackedInt32Array step_lists = vget(bullets, "step_lists"); sim.steps = step_lists.ptr();


// Simulates one frame of the bullets
void BulletCore::step(Variant bullets, const Variant &enemies, const Variant &lasers, const Variant &player,
		const PackedInt32Array &sin_table, const PackedInt32Array &atan_table,
		const PackedInt32Array &constants) {
	ERR_FAIL_COND_MSG(bullets.get_type() != Variant::OBJECT, "BulletCore.step: bullets is null");
	ERR_FAIL_COND_MSG(!has_all_constants(constants), "BulletCore: CORE_CONSTANTS has the wrong size (old bullet_manager.gd?)");
	Sim sim;
	sim.K = constants.ptr();
	sim.sin_t = sin_table.ptr();
	sim.atan_t = atan_table.ptr();

	TAKE_ALL
	Taken<PackedInt32Array> t_events(bullets, "events");
	sim.events = &t_events.array;

	if (player.get_type() == Variant::OBJECT) {
		sim.has_player = true;
		sim.player_x = (i64)vget(player, "x_pos");
		sim.player_y = (i64)vget(player, "y_pos");
	}
	if (enemies.get_type() == Variant::OBJECT) {
		sim.has_enemies = true;
		sim.e_used.load(enemies, "is_used");
		sim.e_gen.load(enemies, "generation");
		sim.e_x.load(enemies, "x_pos");
		sim.e_y.load(enemies, "y_pos");
	}
	sim.lasers_obj = lasers;
	const PackedInt32Array paths = vget(bullets, "paths");
	sim.paths = paths.ptr();

	sim.run((bool)vget(bullets, "bullet_reactions"));
	// The Taken<> destructors put every array back into the BulletManager
}

// ---------------------------------------------------------------------------
// Fires a volley
// ---------------------------------------------------------------------------
int64_t BulletCore::spawn_many(Variant bullets, const Vector2i &from, const PackedInt32Array &angles,
		const PackedInt32Array &speeds, const PackedInt32Array &cfg, int64_t row,
		int64_t owner, int64_t owner_gen, int64_t source, int64_t source_gen, int64_t step_list,
		const PackedInt32Array &sin_table, const PackedInt32Array &constants) {
	ERR_FAIL_COND_V_MSG(bullets.get_type() != Variant::OBJECT, 0, "BulletCore.spawn_many: bullets is null");
	ERR_FAIL_COND_V_MSG(!has_all_constants(constants), 0, "BulletCore: CORE_CONSTANTS has the wrong size (old bullet_manager.gd?)");
	ERR_FAIL_COND_V(angles.size() != speeds.size(), 0);
	ERR_FAIL_COND_V(row < 0 || row + constants[C_CFG_NEAR] >= cfg.size(), 0);
	Sim sim;
	sim.K = constants.ptr();
	sim.sin_t = sin_table.ptr();
	TAKE_ALL
	const int32_t *row_ptr = cfg.ptr() + row;
	const int32_t *a = angles.ptr();
	const int32_t *sp = speeds.ptr();
	i64 search_from = 0;
	bool reactions = false;
	int64_t spawned = 0;
	for (i64 k = 0; k < angles.size(); k++) {
		if (sim.spawn(search_from, from.x, from.y, a[k], sp[k], row_ptr, owner, owner_gen, source, source_gen,
					step_list, reactions) == -1) {
			break;   // the pool is full
		}
		spawned++;
	}
	if (reactions) {
		vset(bullets, "bullet_reactions", true);
	}
	return spawned;
}

// ---------------------------------------------------------------------------
// The bullet setup rows of the scripts
// ---------------------------------------------------------------------------
void BulletCore::copy_setup(Variant enemies, int64_t row, int64_t source, const PackedInt32Array &defaults) {
	ERR_FAIL_COND(enemies.get_type() != Variant::OBJECT);
	Taken<PackedInt32Array> rows(enemies, "bullet_cfg");
	const i64 size = defaults.size();
	ERR_FAIL_COND(row < 0 || row + size > rows.array.size() || source + size > rows.array.size());
	int32_t *cfg = rows.array.ptrw();
	std::memmove(cfg + row, source < 0 ? defaults.ptr() : cfg + source, (size_t)size * sizeof(int32_t));
}

void BulletCore::write_setup(Variant enemies, int64_t row, const PackedInt32Array &keys, const PackedInt32Array &values,
		int64_t zero_from, int64_t zero_to) {
	ERR_FAIL_COND(enemies.get_type() != Variant::OBJECT);
	ERR_FAIL_COND(keys.size() != values.size());
	Taken<PackedInt32Array> rows(enemies, "bullet_cfg");
	const i64 size = rows.array.size();
	int32_t *cfg = rows.array.ptrw();
	const int32_t *k = keys.ptr();
	const int32_t *v = values.ptr();
	for (i64 i = 0; i < keys.size(); i++) {
		const i64 at = row + k[i];
		ERR_FAIL_COND(at < 0 || at >= size);
		cfg[at] = v[i];
	}
	for (i64 at = imax(row + zero_from, 0); at < row + zero_to && at < size; at++) {
		cfg[at] = 0;
	}
}

// ---------------------------------------------------------------------------
// Fires the volleys that waited, in order
// ---------------------------------------------------------------------------
int64_t BulletCore::spawn_volleys(Variant bullets, const PackedInt32Array &heads, const PackedInt32Array &angles,
		const PackedInt32Array &speeds, const PackedInt32Array &setups,
		const PackedInt32Array &sin_table, const PackedInt32Array &constants) {
	const i64 VOLLEY_HEAD = 8;   // WaitingVolleys.HEAD_SIZE
	ERR_FAIL_COND_V_MSG(bullets.get_type() != Variant::OBJECT, 0, "BulletCore.spawn_volleys: bullets is null");
	ERR_FAIL_COND_V_MSG(!has_all_constants(constants), 0, "BulletCore: CORE_CONSTANTS has the wrong size (old bullet_manager.gd?)");
	ERR_FAIL_COND_V(angles.size() != speeds.size() || heads.size() < VOLLEY_HEAD, 0);
	const i64 volleys = heads.size() / VOLLEY_HEAD;
	const i64 row_size = setups.size() / volleys;
	ERR_FAIL_COND_V(row_size <= constants[C_CFG_NEAR], 0);
	Sim sim;
	sim.K = constants.ptr();
	sim.sin_t = sin_table.ptr();
	TAKE_ALL
	const int32_t *a = angles.ptr();
	const int32_t *sp = speeds.ptr();
	i64 search_from = 0;
	bool reactions = false;
	i64 spawned = 0;
	i64 next = 0;
	for (i64 v = 0; v < volleys; v++) {
		const int32_t *h = heads.ptr() + v * VOLLEY_HEAD;
		const int32_t *row = setups.ptr() + v * row_size;
		for (i64 k = 0; k < h[2] && next < angles.size(); k++, next++) {
			if (sim.spawn(search_from, h[0], h[1], a[next], sp[next], row, h[3], h[4], h[5], h[6], h[7], reactions) != -1) {
				spawned++;
			}
		}
	}
	if (reactions) {
		vset(bullets, "bullet_reactions", true);
	}
	return spawned;
}

// ---------------------------------------------------------------------------
// Fills the bullet buffers
// ---------------------------------------------------------------------------
Vector3i BulletCore::fill_multimesh(Variant renderer, const Variant &bullets,
		const PackedFloat32Array &rot_cos, const PackedFloat32Array &rot_sin,
		const PackedFloat32Array &cell_u, const PackedFloat32Array &cell_v,
		const PackedFloat32Array &cell_box, const PackedInt32Array &constants) {
	ERR_FAIL_COND_V(renderer.get_type() != Variant::OBJECT, Vector3i());
	ERR_FAIL_COND_V(bullets.get_type() != Variant::OBJECT, Vector3i());
	ERR_FAIL_COND_V_MSG(!has_all_constants(constants), Vector3i(), "BulletCore: CORE_CONSTANTS has the wrong size");
	ERR_FAIL_COND_V_MSG(cell_box.size() < cell_u.size() * 4, Vector3i(), "BulletCore: CELL_BOX is too small (old field_renderer.gd?)");
	const int32_t *K = constants.ptr();

	Taken<PackedFloat32Array> big(renderer, "buffer_big");
	Taken<PackedFloat32Array> small(renderer, "buffer_small");
	Taken<PackedFloat32Array> huge(renderer, "buffer_huge");
	ERR_FAIL_COND_V_MSG(big.array.size() < (int64_t)K[C_MAX_BULLETS] * 16 || small.array.size() < (int64_t)K[C_MAX_BULLETS] * 16
					|| huge.array.size() < (int64_t)K[C_MAX_BULLETS] * 16,
			Vector3i(), "BulletCore.fill_multimesh: the buffers are smaller than MAX_BULLETS records");
	float *big_buf = big.array.ptrw();
	float *small_buf = small.array.ptrw();
	float *huge_buf = huge.array.ptrw();
	const i64 cell_count = cell_u.size();

	// Read-only data (no copies: reading never copies a packed array)
	const float *rc = rot_cos.ptr();
	const float *rs = rot_sin.ptr();
	const float *cu = cell_u.ptr();
	const float *cv = cell_v.ptr();
	const float *cb = cell_box.ptr();   // per cell: body box x, y, core box x, y (fractions of the cell)

	PackedByteArray is_used = vget(bullets, "is_used");
	PackedByteArray rot_mode = vget(bullets, "rot_mode");
	PackedInt32Array x_pos = vget(bullets, "x_pos");
	PackedInt32Array y_pos = vget(bullets, "y_pos");
	PackedInt32Array type = vget(bullets, "type");
	PackedInt32Array color = vget(bullets, "color");
	PackedInt32Array rot_value = vget(bullets, "rot_value");
	PackedInt32Array angle = vget(bullets, "angle");
	PackedInt32Array dx = vget(bullets, "dx");
	PackedInt32Array dy = vget(bullets, "dy");
	PackedInt32Array gvx = vget(bullets, "gvx");
	PackedInt32Array gvy = vget(bullets, "gvy");
	PackedInt32Array age = vget(bullets, "age");
	PackedInt32Array scale = vget(bullets, "scale");
	PackedInt32Array alpha = vget(bullets, "alpha");
	PackedInt32Array spawn_frames = vget(bullets, "spawn_frames");
	const int32_t *spf = spawn_frames.ptr();
	const uint8_t *used = is_used.ptr();
	const uint8_t *rmode = rot_mode.ptr();
	const int32_t *xp = x_pos.ptr(), *yp = y_pos.ptr(), *tp = type.ptr(), *cp = color.ptr();
	const int32_t *rv = rot_value.ptr(), *ap = angle.ptr(), *dxp = dx.ptr(), *dyp = dy.ptr();
	const int32_t *gvxp = gvx.ptr(), *gvyp = gvy.ptr(), *agep = age.ptr(), *sp = scale.ptr(), *alp = alpha.ptr();

	const i64 n = K[C_MAX_BULLETS];
	const i64 mask = K[C_ANGLE_MASK];
	const i64 color_count = K[C_COLOR_COUNT];
	const double unit = K[C_UNIT];
	const double normal_scale = K[C_NORMAL_SCALE];
	const double opaque = K[C_OPAQUE];
	const double gravity_shift = K[C_GRAVITY_SHIFT];
	const double sprite_offset = Math_TAU / 4.0;
	const i64 quarter = K[C_ANGLE_UNIT] / 4;   // the sprite offset in angle units (1024)
	i64 big_count = 0, small_count = 0, huge_count = 0;

	for (i64 i = 0; i < n; i++) {
		if (used[i] == 0 || alp[i] <= 0) {
			continue;
		}
		double c = 1.0, s = 0.0;
		i64 mode = rmode[i];
		if (mode == K[C_ROT_AIMED]) {
			if (gvxp[i] == 0 && gvyp[i] == 0) {
				i64 a = ap[i] & mask;
				c = rc[a];
				s = rs[a];
			} else {
				double r = std::atan2(dyp[i] + gvyp[i] / gravity_shift, dxp[i] + gvxp[i] / gravity_shift) + sprite_offset;
				c = std::cos(r);
				s = std::sin(r);
			}
		} else if (mode == K[C_ROT_FIXED]) {
			i64 a = rv[i] & mask;
			c = rc[a];
			s = rs[a];
		} else if (mode == K[C_ROT_SPIN]) {
			i64 a = ((i64)rv[i] * agep[i] - quarter) & mask;
			c = rc[a];
			s = rs[a];
		} else if (mode == K[C_ROT_SPIN_R]) {
			i64 a = (-(i64)rv[i] * agep[i] - quarter) & mask;
			c = rc[a];
			s = rs[a];
		}
		double k = sp[i] / normal_scale;
		double opacity = alp[i] / opaque;
		double core = 1.0;
		if (spf[i] >= GHOST) {
			opacity *= ghost_opacity(agep[i], spf[i]) / 256.0;
			core -= ghost_share(agep[i], spf[i]) / 256.0;   // a ghost has no white core
		} else if (agep[i] < spf[i]) {
			// Spawn effect: from SPAWN_SCALE times the size, invisible, to normal
			double t = (double)agep[i] / spf[i];
			k *= 1.0 + (SPAWN_SCALE - 1.0) * (1.0 - t);
			opacity *= t;
		}
		c *= k;
		s *= k;
		if (tp[i] < 0 || cp[i] < 0 || cp[i] >= color_count) {
			continue;   // not a real type or color (from an expression): nothing to draw
		}
		i64 cell = (i64)tp[i] * color_count + cp[i];
		if (cell >= cell_count) {
			continue;
		}
		float *o;
		const int32_t sheet = type_cell(K, tp[i]);
		if (sheet == 64) {
			o = huge_buf + huge_count * 16;
			huge_count++;
		} else if (sheet == 32) {
			o = big_buf + big_count * 16;
			big_count++;
		} else {
			o = small_buf + small_count * 16;
			small_count++;
		}
		o[0] = (float)c;
		o[1] = (float)-s;
		o[3] = (float)(xp[i] / unit);
		o[4] = (float)s;
		o[5] = (float)c;
		o[7] = (float)(yp[i] / unit);
		o[8] = cb[cell * 4];
		o[9] = cb[cell * 4 + 1];
		o[10] = (float)core;
		o[11] = (float)opacity;
		o[12] = cu[cell];
		o[13] = cv[cell];
		o[14] = cb[cell * 4 + 2];
		o[15] = cb[cell * 4 + 3];
	}
	return Vector3i((int32_t)big_count, (int32_t)small_count, (int32_t)huge_count);
}

// ---------------------------------------------------------------------------
// Checks the arguments
// ---------------------------------------------------------------------------
#define CHECK_POOL_ARGS(ret) \
	ERR_FAIL_COND_V_MSG(bullets.get_type() != Variant::OBJECT, ret, "BulletCore: bullets is null"); \
	ERR_FAIL_COND_V_MSG(!has_all_constants(constants), ret, "BulletCore: CORE_CONSTANTS has the wrong size (old bullet_manager.gd?)");
#define CHECK_POOL_ARGS_VOID \
	ERR_FAIL_COND_MSG(bullets.get_type() != Variant::OBJECT, "BulletCore: bullets is null"); \
	ERR_FAIL_COND_MSG(!has_all_constants(constants), "BulletCore: CORE_CONSTANTS has the wrong size (old bullet_manager.gd?)");

// What the areas do to the bullets in one frame
void BulletCore::apply_areas(Variant bullets, const PackedInt32Array &rows, const PackedInt32Array &constants) {
	CHECK_POOL_ARGS_VOID
	ERR_FAIL_COND(rows.size() % A_COUNT != 0);
	Sim sim;
	sim.K = constants.ptr();
	TAKE_ALL
	Taken<PackedInt32Array> t_events(bullets, "events");
	sim.events = &t_events.array;
	sim.apply_areas(rows.ptr(), rows.size());
}

// Removes a group (bullets or lasers)
void BulletCore::group_clear(Variant bullets, int64_t g, const PackedInt32Array &constants) {
	CHECK_POOL_ARGS_VOID
	Taken<PackedByteArray> used(bullets, "is_used");
	const PackedByteArray group = vget(bullets, "group");
	uint8_t *u = used.array.ptrw();
	const uint8_t *gr = group.ptr();
	const i64 n = used.array.size();   // any pool: bullets or lasers
	for (i64 i = 0; i < n; i++) {
		if (u[i] && (g == -1 || gr[i] == g)) {
			u[i] = 0;
		}
	}
}

// Freezes a group (bullets or lasers)
void BulletCore::group_freeze(Variant bullets, int64_t g, int64_t frames, const PackedInt32Array &constants) {
	CHECK_POOL_ARGS_VOID
	const PackedByteArray used = vget(bullets, "is_used");
	const PackedByteArray group = vget(bullets, "group");
	Taken<PackedInt32Array> freeze(bullets, "freeze");
	const uint8_t *u = used.ptr();
	const uint8_t *gr = group.ptr();
	int32_t *fr = freeze.array.ptrw();
	const i64 n = used.size();   // any pool: bullets or lasers
	for (i64 i = 0; i < n; i++) {
		if (u[i] && (g == -1 || gr[i] == g)) {
			fr[i] = (int32_t)imax(frames, 0);
		}
	}
}

// Applies a step to a group of bullets
void BulletCore::group_step(Variant bullets, const Variant &player, int64_t g, int64_t kind, int64_t frames, int64_t a, int64_t b,
		const PackedInt32Array &sin_table, const PackedInt32Array &atan_table, const PackedInt32Array &constants) {
	CHECK_POOL_ARGS_VOID
	Sim sim;
	sim.K = constants.ptr();
	sim.sin_t = sin_table.ptr();
	sim.atan_t = atan_table.ptr();
	TAKE_ALL
	Taken<PackedInt32Array> t_events(bullets, "events");
	sim.events = &t_events.array;
	if (player.get_type() == Variant::OBJECT) {
		sim.has_player = true;
		sim.player_x = (i64)vget(player, "x_pos");
		sim.player_y = (i64)vget(player, "y_pos");
	}
	sim.group_step(g, kind, frames, a, b);
}

// Removes a group, letting them fade out
int64_t BulletCore::group_cancel(Variant bullets, Variant fades, int64_t g, int64_t frames,
		const PackedInt32Array &atan_table, const PackedInt32Array &constants) {
	CHECK_POOL_ARGS(0)
	ERR_FAIL_COND_V_MSG(fades.get_type() != Variant::OBJECT, 0, "BulletCore.group_cancel: fades is null");
	Sim sim;   // for iatan2 only
	sim.K = constants.ptr();
	sim.atan_t = atan_table.ptr();
	const int32_t *K = sim.K;

	Taken<PackedByteArray> used(bullets, "is_used");
	uint8_t *u = used.array.ptrw();
	// Read-only (through const pointers: writing would copy the arrays the object shares)
	const PackedByteArray a_group = vget(bullets, "group"), a_rot_mode = vget(bullets, "rot_mode");
	const PackedInt32Array a_alpha = vget(bullets, "alpha"), a_x = vget(bullets, "x_pos"), a_y = vget(bullets, "y_pos");
	const PackedInt32Array a_type = vget(bullets, "type"), a_color = vget(bullets, "color"), a_scale = vget(bullets, "scale");
	const PackedInt32Array a_rot_value = vget(bullets, "rot_value"), a_angle = vget(bullets, "angle"), a_age = vget(bullets, "age"), a_spawn = vget(bullets, "spawn_frames");
	const PackedInt32Array a_dx = vget(bullets, "dx"), a_dy = vget(bullets, "dy"), a_gvx = vget(bullets, "gvx"), a_gvy = vget(bullets, "gvy");
	const uint8_t *group = a_group.ptr(), *rot_mode = a_rot_mode.ptr();
	const int32_t *alpha = a_alpha.ptr(), *x_pos = a_x.ptr(), *y_pos = a_y.ptr(), *type = a_type.ptr();
	const int32_t *color = a_color.ptr(), *scale = a_scale.ptr(), *rot_value = a_rot_value.ptr();
	const int32_t *angle = a_angle.ptr(), *age = a_age.ptr(), *dx = a_dx.ptr(), *dy = a_dy.ptr();
	const int32_t *gvx = a_gvx.ptr(), *gvy = a_gvy.ptr();

	Taken<PackedByteArray> f_used(fades, "is_used");
	Taken<PackedInt32Array> f_x(fades, "x_pos"), f_y(fades, "y_pos"), f_type(fades, "type"), f_color(fades, "color");
	Taken<PackedInt32Array> f_rot(fades, "rot"), f_scale(fades, "scale"), f_alpha(fades, "alpha"), f_left(fades, "left"), f_total(fades, "total");
	uint8_t *fu = f_used.array.ptrw();
	int32_t *fx = f_x.array.ptrw(), *fy = f_y.array.ptrw(), *ftype = f_type.array.ptrw(), *fcolor = f_color.array.ptrw();
	int32_t *frot = f_rot.array.ptrw(), *fscale = f_scale.array.ptrw(), *falpha = f_alpha.array.ptrw();
	int32_t *fleft = f_left.array.ptrw(), *ftotal = f_total.array.ptrw();
	const i64 max_fades = f_used.array.size();
	i64 cursor = (i64)vget(fades, "cursor");
	bool is_full = false;

	const i64 n = K[C_MAX_BULLETS];
	const i64 mask = K[C_ANGLE_MASK];
	int64_t count = 0;
	for (i64 i = 0; i < n; i++) {
		if (u[i] == 0 || (g != -1 && group[i] != g)) {
			continue;
		}
		count++;
		u[i] = 0;
		if (alpha[i] <= 0 || frames <= 0) {
			continue;   // invisible: nothing to show
		}
		// BulletFades.free_slot(): the next free slot from the cursor on. Once
		// it's full it stays full: the others just vanish
		i64 slot = -1;
		for (i64 k = 0; k < max_fades && !is_full; k++) {
			i64 s = (cursor + k) % max_fades;
			if (fu[s] == 0) {
				cursor = (s + 1) % max_fades;
				slot = s;
				break;
			}
		}
		if (slot == -1) {
			is_full = true;
			continue;
		}
		// BulletFades.sprite_rotation()
		i64 rot = 0;
		const i64 mode = rot_mode[i];
		if (mode == K[C_ROT_AIMED]) {
			if (gvx[i] == 0 && gvy[i] == 0) {
				rot = angle[i] & mask;
			} else {
				rot = sim.iatan2((i64)dx[i] * K[C_GRAVITY_SHIFT] + gvx[i], (i64)dy[i] * K[C_GRAVITY_SHIFT] + gvy[i]);
			}
		} else if (mode == K[C_ROT_FIXED]) {
			rot = rot_value[i] & mask;
		} else if (mode == K[C_ROT_SPIN]) {
			rot = ((i64)rot_value[i] * age[i] - K[C_QUARTER_TURN]) & mask;
		} else if (mode == K[C_ROT_SPIN_R]) {
			rot = (-(i64)rot_value[i] * age[i] - K[C_QUARTER_TURN]) & mask;
		}
		fu[slot] = 1;
		fx[slot] = x_pos[i];
		fy[slot] = y_pos[i];
		ftype[slot] = type[i];
		fcolor[slot] = color[i];
		frot[slot] = (int32_t)rot;
		fscale[slot] = scale[i];
		falpha[slot] = (int32_t)((i64)alpha[i] * ghost_opacity(age[i], a_spawn[i]) / 256);
		fleft[slot] = (int32_t)frames;
		ftotal[slot] = (int32_t)frames;
	}
	vset(fades, "cursor", cursor);
	return count;
}

// ---------------------------------------------------------------------------
// Bullets touching bullets
// ---------------------------------------------------------------------------
void BulletCore::find_touches(Variant bullets, const PackedInt32Array &constants) {
	CHECK_POOL_ARGS_VOID
	Sim sim;   // for its hitboxes and its events
	sim.K = constants.ptr();
	const i64 n = sim.K[C_MAX_BULLETS];
	// Read-only: through const arrays, which are never copied
	const PackedByteArray a_used = vget(bullets, "is_used"), a_group = vget(bullets, "group");
	const PackedInt32Array a_gen = vget(bullets, "generation"), a_x = vget(bullets, "x_pos"), a_y = vget(bullets, "y_pos");
	const PackedInt32Array a_radius = vget(bullets, "radius"), a_scale = vget(bullets, "scale");
	const PackedInt32Array a_age = vget(bullets, "age"), a_spawn = vget(bullets, "spawn_frames");
	const PackedInt32Array a_touch_gen = vget(bullets, "touch_gen"), a_groups = vget(bullets, "touch_groups"), a_event = vget(bullets, "touch_event");
	const PackedInt32Array a_owner = vget(bullets, "owner"), a_owner_gen = vget(bullets, "owner_gen");
	const PackedInt32Array a_angle = vget(bullets, "angle"), a_speed = vget(bullets, "speed"), a_color = vget(bullets, "color");
	const uint8_t *used = a_used.ptr(), *group = a_group.ptr();
	const int32_t *generation = a_gen.ptr(), *x_pos = a_x.ptr(), *y_pos = a_y.ptr(), *radius = a_radius.ptr(), *scale = a_scale.ptr();
	const int32_t *age = a_age.ptr(), *spawn_frames = a_spawn.ptr();
	const int32_t *touch_gen = a_touch_gen.ptr(), *touch_groups = a_groups.ptr(), *touch_event = a_event.ptr();
	const int32_t *owner = a_owner.ptr(), *owner_gen = a_owner_gen.ptr(), *angle = a_angle.ptr(), *speed = a_speed.ptr(), *color = a_color.ptr();
	const i64 normal = sim.K[C_NORMAL_SCALE];
	auto hit_radius = [&](i64 i) { return (i64)radius[i] * scale[i] / normal; };
	auto are_touching = [&](i64 a, i64 b) {
		const i64 x = (i64)x_pos[a] - x_pos[b], y = (i64)y_pos[a] - y_pos[b], r = hit_radius(a) + hit_radius(b);
		return x * x + y * y <= r * r;
	};

	Taken<PackedByteArray> t_has(bullets, "has_touch");
	uint8_t *has_touch = t_has.array.ptrw();
	std::vector<int32_t> movers;   // the ones that react
	i64 wanted = 0;
	for (i64 i = 0; i < n; i++) {
		if (has_touch[i] != 1) {
			continue;
		}
		if (used[i] == 0 || generation[i] != touch_gen[i]) {
			has_touch[i] = 0;
		} else if (can_hit(age[i], spawn_frames[i])) {
			movers.push_back((int32_t)i);
			wanted |= touch_groups[i];
		}
	}
	if (movers.empty()) {
		return;
	}

	// The bullets they may touch, by cell: first of each cell, then the next of each
	std::vector<int32_t> first(CELLS_X * CELLS_Y, -1), slots, next;
	i64 largest = 0;
	for (i64 i = 0; i < n; i++) {
		if (used[i] != 1 || !(wanted & ((i64)1 << group[i])) || !can_hit(age[i], spawn_frames[i])) {
			continue;
		}
		const int cx = x_pos[i] >> CELL_SHIFT, cy = y_pos[i] >> CELL_SHIFT;
		if (cx >= 0 && cx < CELLS_X && cy >= 0 && cy < CELLS_Y) {
			next.push_back(first[cy * CELLS_X + cx]);
			first[cy * CELLS_X + cx] = (int32_t)slots.size();
			slots.push_back((int32_t)i);
			largest = imax(largest, hit_radius(i));
		}
	}

	Taken<PackedInt32Array> t_touching(bullets, "touching"), t_touching_gen(bullets, "touching_gen"), t_events(bullets, "events");
	int32_t *touching = t_touching.array.ptrw(), *touching_gen = t_touching_gen.array.ptrw();
	PackedInt32Array &events = t_events.array;
	for (i64 m : movers) {
		const i64 last = touching[m];
		if (last != -1 && used[last] == 1 && generation[last] == touching_gen[m] && are_touching(m, last)) {
			continue;
		}
		i64 found = -1;
		const i64 reach = hit_radius(m) + largest;
		const i64 top = imax((y_pos[m] - reach) >> CELL_SHIFT, 0), bottom = std::min((y_pos[m] + reach) >> CELL_SHIFT, (i64)CELLS_Y - 1);
		const i64 left = imax((x_pos[m] - reach) >> CELL_SHIFT, 0), right = std::min((x_pos[m] + reach) >> CELL_SHIFT, (i64)CELLS_X - 1);
		for (i64 cy = top; cy <= bottom; cy++) {
			for (i64 cx = left; cx <= right; cx++) {
				for (int32_t k = first[cy * CELLS_X + cx]; k != -1; k = next[k]) {
					const i64 other = slots[k];
					// The lowest slot, whatever the cell: the same one for everybody
					if (other != m && (touch_groups[m] & ((i64)1 << group[other])) && (found == -1 || other < found) && are_touching(m, other)) {
						found = other;
					}
				}
			}
		}
		touching[m] = (int32_t)found;
		if (found == -1) {
			continue;
		}
		touching_gen[m] = generation[found];
		if (touch_event[m] != 0 && owner[m] != -1) {
			const int32_t values[EVENT_SIZE] = { owner[m], owner_gen[m], touch_event[m] - 1, x_pos[m], y_pos[m],
				angle[m], speed[m], touching_gen[m], color[m], (int32_t)m, generation[m], 0 };
			const i64 size = events.size();
			events.resize(size + EVENT_SIZE);
			std::copy(values, values + EVENT_SIZE, events.ptrw() + size);
		}
		const i64 end = events.size();
		if (end > 0 && events.ptr()[end - EVENT_SIZE + EV_BULLET] == m) {
			events.ptrw()[end - EVENT_SIZE + EV_LENGTH] = (int32_t)(TOUCH_EVENT - found);
		}
	}
}

// How many bullets are in a circle
int64_t BulletCore::count_bullets(const Variant &bullets, int64_t x, int64_t y, int64_t radius, const PackedInt32Array &constants) {
	CHECK_POOL_ARGS(0)
	const PackedByteArray a_used = vget(bullets, "is_used");
	const PackedInt32Array a_x = vget(bullets, "x_pos"), a_y = vget(bullets, "y_pos");
	const uint8_t *used = a_used.ptr();
	const int32_t *x_pos = a_x.ptr(), *y_pos = a_y.ptr();
	int64_t count = 0;
	for (i64 i = 0; i < constants[C_MAX_BULLETS]; i++) {
		const i64 to_x = x_pos[i] - x, to_y = y_pos[i] - y;
		count += used[i] == 1 && to_x * to_x + to_y * to_y <= radius * radius;
	}
	return count;
}

// ---------------------------------------------------------------------------
// Grazes and hits
// ---------------------------------------------------------------------------
Vector3i BulletCore::player_check(const Variant &bullets, const Variant &lasers, Variant rules,
		int64_t px, int64_t py, int64_t hitbox, int64_t graze_radius,
		const PackedInt32Array &sin_table, const PackedInt32Array &constants) {
	CHECK_POOL_ARGS(Vector3i())
	ERR_FAIL_COND_V_MSG(rules.get_type() != Variant::OBJECT, Vector3i(), "BulletCore.player_check: rules is null");
	const int32_t *K = constants.ptr();
	const PackedByteArray used = vget(bullets, "is_used");
	const PackedInt32Array x_pos = vget(bullets, "x_pos"), y_pos = vget(bullets, "y_pos"), radius = vget(bullets, "radius");
	const PackedInt32Array scale = vget(bullets, "scale"), age = vget(bullets, "age"), spawn_frames = vget(bullets, "spawn_frames");
	const PackedInt32Array generation = vget(bullets, "generation");
	const uint8_t *u = used.ptr();
	const int32_t *xp = x_pos.ptr(), *yp = y_pos.ptr(), *rp = radius.ptr(), *sp = scale.ptr();
	const int32_t *ap = age.ptr(), *spf = spawn_frames.ptr(), *gen = generation.ptr();
	Taken<PackedInt32Array> mark(rules, "graze_mark");
	int32_t *gm = mark.array.ptrw();

	const i64 n = K[C_MAX_BULLETS];
	i64 grazes = 0;
	bool hit = false;
	for (i64 i = 0; i < n; i++) {
		if (u[i] == 0) {
			continue;
		}
		const i64 r = (i64)rp[i] * sp[i] / K[C_NORMAL_SCALE];
		const i64 graze_reach = graze_radius + r;
		const i64 ddx = px - xp[i];
		if (ddx > graze_reach || ddx < -graze_reach) {
			continue;
		}
		const i64 ddy = py - yp[i];
		if (ddy > graze_reach || ddy < -graze_reach) {
			continue;
		}
		if (!can_hit(ap[i], spf[i])) {
			continue;   // still spawning (BSP), or a ghost
		}
		const i64 d2 = ddx * ddx + ddy * ddy;
		if (d2 > graze_reach * graze_reach) {
			continue;
		}
		const i64 hit_reach = hitbox + r;
		if (d2 <= hit_reach * hit_reach) {
			hit = true;
		} else if (gm[i] != gen[i]) {
			gm[i] = gen[i];
			grazes++;
		}
	}
	bool laser_hit = false;
	if (!hit && lasers.get_type() == Variant::OBJECT) {
		Sim sim;
		sim.K = K;
		sim.sin_t = sin_table.ptr();
		sim.lasers_obj = lasers;
		laser_hit = sim.lasers_hit(px, py, hitbox);
	}
	return Vector3i((int32_t)grazes, hit ? 1 : 0, laser_hit ? 1 : 0);
}

// ---------------------------------------------------------------------------
// Draws the fades
// ---------------------------------------------------------------------------
Vector3i BulletCore::fill_fades(Variant renderer, const Variant &fades, const Vector3i &counts,
		const PackedFloat32Array &rot_cos, const PackedFloat32Array &rot_sin,
		const PackedFloat32Array &cell_u, const PackedFloat32Array &cell_v,
		const PackedFloat32Array &cell_box, const PackedInt32Array &constants) {
	ERR_FAIL_COND_V(renderer.get_type() != Variant::OBJECT, counts);
	ERR_FAIL_COND_V(fades.get_type() != Variant::OBJECT, counts);
	ERR_FAIL_COND_V_MSG(!has_all_constants(constants), counts, "BulletCore: CORE_CONSTANTS has the wrong size");
	const int32_t *K = constants.ptr();
	const PackedByteArray used = vget(fades, "is_used");
	const uint8_t *u = used.ptr();
	const i64 max_fades = used.size();
	i64 first = -1;
	for (i64 i = 0; i < max_fades; i++) {
		if (u[i]) {
			first = i;
			break;
		}
	}
	if (first == -1) {
		return counts;
	}
	Taken<PackedFloat32Array> big(renderer, "buffer_big");
	Taken<PackedFloat32Array> small(renderer, "buffer_small");
	Taken<PackedFloat32Array> huge(renderer, "buffer_huge");
	ERR_FAIL_COND_V_MSG(big.array.size() < (int64_t)K[C_MAX_BULLETS] * 16 || small.array.size() < (int64_t)K[C_MAX_BULLETS] * 16
					|| huge.array.size() < (int64_t)K[C_MAX_BULLETS] * 16,
			counts, "BulletCore.fill_fades: the buffers are smaller than MAX_BULLETS records");
	float *big_buf = big.array.ptrw();
	float *small_buf = small.array.ptrw();
	float *huge_buf = huge.array.ptrw();
	const i64 cell_count = cell_u.size();
	const i64 rot_count = rot_cos.size();
	const float *rc = rot_cos.ptr(), *rs = rot_sin.ptr(), *cu = cell_u.ptr(), *cv = cell_v.ptr(), *cb = cell_box.ptr();
	const PackedInt32Array x_pos = vget(fades, "x_pos"), y_pos = vget(fades, "y_pos"), type = vget(fades, "type");
	const PackedInt32Array color = vget(fades, "color"), rot = vget(fades, "rot"), scale = vget(fades, "scale");
	const PackedInt32Array alpha = vget(fades, "alpha"), left = vget(fades, "left"), total = vget(fades, "total");
	const int32_t *xp = x_pos.ptr(), *yp = y_pos.ptr(), *tp = type.ptr(), *cp = color.ptr(), *rp = rot.ptr();
	const int32_t *sp = scale.ptr(), *alp = alpha.ptr(), *lp = left.ptr(), *tot = total.ptr();

	const i64 n = K[C_MAX_BULLETS];
	const double unit = K[C_UNIT];
	i64 big_count = counts.x, small_count = counts.y, huge_count = counts.z;
	for (i64 i = first; i < max_fades; i++) {
		if (u[i] == 0) {
			continue;
		}
		if (tp[i] < 0 || cp[i] < 0 || cp[i] >= K[C_COLOR_COUNT] || tot[i] <= 0 || rp[i] < 0 || rp[i] >= rot_count) {
			continue;   // nothing sensible to draw
		}
		if ((i64)tp[i] * K[C_COLOR_COUNT] + cp[i] >= cell_count) {
			continue;
		}
		const double t = (double)lp[i] / tot[i];   // 1 at the start, toward 0 at the end
		const double k = sp[i] / (double)K[C_NORMAL_SCALE] * (1.0 + (SPAWN_SCALE - 1.0) * (1.0 - t));
		const double c = (double)rc[rp[i]] * k;
		const double s = (double)rs[rp[i]] * k;
		const i64 cell = (i64)tp[i] * K[C_COLOR_COUNT] + cp[i];
		const double x = xp[i] / unit;
		const double y = yp[i] / unit;
		const double opacity = alp[i] / (double)K[C_OPAQUE] * t;
		float *o;
		const int32_t sheet = type_cell(K, tp[i]);
		if (sheet == 64) {
			if (huge_count >= n) {
				continue;
			}
			o = huge_buf + huge_count * 16;
			huge_count++;
		} else if (sheet == 32) {
			if (big_count >= n) {
				continue;
			}
			o = big_buf + big_count * 16;
			big_count++;
		} else {
			if (small_count >= n) {
				continue;
			}
			o = small_buf + small_count * 16;
			small_count++;
		}
		o[0] = (float)c;
		o[1] = (float)-s;
		o[3] = (float)x;
		o[4] = (float)s;
		o[5] = (float)c;
		o[7] = (float)y;
		o[8] = cb[cell * 4];
		o[9] = cb[cell * 4 + 1];
		o[10] = 1.0f;
		o[11] = (float)opacity;
		o[12] = cu[cell];
		o[13] = cv[cell];
		o[14] = cb[cell * 4 + 2];
		o[15] = cb[cell * 4 + 3];
	}
	return Vector3i((int32_t)big_count, (int32_t)small_count, (int32_t)huge_count);
}

// ---------------------------------------------------------------------------
// Every laser array
// ---------------------------------------------------------------------------
struct LaserSim {
	const int32_t *K;
	const int32_t *sin_t;
	const int32_t *atan_t;

	uint8_t *is_used; uint8_t *kind; int32_t *owner; int32_t *owner_gen; uint8_t *attached;
	int32_t *event_address; int32_t *x_pos; int32_t *y_pos; int32_t *angle; int32_t *speed;
	int32_t *spin; int32_t *length; int32_t *width; int32_t *warn; int32_t *active;
	int32_t *grow_frames; int32_t *fade_frames; int32_t *age; int32_t *travelled; int32_t *color;
	uint8_t *group; int32_t *freeze; int32_t *scale; int32_t *scale_target; int32_t *scale_frames;
	int32_t *alpha; int32_t *alpha_target; int32_t *alpha_frames; int32_t *ghost;
	uint8_t *step_count; uint8_t *step_index; int32_t *step_timer; int32_t *steps;
	int32_t *points_x; int32_t *points_y; int32_t *point_count; int32_t *point_head;
	int32_t *accel; int32_t *accel_frames; int32_t *curve; int32_t *curve_frames; int32_t *gx; int32_t *gy; int32_t *gvx; int32_t *gvy; int32_t *wall_count; int32_t *bounce_event; int32_t *fold_angle;
	uint8_t *wall_mode; uint8_t *walls;
	PackedInt32Array *events;

	bool has_player = false;
	i64 player_x = 0, player_y = 0;
	bool has_enemies = false;
	IntView e_used, e_gen, e_x, e_y;

	inline i64 isin(i64 a) const { return sin_t[a & K[C_ANGLE_MASK]]; }
	inline i64 icos(i64 a) const { return sin_t[(a + K[C_QUARTER_TURN]) & K[C_ANGLE_MASK]]; }
	// Angle of a vector
	i64 iatan2(i64 x, i64 y) const {
		Sim s;
		s.K = K;
		s.atan_t = atan_t;
		return s.iatan2(x, y);
	}

	// Angle from a laser to the player
	i64 aim_angle(i64 i) const {
		return has_player ? iatan2(player_x - x_pos[i], player_y - y_pos[i]) : (i64)angle[i];
	}
	// Test for a point outside the field
	bool outside(i64 x, i64 y) const {
		const i64 m = K[C_DESPAWN_MARGIN];
		return x < -m || x > K[C_FIELD_WIDTH] + m || y < -m || y > K[C_FIELD_HEIGHT] + m;
	}
	// Adds the head to a curvy laser's body
	void add_point(i64 i) {
		const i64 mp = K[C_L_MAX_POINTS];
		const i64 head = ((i64)point_head[i] + 1) % mp;
		point_head[i] = (int32_t)head;
		points_x[i * mp + head] = x_pos[i];
		points_y[i * mp + head] = y_pos[i];
		point_count[i] = (int32_t)imin((i64)point_count[i] + 1, length[i]);
	}
	// Adds a corner to a FOLDED laser: its head goes on from here
	void add_corner(i64 i, i64 x, i64 y) {
		const i64 mp = K[C_L_MAX_POINTS];
		const i64 head = ((i64)point_head[i] + 1) % mp;
		point_head[i] = (int32_t)head;
		points_x[i * mp + head] = (int32_t)x;
		points_y[i * mp + head] = (int32_t)y;
		point_count[i] = (int32_t)imin((i64)point_count[i] + 1, mp);
	}
	// Moves the first point of a FOLDED laser
	void move_head(i64 i, i64 x, i64 y) {
		const i64 index = i * K[C_L_MAX_POINTS] + point_head[i];
		points_x[index] = (int32_t)x;
		points_y[index] = (int32_t)y;
	}
	// Keeps a FOLDED laser as long as it should be, measured along its body
	void cut_tail(i64 i) {
		i64 left = imin(length[i], travelled[i]);
		for (i64 k = 0; k < (i64)point_count[i] - 1; k++) {
			const i64 a = laser_point_index(K, i, point_head[i], k);
			const i64 b = laser_point_index(K, i, point_head[i], k + 1);
			const i64 by_x = (i64)points_x[b] - points_x[a], by_y = (i64)points_y[b] - points_y[a];
			const i64 d = Sim::isqrt(by_x * by_x + by_y * by_y);
			if (d > 0 && d >= left) {
				points_x[b] = (int32_t)(points_x[a] + by_x * left / d);
				points_y[b] = (int32_t)(points_y[a] + by_y * left / d);
				point_count[i] = (int32_t)(k + 2);
				return;
			}
			left -= d;
		}
	}
	// Bounces a laser's head on the edges of the field when it goes out: true
	// if it did, and where it touched
	bool bounce(i64 i, i64 from_x, i64 from_y, i64 &corner_x, i64 &corner_y) {
		const i64 w = walls[i], width_ = K[C_FIELD_WIDTH], height_ = K[C_FIELD_HEIGHT];
		const i64 by_x = x_pos[i] - from_x, by_y = y_pos[i] - from_y;
		i64 edge_x = -1, edge_y = -1;
		if ((w & K[C_WALL_LEFT]) && x_pos[i] < 0 && by_x < 0) {
			edge_x = 0;
		} else if ((w & K[C_WALL_RIGHT]) && x_pos[i] > width_ && by_x > 0) {
			edge_x = width_;
		}
		if ((w & K[C_WALL_TOP]) && y_pos[i] < 0 && by_y < 0) {
			edge_y = 0;
		} else if ((w & K[C_WALL_BOTTOM]) && y_pos[i] > height_ && by_y > 0) {
			edge_y = height_;
		}
		if (edge_x == -1 && edge_y == -1) {
			return false;
		}
		corner_x = edge_x;
		corner_y = edge_y;
		if (edge_y == -1) {
			corner_y = from_y + by_y * (edge_x - from_x) / by_x;
		} else if (edge_x == -1) {
			corner_x = from_x + by_x * (edge_y - from_y) / by_y;
		}
		if (edge_x != -1) {
			x_pos[i] = (int32_t)(2 * edge_x - x_pos[i]);
			angle[i] = (int32_t)((K[C_ANGLE_UNIT] / 2 - angle[i]) & K[C_ANGLE_MASK]);
			gvx[i] = (int32_t)(-(i64)gvx[i]);
		}
		if (edge_y != -1) {
			y_pos[i] = (int32_t)(2 * edge_y - y_pos[i]);
			angle[i] = (int32_t)((-angle[i]) & K[C_ANGLE_MASK]);
			gvy[i] = (int32_t)(-(i64)gvy[i]);
		}
		wall_count[i] -= 1;
		queue_event_at(i, bounce_event[i], wall_count[i]);
		return true;
	}
	// A curvy laser that left the field comes back on the other side
	void wrap_around(i64 i) {
		const i64 w = walls[i], width_ = K[C_FIELD_WIDTH], height_ = K[C_FIELD_HEIGHT];
		const i64 r = laser_current_width(K, kind[i], width[i], scale[i], grow_frames[i], age[i], warn[i]) / 2;
		bool moved = true;
		if ((w & K[C_WALL_LEFT]) && x_pos[i] < -r) {
			x_pos[i] = (int32_t)(x_pos[i] + width_ + 2 * r);
		} else if ((w & K[C_WALL_RIGHT]) && x_pos[i] > width_ + r) {
			x_pos[i] = (int32_t)(x_pos[i] - width_ - 2 * r);
		} else {
			moved = false;
		}
		if ((w & K[C_WALL_TOP]) && y_pos[i] < -r) {
			y_pos[i] = (int32_t)(y_pos[i] + height_ + 2 * r);
			moved = true;
		} else if ((w & K[C_WALL_BOTTOM]) && y_pos[i] > height_ + r) {
			y_pos[i] = (int32_t)(y_pos[i] - height_ - 2 * r);
			moved = true;
		}
		if (moved) {
			wall_count[i] -= 1;
		}
	}
	// Moves a straight laser. Once it has bounced (FOLDED), its body follows
	// its head around the corners
	void fly_straight(i64 i) {
		const i64 folded = K[C_LK_FOLDED], mask = K[C_ANGLE_MASK];
		const i64 from_x = x_pos[i], from_y = y_pos[i];
		i64 tail_x, tail_y;
		laser_end_point(K, sin_t, kind[i], x_pos[i], y_pos[i], angle[i], length[i], travelled[i], tail_x, tail_y);
		if (kind[i] == folded) {
			const i64 half = K[C_ANGLE_UNIT] / 2;
			if (iabs((((i64)angle[i] - fold_angle[i] + half) & mask) - half) >= K[C_FOLD_ANGLE]) {
				add_corner(i, x_pos[i], y_pos[i]);
				fold_angle[i] = angle[i];
			}
		}
		x_pos[i] = (int32_t)(x_pos[i] + icos(angle[i]) * speed[i] / K[C_TRIG_SCALE]);
		y_pos[i] = (int32_t)(y_pos[i] + isin(angle[i]) * speed[i] / K[C_TRIG_SCALE]);
		travelled[i] = (int32_t)((i64)travelled[i] + speed[i]);
		i64 corner_x, corner_y;
		if (wall_count[i] > 0 && bounce(i, from_x, from_y, corner_x, corner_y)) {
			if (kind[i] == K[C_LK_SHOT]) {
				kind[i] = (uint8_t)folded;
				point_count[i] = 0;
				add_corner(i, tail_x, tail_y);
				add_corner(i, corner_x, corner_y);
			} else {
				move_head(i, corner_x, corner_y);
			}
			add_corner(i, x_pos[i], y_pos[i]);
			fold_angle[i] = angle[i];
		}
		if (kind[i] == folded) {
			move_head(i, x_pos[i], y_pos[i]);
			cut_tail(i);
		}
	}
	// Queues a laser event
	void queue_event(i64 i, i64 param) { queue_event_at(i, event_address[i], param); }
	// Queues a laser event at a label (address + 1, 0 = none)
	void queue_event_at(i64 i, i64 address, i64 param) {
		if (address == 0 || owner[i] == -1) {
			return;
		}
		i64 laser_length = length[i];
		if (kind[i] == K[C_LK_SHOT] || kind[i] == K[C_LK_FOLDED]) {
			laser_length = imin(length[i], travelled[i]);
		} else if (kind[i] == K[C_LK_CURVE]) {
			laser_length = ((i64)point_count[i] - 1) * speed[i];
		}
		const int32_t values[EVENT_SIZE] = { owner[i], owner_gen[i], (int32_t)(address - 1), x_pos[i], y_pos[i],
			angle[i], speed[i], (int32_t)param, color[i], -1, 0, (int32_t)laser_length };
		const i64 size = events->size();
		events->resize(size + EVENT_SIZE);   // once: push_back would do it for each value
		std::copy(values, values + EVENT_SIZE, events->ptrw() + size);
	}
	// Changes the width over some frames
	void tween_scale(i64 i, i64 target, i64 frames) {
		target = imax(target, 0);
		if (frames <= 0) {
			scale[i] = (int32_t)target;
			scale_frames[i] = 0;
		} else {
			scale_target[i] = (int32_t)target;
			scale_frames[i] = (int32_t)frames;
		}
	}
	// Changes the opacity over some frames
	void tween_alpha(i64 i, i64 target, i64 frames) {
		target = iclamp(target, 0, K[C_OPAQUE]);
		if (frames <= 0) {
			alpha[i] = (int32_t)target;
			alpha_frames[i] = 0;
		} else {
			alpha_target[i] = (int32_t)target;
			alpha_frames[i] = (int32_t)frames;
		}
	}

	// Runs the laser's steps
	void run_steps(i64 i) {
		const i64 per_laser = (i64)K[C_MAX_STEPS] * K[C_STEP_SIZE];
		const i64 mask = K[C_ANGLE_MASK];
		while (step_index[i] < step_count[i]) {
			const i64 base = i * per_laser + (i64)step_index[i] * K[C_STEP_SIZE];
			const i64 kind_ = steps[base];
			const i64 frames = steps[base + 1];
			const i64 a = steps[base + 2];
			const i64 b = steps[base + 3];
			if (step_timer[i] == 0) {
				if (kind_ == K[C_S_POP]) {
					queue_event(i, a);
					is_used[i] = 0;
					return;
				} else if (kind_ == K[C_S_SPEED]) {
					speed[i] = (int32_t)imax(a, 0);
				} else if (kind_ == K[C_S_TURN]) {
					angle[i] = (int32_t)(((i64)angle[i] + a) & mask);
				} else if (kind_ == K[C_S_ANGLE]) {
					angle[i] = (int32_t)(a & mask);
				} else if (kind_ == K[C_S_AIM]) {
					angle[i] = (int32_t)aim_angle(i);
					if (a > 0) {
						speed[i] = (int32_t)a;
					}
				} else if (kind_ == K[C_S_SIZE]) {
					tween_scale(i, a, frames);
				} else if (kind_ == K[C_S_FADE]) {
					tween_alpha(i, a, frames);
				} else if (kind_ == K[C_S_GHOST]) {
					ghost[i] = change_ghost(age[i], ghost[i], a != 0, frames);
				}
			}
			if (frames > 0) {
				if (kind_ == K[C_S_ACCEL]) {
					speed[i] = (int32_t)imax((i64)speed[i] + a, 0);
				} else if (kind_ == K[C_S_CURVE]) {
					angle[i] = (int32_t)(((i64)angle[i] + a) & mask);
				} else if (kind_ == K[C_S_HOME]) {
					const i64 half = K[C_ANGLE_UNIT] / 2;
					const i64 diff = ((aim_angle(i) - angle[i] + half) & mask) - half;
					angle[i] = (int32_t)(((i64)angle[i] + iclamp(diff, -a, a)) & mask);
				}
			}
			if (kind_ == K[C_S_EMIT]) {
				if (step_timer[i] == 0 || (a > 0 && step_timer[i] % a == 0)) {
					queue_event(i, b);
				}
			}
			step_timer[i] += 1;
			if (step_timer[i] < frames) {
				break;
			}
			step_index[i] = (uint8_t)(step_index[i] + 1);
			step_timer[i] = 0;
			if (frames > 0) {
				break;
			}
		}
	}

	// Simulates one frame of the lasers
	void run() {
		const i64 mask = K[C_ANGLE_MASK];
		for (i64 i = 0; i < K[C_L_MAX]; i++) {
			if (is_used[i] == 0) {
				continue;
			}
			if (freeze[i] > 0) {
				freeze[i] -= 1;
				continue;
			}
			age[i] += 1;
			if (scale_frames[i] > 0) {
				scale[i] = (int32_t)(scale[i] + ((i64)scale_target[i] - scale[i]) / scale_frames[i]);
				scale_frames[i] -= 1;
			}
			if (alpha_frames[i] > 0) {
				alpha[i] = (int32_t)(alpha[i] + ((i64)alpha_target[i] - alpha[i]) / alpha_frames[i]);
				alpha_frames[i] -= 1;
			}
			if (accel_frames[i] != 0) {
				speed[i] = (int32_t)((i64)speed[i] + accel[i]);
				if (accel[i] < 0 && speed[i] <= 0) {
					speed[i] = 0;
					accel_frames[i] = 0;
				} else if (accel_frames[i] > 0) {
					accel_frames[i] -= 1;
				}
			}
			if (curve_frames[i] != 0) {
				angle[i] = (int32_t)(((i64)angle[i] + curve[i]) & mask);
				if (curve_frames[i] > 0) {
					curve_frames[i] -= 1;
				}
			}
			if (step_index[i] < step_count[i]) {
				run_steps(i);
				if (is_used[i] == 0) {
					continue;   // popped
				}
			}
			if (kind[i] == K[C_LK_FIXED]) {
				if (attached[i] && owner[i] != -1 && has_enemies) {
					const i64 o = owner[i];
					if (e_used[o] && e_gen[o] == owner_gen[i]) {
						x_pos[i] = (int32_t)e_x[o];
						y_pos[i] = (int32_t)e_y[o];
					}
				}
				angle[i] = (int32_t)(((i64)angle[i] + spin[i]) & mask);
				if ((i64)age[i] >= (i64)warn[i] + active[i] + fade_frames[i]) {
					is_used[i] = 0;
				}
			} else if (kind[i] == K[C_LK_SHOT] || kind[i] == K[C_LK_FOLDED]) {
				fly_straight(i);
				i64 tx, ty;
				if (kind[i] == K[C_LK_SHOT]) {
					laser_end_point(K, sin_t, kind[i], x_pos[i], y_pos[i], angle[i], length[i], travelled[i], tx, ty);
				} else {
					const i64 tail = laser_point_index(K, i, point_head[i], (i64)point_count[i] - 1);
					tx = points_x[tail];
					ty = points_y[tail];
				}
				if (outside(x_pos[i], y_pos[i]) && outside(tx, ty) && travelled[i] > length[i]) {
					is_used[i] = 0;
				}
			} else if (kind[i] == K[C_LK_CURVE]) {
				angle[i] = (int32_t)(((i64)angle[i] + spin[i]) & mask);
				const i64 from_x = x_pos[i], from_y = y_pos[i];
				gvx[i] = (int32_t)((i64)gvx[i] + gx[i]);
				gvy[i] = (int32_t)((i64)gvy[i] + gy[i]);
				x_pos[i] = (int32_t)(x_pos[i] + icos(angle[i]) * speed[i] / K[C_TRIG_SCALE] + gvx[i] / K[C_GRAVITY_SHIFT]);
				y_pos[i] = (int32_t)(y_pos[i] + isin(angle[i]) * speed[i] / K[C_TRIG_SCALE] + gvy[i] / K[C_GRAVITY_SHIFT]);
				if (wall_count[i] > 0) {
					if (wall_mode[i] == K[C_WM_BOUNCE]) {
						i64 corner_x, corner_y;
						bounce(i, from_x, from_y, corner_x, corner_y);
					} else {
						wrap_around(i);
					}
				}
				add_point(i);
				const i64 tail = laser_point_index(K, i, point_head[i], (i64)point_count[i] - 1);
				if (outside(x_pos[i], y_pos[i]) && outside(points_x[tail], points_y[tail])) {
					is_used[i] = 0;
				}
			}
		}
	}

	// Applies a step to a group of lasers
	void group_step(i64 g, i64 step_kind, i64 frames, i64 a, i64 b) {
		const i64 mask = K[C_ANGLE_MASK];
		for (i64 i = 0; i < K[C_L_MAX]; i++) {
			if (is_used[i] != 1 || (g != -1 && group[i] != g)) {
				continue;
			}
			if (step_kind == K[C_S_SPEED]) {
				speed[i] = (int32_t)imax(a, 0);
			} else if (step_kind == K[C_S_TURN]) {
				angle[i] = (int32_t)(((i64)angle[i] + a) & mask);
			} else if (step_kind == K[C_S_ANGLE]) {
				angle[i] = (int32_t)(a & mask);
			} else if (step_kind == K[C_S_AIM]) {
				angle[i] = (int32_t)aim_angle(i);
				if (a > 0 && kind[i] != K[C_LK_FIXED]) {
					speed[i] = (int32_t)a;
				}
			} else if (step_kind == K[C_S_LOOK]) {
				color[i] = (int32_t)b;
			} else if (step_kind == K[C_S_POP]) {
				queue_event(i, a);
				is_used[i] = 0;
			} else if (step_kind == K[C_S_EMIT]) {
				queue_event(i, a);
			} else if (step_kind == K[C_S_SIZE]) {
				tween_scale(i, a, frames);
			} else if (step_kind == K[C_S_FADE]) {
				tween_alpha(i, a, frames);
			} else if (step_kind == K[C_S_GHOST]) {
				ghost[i] = change_ghost(age[i], ghost[i], a != 0, frames);
			}
		}
	}
};

// Takes every laser array
#define TAKE_L(T, field) Taken<T> tl_##field(lasers, #field); ls.field = tl_##field.array.ptrw();
// Every array of the LaserManager, taken out while C++ works on it
#define TAKE_LASERS \
TAKE_L(PackedByteArray, is_used) \
TAKE_L(PackedByteArray, kind) \
TAKE_L(PackedInt32Array, owner) \
TAKE_L(PackedInt32Array, owner_gen) \
TAKE_L(PackedByteArray, attached) \
TAKE_L(PackedInt32Array, event_address) \
TAKE_L(PackedInt32Array, x_pos) \
TAKE_L(PackedInt32Array, y_pos) \
TAKE_L(PackedInt32Array, angle) \
TAKE_L(PackedInt32Array, speed) \
TAKE_L(PackedInt32Array, spin) \
TAKE_L(PackedInt32Array, length) \
TAKE_L(PackedInt32Array, width) \
TAKE_L(PackedInt32Array, warn) \
TAKE_L(PackedInt32Array, active) \
TAKE_L(PackedInt32Array, grow_frames) \
TAKE_L(PackedInt32Array, fade_frames) \
TAKE_L(PackedInt32Array, age) \
TAKE_L(PackedInt32Array, travelled) \
TAKE_L(PackedInt32Array, color) \
TAKE_L(PackedByteArray, group) \
TAKE_L(PackedInt32Array, freeze) \
TAKE_L(PackedInt32Array, scale) \
TAKE_L(PackedInt32Array, scale_target) \
TAKE_L(PackedInt32Array, scale_frames) \
TAKE_L(PackedInt32Array, alpha) \
TAKE_L(PackedInt32Array, ghost) \
TAKE_L(PackedInt32Array, alpha_target) \
TAKE_L(PackedInt32Array, alpha_frames) \
TAKE_L(PackedByteArray, step_count) \
TAKE_L(PackedByteArray, step_index) \
TAKE_L(PackedInt32Array, step_timer) \
TAKE_L(PackedInt32Array, steps) \
TAKE_L(PackedInt32Array, points_x) \
TAKE_L(PackedInt32Array, points_y) \
TAKE_L(PackedInt32Array, point_count) \
TAKE_L(PackedInt32Array, point_head) \
TAKE_L(PackedInt32Array, accel) \
TAKE_L(PackedInt32Array, accel_frames) \
TAKE_L(PackedInt32Array, curve) \
TAKE_L(PackedInt32Array, curve_frames) \
TAKE_L(PackedInt32Array, gx) \
TAKE_L(PackedInt32Array, gy) \
TAKE_L(PackedInt32Array, gvx) \
TAKE_L(PackedInt32Array, gvy) \
TAKE_L(PackedInt32Array, wall_count) \
TAKE_L(PackedInt32Array, bounce_event) \
TAKE_L(PackedInt32Array, fold_angle) \
TAKE_L(PackedByteArray, wall_mode) \
TAKE_L(PackedByteArray, walls) \
Taken<PackedInt32Array> tl_events(lasers, "events"); ls.events = &tl_events.array;

// Sets up the laser simulation
static void laser_setup(LaserSim &ls, const Variant &player, const PackedInt32Array &sin_table,
		const PackedInt32Array &atan_table, const PackedInt32Array &constants) {
	ls.K = constants.ptr();
	ls.sin_t = sin_table.ptr();
	ls.atan_t = atan_table.ptr();
	if (player.get_type() == Variant::OBJECT) {
		ls.has_player = true;
		ls.player_x = (i64)vget(player, "x_pos");
		ls.player_y = (i64)vget(player, "y_pos");
	}
}

// Simulates one frame of the lasers
void BulletCore::laser_step(Variant lasers, const Variant &enemies, const Variant &player,
		const PackedInt32Array &sin_table, const PackedInt32Array &atan_table, const PackedInt32Array &constants) {
	ERR_FAIL_COND_MSG(lasers.get_type() != Variant::OBJECT, "BulletCore.laser_step: lasers is null");
	ERR_FAIL_COND_MSG(!has_all_constants(constants), "BulletCore: CORE_CONSTANTS has the wrong size (old bullet_manager.gd?)");
	LaserSim ls;
	laser_setup(ls, player, sin_table, atan_table, constants);
	if (enemies.get_type() == Variant::OBJECT) {
		ls.has_enemies = true;
		ls.e_used.load(enemies, "is_used");
		ls.e_gen.load(enemies, "generation");
		ls.e_x.load(enemies, "x_pos");
		ls.e_y.load(enemies, "y_pos");
	}
	TAKE_LASERS
	ls.run();
}

// Applies a step to a group of lasers
void BulletCore::laser_group_step(Variant lasers, const Variant &player, int64_t g, int64_t kind, int64_t frames,
		int64_t a, int64_t b, const PackedInt32Array &sin_table, const PackedInt32Array &atan_table,
		const PackedInt32Array &constants) {
	ERR_FAIL_COND_MSG(lasers.get_type() != Variant::OBJECT, "BulletCore.laser_group_step: lasers is null");
	ERR_FAIL_COND_MSG(!has_all_constants(constants), "BulletCore: CORE_CONSTANTS has the wrong size (old bullet_manager.gd?)");
	LaserSim ls;
	laser_setup(ls, player, sin_table, atan_table, constants);
	TAKE_LASERS
	ls.group_step(g, kind, frames, a, b);
}

// ---------------------------------------------------------------------------
// Laser triangles for LaserRenderer (version 5), = LaserRenderer.build_gd
// ---------------------------------------------------------------------------

// Where each value sits in laser_mesh's `params` (LaserRenderer.mesh_params)
enum LaserMeshParam {
	LM_FROM_32,          // px: lasers this wide or wider use the 32 sheet
	LM_FROM_64,          // px: ... the 64 sheet (huge when there is none)
	LM_SHEET_16_W, LM_SHEET_16_H,
	LM_SHEET_32_W, LM_SHEET_32_H,
	LM_SHEET_64_W, LM_SHEET_64_H,
	LM_WARNING_WIDTH,    // px
	LM_WARNING_ALPHA,
	LM_COUNT
};

// Triangles drawn with one sheet
struct LaserBatch {
	std::vector<Vector2> points;
	std::vector<Vector2> uvs;
	std::vector<Color> colors;
	std::vector<int32_t> indices;
	double inv_w = 1.0, inv_h = 1.0;   // 1 / the sheet's size

	// A quad: corners p0 (src's top left), p1 (top right), p2, p3; src in texels
	void quad(Vector2 p0, Vector2 p1, Vector2 p2, Vector2 p3, double sx, double sy, double sw, double sh, const Color &tint) {
		const int32_t v = (int32_t)points.size();
		const float u0 = (float)(sx * inv_w), v0 = (float)(sy * inv_h);
		const float u1 = (float)((sx + sw) * inv_w), v1 = (float)((sy + sh) * inv_h);
		points.push_back(p0);
		points.push_back(p1);
		points.push_back(p2);
		points.push_back(p3);
		uvs.push_back(Vector2(u0, v0));
		uvs.push_back(Vector2(u1, v0));
		uvs.push_back(Vector2(u1, v1));
		uvs.push_back(Vector2(u0, v1));
		for (int k = 0; k < 4; k++) {
			colors.push_back(tint);
		}
		const int32_t q[6] = { v, v + 1, v + 2, v, v + 2, v + 3 };
		indices.insert(indices.end(), q, q + 6);
	}

	// As an Array: [points, uvs, colors, indices]
	Array to_array() const {
		PackedVector2Array p, u;
		PackedColorArray c;
		PackedInt32Array idx;
		p.resize((int64_t)points.size());
		u.resize((int64_t)uvs.size());
		c.resize((int64_t)colors.size());
		idx.resize((int64_t)indices.size());
		if (!points.empty()) {
			std::copy(points.begin(), points.end(), p.ptrw());
			std::copy(uvs.begin(), uvs.end(), u.ptrw());
			std::copy(colors.begin(), colors.end(), c.ptrw());
			std::copy(indices.begin(), indices.end(), idx.ptrw());
		}
		Array out;
		out.push_back(p);
		out.push_back(u);
		out.push_back(c);
		out.push_back(idx);
		return out;
	}
};

// A laser's body from a to b: the body texels repeated along it (straight lasers)
static void laser_mesh_body(LaserBatch &out, double sx, double sy, double sw, double sh,
		Vector2 a, Vector2 b, double width, const Color &tint) {
	const double length = a.distance_to(b);
	if (length <= 0.0) {
		return;
	}
	const double tile = std::max(width * sh / sw, 1.0);
	const Vector2 along = (a - b) / (real_t)length;
	const Vector2 across = Vector2(-along.y, along.x) * (real_t)(width / 2.0);
	double done = 0.0;
	while (done < length) {
		double phase = std::fmod(done, tile);
		if (tile - phase < 0.01) {   // float rounding: we're at the start of the next copy
			phase = 0.0;
		}
		const double piece = std::min(tile - phase, length - done);
		const Vector2 p = b + along * (real_t)done;
		const Vector2 q = p + along * (real_t)piece;
		out.quad(p + across, p - across, q - across, q + across, sx, sy + phase / tile * sh, sw, piece / tile * sh, tint);
		done += piece;
	}
}

// A laser's end at `at`, sticking out along `outward`
static void laser_mesh_cap(LaserBatch &out, double sx, double sy, double sw, double sh, bool is_bottom,
		Vector2 at, Vector2 outward, double width, const Color &tint) {
	if (outward.is_zero_approx()) {
		return;
	}
	const Vector2 forward = outward.normalized() * (real_t)(width / 2.0);
	const Vector2 across = Vector2(-forward.y, forward.x);
	if (is_bottom) {
		out.quad(at + across, at - across, at + forward - across, at + forward + across, sx, sy, sw, sh, tint);
	} else {
		out.quad(at + forward - across, at + forward + across, at + across, at - across, sx, sy, sw, sh, tint);
	}
}

// Test for a laser that went around the field between two points, in px (LaserRenderer.is_gap)
static bool laser_mesh_gap(const int32_t *K, Vector2 a, Vector2 b) {
	return std::fabs((double)b.x - a.x) > K[C_FIELD_WIDTH] / (2.0 * K[C_UNIT]) || std::fabs((double)b.y - a.y) > K[C_FIELD_HEIGHT] / (2.0 * K[C_UNIT]);
}

// Which way a segment's end is cut, next to a segment going along `other` (LaserRenderer.join_side)
static Vector2 laser_mesh_join(Vector2 along, double length, Vector2 other, double half) {
	const Vector2 side(-along.y, along.x);
	const double other_length = other.length();
	const Vector2 other_along = other / (real_t)other_length;
	const double turn = 1.0 + along.dot(other_along);
	if (turn < 0.25) {   // LaserRenderer.SHARPEST_JOIN
		return side;
	}
	const Vector2 joined = (side + Vector2(-other_along.y, other_along.x)) / (real_t)turn;
	if (std::fabs((double)joined.dot(along)) * half > std::min(length, other_length)) {
		return side;
	}
	return joined;
}

// The body of a bounced laser: a band per segment, cut at the corners (LaserRenderer.add_folds)
static void laser_mesh_folds(LaserBatch &out, std::vector<Vector2> &curve, double sx, double sw, double sh, double width, const Color &tint) {
	size_t kept = 1;
	for (size_t k = 1; k < curve.size(); k++) {
		if (curve[k].distance_to(curve[kept - 1]) > 0.01) {
			curve[kept] = curve[k];
			kept++;
		}
	}
	curve.resize(kept);
	const double tile = std::max(width * sh / sw, 1.0);
	const float u0 = (float)(sx * out.inv_w), u1 = (float)((sx + sw) * out.inv_w);
	const double half = width / 2.0;
	double v = 2.0;
	for (i64 k = (i64)kept - 2; k >= 0; k--) {
		const Vector2 tail = curve[k + 1], head = curve[k];
		const double length = head.distance_to(tail);
		const Vector2 along = (head - tail) / (real_t)length;
		Vector2 tail_side(-along.y, along.x);
		Vector2 head_side = tail_side;
		if (k + 2 < (i64)kept) {
			tail_side = laser_mesh_join(along, length, curve[k + 1] - curve[k + 2], half);
		}
		if (k > 0) {
			head_side = laser_mesh_join(along, length, curve[k - 1] - curve[k], half);
		}
		const int32_t o = (int32_t)out.points.size();
		const double tail_shift = tail_side.dot(along) * half / tile;
		const double head_shift = head_side.dot(along) * half / tile;
		const double end = v + length / tile;
		out.points.push_back(tail + tail_side * (real_t)half);
		out.points.push_back(tail - tail_side * (real_t)half);
		out.points.push_back(head - head_side * (real_t)half);
		out.points.push_back(head + head_side * (real_t)half);
		out.uvs.push_back(Vector2(u0, (float)(v + tail_shift)));
		out.uvs.push_back(Vector2(u1, (float)(v - tail_shift)));
		out.uvs.push_back(Vector2(u1, (float)(end - head_shift)));
		out.uvs.push_back(Vector2(u0, (float)(end + head_shift)));
		out.colors.insert(out.colors.end(), 4, tint);
		const int32_t q[6] = { o, o + 1, o + 2, o, o + 2, o + 3 };
		out.indices.insert(out.indices.end(), q, q + 6);
		v = end;
	}
}

// Builds every laser's triangles. Returns 6 batches, [points, uvs, colors,
// indices] each: index sheet * 2 (0 = 16, 1 = 32, 2 = 64 px sheet) for the
// lasers, sheet * 2 + 1 for their warning lines (they have no core)
Array BulletCore::laser_mesh(const Variant &lasers, const PackedFloat32Array &params,
		const PackedInt32Array &sin_table, const PackedInt32Array &constants) {
	Array result;
	ERR_FAIL_COND_V_MSG(lasers.get_type() != Variant::OBJECT, result, "BulletCore.laser_mesh: lasers is null");
	ERR_FAIL_COND_V_MSG(!has_all_constants(constants), result, "BulletCore: CORE_CONSTANTS has the wrong size (old bullet_manager.gd?)");
	ERR_FAIL_COND_V_MSG(params.size() != LM_COUNT, result, "BulletCore.laser_mesh: params has the wrong size (old laser_renderer.gd?)");
	const int32_t *K = constants.ptr();
	const int32_t *sin_t = sin_table.ptr();
	const float *P = params.ptr();

	IntView used, kind, alpha, width, scale, grow, age, warn, active, fade, color, ghost;
	IntView x_pos, y_pos, angle, length, travelled, count, head, px, py;
	used.load(lasers, "is_used");
	kind.load(lasers, "kind");
	alpha.load(lasers, "alpha");
	width.load(lasers, "width");
	scale.load(lasers, "scale");
	grow.load(lasers, "grow_frames");
	age.load(lasers, "age");
	warn.load(lasers, "warn");
	active.load(lasers, "active");
	fade.load(lasers, "fade_frames");
	ghost.load(lasers, "ghost");
	color.load(lasers, "color");
	x_pos.load(lasers, "x_pos");
	y_pos.load(lasers, "y_pos");
	angle.load(lasers, "angle");
	length.load(lasers, "length");
	travelled.load(lasers, "travelled");
	count.load(lasers, "point_count");
	head.load(lasers, "point_head");
	px.load(lasers, "points_x");
	py.load(lasers, "points_y");

	LaserBatch batches[6];
	const double sheet_w[3] = { P[LM_SHEET_16_W], P[LM_SHEET_32_W], P[LM_SHEET_64_W] };
	const double sheet_h[3] = { P[LM_SHEET_16_H], P[LM_SHEET_32_H], P[LM_SHEET_64_H] };
	for (int s = 0; s < 6; s++) {
		batches[s].inv_w = sheet_w[s / 2] > 0.0 ? 1.0 / sheet_w[s / 2] : 1.0;
		batches[s].inv_h = sheet_h[s / 2] > 0.0 ? 1.0 / sheet_h[s / 2] : 1.0;
	}
	const double unit = K[C_UNIT];
	const i64 max_points = K[C_L_MAX_POINTS];
	std::vector<Vector2> curve;
	curve.reserve((size_t)max_points);

	for (i64 i = 0; i < K[C_L_MAX]; i++) {
		if (used[i] == 0 || alpha[i] <= 0) {
			continue;   // free, or invisible (it still hurts)
		}
		const i64 k_kind = kind[i];
		double w = laser_current_width(K, k_kind, width[i], scale[i], grow[i], age[i], warn[i]) / unit;
		Color tint(1, 1, 1, (float)(alpha[i] / (double)K[C_OPAQUE] * ghost_opacity(age[i], ghost[i]) / 256.0));
		bool warning = false;
		if (k_kind == K[C_LK_FIXED]) {
			const i64 a = age[i], wn = warn[i], on = active[i];
			if (a < wn) {
				// Warning line: thin and see-through
				w = P[LM_WARNING_WIDTH];
				tint.a *= P[LM_WARNING_ALPHA];
				warning = true;
			} else if (a < wn + grow[i]) {
				// Widening from the warning line: never thinner than the line was
				w = std::max(w, (double)P[LM_WARNING_WIDTH]);
			} else if (a >= wn + on) {
				// Fading out: thinner and more transparent
				const i64 f = fade[i];
				const double t = f > 0 ? (double)(a - wn - on) / f : 1.0;
				w *= 1.0 - t;
				tint.a *= (float)(1.0 - t);
			}
		}
		if (w <= 0.0) {
			continue;
		}

		// The sheet, and the cell's parts for this color
		const int sheet = (w >= P[LM_FROM_64]) ? 2 : (w >= P[LM_FROM_32] ? 1 : 0);
		const double cell = sheet_w[sheet] / K[C_COLOR_COUNT];
		const double x = color[i] * cell + 0.5;   // half a pixel in: no bleeding from the neighbors
		const double cw = cell - 1.0;
		LaserBatch &out = batches[sheet * 2 + (warning ? 1 : 0)];

		if (laser_has_points(K, k_kind)) {
			const i64 n = imin(count[i], max_points);
			if (n < 2) {
				continue;
			}
			// The points, head (0) to tail
			curve.clear();
			for (i64 k = 0; k < n; k++) {
				const i64 index = laser_point_index(K, i, head[i], k);
				curve.push_back(Vector2((real_t)(px[index] / unit), (real_t)(py[index] / unit)));
			}
			if (k_kind != K[C_LK_CURVE]) {
				laser_mesh_folds(out, curve, x, cw, cell, w, tint);
				const i64 last = (i64)curve.size() - 1;
				if (last > 0) {   // (the caps as on a straight laser)
					laser_mesh_cap(out, x, cell / 2.0, cw, cell / 2.0, false, curve[last], curve[last] - curve[last - 1], w, tint);
					laser_mesh_cap(out, x, cell * 2.0, cw, cell / 2.0, true, curve[0], curve[0] - curve[1], w, tint);
				}
				continue;
			}
			// The body: one strip, two vertices per point. UV.y = 2 + the position
			// along the body pattern (the shaders wrap it: SpriteShaders.LASER_WRAP)
			const double tile = std::max(w * cell / cw, 1.0);
			const float u0 = (float)(x * out.inv_w), u1 = (float)((x + cw) * out.inv_w);
			const int32_t base = (int32_t)out.points.size();
			out.points.resize(out.points.size() + n * 2);
			out.uvs.resize(out.uvs.size() + n * 2);
			Vector2 along(0, -1);
			double v = 2.0;
			for (i64 k = n - 1; k >= 0; k--) {
				const Vector2 p = curve[k];
				if (k < n - 1 && !laser_mesh_gap(K, p, curve[k + 1])) {
					v += p.distance_to(curve[k + 1]) / tile;
				}
				// Toward the head, averaged over the point's two segments
				i64 before = imax(k - 1, 0), after = imin(k + 1, n - 1);
				if (laser_mesh_gap(K, curve[before], p)) {
					before = k;
				}
				if (laser_mesh_gap(K, p, curve[after])) {
					after = k;
				}
				const Vector2 d = curve[before] - curve[after];
				if (!d.is_zero_approx()) {
					along = d.normalized();
				}
				const Vector2 across = Vector2(-along.y, along.x) * (real_t)(w / 2.0);
				out.points[base + k * 2] = p + across;
				out.points[base + k * 2 + 1] = p - across;
				out.uvs[base + k * 2] = Vector2(u0, (float)v);
				out.uvs[base + k * 2 + 1] = Vector2(u1, (float)v);
			}
			out.colors.insert(out.colors.end(), (size_t)(n * 2), tint);
			for (i64 k = 0; k < n - 1; k++) {
				if (laser_mesh_gap(K, curve[k], curve[k + 1])) {
					continue;
				}
				const int32_t o = base + (int32_t)k * 2;
				const int32_t q[6] = { o, o + 1, o + 3, o, o + 3, o + 2 };
				out.indices.insert(out.indices.end(), q, q + 6);
			}
			// Caps: past the head (point 0) and past the tail
			laser_mesh_cap(out, x, cell / 2.0, cw, cell / 2.0, false, curve[0], curve[0] - curve[1], w, tint);
			laser_mesh_cap(out, x, cell * 2.0, cw, cell / 2.0, true, curve[n - 1], curve[n - 1] - curve[n - 2], w, tint);
		} else {
			i64 ex, ey;
			laser_end_point(K, sin_t, k_kind, x_pos[i], y_pos[i], angle[i], length[i], travelled[i], ex, ey);
			const Vector2 a((real_t)(x_pos[i] / unit), (real_t)(y_pos[i] / unit));
			const Vector2 b((real_t)(ex / unit), (real_t)(ey / unit));
			if (a.is_equal_approx(b)) {
				continue;
			}
			if (warning) {
				// Just a thin line: one row stretched is enough
				const Vector2 along = (a - b).normalized();
				const Vector2 across = Vector2(-along.y, along.x) * (real_t)(w / 2.0);
				out.quad(b + across, b - across, a - across, a + across, x, cell * 1.5 - 0.25, cw, 0.5, tint);
				continue;
			}
			laser_mesh_body(out, x, cell, cw, cell, a, b, w, tint);
			laser_mesh_cap(out, x, cell / 2.0, cw, cell / 2.0, false, b, b - a, w, tint);
			laser_mesh_cap(out, x, cell * 2.0, cw, cell / 2.0, true, a, a - b, w, tint);
		}
	}
	for (int s = 0; s < 6; s++) {
		result.push_back(batches[s].to_array());
	}
	return result;
}

// ---------------------------------------------------------------------------
// The player's shots
// ---------------------------------------------------------------------------

// Shot i turns toward the nearest target in the field (PlayerShots.home). False: none
struct Homing {
	const int32_t *delay, *ease, *turn, *growth, *ramp;
	std::vector<int32_t> prey;   // the targets that can be chased
	bool turn_shot(const Sim &sim, i64 i, i64 x, i64 y, i64 age, const int32_t *ex, const int32_t *ey, int32_t &angle) const {
		const int32_t *K = sim.K;
		i64 best = -1, best_d2 = 0;
		for (int32_t e : prey) {
			const i64 dx = (ex[e] - x) / K[C_UNIT], dy = (ey[e] - y) / K[C_UNIT];
			const i64 d2 = dx * dx + dy * dy;
			if (best == -1 || d2 < best_d2) {
				best = e;
				best_d2 = d2;
			}
		}
		if (best == -1) {
			return false;
		}
		const i64 half = K[C_ANGLE_UNIT] / 2;
		const i64 diff = ((sim.iatan2(ex[best] - x, ey[best] - y) - angle + half) & K[C_ANGLE_MASK]) - half;
		const i64 flying = age - delay[i];
		const i64 cap = turn[i] + flying * growth[i];
		const i64 by = diff / imax(ease[i] - flying / ramp[i], 1);
		// clampi(by, -cap, cap): the lower limit first, like Godot's
		angle = (int32_t)((angle + iclamp(by, -cap, cap)) & K[C_ANGLE_MASK]);
		return true;
	}
};

// Moves the shots and finds what they touch. What has to be done about it is
// for PlayerShots.step, in this order: (kind, slot, amount) for each
PackedInt32Array BulletCore::shots_step(Variant shots, const Variant &enemies, const PackedInt32Array &targets,
		int64_t chased_role, int64_t margin,
		const PackedInt32Array &sin_table, const PackedInt32Array &atan_table, const PackedInt32Array &constants) {
	PackedInt32Array found;
	ERR_FAIL_COND_V_MSG(shots.get_type() != Variant::OBJECT || enemies.get_type() != Variant::OBJECT, found, "BulletCore.shots_step: shots or enemies is null");
	ERR_FAIL_COND_V_MSG(!has_all_constants(constants), found, "BulletCore: CORE_CONSTANTS has the wrong size (old bullet_manager.gd?)");
	Sim sim;
	sim.K = constants.ptr();
	sim.sin_t = sin_table.ptr();
	sim.atan_t = atan_table.ptr();
	const int32_t *K = sim.K;

	// Read-only: through const arrays, which are never copied
	const PackedInt32Array a_ex = vget(enemies, "x_pos"), a_ey = vget(enemies, "y_pos"), a_er = vget(enemies, "radius");
	const PackedByteArray a_role = vget(enemies, "role");
	const int32_t *ex = a_ex.ptr(), *ey = a_ey.ptr(), *er = a_er.ptr();
	const PackedInt32Array a_radius = vget(shots, "radius"), a_damage = vget(shots, "damage"), a_pierce = vget(shots, "pierce");
	const PackedInt32Array a_accel = vget(shots, "accel"), a_top = vget(shots, "top_speed"), a_turn = vget(shots, "turn");
	const PackedInt32Array a_gx = vget(shots, "gravity_x"), a_gy = vget(shots, "gravity_y"), a_walls = vget(shots, "walls");
	const PackedInt32Array a_blast = vget(shots, "blast"), a_near = vget(shots, "blast_near"), a_beam = vget(shots, "beam");
	const PackedInt32Array a_delay = vget(shots, "home_delay"), a_ease = vget(shots, "home_ease"), a_hturn = vget(shots, "home_turn");
	const PackedInt32Array a_growth = vget(shots, "home_growth"), a_ramp = vget(shots, "home_ramp");
	const int32_t *radius = a_radius.ptr(), *damage = a_damage.ptr(), *pierce = a_pierce.ptr();
	const int32_t *accel = a_accel.ptr(), *top_speed = a_top.ptr(), *turn = a_turn.ptr();
	const int32_t *gravity_x = a_gx.ptr(), *gravity_y = a_gy.ptr(), *walls = a_walls.ptr();
	const int32_t *blast = a_blast.ptr(), *blast_near = a_near.ptr(), *beam = a_beam.ptr(), *home_delay = a_delay.ptr();

	Taken<PackedByteArray> t_used(shots, "is_used"), t_bomb(shots, "from_bomb");
	Taken<PackedInt32Array> t_x(shots, "x_pos"), t_y(shots, "y_pos"), t_angle(shots, "angle"), t_speed(shots, "speed"), t_age(shots, "age");
	Taken<PackedInt32Array> t_accel_frames(shots, "accel_frames"), t_turn_frames(shots, "turn_frames");
	Taken<PackedInt32Array> t_fall_x(shots, "fall_x"), t_fall_y(shots, "fall_y"), t_wait(shots, "hit_wait");
	Taken<PackedInt32Array> t_bounces(shots, "bounces"), t_wraps(shots, "wraps");
	uint8_t *used = t_used.array.ptrw(), *from_bomb = t_bomb.array.ptrw();
	int32_t *x_pos = t_x.array.ptrw(), *y_pos = t_y.array.ptrw(), *angle = t_angle.array.ptrw(), *speed = t_speed.array.ptrw(), *age = t_age.array.ptrw();
	int32_t *accel_frames = t_accel_frames.array.ptrw(), *turn_frames = t_turn_frames.array.ptrw();
	int32_t *fall_x = t_fall_x.array.ptrw(), *fall_y = t_fall_y.array.ptrw(), *hit_wait = t_wait.array.ptrw();
	int32_t *bounces = t_bounces.array.ptrw(), *wraps = t_wraps.array.ptrw();
	const i64 n = t_used.array.size();

	const int32_t *target = targets.ptr();
	const i64 target_count = targets.size();
	const i64 width = K[C_FIELD_WIDTH], height = K[C_FIELD_HEIGHT];
	Homing homing = { a_delay.ptr(), a_ease.ptr(), a_hturn.ptr(), a_growth.ptr(), a_ramp.ptr(), {} };
	for (i64 k = 0; k < target_count; k++) {
		const i64 e = target[k];
		if (a_role[e] == chased_role && ex[e] >= 0 && ex[e] <= width && ey[e] >= 0 && ey[e] <= height) {
			homing.prey.push_back((int32_t)e);
		}
	}
	std::vector<int32_t> events;
	auto add = [&](i64 kind, i64 slot, i64 amount) {
		events.push_back((int32_t)kind);
		events.push_back((int32_t)slot);
		events.push_back((int32_t)amount);
	};

	for (i64 i = 0; i < n; i++) {
		if (used[i] != 1) {
			continue;
		}
		age[i] += 1;
		if (beam[i] > 0) {
			add(SHOT_BEAM, i, 0);   // PlayerShots.step_beam
			continue;
		}
		bool chasing = false;
		if (home_delay[i] >= 0 && age[i] > home_delay[i] && target_count > 0) {
			chasing = homing.turn_shot(sim, i, x_pos[i], y_pos[i], age[i], ex, ey, angle[i]);
		}
		if (turn[i] != 0 && turn_frames[i] != 0 && !chasing) {
			angle[i] = (int32_t)(((i64)angle[i] + turn[i]) & K[C_ANGLE_MASK]);
			if (turn_frames[i] > 0) {
				turn_frames[i] -= 1;
			}
		}
		if (accel[i] != 0 && accel_frames[i] != 0) {
			if (accel_frames[i] > 0) {
				accel_frames[i] -= 1;
			}
			if (chasing || home_delay[i] < 0) {
				speed[i] = (int32_t)imax((i64)speed[i] + accel[i], 0);
				if (top_speed[i] > 0 && speed[i] > top_speed[i]) {
					speed[i] = top_speed[i];
				}
			} else if (age[i] > home_delay[i]) {
				speed[i] = (int32_t)imax((i64)speed[i] - std::abs((i64)accel[i]), 0);   // nothing to chase: stops and waits there
			}
		}
		const i64 v = speed[i];
		const i64 from_x = x_pos[i], from_y = y_pos[i];
		x_pos[i] = (int32_t)(from_x + sim.icos(angle[i]) * v / K[C_TRIG_SCALE]);
		y_pos[i] = (int32_t)(from_y + sim.isin(angle[i]) * v / K[C_TRIG_SCALE]);
		if (gravity_x[i] != 0 || gravity_y[i] != 0) {
			fall_x[i] = (int32_t)((i64)fall_x[i] + gravity_x[i]);
			fall_y[i] = (int32_t)((i64)fall_y[i] + gravity_y[i]);
			x_pos[i] = (int32_t)((i64)x_pos[i] + fall_x[i] / K[C_GRAVITY_SHIFT]);
			y_pos[i] = (int32_t)((i64)y_pos[i] + fall_y[i] / K[C_GRAVITY_SHIFT]);
		}
		if (bounces[i] > 0) {   // PlayerShots.bounce
			const i64 by_x = x_pos[i] - from_x, by_y = y_pos[i] - from_y;
			bool hit = false;
			const bool left = (walls[i] & K[C_WALL_LEFT]) && x_pos[i] < 0 && by_x < 0;
			const bool top = (walls[i] & K[C_WALL_TOP]) && y_pos[i] < 0 && by_y < 0;
			if (left || ((walls[i] & K[C_WALL_RIGHT]) && x_pos[i] > width && by_x > 0)) {
				x_pos[i] = (int32_t)((left ? 0 : 2 * width) - x_pos[i]);
				angle[i] = (int32_t)((K[C_ANGLE_UNIT] / 2 - (i64)angle[i]) & K[C_ANGLE_MASK]);
				fall_x[i] = -fall_x[i];
				hit = true;
			}
			if (top || ((walls[i] & K[C_WALL_BOTTOM]) && y_pos[i] > height && by_y > 0)) {
				y_pos[i] = (int32_t)((top ? 0 : 2 * height) - y_pos[i]);
				angle[i] = (int32_t)(-(i64)angle[i] & K[C_ANGLE_MASK]);
				fall_y[i] = -fall_y[i];
				hit = true;
			}
			bounces[i] -= hit;
		} else if (wraps[i] > 0) {   // PlayerShots.wrap_around
			const i64 r = std::min((i64)radius[i], (i64)margin);
			const int32_t was_x = x_pos[i], was_y = y_pos[i];
			if ((walls[i] & K[C_WALL_LEFT]) && x_pos[i] < -r) {
				x_pos[i] = (int32_t)(x_pos[i] + width + 2 * r);
			} else if ((walls[i] & K[C_WALL_RIGHT]) && x_pos[i] > width + r) {
				x_pos[i] = (int32_t)(x_pos[i] - (width + 2 * r));
			}
			if ((walls[i] & K[C_WALL_TOP]) && y_pos[i] < -r) {
				y_pos[i] = (int32_t)(y_pos[i] + height + 2 * r);
			} else if ((walls[i] & K[C_WALL_BOTTOM]) && y_pos[i] > height + r) {
				y_pos[i] = (int32_t)(y_pos[i] - (height + 2 * r));
			}
			wraps[i] -= was_x != x_pos[i] || was_y != y_pos[i];
		}
		// Test for a target whose center is at most this far, its radius included or not
		auto is_near = [&](i64 e, i64 reach) {
			const i64 dx = (i64)ex[e] - x_pos[i], dy = (i64)ey[e] - y_pos[i];
			return dx * dx + dy * dy <= reach * reach;
		};
		if (blast[i] > 0) {
			// Explodes at an enemy's center (a fast one can't jump over it)
			const i64 reach = imax(blast_near[i], v);
			bool explodes = false;
			for (i64 k = 0; k < target_count && !explodes; k++) {
				explodes = is_near(target[k], reach);
			}
			if (explodes) {   // PlayerShots.explode
				for (i64 k = 0; k < target_count; k++) {
					if (is_near(target[k], (i64)er[target[k]] + blast[i])) {
						add(SHOT_HIT, target[k], damage[i]);
					}
				}
				add(from_bomb[i] ? SHOT_EXPLOSION : SHOT_BURST, i, 0);
				used[i] = 0;
				from_bomb[i] = 0;
				continue;
			}
		} else if (hit_wait[i] > 0) {
			hit_wait[i] -= 1;
		} else {
			// The first enemy (lowest slot) touching it
			i64 touched = -1;
			for (i64 k = 0; k < target_count && touched == -1; k++) {
				if (is_near(target[k], (i64)er[target[k]] + radius[i])) {
					touched = target[k];
				}
			}
			if (touched != -1) {
				add(SHOT_HIT, touched, damage[i]);
				if (pierce[i] > 0) {
					hit_wait[i] = pierce[i] - 1;   // goes on, hits again later
				} else {
					used[i] = 0;
					from_bomb[i] = 0;
					continue;
				}
			}
		}
		if (x_pos[i] < -margin || x_pos[i] > width + margin || y_pos[i] < -margin || y_pos[i] > height + margin) {
			used[i] = 0;
			from_bomb[i] = 0;
		}
	}
	found.resize(events.size());
	std::copy(events.begin(), events.end(), found.ptrw());
	return found;
}

// Version of this build
int64_t BulletCore::version() {
	return CORE_VERSION;
}

// Tells Godot about the functions
void BulletCore::_bind_methods() {
	ClassDB::bind_static_method("BulletCore", D_METHOD("version"), &BulletCore::version);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("step", "bullets", "enemies", "lasers", "player", "sin_table", "atan_table", "constants"),
			&BulletCore::step);
	ClassDB::bind_static_method("BulletCore", D_METHOD("copy_setup", "enemies", "row", "source", "defaults"), &BulletCore::copy_setup);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("write_setup", "enemies", "row", "keys", "values", "zero_from", "zero_to"), &BulletCore::write_setup);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("spawn_volleys", "bullets", "heads", "angles", "speeds", "setups", "sin_table", "constants"),
			&BulletCore::spawn_volleys);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("spawn_many", "bullets", "from", "angles", "speeds", "cfg", "row", "owner", "owner_gen", "source", "source_gen", "step_list", "sin_table", "constants"),
			&BulletCore::spawn_many);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("fill_multimesh", "renderer", "bullets", "rot_cos", "rot_sin", "cell_u", "cell_v", "cell_box", "constants"),
			&BulletCore::fill_multimesh);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("shots_step", "shots", "enemies", "targets", "chased_role", "margin", "sin_table", "atan_table", "constants"),
			&BulletCore::shots_step);
	ClassDB::bind_static_method("BulletCore", D_METHOD("apply_areas", "bullets", "rows", "constants"), &BulletCore::apply_areas);
	ClassDB::bind_static_method("BulletCore", D_METHOD("find_touches", "bullets", "constants"), &BulletCore::find_touches);
	ClassDB::bind_static_method("BulletCore", D_METHOD("count_bullets", "bullets", "x", "y", "radius", "constants"), &BulletCore::count_bullets);
	ClassDB::bind_static_method("BulletCore", D_METHOD("group_clear", "bullets", "group", "constants"), &BulletCore::group_clear);
	ClassDB::bind_static_method("BulletCore", D_METHOD("group_freeze", "bullets", "group", "frames", "constants"), &BulletCore::group_freeze);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("group_step", "bullets", "player", "group", "kind", "frames", "a", "b", "sin_table", "atan_table", "constants"),
			&BulletCore::group_step);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("group_cancel", "bullets", "fades", "group", "frames", "atan_table", "constants"),
			&BulletCore::group_cancel);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("player_check", "bullets", "lasers", "rules", "px", "py", "hitbox", "graze_radius", "sin_table", "constants"),
			&BulletCore::player_check);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("fill_fades", "renderer", "fades", "counts", "rot_cos", "rot_sin", "cell_u", "cell_v", "cell_box", "constants"),
			&BulletCore::fill_fades);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("laser_step", "lasers", "enemies", "player", "sin_table", "atan_table", "constants"),
			&BulletCore::laser_step);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("laser_group_step", "lasers", "player", "group", "kind", "frames", "a", "b", "sin_table", "atan_table", "constants"),
			&BulletCore::laser_group_step);
	ClassDB::bind_static_method("BulletCore",
			D_METHOD("laser_mesh", "lasers", "params", "sin_table", "constants"),
			&BulletCore::laser_mesh);
}
