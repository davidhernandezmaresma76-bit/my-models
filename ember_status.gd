## EmberForge Status Effects: put a status on any character with one line.
##
##     EmberStatus.apply($Knight, "burn")            # on until you clear it
##     EmberStatus.apply($Knight, "frost", 3.0)      # fades out after 3 seconds
##     EmberStatus.clear($Knight)
##     EmberStatus.low_poly = true                   # chunky low-poly style for everything applied after this
##
## Statuses: burn, frost, shock, curse, poison, holy. Each one is three layers:
##   - a tint over the body (frost frosts it over, curse darkens it),
##   - a moving glow on top (flames, ice cracks, arcs, smoke, bubbles, light),
##   - particles (embers, snowflakes, sparks, wisps, bubbles, motes).
## It sets "Material Overlay" on every MeshInstance3D under the node you pass, so it works on skinned characters and
## models made of many meshes, and adds one GPUParticles3D child. It replaces any overlay material those meshes
## already had (and puts nothing back on clear). Each call gets its own copies, so two enemies can burn at different
## strengths. Made with EmberForge (miacatt.itch.io/emberforge-suite-pro). MIT licence.
class_name EmberStatus
extends RefCounted

const STATUSES := ["burn", "frost", "shock", "curse", "poison", "holy"]
const PRESET_DIR := "res://addons/ember_status/presets/"
const TINT_SHADER := preload("res://addons/ember_status/status_tint.gdshader")
const PARTICLE_SHADER := preload("res://addons/ember_status/status_particle.gdshader")
const FADE_TIME := 0.25
const META_KEY := &"ember_status"

## Low-poly style (flat facets, three colour bands, hard-edged particles). Set it before apply().
static var low_poly := false

# Per status: tint colour + alpha, where the tint gathers (edge_bias), and the particles.
# shape: 0 soft dot, 1 streak, 2 flake, 3 bubble, 4 twinkle. vel = upward speed, spread = sideways speed,
# grav = vertical gravity, life = seconds, size = metres (min, max), colors = start, middle, end.
const LOOKS := {
	"burn": {
		"tint": Color(0.35, 0.06, 0.0, 0.3), "edge_bias": 0.6,
		"shape": 0, "amount": 28, "life": 0.9, "vel": 1.1, "spread": 0.35, "grav": 1.6, "size": Vector2(0.025, 0.06),
		"colors": [Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.45, 0.05, 0.9), Color(0.6, 0.05, 0.0, 0.0)],
	},
	"frost": {
		"tint": Color(0.78, 0.92, 1.0, 0.5), "edge_bias": 0.55,
		"shape": 2, "amount": 16, "life": 2.2, "vel": 0.1, "spread": 0.25, "grav": -0.35, "size": Vector2(0.05, 0.09),
		"colors": [Color(0.9, 0.98, 1.0, 0.0), Color(0.75, 0.93, 1.0, 0.9), Color(0.4, 0.75, 1.0, 0.0)],
	},
	"shock": {
		"tint": Color(0.55, 0.7, 1.0, 0.18), "edge_bias": 1.0,
		"shape": 4, "amount": 36, "life": 0.22, "vel": 0.3, "spread": 2.6, "grav": 0.0, "size": Vector2(0.05, 0.12),
		"colors": [Color(1.0, 1.0, 1.0, 1.0), Color(0.55, 0.8, 1.0, 1.0), Color(0.2, 0.3, 1.0, 0.0)],
	},
	"curse": {
		"tint": Color(0.06, 0.0, 0.12, 0.6), "edge_bias": -0.35,
		"shape": 0, "amount": 14, "life": 1.7, "vel": 0.45, "spread": 0.15, "grav": 0.2, "size": Vector2(0.12, 0.22),
		"colors": [Color(0.35, 0.05, 0.55, 0.0), Color(0.45, 0.1, 0.7, 0.45), Color(0.1, 0.0, 0.2, 0.0)],
		"softness": 1.0,
	},
	"poison": {
		"tint": Color(0.18, 0.55, 0.08, 0.32), "edge_bias": 0.3,
		"shape": 3, "amount": 16, "life": 1.3, "vel": 0.55, "spread": 0.2, "grav": 0.3, "size": Vector2(0.04, 0.08),
		"colors": [Color(0.85, 1.0, 0.6, 0.0), Color(0.45, 0.95, 0.15, 0.9), Color(0.1, 0.4, 0.05, 0.0)],
	},
	"holy": {
		"tint": Color(1.0, 0.85, 0.5, 0.25), "edge_bias": 0.8,
		"shape": 4, "amount": 20, "life": 1.6, "vel": 0.8, "spread": 0.15, "grav": 0.3, "size": Vector2(0.05, 0.09),
		"colors": [Color(1.0, 1.0, 0.9, 0.0), Color(1.0, 0.85, 0.35, 1.0), Color(1.0, 0.55, 0.0, 0.0)],
	},
}


