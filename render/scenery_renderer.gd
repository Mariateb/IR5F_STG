extends Node2D
class_name SceneryRenderer

# ---------------------------------------------------------------------------
# Draws the stage background (SceneryState) at the bottom of the field.
# It only reads the state, so it shows the same thing in replays and after a
# rollback. Layers, bottom to top:
#   corridor   a small 3D scene (planes, objects, boxes, fog) drawn
#              into its own image (a SubViewport) at the field's resolution, up to
#              MAX_3D_SCALE: the slowest part of a frame for the graphics card.
#              Objects (GOB / GOR) and boxes (GBX / GBR) are real geometry: hidden
#              by what's in front, in perspective, only the faces turned to the
#              camera drawn. The planes (SceneryPlanes) are the corridor's four
#              sides and the script's own. The see-through ones are drawn after
#              everything solid, in the order they were added, then the flat objects.
#              The sky (GSK) is a big sphere around the camera. What the fog hides
#              takes the color of the sky behind it, so nothing pops in against it
#              Mist, rain, snow, petals and fireflies (GEF): WeatherRenderer
#              A bend (GBE) is made by the shaders: they move every point of the scene
#              by the square of its distance ahead (BEND_CODE)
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

const MAX_3D_SCALE := 1.5    # px of the 3D image for one of the field: more is sharper, and slower
const SMOOTHING := Viewport.MSAA_2X   # of its edges (RenderSettings.smooth_background). 4X is smoother, and slower
const STRIPS := 100          # along a plane while the corridor bends: straight pieces that make the curve
const BOX_STRIPS := 24       # along a box
const MAX_CULL_MARGIN := 16384.0   # Godot's limit

# Where a point of the scene goes when the corridor bends: further and further
# aside ahead of the camera (which is at z 0), nothing behind it. Used by every
# shader of the scene but the sky's
const BEND_CODE := """
uniform vec2 bend;                // px right and up, BEND_AT px ahead
vec2 bend_at(float z) {
	float ahead = max(-z, 0.0) / %.1f;
	return bend * ahead * ahead;
}
""" % SceneryState.BEND_AT

# The sky's color in a direction: its image or its own color, and the fog that
# hides it near the horizon. Used by every shader below: what's far fades into it
const SKY_CODE := """
uniform bool has_sky;
uniform sampler2D sky_a : source_color, filter_linear, repeat_disable;
uniform sampler2D sky_b : source_color, filter_linear, repeat_disable;
uniform float sky_mix;            // the images over the color
uniform float sky_swap;           // 0: sky_a, 1: sky_b
uniform vec2 sky_size_a;          // angles (radians) the images cover: width, height
uniform vec2 sky_size_b;
uniform vec2 sky_bottom;          // how high above the horizon each one starts
uniform float sky_drift_a;        // how far they have turned
uniform float sky_drift_b;
uniform vec3 sky_color : source_color;
uniform float sky_color_mix;      // 0: the fog's color
uniform float sky_fog_height;
uniform float fog_opacity;        // 0-1: how much the fog hides, at most

// Where a direction falls in an image: repeated sideways, every other one
// mirrored so they join. Under its bottom, y is more than 1
vec2 sky_uv(float yaw, float up, vec2 size, float bottom) {
	float across = mod(0.5 + yaw / size.x, 2.0);
	return vec2(across > 1.0 ? 2.0 - across : across, max(1.0 - (up - bottom) / size.y, 0.0));
}

vec3 sky_at(vec3 way, vec3 fog) {
	float up = asin(clamp(way.y, -1.0, 1.0));
	float yaw = atan(way.x, -way.z);
	vec3 c = mix(fog, sky_color, sky_color_mix);
	vec2 uv_a = sky_uv(yaw - sky_drift_a, up, sky_size_a, sky_bottom.x);
	vec2 uv_b = sky_uv(yaw - sky_drift_b, up, sky_size_b, sky_bottom.y);
	vec4 a = textureLod(sky_a, uv_a, 0.0) * step(uv_a.y, 1.0);
	vec4 b = sky_swap > 0.0 ? textureLod(sky_b, uv_b, 0.0) * step(uv_b.y, 1.0) : a;
	a.rgb = mix(c, a.rgb, a.a);
	b.rgb = mix(c, b.rgb, b.a);
	c = mix(c, mix(a.rgb, b.rgb, sky_swap), sky_mix);
	return mix(c, fog, fog_opacity * (1.0 - smoothstep(0.0, max(sky_fog_height, 0.0001), up)));
}

// What stops at the end of a fog one can see through fades into the sky there
const float FADE_FROM = 0.85;      // of the way
float gone_at(float away, float far) {
	return fog_opacity < 1.0 ? smoothstep(far * FADE_FROM, far, away) : 0.0;
}

// A color in the fog. amount: 0 to 1 as it gets farther; behind: the sky there
vec3 in_fog(vec3 c, vec3 behind, vec3 fog, float amount, float gone) {
	return mix(mix(c, mix(fog, behind, fog_opacity), amount * fog_opacity), behind, gone);
}
"""

