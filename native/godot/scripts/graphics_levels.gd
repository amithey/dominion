extends RefCounted
## The graphics levels: what each one draws, and which one a computer starts on. world.quality holds the level's name.
## Every level is complete (apply() sets everything), so any change in the settings takes effect at once and can be undone.
## What the level changes elsewhere (particles, rubble, voices, traffic) is asked for through sparse() or rank().

const ORDER := ["minimum", "low", "balanced", "high", "ultra"]
const NAMES := {"minimum": "Minimum", "low": "Low", "balanced": "Balanced", "high": "High", "ultra": "Ultra"}
const HINTS := {
	"ultra": "Everything, with light bouncing between ground, walls and vehicles. For a strong graphics card.",
	"high": "Soft contact shadows, far shadows, sharp at full resolution. For most graphics cards.",
	"balanced": "Lighter shadows and upscaling: smooth on most laptops.",
	"low": "No grass, near shadows only, simpler ground: for older laptops.",
	"minimum": "Only what the battle needs, drawn at half resolution: the fastest."}

## scale: share of the window's width and height the 3D picture is drawn at; pixels: the most it may draw in all, so that a
## 4K screen does not cost four times as much (interface text always stays at full resolution). lod: how many pixels a model
## may be off its full shape. unit_shadow and unit_motion: metres within which a unit casts a shadow and moves its limbs.
const LEVELS := {
	"ultra": {"scale": 1.0, "pixels": 8.4e6, "msaa": true, "fxaa": true, "ssao": true, "ssil": true, "glow": true, "clouds": true,
		"splits": 4, "shadow_reach": 220.0, "shadow_map": 2048, "soft": true, "land_shadow": true, "lite_ground": false, "lod": 1.0,
		"grass": 110.0, "grass_share": 1.0, "trees": [58.0, 135.0], "unit_shadow": 75.0, "unit_motion": 110.0},
	"high": {"scale": 1.0, "pixels": 3.8e6, "msaa": true, "fxaa": true, "ssao": true, "ssil": false, "glow": true, "clouds": true,
		"splits": 4, "shadow_reach": 200.0, "shadow_map": 2048, "soft": true, "land_shadow": true, "lite_ground": false, "lod": 1.0,
		"grass": 110.0, "grass_share": 1.0, "trees": [58.0, 135.0], "unit_shadow": 75.0, "unit_motion": 110.0},
	"balanced": {"scale": 0.77, "pixels": 1.6e6, "msaa": false, "fxaa": true, "ssao": false, "ssil": false, "glow": true, "clouds": true,
		"splits": 2, "shadow_reach": 140.0, "shadow_map": 2048, "soft": true, "land_shadow": true, "lite_ground": false, "lod": 1.6,
		"grass": 75.0, "grass_share": 0.68, "trees": [40.0, 102.0], "unit_shadow": 75.0, "unit_motion": 110.0},
	"low": {"scale": 0.6, "pixels": 0.9e6, "msaa": false, "fxaa": false, "ssao": false, "ssil": false, "glow": false, "clouds": false,
		"splits": 2, "shadow_reach": 95.0, "shadow_map": 1024, "soft": false, "land_shadow": false, "lite_ground": true, "lod": 2.5,
		"grass": 0.0, "grass_share": 0.0, "trees": [23.0, 70.0], "unit_shadow": 60.0, "unit_motion": 90.0},
	"minimum": {"scale": 0.5, "pixels": 0.55e6, "msaa": false, "fxaa": false, "ssao": false, "ssil": false, "glow": false, "clouds": false,
		"splits": 1, "shadow_reach": 65.0, "shadow_map": 1024, "soft": false, "land_shadow": false, "lite_ground": true, "lod": 4.0,
		"grass": 0.0, "grass_share": 0.0, "trees": [14.0, 48.0], "unit_shadow": 40.0, "unit_motion": 60.0}}

const Trees := preload("res://scripts/env_trees.gd")

static func of(level: String) -> Dictionary:
	return LEVELS.get(level, LEVELS.balanced)

static func rank(level: String) -> int:
	return maxi(ORDER.find(level), 0)

## The level `steps` above (or below) this one, held inside the list.
static func step(level: String, steps: int) -> String:
	return ORDER[clampi(rank(level) + steps, 0, ORDER.size() - 1)]

## Low and Minimum: fewer particles, less rubble, fewer voices.
static func sparse(w: Object) -> bool:
	return w != null and str(w.get("quality")) in ["low", "minimum"]