## Puts `status` on everything under `target`. `duration` 0 keeps it on until clear(). Returns the glow material,
## so you can change it live (for example `mat.set_shader_parameter("intensity", 0.5)`).
static func apply(target: Node3D, status: String, duration: float = 0.0, intensity: float = 1.0) -> ShaderMaterial:
	if not STATUSES.has(status):
		push_warning("EmberStatus: unknown status '%s'. Use one of %s." % [status, STATUSES])
		return null
	_remove(target)
	var look: Dictionary = LOOKS[status]

	var glow: ShaderMaterial = (load(PRESET_DIR + status + ".tres") as ShaderMaterial).duplicate()
	glow.set_shader_parameter("low_poly", low_poly)
	glow.set_shader_parameter("intensity", 0.0)
	var tint := ShaderMaterial.new()
	tint.shader = TINT_SHADER
	tint.render_priority = 0
	tint.set_shader_parameter("tint", look.tint)
	tint.set_shader_parameter("edge_bias", look.edge_bias)
	tint.set_shader_parameter("low_poly", low_poly)
	tint.set_shader_parameter("intensity", 0.0)
	tint.next_pass = glow
	for mesh in _meshes(target):
		mesh.material_overlay = tint

	var particles := _make_particles(target, look)
	target.set_meta(META_KEY, {"tint": tint, "glow": glow, "particles": particles})

	var set_level := func(v: float) -> void:
		glow.set_shader_parameter("intensity", v)
		tint.set_shader_parameter("intensity", v)
	var tween := target.create_tween()
	tween.tween_method(set_level, 0.0, intensity, FADE_TIME)
	# Flash as it lands.
	glow.set_shader_parameter("flash", 1.0)
	target.create_tween().tween_method(func(v: float) -> void: glow.set_shader_parameter("flash", v), 1.0, 0.0, 0.35)
	if duration > 0.0:
		tween.tween_interval(duration)
		tween.tween_callback(func() -> void: clear(target))
	return glow


## Fades out and removes whatever status `target` has.
static func clear(target: Node3D) -> void:
	if not target.has_meta(META_KEY):
		return
	var layers: Dictionary = target.get_meta(META_KEY)
	var glow: ShaderMaterial = layers.glow
	var tint: ShaderMaterial = layers.tint
	var particles: GPUParticles3D = layers.particles
	if is_instance_valid(particles):
		particles.emitting = false
	var from: float = glow.get_shader_parameter("intensity")
	var tween := target.create_tween()
	tween.tween_method(func(v: float) -> void:
		glow.set_shader_parameter("intensity", v)
		tint.set_shader_parameter("intensity", v), from, 0.0, FADE_TIME)
	tween.tween_callback(func() -> void:
		if target.has_meta(META_KEY) and target.get_meta(META_KEY) == layers:
			_remove(target))


## True if `target` has a status on right now.
static func has_status(target: Node3D) -> bool:
	return target.has_meta(META_KEY)


static func _remove(target: Node3D) -> void:
	if not is_instance_valid(target) or not target.has_meta(META_KEY):
		return
	var layers: Dictionary = target.get_meta(META_KEY)
	for mesh in _meshes(target):
		if mesh.material_overlay == layers.tint:
			mesh.material_overlay = null
	var particles: GPUParticles3D = layers.particles
	if is_instance_valid(particles):
		# Let the last particles finish before freeing the emitter.
		particles.emitting = false
		var t := particles.get_tree().create_timer(particles.lifetime + 0.1) if particles.is_inside_tree() else null
		if t:
			t.timeout.connect(particles.queue_free)
		else:
			particles.queue_free()
	target.remove_meta(META_KEY)


static func _make_particles(target: Node3D, look: Dictionary) -> GPUParticles3D:
	var box := _bounds(target)
	var p := GPUParticles3D.new()
	p.name = "EmberStatusParticles"
	p.amount = look.amount
	p.lifetime = look.life
	p.local_coords = false
	p.position = box.get_center()
	p.visibility_aabb = AABB(-box.size, box.size * 2.0)

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box.size * Vector3(0.45, 0.45, 0.45)
	pm.direction = Vector3.UP
	pm.spread = 180.0 if look.spread > 1.0 else 25.0
	pm.initial_velocity_min = look.vel * 0.6 + (look.spread if look.spread > 1.0 else 0.0) * 0.5
	pm.initial_velocity_max = look.vel * 1.4 + (look.spread if look.spread > 1.0 else 0.0)
	pm.gravity = Vector3(0.0, look.grav, 0.0)
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	pm.turbulence_enabled = look.spread <= 1.0
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_influence_min = look.spread * 0.2
	pm.turbulence_influence_max = look.spread * 0.6
	pm.scale_min = 1.0
	pm.scale_max = look.size.y / look.size.x
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	var grad := Gradient.new()
	grad.colors = PackedColorArray(look.colors)
	grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	p.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(look.size.x, look.size.x)
	var mat := ShaderMaterial.new()
	mat.shader = PARTICLE_SHADER
	mat.render_priority = 2
	mat.set_shader_parameter("shape", look.shape)
	mat.set_shader_parameter("low_poly", low_poly)
	mat.set_shader_parameter("softness", look.get("softness", 0.0))
	quad.material = mat
	p.draw_pass_1 = quad

	target.add_child(p)
	return p


# Bounding box of every mesh under `target`, in target's local space (where the particles spawn).
static func _bounds(target: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mesh in _meshes(target):
		if mesh.mesh == null:
			continue
		var xf := target.global_transform.affine_inverse() * mesh.global_transform if mesh.is_inside_tree() and target.is_inside_tree() else _relative(target, mesh)
		var box := xf * mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false
	if first:
		out = AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 1.8, 0.6))
	return out


static func _relative(target: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != target:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


static func _meshes(target: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if target is MeshInstance3D:
		out.append(target)
	for child in target.find_children("*", "MeshInstance3D", true, false):
		out.append(child)
	return out