const SKY_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float light;
uniform vec3 fog_color : source_color;
varying vec3 world;
""" + SKY_CODE + """
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	bool in_glow_image = (CAMERA_VISIBLE_LAYERS & 2u) != 0u;
	ALBEDO = in_glow_image ? vec3(0.0) : sky_at(normalize(world - CAMERA_POSITION_WORLD), fog_color) * min(light, 1.0);
}
"""

# The planes. Their image is placed by where they are in the world, so a plane
# can be cut anywhere. %s: the alpha line (see-through planes)
const PLANE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float mix_b;          // 0: tex_a, 1: tex_b
uniform bool upright;         // the image stands up, as on a wall (top = up)
uniform float flip;           // 1 or -1: which way an upright image runs along the corridor
uniform vec2 middle;          // of the plane, across the corridor, px
uniform vec2 across_way;      // which way it goes across (1 0: a floor, 0 1: a wall)
uniform vec2 across_size;     // px across one repeat of tex_a / tex_b covers
uniform float slide;          // how far the image has slid across, px
uniform bool endless;         // no width: it goes on past what can be seen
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
varying vec3 world;           // before the bend: where the image goes
varying vec3 seen;            // after it
""" + BEND_CODE + SKY_CODE + """
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 moved = bend_at(world.z);
	if (endless) {   // its image slides across instead, so its sides never show
		world.xy -= across_way * dot(moved, across_way);
	}
	seen = world + vec3(moved, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(seen, 1.0)).xyz;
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
	vec4 c = a;
	if (mix_b > 0.0) {   // only while it changes: reading an image for every pixel is slow
		c = mix(a, texture(tex_b, plane_uv(across_size.y, tile.y, offset.y)), mix_b);
	}
	c.rgb *= pow(tint, vec3(2.2));   // 3D colors are linear here
	float fog = smoothstep(fog_near, fog_far, length(VERTEX));
	float gone = gone_at(length(VERTEX), fog_far);
	if ((CAMERA_VISIBLE_LAYERS & 2u) != 0u) {   // the glow image: only what shines, hiding what's behind
		float bright = smoothstep(GLOW_FROM, GLOW_FULL, pow(max(c.r, max(c.g, c.b)), 1.0 / 2.2));
		ALBEDO = c.rgb * pow(bright * glow * min(light, 1.0) * (1.0 - fog * fog_opacity) * (1.0 - gone), 2.2);
	} else {
		vec3 behind = has_sky && fog + gone > 0.0 ? sky_at(normalize(seen - CAMERA_POSITION_WORLD), fog_color) : fog_color;
		ALBEDO = in_fog(c.rgb * light, behind * min(light, 1.0), fog_color * min(light, 1.0), fog, gone);
	}
	%s
}
"""

