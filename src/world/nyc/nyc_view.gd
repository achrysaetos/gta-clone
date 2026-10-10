class_name NycView
extends Node
## Keeps the player in view among towers. Modes, compared in test_nyc:
##   "hide":  the default level's rule; World hides every building on a ray
##            from the player to the camera.
##   "slice": towers near the player on the camera's side are cut above
##            SLICE_HEIGHT (palette shader), nothing is hidden whole.
##   "fade":  walls inside a cone around the ray from the player to the
##            camera dither away toward its axis, and so do narrower ones
##            for the nearest NPCs; nothing hidden.
##   "pitch": the camera steepens until rays from the player clear the towers;
##            World still hides whatever blocks at the steepest pitch.

const MODES := ["hide", "slice", "fade", "pitch"]
## Shader slice_mode per mode that cuts in the shader.
const SHADER := {"slice": 0, "fade": 1}
const SLICE_HEIGHT := 3.2
const SLICE_RADIUS := 45.0
## The fade cone's radius at the actor and its growth per meter toward the
## camera; NPCs within NPC_REACH get cones NPC_RADIUS wide. No growth: a cone
## reaching tower tops 150 m up spread its dithered ring over the whole
## screen at close zoom, and every tower silhouette inside it read as a hard
## edge (docs/evidence/nyclook_storefront.png).
const FADE_RADIUS := 4.0
const FADE_SPREAD := 0.0
const NPC_RADIUS := 1.6
## Share of a faded wall's pixels kept on the cone's axis. Any veil left
## there shows the occluder's silhouette as a hard edge across the street.
const FADE_FLOOR := 0.0
## Seconds for a tower's fade to come on once it hides an actor, and go off.
const GATE_RAMP := 0.2
const NPC_REACH := 22.0
## Street trees within this distance of the player draw their full mesh.
const TREE_NEAR := 70.0
## Shop and lobby signs within this distance draw; each is a draw call.
const SIGN_NEAR := 55.0
const PITCHES := [-40.0, -50.0, -60.0, -70.0, -80.0]
const RAY := 150.0
const REPLAN_EVERY := 0.1
const NEAR := -240.0
const FAR := 320.0

## "fade" won the comparison in test_nyc; see docs/tracks/nyc.md.
const DEFAULT := "fade"

var mode := DEFAULT
## The towers' copy of the palette material; slicing never touches props.
var material: ShaderMaterial
## NycStreet.tree_cells: near and far tree batches per cell.
var trees := []
## Street furniture rows as built (kind, pos, rot), for the radar and tests.
var decor := []
## The NPC fade cones sent to the shader this frame: (center, radius).
var npc_cones := []
var _replan := 0.0
var _lod := 0.0


func focus() -> Node3D:
	var p: Humanoid = Game.world.player
	return p.vehicle if p.vehicle else p


