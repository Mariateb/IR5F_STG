extends Node2D
class_name SceneryRenderer

# ---------------------------------------------------------------------------
# Draws the stage background (SceneryState) at the bottom of the field.
# It only reads the state, so it shows the same thing in replays and after a
# rollback. Layers, bottom to top:
#   corridor   a small 3D scene (planes, objects, boxes, fog) drawn
#              into its own image (a SubViewport) at the field's resolution.
#              Objects (GOB / GOR) and boxes (GBX / GBR) are real geometry: hidden
#              by what's in front, in perspective, only the faces turned to the
#              camera drawn. The planes (SceneryPlanes) are the corridor's four
#              sides and the script's own. The see-through ones are drawn after
#              everything solid, in the order they were added, then the flat objects
#              Objects with a GLOW are drawn a second time, shining alone on
#              black, into a half-size image that BackgroundEffects blurs
#   images     still backgrounds (GIM), crossfading
#   spell      the spell card background (GSC), animated
# All of them are drawn into one image, shown through BackgroundEffects (GFX:
# blur, glow, colors). The field draws lasers, enemies, bullets and the player on top.
#
# The 3D scene is only rendered while it can be seen (not behind a still
# image or an opaque spell background).
# ---------------------------------------------------------------------------

const MARGIN := 16.0       # px drawn past each edge of the field, so shaking never shows the edges
const LENGTH := 6000.0     # px: how far ahead the corridor's sides reach
const BEHIND_PX := 600.0   # px of corridor behind the camera (seen when looking down or back)

# The planes. Their image is placed by where they are in the world, so a plane
# can be cut anywhere. %s: the alpha line (see-through planes)
const PLANE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float mix_b;          // 0: tex_a, 1: tex_b
uniform bool upright;         // the image stands up, as on a wall (top = up)
uniform float flip;           // 1 or -1: which way an upright image runs along the corridor
uniform vec2 middle;          // of the plane, across the corridor, px
uniform vec2 across_way;      // which way it goes across (1 0: a floor, 0 1: a wall)
uniform vec2 across_size;     // px across one repeat of tex_a / tex_b covers
uniform float slide;          // how far the image has slid across, px
uniform vec3 tint;            // 0-1, as seen
uniform float opacity;
uniform float glow;           // 0-1: how much its bright parts shine in the glow image
const float GLOW_FROM = 0.65; // as in SOLID_SHADER
const float GLOW_FULL = 0.9;
uniform vec2 tile;            // px of corridor one repeat of tex_a / tex_b covers
uniform vec2 offset;          // how far each texture has scrolled (0-1 of a repeat)
uniform float light;
uniform vec3 fog_color : source_color;
uniform float fog_near;
uniform float fog_far;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 plane_uv(float size, float tile_len, float scroll) {
	float along = -world.z / tile_len + scroll;
	float across = (dot(world.xy - middle, across_way) - slide) / size;
	if (upright) {
		return vec2(flip * along, 0.5 - across);
	}
	return vec2(across + 0.5, -along);
}

