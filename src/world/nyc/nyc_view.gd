class_name NycView
extends Node
## Keeps the player in view among towers. Modes, compared in test_nyc:
##   "hide":  the default level's rule; World hides every building on a ray
##            from the player to the camera.
##   "slice": towers near the player on the camera's side are cut above
##            SLICE_HEIGHT (palette shader), nothing is hidden whole.
##   "fade":  walls inside a cylinder around the ray from the player to the
##            camera dither down to a fifth of their pixels; nothing hidden.
##   "pitch": the camera steepens until rays from the player clear the towers;
##            World still hides whatever blocks at the steepest pitch.

const MODES := ["hide", "slice", "fade", "pitch"]
## Shader slice_mode per mode that cuts in the shader.
const SHADER := {"slice": 0, "fade": 1}
const SLICE_HEIGHT := 3.2
const SLICE_RADIUS := 45.0
const FADE_RADIUS := 9.0
const PITCHES := [-40.0, -50.0, -60.0, -70.0, -80.0]
const RAY := 150.0
const REPLAN_EVERY := 0.1

## "fade" won the comparison in test_nyc; see docs/tracks/nyc.md.
const DEFAULT := "fade"

var mode := DEFAULT
## The towers' copy of the palette material; slicing never touches props.
var material: ShaderMaterial
var _replan := 0.0


func focus() -> Node3D:
	var p: Humanoid = Game.world.player
	return p.vehicle if p.vehicle else p


func _process(delta: float) -> void:
	var world: World = Game.world
	if world == null or world.player == null:
		return
	var cam := world.camera
	var shader: int = SHADER.get(mode, -1)
	world.hide_occluders = shader < 0
	material.set_shader_parameter("slice_on", shader >= 0)
	var p := focus().global_position
	if shader >= 0:
		var r := SLICE_RADIUS if mode == "slice" else FADE_RADIUS
		var center := p + Vector3.UP * (0.0 if mode == "slice" else 1.0)
		material.set_shader_parameter("slice_mode", shader)
		material.set_shader_parameter("slice_center", Vector4(center.x, center.y, center.z, r))
		material.set_shader_parameter("slice_height", SLICE_HEIGHT)
		material.set_shader_parameter("slice_to_cam", cam.global_basis.z)
	_replan -= delta
	if mode == "pitch" and _replan <= 0.0:
		_replan = REPLAN_EVERY
		cam.pitch = clear_pitch(p, cam.yaw)
	elif mode != "pitch":
		cam.pitch = IsoCamera.PITCH


## The shallowest pitch at which rays from the actor's feet and head reach
## the camera unobstructed; the steepest one if none does.
func clear_pitch(p: Vector3, yaw: float) -> float:
	var space := get_viewport().get_world_3d().direct_space_state
	for pitch in PITCHES:
		var to_cam := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0)).z
		var clear := true
		for h in [0.4, 1.6]:
			var from: Vector3 = p + Vector3.UP * h
			var q := PhysicsRayQueryParameters3D.create(from, from + to_cam * RAY, Layers.WORLD)
			if not space.intersect_ray(q).is_empty():
				clear = false
				break
		if clear:
			return pitch
	return PITCHES[-1]


## True if a point is cut (or faded to a dither) by the current mode.
func sliced(at: Vector3) -> bool:
	var to_cam: Vector3 = Game.world.camera.global_basis.z
	var rel := at - focus().global_position
	if mode == "slice":
		var flat := Vector2(rel.x, rel.z)
		return at.y > SLICE_HEIGHT and flat.length() < SLICE_RADIUS and flat.dot(Vector2(to_cam.x, to_cam.z)) > -2.0
	if mode == "fade":
		rel -= Vector3.UP
		var along := rel.dot(to_cam)
		return along > 1.0 and (rel - to_cam * along).length() < FADE_RADIUS
	return false