## The share of the window the 3D picture is drawn at, on a window of this size.
static func scale_for(level: String, size: Vector2i) -> float:
	var l := of(level)
	return clampf(minf(l.scale, sqrt(l.pixels / maxf(float(size.x) * float(size.y), 1.0))), 0.33, 1.0)

static func fit_window(w: Node) -> void:
	var viewport := w.get_viewport()
	var share := scale_for(w.quality, DisplayServer.window_get_size() if DisplayServer.get_name() != "headless" else Vector2i(viewport.get_visible_rect().size))
	# FSR sharpens what it enlarges, but takes time of its own: the lowest level does without.
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if share < 1.0 and w.quality != "minimum" else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = share

static func apply(w: Node) -> void:
	var l := of(w.quality)
	var viewport := w.get_viewport()
	fit_window(w)
	viewport.msaa_3d = Viewport.MSAA_2X if l.msaa else Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if l.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.mesh_lod_threshold = l.lod
	var env: Environment = w.env
	env.glow_enabled = l.glow
	env.ssao_enabled = l.ssao
	env.ssil_enabled = l.ssil
	env.ssil_radius = 3.0
	env.ssil_intensity = 0.8
	env.sky = w.sky_cloud if l.clouds else w.sky_plain
	var sun: DirectionalLight3D = w.sun
	sun.directional_shadow_mode = {1: DirectionalLight3D.SHADOW_ORTHOGONAL, 2: DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, 4: DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS}[l.splits]
	sun.directional_shadow_max_distance = l.shadow_reach
	sun.directional_shadow_fade_start = {1: 0.7, 2: 0.8 if l.soft else 0.75, 4: 0.85}[l.splits]
	RenderingServer.directional_shadow_atlas_set_size(l.shadow_map, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW if l.soft else RenderingServer.SHADOW_QUALITY_HARD)
	dress_ground(w)
	for node in w.tree_nodes:
		if node.has_meta("tree_lod"):
			Trees.configure_lod(node, w.quality)
	dress_grass(w)

## The land: its shader and its shadow (hills shade valleys only from Balanced up).
static func dress_ground(w: Node) -> void:
	if w.terrain_node == null: return
	var l := of(w.quality)
	var shader: Shader = load("res://shaders/terrain_lite.gdshader" if l.lite_ground else "res://shaders/terrain.gdshader")
	var material: ShaderMaterial = w.terrain_node.material_override
	if material.shader != shader: material.shader = shader
	for tile in w.terrain_tiles:
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l.land_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## The grass stands as thick as it was sown (build_grass); lighter levels show a share of it, and less far.
static func dress_grass(w: Node) -> void:
	var l := of(w.quality)
	for patch in w.grass_nodes:
		patch.visible = l.grass > 0.0
		if l.grass <= 0.0: continue
		var reach: float = l.grass * float(patch.get_meta("reach", 1.0))
		patch.visibility_range_end = reach
		patch.material_override.set_shader_parameter("far_fade_start", reach)
		var share := minf(1.0, float(l.grass_share) / float(patch.get_meta("sown", 1.0)))
		patch.multimesh.visible_instance_count = -1 if share >= 1.0 else ceili(patch.multimesh.instance_count * share)

# ---------------------------------------------------------------- the first guess

## The level a computer starts on, from the kind and name of its graphics chip. It is only a guess: graphics_auto.gd
## measures the game as it runs and corrects it.
static func guess(kind: int, adapter: String) -> String:
	var chip := adapter.to_lower()
	if kind == RenderingDevice.DEVICE_TYPE_CPU or chip.contains("llvmpipe") or chip.contains("basic render") or chip.contains("swiftshader"):
		return "minimum"   # no working graphics driver: the processor draws
	var small := chip.contains("intel") and not chip.contains("arc") or chip.contains("radeon(tm) graphics") or chip.contains("vega") and chip.contains("graphics")
	if kind == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU or small:
		for old in ["hd graphics", "uhd graphics"]:
			if chip.contains(old): return "low"
		return "balanced"
	return "high"

static func here() -> String:
	return guess(RenderingServer.get_video_adapter_type(), RenderingServer.get_video_adapter_name())

## Which computer and window size a measured level belongs to.
static func computer() -> String:
	var size := DisplayServer.screen_get_size()
	return "%s %dx%d" % [RenderingServer.get_video_adapter_name(), size.x, size.y]

## What versions up to 1.2.0 chose by themselves. A saved level equal to it was most likely never touched by the player.
static func old_guess() -> String:
	var chip := RenderingServer.get_video_adapter_name().to_lower()
	return "balanced" if chip.contains("intel") or chip.contains("radeon(tm) graphics") or chip.contains("vega") else "high"