void fragment() {
	vec4 a = texture(tex_a, plane_uv(across_size.x, tile.x, offset.x));
	vec4 b = texture(tex_b, plane_uv(across_size.y, tile.y, offset.y));
	vec4 c = mix(a, b, mix_b);
	c.rgb *= pow(tint, vec3(2.2));   // 3D colors are linear here
	float fog = smoothstep(fog_near, fog_far, length(VERTEX));
	if ((CAMERA_VISIBLE_LAYERS & 2u) != 0u) {   // the glow image: only what shines, hiding what's behind
		float bright = smoothstep(GLOW_FROM, GLOW_FULL, pow(max(c.r, max(c.g, c.b)), 1.0 / 2.2));
		ALBEDO = c.rgb * pow(bright * glow * min(light, 1.0) * (1.0 - fog), 2.2);
	} else {
		ALBEDO = mix(c.rgb * light, fog_color * min(light, 1.0), fog);
	}
	%s
}
"""

# Objects and boxes: a 1 x 1 x 1 shape stretched to its size. The image goes on
# each face: upright on the sides, like the corridor's walls; on the top and
# bottom like its floor. `tiled` repeats it to keep its proportions.
# %s: the textures' repeat mode (twice), the alpha line (flat objects)
const SOLID_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, %s;
uniform sampler2D cap_tex : source_color, filter_linear_mipmap_anisotropic, %s;   // top and bottom
uniform bool tiled;
uniform float light;
uniform vec3 fog_color : source_color;
uniform float fog_near;
uniform float fog_far;
uniform float glow;                // 0-1: how much its bright parts shine in the glow image
const float GLOW_FROM = 0.65;      // brightness of the image that starts shining...
const float GLOW_FULL = 0.9;       // ...and that shines fully
// Brightness of each face: so the edges of a box show
const float SIDE_SHADE = 0.72;     // left and right
const float TOP_SHADE = 1.1;
const float BOTTOM_SHADE = 0.5;
varying vec2 face_uv;
varying flat float shade;
varying flat float is_cap;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 v = VERTEX;
	shade = 1.0;
	is_cap = 0.0;
	if (abs(NORMAL.y) > 0.5) {
		is_cap = 1.0;
		shade = NORMAL.y > 0.0 ? TOP_SHADE : BOTTOM_SHADE;
		face_uv = vec2(v.x, v.z) + 0.5;
		if (tiled) {   // the image covers the width, and repeats along the corridor
			vec2 t = vec2(textureSize(cap_tex, 0));
			face_uv.y *= size.z / (size.x * t.y / t.x);
		}
	} else {
		float across = size.x;
		if (abs(NORMAL.x) > 0.5) {
			shade = SIDE_SHADE;
			across = size.z;
			face_uv.x = 0.5 - v.z * sign(NORMAL.x);
		} else {
			face_uv.x = 0.5 + v.x * sign(NORMAL.z);
		}
		face_uv.y = 0.5 - v.y;
		if (tiled) {   // the image covers the height, and repeats across
			vec2 t = vec2(textureSize(tex, 0));
			face_uv.x *= across / (size.y * t.x / t.y);
		}
	}
}

void fragment() {
	vec4 side = texture(tex, face_uv);
	vec4 cap = texture(cap_tex, face_uv);
	vec4 c = is_cap > 0.5 ? cap : side;
	float fog = smoothstep(fog_near, fog_far, length(VERTEX));
	if ((CAMERA_VISIBLE_LAYERS & 2u) != 0u) {   // the glow image: only what shines, hiding what's behind
		// 3D colors are linear here: the powers of 2.2 go from and to the brightness seen
		float bright = smoothstep(GLOW_FROM, GLOW_FULL, pow(max(c.r, max(c.g, c.b)), 1.0 / 2.2));
		ALBEDO = c.rgb * pow(bright * glow * min(light, 1.0) * (1.0 - fog), 2.2);
	} else {
		ALBEDO = mix(c.rgb * light * shade, fog_color * min(light, 1.0), fog);
	}
	%s
}
"""

const SPELL_SHADER := """
shader_type canvas_item;
uniform sampler2D tex : filter_linear_mipmap, repeat_enable;
uniform float t;            // frames
uniform float alpha;
uniform vec2 rect_size;
void fragment() {
	vec2 p = UV * rect_size;
	// a layer scrolling diagonally...
	vec3 a = texture(tex, p / 256.0 + vec2(t * 0.0011, t * 0.0023)).rgb;
	// ...and a bigger one turning slowly around the middle, breathing
	float ang = t * 0.0035;
	vec2 c = p - rect_size * 0.5;
	c = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * c;
	vec3 b = texture(tex, c / (300.0 + 20.0 * sin(t * 0.02)) + 0.5).rgb;
	COLOR = vec4(max(a * 0.7, b), alpha);
}
"""

var state: SceneryState
var viewport: SubViewport
var camera: Camera3D
var environment: Environment
var planes: Array[MeshInstance3D] = []            # one per SceneryPlanes slot
var plane_materials: Array[ShaderMaterial] = []
var clear_materials: Array[ShaderMaterial] = []   # the same, see-through
const PLANE_PRIORITY := -32                       # of the first see-through plane: under the flat objects
var corridor: Sprite2D
var images: Node2D
var box_mesh := BoxMesh.new()          # 1 x 1 x 1
var flat_mesh := QuadMesh.new()        # 1 x 1, facing the camera's start
var solid_shader: Shader               # boxes
var flat_shader: Shader                # objects with transparent parts
var solids: Array[MeshInstance3D] = [] # objects and boxes: reused every frame
var solids_shown := 0
var solid_materials := {}              # "prop 0 glow 256" / "surface 2 glow 0" -> its material
const MAX_MATERIALS := 64              # made again from nothing past this (scripts with random glows)
var glow_viewport: SubViewport         # the same 3D scene, only what glows
var glow_camera: Camera3D
var glowing := false                   # something in sight glows
var spell: ColorRect
var content: Node2D        # every layer above, drawn into the effects' image
var effects: BackgroundEffects
var render_scale := 0.0