# Objects and boxes: a 1 x 1 x 1 shape stretched to its size. The image goes on
# each face: upright on the sides, like the corridor's walls; on the top and
# bottom like its floor. `tiled` repeats it to keep its proportions.
# %s: which faces to hide, the textures' repeat mode (twice), the alpha line
# (flat objects, see-through boxes)
const SOLID_SHADER := """
shader_type spatial;
render_mode unshaded, skip_vertex_transform, %s;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, %s;
uniform sampler2D cap_tex : source_color, filter_linear_mipmap_anisotropic, %s;   // top and bottom
uniform bool tiled;
uniform float image_width;         // px: `tiled`, one repeat of the image, from the bottom up. 0: it covers the box once
uniform float light;
uniform vec3 fog_color : source_color;
uniform float fog_near;
uniform float fog_far;
uniform vec3 tint;                 // 0-1, as seen
uniform float opacity;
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
varying vec3 world;
""" + BEND_CODE + SKY_CODE + """
void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 v = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world.xy += bend_at(world.z);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	shade = 1.0;
	is_cap = 0.0;
	if (abs(NORMAL.y) > 0.5) {
		is_cap = 1.0;
		shade = NORMAL.y > 0.0 ? TOP_SHADE : BOTTOM_SHADE;
		face_uv = vec2(v.x, v.z) + 0.5;
		vec2 t = vec2(textureSize(cap_tex, 0));
		if (tiled && image_width > 0.0) {
			face_uv = vec2(v.x * size.x, v.z * size.z * t.x / t.y) / image_width;
		} else if (tiled) {   // the image covers the width, and repeats along the corridor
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
		vec2 t = vec2(textureSize(tex, 0));
		if (tiled && image_width > 0.0) {
			face_uv = vec2(face_uv.x * across, -(0.5 + v.y) * size.y * t.x / t.y) / image_width;
		} else if (tiled) {   // the image covers the height, and repeats across
			face_uv.x *= across / (size.y * t.x / t.y);
		}
	}
}

void fragment() {
	vec4 side = texture(tex, face_uv);
	vec4 cap = texture(cap_tex, face_uv);
	vec4 c = is_cap > 0.5 ? cap : side;
	c.rgb *= pow(tint, vec3(2.2));   // 3D colors are linear here
	float fog = smoothstep(fog_near, fog_far, length(VERTEX));
	float gone = gone_at(length(VERTEX), fog_far);
	if ((CAMERA_VISIBLE_LAYERS & 2u) != 0u) {   // the glow image: only what shines, hiding what's behind
		// 3D colors are linear here: the powers of 2.2 go from and to the brightness seen
		float bright = smoothstep(GLOW_FROM, GLOW_FULL, pow(max(c.r, max(c.g, c.b)), 1.0 / 2.2));
		ALBEDO = c.rgb * pow(bright * glow * min(light, 1.0) * (1.0 - fog * fog_opacity) * (1.0 - gone), 2.2);
	} else {
		vec3 behind = has_sky && fog + gone > 0.0 ? sky_at(normalize(world - CAMERA_POSITION_WORLD), fog_color) : fog_color;
		ALBEDO = in_fog(c.rgb * light * shade, behind * min(light, 1.0), fog_color * min(light, 1.0), fog, gone);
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

# Many solid boxes drawn as one. Only moved along, until one comes or goes
class Row:
	var node := MultiMeshInstance3D.new()
	var made := []   # what its boxes were placed from

var state: SceneryState
var viewport: SubViewport
var camera: Camera3D
var environment: Environment
var planes: Array[MeshInstance3D] = []            # one per SceneryPlanes slot
var plane_materials: Array[ShaderMaterial] = []
var clear_materials: Array[ShaderMaterial] = []   # the same, see-through
const SKY_PRIORITY := 100                         # after what hides it
const PLANE_PRIORITY := -32                       # of the first see-through plane: under the flat objects
var plane_mesh := PlaneMesh.new()      # 1 x 1, flat in X-Z, facing up
var bent_plane_mesh := PlaneMesh.new() # the same cut in STRIPS, while the corridor bends
var bent_box_mesh := BoxMesh.new()     # box_mesh cut in BOX_STRIPS
var corridor: Sprite2D
var images: Node2D
var box_mesh := BoxMesh.new()          # 1 x 1 x 1
var flat_mesh := QuadMesh.new()        # 1 x 1, facing the camera's start
var sky: MeshInstance3D                # around the camera
var sky_material := ShaderMaterial.new()
const SPARE_BOXES := 8                 # room for more in a row, so it isn't made again each time
const SKY_DISTANCE := 7000.0           # px: past the planes, before the camera's end
enum Look { SOLID, CLEAR, FLAT }       # boxes, see-through boxes, objects with transparent parts
var solid_shaders: Array[Shader] = []  # one per Look
var solids: Array[MeshInstance3D] = [] # objects and boxes: reused every frame
var rows := {}                         # slot of SceneryObjects -> its Row: solid boxes, drawn all at once
var lighting := []                     # what give_light gives, this frame
var lit := {}                          # material -> the `lighting` it has
var given := {}                        # material -> its settings, as last given
var solids_shown := 0
var solid_materials := {}              # slot of SceneryObjects * Look.size() + Look -> its material
var glow_viewport: SubViewport         # the same 3D scene, only what glows
var glow_camera: Camera3D
var glowing := false                   # something in sight glows
var weather: WeatherRenderer           # mist, rain, snow...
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
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	content = Node2D.new()
	content.add_child(viewport)
	camera = Camera3D.new()
	camera.near = 1.0
	camera.far = LENGTH + BEHIND_PX + 1000.0
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	camera.environment = environment
	camera.cull_mask = 1 | WeatherRenderer.LAYER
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
	plane_mesh.size = Vector2.ONE
	bent_plane_mesh.size = Vector2.ONE
	bent_plane_mesh.subdivide_depth = STRIPS - 1
	for k in SceneryPlanes.MAX_PLANES:
		var mesh := MeshInstance3D.new()
		mesh.mesh = plane_mesh
		mesh.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)   # the shader can move them: always in sight
		mesh.visible = false
		viewport.add_child(mesh)
		planes.append(mesh)
		plane_materials.append(ShaderMaterial.new())
		plane_materials[k].shader = shader
		clear_materials.append(ShaderMaterial.new())
		clear_materials[k].shader = clear_shader
		clear_materials[k].render_priority = PLANE_PRIORITY + k

	box_mesh.size = Vector3.ONE
	bent_box_mesh.size = Vector3.ONE
	bent_box_mesh.subdivide_width = BOX_STRIPS - 1    # a box can be turned: both ways
	bent_box_mesh.subdivide_depth = BOX_STRIPS - 1
	flat_mesh.size = Vector2.ONE
	for words in [["cull_back", "repeat_enable", "repeat_enable", ""],
			["cull_back", "repeat_enable", "repeat_enable", "ALPHA = c.a * opacity;"],
			["cull_disabled", "repeat_disable", "repeat_disable", "ALPHA = c.a * opacity;"]]:
		var solid_shader := Shader.new()
		solid_shader.code = SOLID_SHADER % words
		solid_shaders.append(solid_shader)

	sky = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = SKY_DISTANCE
	sphere.height = 2.0 * SKY_DISTANCE
	sky.mesh = sphere
	sky_material.shader = Shader.new()
	sky_material.shader.code = SKY_SHADER
	sky_material.render_priority = SKY_PRIORITY
	sky.material_override = sky_material
	sky.visible = false
	viewport.add_child(sky)

	weather = WeatherRenderer.new(self)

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
	var smoothing := SMOOTHING if RenderSettings.shared.smooth_background else Viewport.MSAA_DISABLED
	if viewport.msaa_3d != smoothing:
		viewport.msaa_3d = smoothing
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
		update_lighting(fog_color, light)
		update_corridor(fog_color, light)
		update_objects()
		weather.refresh(fog_color, light)

	images.visible = image_mix > 0.0 and spell_mix < 1.0
	if images.visible:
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

# Matches the images' resolution to the field
func update_scale() -> void:
	var parent := get_parent() as Node2D
	var s := parent.get_global_transform().get_scale().x if parent != null else 1.0
	if is_equal_approx(s, render_scale):
		return
	render_scale = s
	viewport.size = Vector2i(((field_size() + Vector2(2 * MARGIN, 2 * MARGIN)) * minf(s, MAX_3D_SCALE)).ceil())
	glow_viewport.size = (viewport.size + Vector2i.ONE) / 2
	corridor.scale = Vector2.ONE / minf(s, MAX_3D_SCALE)
	effects.set_render_scale(s)

# Angle units to radians
func to_rad(angle: int) -> float:
	return angle * TAU / GameBoard.ANGLE_UNIT

# Units to pixels
func px(units: int) -> float:
	return units / float(GameBoard.UNIT)

# The bend, in px
func bend() -> Vector2:
	return Vector2(px(state.value[SceneryState.Param.BEND_X]), px(state.value[SceneryState.Param.BEND_Y]))

# How far a point of the scene moves with it (as BEND_CODE)
func bend_at(z: float) -> Vector2:
	var ahead := maxf(-z, 0.0) / SceneryState.BEND_AT
	return bend() * ahead * ahead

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
	sky.visible = state.has_sky()
	if sky.visible:
		sky.position = camera.position
		sky_material.set_shader_parameter("light", light)
		sky_material.set_shader_parameter("fog_color", fog_color)
		if lit.get(sky_material) != lighting:
			lit[sky_material] = lighting
			give_sky(sky_material)

	for k in SceneryPlanes.MAX_PLANES:
		update_plane(k, w, h, travel)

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
func update_plane(k: int, w: float, h: float, travel: float) -> void:
	var P := SceneryPlanes.Param
	var p := state.planes
	var v := p.value.slice(k * P.COUNT, (k + 1) * P.COUNT)
	planes[k].visible = p.is_used[k] == 1 and v[P.OPACITY] > 0
	if not planes[k].visible:
		return
	planes[k].mesh = plane_mesh if bend() == Vector2.ZERO else bent_plane_mesh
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
	m.set_shader_parameter("offset", Vector2(fposmod(gone, tile.x) / tile.x, fposmod(gone, tile.y) / tile.y))
	m.set_shader_parameter("slide", px(p.slide_x[k]))
	give_light(m)
	if not is_new(m, [tex_a, tex_b, upright, middle, way, width, across, tile, v[P.MIX], v[P.RED], v[P.GREEN], v[P.BLUE], v[P.OPACITY], v[P.GLOW]]):
		return
	m.set_shader_parameter("tex_a", tex_a)
	m.set_shader_parameter("tex_b", tex_b)
	m.set_shader_parameter("mix_b", v[P.MIX] / 256.0)
	m.set_shader_parameter("upright", upright)
	m.set_shader_parameter("flip", -1.0 if middle.x > 0.0 else 1.0)
	m.set_shader_parameter("middle", middle)
	m.set_shader_parameter("across_way", way)
	m.set_shader_parameter("endless", width == 0.0)
	m.set_shader_parameter("across_size", across)
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("tint", Vector3(v[P.RED], v[P.GREEN], v[P.BLUE]) / 255.0)
	m.set_shader_parameter("opacity", v[P.OPACITY] / 256.0)
	m.set_shader_parameter("glow", v[P.GLOW] / float(SceneryState.MAX_OBJECT_GLOW))

# Test for settings a material doesn't have yet, and notes them. Giving the same
# ones again isn't free: they're all sent to the graphics card
func is_new(m: ShaderMaterial, settings: Array) -> bool:
	if given.get(m) == settings:
		return false
	given[m] = settings
	return true

# Notes everything give_light and give_sky depend on, once a frame
func update_lighting(fog_color: Color, light: float) -> void:
	var v := state.value
	var P := SceneryState.Param
	lighting = [light, fog_color, bend(), v[P.FOG_NEAR], v[P.FOG_FAR], v[P.FOG_OPACITY], state.has_sky()]
	if state.has_sky():
		lighting.append_array([state.sky_from, state.sky_to, v[P.SKY_MIX], v[P.SKY_SWAP], state.sky_width_from, state.sky_width_to,
				state.sky_bottom_from, state.sky_bottom_to, sky_drift(state.sky_width_from), sky_drift(state.sky_width_to),
				v[P.SKY_R], v[P.SKY_G], v[P.SKY_B], v[P.SKY_COLOR_MIX], v[P.SKY_FOG]])

# Gives a material the light, the fog, the sky and the bend, if they've changed
func give_light(m: ShaderMaterial) -> void:
	if lit.get(m) == lighting:
		return
	lit[m] = lighting
	m.set_shader_parameter("bend", lighting[2])
	m.set_shader_parameter("light", lighting[0])
	m.set_shader_parameter("fog_color", lighting[1])
	m.set_shader_parameter("fog_near", px(state.value[SceneryState.Param.FOG_NEAR]))
	m.set_shader_parameter("fog_far", px(state.value[SceneryState.Param.FOG_FAR]))
	m.set_shader_parameter("fog_opacity", state.value[SceneryState.Param.FOG_OPACITY] / 256.0)
	m.set_shader_parameter("has_sky", state.has_sky())
	if state.has_sky():
		give_sky(m)

# Gives a material what SKY_CODE needs
func give_sky(m: ShaderMaterial) -> void:
	var v := state.value
	var P := SceneryState.Param
	var tex_a := SceneryCatalog.image(state.sky_from)
	var tex_b := SceneryCatalog.image(state.sky_to)
	m.set_shader_parameter("sky_a", tex_a)
	m.set_shader_parameter("sky_b", tex_b)
	m.set_shader_parameter("sky_mix", v[P.SKY_MIX] / 256.0)
	m.set_shader_parameter("sky_swap", v[P.SKY_SWAP] / 256.0)
	m.set_shader_parameter("sky_size_a", sky_size(tex_a, state.sky_width_from))
	m.set_shader_parameter("sky_size_b", sky_size(tex_b, state.sky_width_to))
	m.set_shader_parameter("sky_bottom", Vector2(to_rad(state.sky_bottom_from), to_rad(state.sky_bottom_to)))
	m.set_shader_parameter("sky_drift_a", sky_drift(state.sky_width_from))
	m.set_shader_parameter("sky_drift_b", sky_drift(state.sky_width_to))
	m.set_shader_parameter("sky_color", Color8(v[P.SKY_R], v[P.SKY_G], v[P.SKY_B]))
	m.set_shader_parameter("sky_color_mix", v[P.SKY_COLOR_MIX] / 256.0)
	m.set_shader_parameter("sky_fog_height", to_rad(v[P.SKY_FOG]))
	m.set_shader_parameter("fog_opacity", v[P.FOG_OPACITY] / 256.0)

# Angles an image of the sky covers, keeping its proportions
func sky_size(tex: Texture2D, width: int) -> Vector2:
	var across := to_rad(width)
	return Vector2(across, across * tex.get_height() / tex.get_width() if tex != null else across)

# How far an image of the sky has turned: back to 0 after two of them (the
# second is mirrored), so it stays a small number
const SKY_FRAMES := 60   # SKY_SPEED is for this many frames
func sky_drift(width: int) -> float:
	var own := to_rad(state.sky_drift % (2 * width * SKY_FRAMES)) / SKY_FRAMES
	return own - fmod(bend_turned(), 2.0 * to_rad(width))

# How far the camera has turned right with the bends, in radians. A corridor
# that's `bend * (d / BEND_AT)^2` aside turns by 2 * bend / BEND_AT^2 a px
func bend_turned() -> float:
	return 2.0 * state.bend_turned / (GameBoard.UNIT * GameBoard.UNIT) / (SceneryState.BEND_AT * SceneryState.BEND_AT)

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
func update_objects() -> void:
	var P := SceneryObjects.Param
	var objects := state.objects
	var fog := state.value[SceneryState.Param.FOG_FAR]
	solids_shown = 0
	for slot in rows:
		rows[slot].node.visible = false
	var i := objects.is_used.find(1)
	while i != -1:
		var v := objects.value.slice(i * P.COUNT, (i + 1) * P.COUNT)
		var material := object_material(i, v) if v[P.OPACITY] > 0 else null
		if material != null:
			give_light(material)
			var shown := solids_shown
			var in_row := 0
			if i < SceneryObjects.MAX_OBJECTS:
				show_solid(i, material, v, Vector3i(v[P.X], v[P.Y], 0), objects.z[i], v[P.SIZE], objects.box(i), px(fog))
			else:
				in_row = update_row(i, material, v, fog)
			glowing = glowing or (v[P.GLOW] > 0 and solids_shown + in_row > shown)
		i = objects.is_used.find(1, i + 1)
	for k in range(solids_shown, solids.size()):
		solids[k].visible = false

@warning_ignore("integer_division")
# Places what's in sight of a row or a scatter. Returns how many boxes are drawn as one
func update_row(i: int, material: ShaderMaterial, v: PackedInt32Array, fog: int) -> int:
	var P := SceneryObjects.Param
	var objects := state.objects
	var spacing := objects.spacing[i]
	var is_scatter := objects.scatter_seed[i] != 0
	var near_z := state.travel - SceneryObjects.BEHIND - objects.depth(i) / 2 - (spacing if is_scatter else 0)
	var far_z := mini(state.travel + fog + objects.depth(i) / 2, objects.last_z[i])
	var first := maxi(0, ceili(float(near_z - objects.z[i]) / spacing))
	var last := mini(floori(float(far_z - objects.z[i]) / spacing), first + 2 * SceneryObjects.MAX_SCATTERED)
	if material.shader == solid_shaders[Look.SOLID] and not is_scatter:   # what's see-through is sorted by Godot, one by one
		return show_row(i, material, v, first, last)
	for n in range(first, last + 1):
		var place := Vector3i(v[P.X], v[P.Y], 0)
		var z := objects.z[i] + n * spacing
		var size := v[P.SIZE]
		if is_scatter:
			var own := objects.place_in_scatter(i, n)
			size = size * own.z / SceneryObjects.FULL
			var tex: Texture2D = material.get_shader_parameter("tex")
			place += Vector3i(own.x, tex.get_height() * size / 2, 0)   # standing on the ground
			z = objects.z[i] + own.y
		var box := objects.box_in_row(i, n)
		place.y -= (objects.box_h[i] - box.y) * size / (2 * SceneryObjects.FULL)   # they all stand as low
		show_solid(i, material, v, place, z, size, box, px(fog))
	return 0

# Draws the boxes `first` to `last` of a row as one. They're placed from the first
# one, so nothing but the whole row moves until one comes, goes or changes
func show_row(i: int, material: ShaderMaterial, v: PackedInt32Array, first: int, last: int) -> int:
	var P := SceneryObjects.Param
	var objects := state.objects
	var count := maxi(last - first + 1, 0)
	if count == 0:
		return 0
	if not rows.has(i):
		rows[i] = Row.new()
		rows[i].node.multimesh = MultiMesh.new()
		rows[i].node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		rows[i].node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)   # the shader can move them: always in sight
		viewport.add_child(rows[i].node)
	var row: Row = rows[i]
	var many := row.node.multimesh
	row.node.visible = true
	row.node.material_override = material
	row.node.position.z = -px(objects.z[i] + first * objects.spacing[i] - state.travel)
	var size := v[P.SIZE]
	var made := [objects.object_number(i), first, count, objects.spacing[i], v[P.X], v[P.Y], size, v[P.ANGLE], v[P.FACING], bend() != Vector2.ZERO]
	if row.made == made:
		return count
	row.made = made
	if many.instance_count < count:
		many.instance_count = count + SPARE_BOXES
	many.visible_instance_count = count
	var turned := Basis(Vector3.UP, -to_rad(v[P.FACING])) * Basis(Vector3.BACK, -to_rad(v[P.ANGLE]))
	var extent := Vector3.ZERO
	for k in count:   # the near ones first: what they hide isn't drawn
		var box := objects.box_in_row(i, first + k)
		extent = solid_extent(i, material, size, box)
		var y := px(v[P.Y]) - px(objects.box_h[i] - box.y) * size / (2.0 * SceneryObjects.FULL)   # they all stand as low
		many.set_instance_transform(k, Transform3D(turned * Basis.from_scale(Vector3(extent.x, extent.y, maxf(extent.z, 1.0))),
				Vector3(px(v[P.X]), y, -px(k * objects.spacing[i]))))
	many.mesh = flat_mesh if extent.z == 0.0 else bent_box_mesh if bend() != Vector2.ZERO else box_mesh
	return count

# Size of an object or a box, in px
func solid_extent(i: int, material: ShaderMaterial, size: int, box: Vector3i) -> Vector3:
	if box.y > 0:
		return Vector3(px(box.x), px(box.y), px(box.z)) * size / 256.0
	var tex: Texture2D = material.get_shader_parameter("tex")
	var shown := tex.get_size() * size / 256.0
	return Vector3(shown.x, shown.y, shown.x if SceneryCatalog.BOXES.has(state.objects.prop[i]) else 0.0)

# Places one object or box, unless the fog hides it
func show_solid(i: int, material: ShaderMaterial, v: PackedInt32Array, place: Vector3i, z: int, size: int, box: Vector3i, fog_far: float) -> void:
	var P := SceneryObjects.Param
	var extent := solid_extent(i, material, size, box)
	var pos := Vector3(px(place.x), px(place.y), -px(z - state.travel))
	var moved := bend_at(pos.z)
	if (pos + Vector3(moved.x, moved.y, 0)).distance_to(camera.position) - extent.length() / 2.0 >= fog_far:
		return
	if solids_shown == solids.size():
		var made := MeshInstance3D.new()
		viewport.add_child(made)
		solids.append(made)
	var node := solids[solids_shown]
	solids_shown += 1
	node.visible = true
	var is_bent := bend() != Vector2.ZERO
	node.mesh = flat_mesh if extent.z == 0.0 else bent_box_mesh if is_bent else box_mesh
	node.extra_cull_margin = minf(bend_at(pos.z - extent.length() / 2.0).length(), MAX_CULL_MARGIN)   # the shader moves it
	node.material_override = material
	node.transform = Transform3D(
			Basis(Vector3.UP, -to_rad(v[P.FACING])) * Basis(Vector3.BACK, -to_rad(v[P.ANGLE]))
			* Basis.from_scale(Vector3(extent.x, extent.y, maxf(extent.z, 1.0))), pos)

# Material of a slot's objects, with its settings (made the first time)
func object_material(i: int, v: PackedInt32Array) -> ShaderMaterial:
	var P := SceneryObjects.Param
	var id := state.objects.prop[i]
	var is_box := state.objects.box_h[i] > 0
	var tex: Texture2D
	var cap: Texture2D
	var look := Look.CLEAR if v[P.OPACITY] < SceneryObjects.FULL else Look.SOLID
	if is_box:
		tex = SceneryCatalog.surface(id)
		cap = tex
		if SceneryCatalog.has_holes(tex):
			look = Look.CLEAR
	elif SceneryCatalog.BOXES.has(id):
		tex = SceneryCatalog.box_face(id, "side")
		cap = SceneryCatalog.box_face(id, "cap")
	else:
		tex = SceneryCatalog.prop(id)
		cap = tex
		look = Look.FLAT
	if tex == null:
		return null
	var key := i * Look.size() + look
	if not solid_materials.has(key):
		solid_materials[key] = ShaderMaterial.new()
		solid_materials[key].shader = solid_shaders[look]
	var m: ShaderMaterial = solid_materials[key]
	var settings := [tex, cap, is_box, state.objects.image_size[i], v[P.SIZE], v[P.RED], v[P.GREEN], v[P.BLUE], v[P.OPACITY], v[P.GLOW]]
	if not is_new(m, settings):
		return m
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("cap_tex", cap)
	m.set_shader_parameter("tiled", is_box)
	m.set_shader_parameter("image_width", px(state.objects.image_size[i]) * v[P.SIZE] / 256.0)
	m.set_shader_parameter("tint", Vector3(v[P.RED], v[P.GREEN], v[P.BLUE]) / 255.0)
	m.set_shader_parameter("opacity", v[P.OPACITY] / 256.0)
	m.set_shader_parameter("glow", v[P.GLOW] / float(SceneryState.MAX_OBJECT_GLOW))
	return m
