#pragma once

// List of the C++ functions (each one has a GDScript twin)
//   step                = BulletManager.step
//   spawn_many          = BulletManager.spawn_many
//   fill_multimesh      = BulletRenderer.fill_buffers
//   group_*             = BulletManager.group_clear / freeze / step, BulletFades.cancel (version 3)
//   player_check        = PlayerRules.graze_and_hit + LaserManager.hits (version 3)
//   fill_fades          = BulletRenderer.fill_fades (version 3)
//   laser_step          = LaserSimulation.step (version 4)
//   laser_group_step    = LaserManager.group_step (version 4)
//   laser_mesh          = LaserRenderer.build_gd (version 5)
//   apply_areas         = BulletSimulation.apply_areas_gd (version 7)
//   shots_step          = PlayerShots.step_gd (version 15)

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/vector2i.hpp>
#include <godot_cpp/variant/vector3i.hpp>
#include <godot_cpp/variant/variant.hpp>
#include <godot_cpp/variant/array.hpp>

namespace godot {

class BulletCore : public RefCounted {
	GDCLASS(BulletCore, RefCounted)

protected:
	static void _bind_methods();

public:
	// Version of this build (BulletManager.CORE_VERSION)
	static int64_t version();
	// Before the library is unloaded (register_types.cpp)
	static void forget_names();

	// bullets: the BulletManager. enemies / lasers / player: may be null.
	// sin_table / atan_table: Math's tables. constants: BulletManager.CORE_CONSTANTS.
	static void step(Variant bullets, const Variant &enemies, const Variant &lasers, const Variant &player,
			const PackedInt32Array &sin_table, const PackedInt32Array &atan_table,
			const PackedInt32Array &constants);

	// BulletManager.spawn() for a whole volley: bullet k at angles[k], speeds[k],
	// all from `from`, with the setup row cfg[row...]. Returns how many were
	// spawned (fewer if the pool is full). step_list: BulletManager.find_step_list's.
	static int64_t spawn_many(Variant bullets, const Vector2i &from, const PackedInt32Array &angles,
			const PackedInt32Array &speeds, const PackedInt32Array &cfg, int64_t row,
			int64_t owner, int64_t owner_gen, int64_t source, int64_t source_gen, int64_t step_list,
			const PackedInt32Array &sin_table, const PackedInt32Array &constants);

	// The bullet setup rows of the scripts, in EnemyState.bullet_cfg (version 12).
	// copy_setup: the row at `row` becomes the one at `source`, or `defaults` (-1).
	// write_setup: values[k] at keys[k], then 0 from zero_from to zero_to
	static void copy_setup(Variant enemies, int64_t row, int64_t source, const PackedInt32Array &defaults);
	static void write_setup(Variant enemies, int64_t row, const PackedInt32Array &keys, const PackedInt32Array &values,
			int64_t zero_from, int64_t zero_to);

	// The same for the volleys that waited (WaitingVolleys, version 12): heads has
	// VOLLEY_HEAD numbers for each, setups a row for each, angles and speeds one after the other
	static int64_t spawn_volleys(Variant bullets, const PackedInt32Array &heads, const PackedInt32Array &angles,
			const PackedInt32Array &speeds, const PackedInt32Array &setups,
			const PackedInt32Array &sin_table, const PackedInt32Array &constants);

	// Fills renderer.buffer_big / buffer_small (MultiMesh records) from the bullets.
	// Returns (big count, small count).
	static Vector3i fill_multimesh(Variant renderer, const Variant &bullets,
			const PackedFloat32Array &rot_cos, const PackedFloat32Array &rot_sin,
			const PackedFloat32Array &cell_u, const PackedFloat32Array &cell_v,
			const PackedFloat32Array &cell_box, const PackedInt32Array &constants);

	// What the areas do to the bullets in one frame. rows: BulletAreas.Param, for each
	static void apply_areas(Variant bullets, const PackedInt32Array &rows, const PackedInt32Array &constants);

	// BulletManager.find_touches and EclVM.count_bullets (version 12)
	static void find_touches(Variant bullets, const PackedInt32Array &constants);
	static int64_t count_bullets(const Variant &bullets, int64_t x, int64_t y, int64_t radius, const PackedInt32Array &constants);

	// X instructions on group g (-1: every bullet), as in BulletManager.
	// group_clear / group_freeze take either pool (bullets or lasers).
	static void group_clear(Variant bullets, int64_t g, const PackedInt32Array &constants);
	static void group_freeze(Variant bullets, int64_t g, int64_t frames, const PackedInt32Array &constants);
	static void group_step(Variant bullets, const Variant &player, int64_t g, int64_t kind, int64_t frames, int64_t a, int64_t b,
			const PackedInt32Array &sin_table, const PackedInt32Array &atan_table, const PackedInt32Array &constants);
	static int64_t group_cancel(Variant bullets, Variant fades, int64_t g, int64_t frames,
			const PackedInt32Array &atan_table, const PackedInt32Array &constants);

	// The player against the bullets (grazes, hit) and the lasers: (grazes, bullet hit, laser hit)
	static Vector3i player_check(const Variant &bullets, const Variant &lasers, Variant rules,
			int64_t px, int64_t py, int64_t hitbox, int64_t graze_radius,
			const PackedInt32Array &sin_table, const PackedInt32Array &constants);

	// The cancel fades after the live bullets, in the same buffers. Returns the new counts.
	static Vector3i fill_fades(Variant renderer, const Variant &fades, const Vector3i &counts,
			const PackedFloat32Array &rot_cos, const PackedFloat32Array &rot_sin,
			const PackedFloat32Array &cell_u, const PackedFloat32Array &cell_v,
			const PackedFloat32Array &cell_box, const PackedInt32Array &constants);

	// The player's shots: one frame. targets: the enemies they can hit. Returns
	// what PlayerShots.step has to do then: (kind, slot, amount) for each thing
	static PackedInt32Array shots_step(Variant shots, const Variant &enemies, const PackedInt32Array &targets,
			int64_t chased_role, int64_t margin,
			const PackedInt32Array &sin_table, const PackedInt32Array &atan_table, const PackedInt32Array &constants);

	// Lasers: one frame (LaserSimulation.step), and XSQ on group g (LaserManager.group_step)
	static void laser_step(Variant lasers, const Variant &enemies, const Variant &player,
			const PackedInt32Array &sin_table, const PackedInt32Array &atan_table, const PackedInt32Array &constants);
	static void laser_group_step(Variant lasers, const Variant &player, int64_t g, int64_t kind, int64_t frames,
			int64_t a, int64_t b, const PackedInt32Array &sin_table, const PackedInt32Array &atan_table,
			const PackedInt32Array &constants);

	// Every laser's triangles for LaserRenderer: 6 batches [points, uvs, colors,
	// indices], sheet * 2 (+ 1 for warning lines). params: LaserRenderer.mesh_params()
	static Array laser_mesh(const Variant &lasers, const PackedFloat32Array &params,
			const PackedInt32Array &sin_table, const PackedInt32Array &constants);
};

} // namespace godot