# Makes the background drawing (3D corridor, images, objects)
func _init(p_state: SceneryState) -> void:
	state = p_state
	var area := field_size() + Vector2(2 * MARGIN, 2 * MARGIN)

	# The 3D corridor, in its own world
	viewport = SubViewport.new()
	viewport.world_3d = World3D.new()
	viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_4X   # the corridor's edges (textures are filtered)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	content = Node2D.new()
	content.add_child(viewport)
	camera = Camera3D.new()
	camera.near = 1.0
	camera.far = LENGTH + BEHIND_PX + 1000.0
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	camera.environment = environment
	camera.cull_mask = 1
	viewport.add_child(camera)

	# The glow image: same scene, same view, its camera on layer 2 as well (the
	# shaders look at that)
	glow_viewport = SubViewport.new()
	glow_viewport.world_3d = viewport.world_3d
	glow_viewport.transparent_bg = false
	glow_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	content.add_child(glow_viewport)
	glow_camera = Camera3D.new()
	glow_camera.near = camera.near
	glow_camera.far = camera.far
	glow_camera.cull_mask = 1 | 2
	var black := Environment.new()
	black.background_mode = Environment.BG_COLOR
	black.background_color = Color.BLACK
	glow_camera.environment = black
	glow_viewport.add_child(glow_camera)
	var shader := Shader.new()
	shader.code = PLANE_SHADER % ""
	var clear_shader := Shader.new()
	clear_shader.code = PLANE_SHADER % "ALPHA = c.a * opacity;"
	for k in SceneryPlanes.MAX_PLANES:
		var mesh := MeshInstance3D.new()
		var plane := PlaneMesh.new()   # 1 x 1, flat in X-Z, facing up
		plane.size = Vector2(1, 1)
		mesh.mesh = plane
		mesh.visible = false
		viewport.add_child(mesh)
		planes.append(mesh)
		plane_materials.append(ShaderMaterial.new())
		plane_materials[k].shader = shader
		clear_materials.append(ShaderMaterial.new())
		clear_materials[k].shader = clear_shader
		clear_materials[k].render_priority = PLANE_PRIORITY + k

	box_mesh.size = Vector3.ONE
	flat_mesh.size = Vector2.ONE
	solid_shader = Shader.new()
	solid_shader.code = SOLID_SHADER % ["repeat_enable", "repeat_enable", ""]
	flat_shader = Shader.new()
	flat_shader.code = SOLID_SHADER % ["repeat_disable", "repeat_disable", "ALPHA = c.a;"]

	corridor = Sprite2D.new()
	corridor.centered = false
	corridor.texture = viewport.get_texture()
	corridor.position = Vector2(-MARGIN, -MARGIN)
	corridor.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	content.add_child(corridor)

	images = Node2D.new()
	images.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	images.draw.connect(draw_images)
	content.add_child(images)

	spell = ColorRect.new()
	spell.position = Vector2(-MARGIN, -MARGIN)
	spell.size = area
	spell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var spell_shader := Shader.new()
	spell_shader.code = SPELL_SHADER
	spell.material = ShaderMaterial.new()
	spell.material.shader = spell_shader
	spell.material.set_shader_parameter("rect_size", area)
	spell.visible = false
	content.add_child(spell)

	effects = BackgroundEffects.new(content, MARGIN, area, glow_viewport.get_texture())
	add_child(effects)

# Field size in pixels
func field_size() -> Vector2:
	return Vector2(GameBoard.FIELD_WIDTH, GameBoard.FIELD_HEIGHT) / float(GameBoard.UNIT)