func _process(delta: float) -> void:
	var world: World = Game.world
	if world == null or world.player == null:
		return
	var cam := world.camera
	# The orthographic camera sits DISTANCE from the player, so tower tops
	# closer than that were clipped; an orthographic view can reach behind it.
	cam.near = NEAR
	cam.far = FAR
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
		material.set_shader_parameter("fade_spread", FADE_SPREAD if mode == "fade" else 0.0)
		npc_cones = _npc_cones(p) if mode == "fade" else [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
		material.set_shader_parameter("fade_extra", npc_cones)
		material.set_shader_parameter("fade_floor", FADE_FLOOR)
		_update_gates(p, cam.global_basis.z, delta)
	_lod -= delta
	if _lod <= 0.0:
		_lod = 0.25
		update_lod(p)
	_replan -= delta
	if mode == "pitch" and _replan <= 0.0:
		_replan = REPLAN_EVERY
		cam.pitch = clear_pitch(p, cam.yaw)
	elif mode != "pitch":
		cam.pitch = IsoCamera.PITCH


## Tower body -> how much of the fade it shows (0..1, the shader's fade_gate).
var gates := {}
var _geoms := {}


## Only towers standing between an actor and the camera fade; each ramps in
## and out over GATE_RAMP so a tower never pops.
func _update_gates(p: Vector3, to_cam: Vector3, delta: float) -> void:
	var want := {}
	if mode == "fade":
		var side := to_cam.cross(Vector3.UP).normalized()
		var space := get_viewport().get_world_3d().direct_space_state
		for off in [Vector3.ZERO, side * 1.2, -side * 1.2]:
			for h in [0.4, 1.6]:
				_occluders(space, p + off + Vector3.UP * h, to_cam, want)
		for c: Vector4 in npc_cones:
			if c.w > 0.0:
				_occluders(space, Vector3(c.x, c.y, c.z), to_cam, want)
	for body in want:
		if not gates.has(body):
			gates[body] = 0.0
	for body: Node3D in gates.keys():
		if not is_instance_valid(body):
			gates.erase(body)
			continue
		var g: float = move_toward(gates[body], 1.0 if want.has(body) else 0.0, delta / GATE_RAMP)
		if not _geoms.has(body):
			_geoms[body] = body.find_children("*", "MeshInstance3D", true, false)
		for mi: MeshInstance3D in _geoms[body]:
			mi.set_instance_shader_parameter("fade_gate", g)
		if g <= 0.0:
			gates.erase(body)
		else:
			gates[body] = g


func _occluders(space: PhysicsDirectSpaceState3D, from: Vector3, to_cam: Vector3, out: Dictionary) -> void:
	var exclude: Array[RID] = []
	for i in 6:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + to_cam * RAY, Layers.WORLD, exclude))
		if hit.is_empty():
			return
		exclude.append(hit.rid)
		var tower := tower_of(hit.collider)
		if tower:
			out[tower] = true


## The tower body a collider belongs to: its facade, or the generated
## interior standing in for it.
static func tower_of(n: Node) -> Node3D:
	while n:
		if n.is_in_group("occluder"):
			return n
		if n is InteriorBuilding:
			return n.spec.get("exterior")
		n = n.get_parent()
	return null


## Fade cones for the four NPCs nearest the actor.
func _npc_cones(p: Vector3) -> Array:
	var near := []
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		var d := n.global_position.distance_to(p)
		if d < NPC_REACH and n.is_visible_in_tree():
			near.append([d, n.global_position])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var out := []
	for i in 4:
		if i < near.size():
			var q: Vector3 = near[i][1] + Vector3.UP
			out.append(Vector4(q.x, q.y, q.z, NPC_RADIUS))
		else:
			out.append(Vector4.ZERO)
	return out


## Every Label3D under the towers (shop and lobby signs).
var signs := []


## Swaps tree batches and shows signs by distance from the player.
func update_lod(p: Vector3) -> void:
	var flat := Vector2(p.x, p.z)
	for l: Label3D in signs:
		l.visible = Vector2(l.global_position.x, l.global_position.z).distance_to(flat) < SIGN_NEAR
	for cell in trees:
		var near: bool = (cell["center"] as Vector2).distance_to(Vector2(p.x, p.z)) < TREE_NEAR
		for n in cell["near"]:
			n.visible = near
		for n in cell["far"]:
			n.visible = not near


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
		return keep(at) < 1.0
	return false


## Share of a tower's pixels the fade keeps at a world point: the palette
## shader's fade_keep over the player's cone and the NPC cones.
func keep(at: Vector3) -> float:
	var to_cam: Vector3 = Game.world.camera.global_basis.z
	var k := _keep(at - focus().global_position - Vector3.UP, FADE_RADIUS, to_cam)
	for c: Vector4 in npc_cones:
		if c.w > 0.0:
			k = minf(k, _keep(at - Vector3(c.x, c.y, c.z), c.w, to_cam))
	return k


static func _keep(rel: Vector3, r: float, to_cam: Vector3) -> float:
	var along := rel.dot(to_cam)
	if along < 0.5:
		return 1.0
	var radius := r + along * FADE_SPREAD
	var lateral := (rel - to_cam * along).length()
	return lerpf(FADE_FLOOR, 1.0, smoothstep(radius * 0.45, radius, lateral))