# Draws one frame of the background
func refresh() -> void:
	update_scale()
	var v := state.value
	var P := SceneryState.Param
	var light := v[P.LIGHT] / 256.0
	var image_mix := v[P.IMAGE_MIX] / 256.0
	var spell_mix := v[P.SPELL_MIX] / 256.0
	var fog_color := Color8(v[P.FOG_R], v[P.FOG_G], v[P.FOG_B])

	# The corridor is rendered only while some of it shows
	var corridor_shows := image_mix < 1.0 and spell_mix < 1.0
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if corridor_shows else SubViewport.UPDATE_DISABLED
	corridor.visible = corridor_shows
	glowing = false
	if corridor_shows:
		update_corridor(fog_color, light)
		update_objects(fog_color, light)

	images.visible = image_mix > 0.0 and spell_mix < 1.0
	images.queue_redraw()

	spell.visible = spell_mix > 0.0 and state.spell != SceneryState.NONE
	if spell.visible:
		spell.material.set_shader_parameter("tex", SceneryCatalog.spell(state.spell))
		spell.material.set_shader_parameter("t", float(state.ticks))
		spell.material.set_shader_parameter("alpha", spell_mix)
	glow_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if glowing else SubViewport.UPDATE_DISABLED
	glow_camera.fov = camera.fov
	glow_camera.transform = camera.transform
	# The images and the spell background hide the objects' glow as they fade in
	var shown := (1.0 - image_mix) * (1.0 - spell_mix) if glowing else 0.0
	effects.update(state, shown * SceneryState.MAX_OBJECT_GLOW / 256.0)

# Matches the 3D image's resolution to the field
func update_scale() -> void:
	var parent := get_parent() as Node2D
	var s := parent.get_global_transform().get_scale().x if parent != null else 1.0
	if is_equal_approx(s, render_scale):
		return
	render_scale = s
	viewport.size = Vector2i(((field_size() + Vector2(2 * MARGIN, 2 * MARGIN)) * s).ceil())
	glow_viewport.size = (viewport.size + Vector2i.ONE) / 2
	corridor.scale = Vector2(1.0 / s, 1.0 / s)
	effects.set_render_scale(s)

# Angle units to radians
func to_rad(angle: int) -> float:
	return angle * TAU / GameBoard.ANGLE_UNIT

# Units to pixels
func px(units: int) -> float:
	return units / float(GameBoard.UNIT)

# Places the camera and the corridor
func update_corridor(fog_color: Color, light: float) -> void:
	var v := state.value
	var P := SceneryState.Param
	var w := px(v[P.WIDTH])
	var h := px(v[P.HEIGHT])
	var travel := px(state.travel)

	# Camera: inside the corridor, looking along it (-Z), turned by the angles
	camera.fov = rad_to_deg(to_rad(v[P.FOV]))
	camera.transform = Transform3D(
			Basis.from_euler(Vector3(to_rad(v[P.PITCH]), -to_rad(v[P.YAW]), -to_rad(v[P.ROLL]))),
			Vector3(px(v[P.CAM_X]), px(v[P.CAM_Y]), 0.0))
	environment.background_color = fog_color * minf(light, 1.0)

	for k in SceneryPlanes.MAX_PLANES:
		update_plane(k, w, h, travel, fog_color, light)

# Where a plane is: [its middle, its angle, its width (0: as far as one can see)]
func plane_place(k: int, w: float, h: float) -> Array:
	match k:
		ECLNames.Sides.FLOOR: return [Vector2(0, -h / 2), 0.0, w]
		ECLNames.Sides.CEILING: return [Vector2(0, h / 2), 0.0, w]
		ECLNames.Sides.LEFT_WALL: return [Vector2(-w / 2, 0), PI / 2, h]
		ECLNames.Sides.RIGHT_WALL: return [Vector2(w / 2, 0), PI / 2, h]
	var at := k * SceneryPlanes.Param.COUNT
	var v := state.planes.value
	return [Vector2(px(v[at + SceneryPlanes.Param.X]), px(v[at + SceneryPlanes.Param.Y])), to_rad(v[at + SceneryPlanes.Param.ANGLE]), px(v[at + SceneryPlanes.Param.WIDTH])]

# Places a plane and gives its material what it needs. w, h: the corridor's size
func update_plane(k: int, w: float, h: float, travel: float, fog_color: Color, light: float) -> void:
	var P := SceneryPlanes.Param
	var p := state.planes
	var v := p.value.slice(k * P.COUNT, (k + 1) * P.COUNT)
	planes[k].visible = p.is_used[k] == 1 and v[P.OPACITY] > 0
	if not planes[k].visible:
		return
	var place := plane_place(k, w, h)
	var middle: Vector2 = place[0]
	var way := Vector2.from_angle(place[1])
	var width: float = place[2]
	# The shape: the 1 x 1 plane stretched (width x length) and turned. With no
	# width, it's cut around the camera, past what can be seen
	var length := LENGTH + BEHIND_PX
	var shown := middle
	if width == 0.0:
		shown = middle + way * way.dot(Vector2(camera.position.x, camera.position.y) - middle)
	planes[k].transform = Transform3D(
			Basis(Vector3.BACK, place[1]) * Basis.from_scale(Vector3(width if width > 0.0 else 2.0 * LENGTH, 1, length)),
			Vector3(shown.x, shown.y, (BEHIND_PX - LENGTH) / 2.0))

	var tex_a := SceneryCatalog.surface(p.surface_from[k])
	var tex_b := SceneryCatalog.surface(p.surface_to[k])
	var upright := p.is_upright[k] == 1
	var stretched := width if width > 0.0 else px(SceneryPlanes.DEFAULT_SIZE)
	var across := Vector2(px(p.size_from[k]) if p.size_from[k] > 0 else stretched, px(v[P.SIZE]) if v[P.SIZE] > 0 else stretched)
	var tile := Vector2(repeat_length(tex_a, across.x, upright), repeat_length(tex_b, across.y, upright))
	var gone := travel + px(p.slide_y[k])
	var see_through: bool = v[P.OPACITY] < SceneryPlanes.FULL or SceneryCatalog.has_holes(tex_a) or SceneryCatalog.has_holes(tex_b)
	var m := clear_materials[k] if see_through else plane_materials[k]
	planes[k].material_override = m
	glowing = glowing or v[P.GLOW] > 0
	m.set_shader_parameter("tex_a", tex_a)
	m.set_shader_parameter("tex_b", tex_b)
	m.set_shader_parameter("mix_b", v[P.MIX] / 256.0)
	m.set_shader_parameter("upright", upright)
	m.set_shader_parameter("flip", -1.0 if middle.x > 0.0 else 1.0)
	m.set_shader_parameter("middle", middle)
	m.set_shader_parameter("across_way", way)
	m.set_shader_parameter("across_size", across)
	m.set_shader_parameter("slide", px(p.slide_x[k]))
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("offset", Vector2(fposmod(gone, tile.x) / tile.x, fposmod(gone, tile.y) / tile.y))
	m.set_shader_parameter("tint", Vector3(v[P.RED], v[P.GREEN], v[P.BLUE]) / 255.0)
	m.set_shader_parameter("opacity", v[P.OPACITY] / 256.0)
	m.set_shader_parameter("glow", v[P.GLOW] / float(SceneryState.MAX_OBJECT_GLOW))
	m.set_shader_parameter("light", light)
	m.set_shader_parameter("fog_color", fog_color)
	m.set_shader_parameter("fog_near", px(state.value[SceneryState.Param.FOG_NEAR]))
	m.set_shader_parameter("fog_far", px(state.value[SceneryState.Param.FOG_FAR]))

# Length of one texture repeat
func repeat_length(tex: Texture2D, across: float, upright: bool) -> float:
	if tex == null:
		return 256.0
	var size := tex.get_size()
	return maxf(across * (size.x / size.y if upright else size.y / size.x), 1.0)

# --- Still images -------------------------------------------------------------------

# Draws the still images
func draw_images() -> void:
	var v := state.value
	var P := SceneryState.Param
	var mix := v[P.IMAGE_MIX] / 256.0
	var shade := Color(1, 1, 1) * minf(v[P.LIGHT] / 256.0, 4.0)
	draw_cover(SceneryCatalog.image(state.image_from), Color(shade, mix))
	if state.image_to != state.image_from:
		draw_cover(SceneryCatalog.image(state.image_to), Color(shade, mix * v[P.IMAGE_SWAP] / 256.0))

# Draws an image covering the field
func draw_cover(tex: Texture2D, color: Color) -> void:
	if tex == null or color.a <= 0.0:
		return
	var area := field_size() + Vector2(2 * MARGIN, 2 * MARGIN)
	var size := tex.get_size()
	var k := maxf(area.x / size.x, area.y / size.y)
	var shown := size * k
	images.draw_texture_rect(tex, Rect2(-Vector2(MARGIN, MARGIN) + (area - shown) / 2.0, shown), false, color)

# --- Objects and boxes ----------------------------------------------------------------

# Places the objects and boxes in sight in the 3D scene
func update_objects(fog_color: Color, light: float) -> void:
	var v := state.value
	var P := SceneryState.Param
	var fog_far := px(v[P.FOG_FAR])
	if solid_materials.size() > MAX_MATERIALS:
		solid_materials.clear()
	for key in solid_materials:
		var m: ShaderMaterial = solid_materials[key]
		m.set_shader_parameter("light", light)
		m.set_shader_parameter("fog_color", fog_color)
		m.set_shader_parameter("fog_near", px(v[P.FOG_NEAR]))
		m.set_shader_parameter("fog_far", fog_far)

	solids_shown = 0
	for i in SceneryState.MAX_OBJECTS:
		if state.obj_size[i] > 0:
			show_solid(state.obj_prop[i], state.obj_x[i], state.obj_y[i], state.obj_z[i], state.obj_size[i],
					Vector3i(state.obj_w[i], state.obj_h[i], state.obj_d[i]), state.obj_glow[i], fog_far)
	for r in SceneryState.MAX_ROWS:
		if state.row_size[r] <= 0:
			continue
		var box := Vector3i(state.row_w[r], state.row_h[r], state.row_d[r])
		var near_z := state.travel - SceneryState.BEHIND - box.z / 2
		var far_z := state.travel + v[P.FOG_FAR] + box.z / 2
		var spacing := state.row_spacing[r]
		var first := maxi(0, ceili(float(near_z - state.row_start[r]) / spacing))
		var last := floori(float(mini(far_z, state.row_end[r]) - state.row_start[r]) / spacing)
		for n in range(first, mini(last, first + 200) + 1):
			show_solid(state.row_prop[r], state.row_x[r], state.row_y[r], state.row_start[r] + n * spacing, state.row_size[r], box, state.row_glow[r], fog_far)
	for k in range(solids_shown, solids.size()):
		solids[k].visible = false

# Places one object or box, unless the fog hides it
func show_solid(id: int, x: int, y: int, z: int, size: int, box: Vector3i, glow: int, fog_far: float) -> void:
	var is_box := box.y > 0
	var material := solid_material(id, is_box, glow)
	if material == null:
		return
	var extent := Vector3(px(box.x), px(box.y), px(box.z))
	if not is_box:
		var tex: Texture2D = material.get_shader_parameter("tex")
		var shown := tex.get_size() * size / 256.0
		extent = Vector3(shown.x, shown.y, shown.x if SceneryCatalog.BOXES.has(id) else 0.0)
	var pos := Vector3(px(x), px(y), -px(z - state.travel))
	if pos.distance_to(camera.position) - extent.length() / 2.0 >= fog_far:
		return
	if solids_shown == solids.size():
		var made := MeshInstance3D.new()
		viewport.add_child(made)
		solids.append(made)
	glowing = glowing or glow > 0
	var node := solids[solids_shown]
	solids_shown += 1
	node.visible = true
	node.mesh = box_mesh if extent.z > 0.0 else flat_mesh
	node.material_override = material
	node.transform = Transform3D(Basis.from_scale(Vector3(extent.x, extent.y, maxf(extent.z, 1.0))), pos)

# Material of a prop, or of a surface on a box (made the first time)
func solid_material(id: int, is_box: bool, glow: int) -> ShaderMaterial:
	var key := "%s %d glow %d" % ["surface" if is_box else "prop", id, glow]
	if solid_materials.has(key):
		return solid_materials[key]
	var cut := not is_box and not SceneryCatalog.BOXES.has(id)   # flat, with transparent parts
	var tex: Texture2D
	var cap: Texture2D
	if is_box:
		tex = SceneryCatalog.surface(id)
		cap = tex
	elif cut:
		tex = SceneryCatalog.prop(id)
		cap = tex
	else:
		tex = SceneryCatalog.box_face(id, "side")
		cap = SceneryCatalog.box_face(id, "cap")
	if tex == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = flat_shader if cut else solid_shader
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("cap_tex", cap)
	m.set_shader_parameter("tiled", is_box)
	m.set_shader_parameter("glow", glow / float(SceneryState.MAX_OBJECT_GLOW))
	var v := state.value
	var P := SceneryState.Param
	m.set_shader_parameter("light", v[P.LIGHT] / 256.0)
	m.set_shader_parameter("fog_color", Color8(v[P.FOG_R], v[P.FOG_G], v[P.FOG_B]))
	m.set_shader_parameter("fog_near", px(v[P.FOG_NEAR]))
	m.set_shader_parameter("fog_far", px(v[P.FOG_FAR]))
	solid_materials[key] = m
	return m
