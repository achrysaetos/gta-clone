extends Node
## Renders contact sheets of assets/generated/*.glb through an orthographic
## camera at the game angle, saves PNGs next to the assets, then quits.
##   godot --path . tools/render_assets.tscn [-- sheet_name ...]

const GEN := "res://assets/generated/"
const TILE := Vector2i(400, 330)
const PITCH := -40.0
const YAW := 225.0 # looks at an asset's front (-Z) and left (-X) sides

# Tile = {asset, yaw?, hide?: [node], cols?: bool, rig?: "car"|"character", label?}
var sheets := {
	"contact_sheet_game_view": {"cols": 1, "tile": Vector2i(1600, 900), "tiles": [
		{"asset": "street_scene", "yaw": 45.0, "ortho": 34.0, "label": "game view: ortho 34 m, yaw 45, pitch -40, true scale"},
		{"asset": "street_scene", "yaw": 45.0, "ortho": 18.0, "label": "game view: ortho 18 m (closest zoom)"},
	]},
	"contact_sheet_vehicles": {"cols": 4, "tiles": [
		{"asset": "car_sedan", "label": "car_sedan (front)"},
		{"asset": "car_sedan", "yaw": 45.0, "label": "car_sedan (rear)"},
		{"asset": "car_sedan", "rig": "car", "label": "car + wheels (meta hubs)"},
		{"asset": "wheel"},
		{"asset": "character_parts", "label": "character_parts (rest)"},
		{"asset": "character_parts", "rig": "character", "label": "character rig posed"},
		{"asset": "character_parts", "rig": "character", "yaw": 45.0, "label": "rig posed (back)"},
		{"asset": "pistol"},
	]},
	"contact_sheet_buildings": {"cols": 4, "tiles": [
		{"asset": "corner_shop"},
		{"asset": "corner_shop", "hide": ["Roof"], "label": "corner_shop Roof hidden"},
		{"asset": "corner_shop", "hide": ["Roof"], "cols": true, "label": "corner_shop collision"},
		{"asset": "corner_shop", "hide": ["Roof", "WallFront", "WallLeft"], "label": "shop: Roof + WallFront + WallLeft hidden"},
		{"asset": "corner_shop", "hide": ["Roof", "WallBack", "WallRight"], "yaw": 45.0, "label": "shop (back view): Roof + WallBack + WallRight hidden"},
		{"asset": "door"},
		{"asset": "apartment_a"},
		{"asset": "apartment_b"},
		{"asset": "office_c"},
		{"asset": "office_c", "yaw": 45.0, "label": "office_c (back)"},
	]},
	"contact_sheet_interior": {"cols": 5, "tiles": [
		{"asset": "shelf"}, {"asset": "counter"}, {"asset": "fridge"},
		{"asset": "soda_can"}, {"asset": "chips_bag"}, {"asset": "cash_bundle"},
		{"asset": "watch_box"}, {"asset": "medkit"},
	]},
	"contact_sheet_props": {"cols": 5, "tiles": [
		{"asset": "lamp_post"}, {"asset": "lamp_post_broken"}, {"asset": "hydrant"},
		{"asset": "hydrant_broken"}, {"asset": "trash_bin"}, {"asset": "bench"},
		{"asset": "traffic_cone"}, {"asset": "street_tree"}, {"asset": "dumpster"},
		{"asset": "newspaper_box"}, {"asset": "barrier"}, {"asset": "bench", "cols": true, "label": "bench collision"},
		{"asset": "dumpster", "cols": true, "label": "dumpster collision"},
		{"asset": "lamp_post", "cols": true, "label": "lamp_post collision"},
		{"asset": "street_tree", "cols": true, "label": "street_tree collision"},
	]},
	"contact_sheet_ground": {"cols": 4, "tiles": [
		{"asset": "road_tile"}, {"asset": "sidewalk_tile"}, {"asset": "crosswalk_tile"},
		{"asset": "street_kit", "label": "kit: road + sidewalks + crosswalk"},
	]},
}

var meta: Dictionary


func _ready() -> void:
	meta = JSON.parse_string(FileAccess.get_file_as_string(GEN + "asset_meta.json"))
	var wanted := OS.get_cmdline_user_args()
	for sheet_name in sheets:
		if wanted.is_empty() or sheet_name in wanted:
			await _render_sheet(sheet_name, sheets[sheet_name])
	get_tree().quit()


func _render_sheet(sheet_name: String, sheet: Dictionary) -> void:
	var cols: int = sheet.cols
	var rows := ceili(sheet.tiles.size() / float(cols))
	var label_h := 26
	var tile_size: Vector2i = sheet.get("tile", TILE)
	var vp := SubViewport.new()
	vp.size = Vector2i(cols * tile_size.x, rows * (tile_size.y + label_h))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color("#1d1f22")
	bg.size = vp.size
	vp.add_child(bg)
	var grid := GridContainer.new()
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", 0)
	grid.add_theme_constant_override("v_separation", 0)
	vp.add_child(grid)
	for tile in sheet.tiles:
		grid.add_child(_make_tile(tile, label_h, tile_size))
	for i in 8:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var path := ProjectSettings.globalize_path(GEN + sheet_name + ".png")
	img.save_png(path)
	print("[render] wrote ", path)
	vp.queue_free()
	await get_tree().process_frame


func _make_tile(tile: Dictionary, label_h: int, tile_size: Vector2i) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var cont := SubViewportContainer.new()
	cont.custom_minimum_size = tile_size
	cont.stretch = true
	var svp := SubViewport.new()
	svp.own_world_3d = true
	svp.msaa_3d = Viewport.MSAA_4X
	svp.size = tile_size
	cont.add_child(svp)
	box.add_child(cont)
	var lab := Label.new()
	lab.text = tile.get("label", tile.asset)
	lab.custom_minimum_size = Vector2(tile_size.x, label_h)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.add_theme_color_override("font_color", Color("#e8e4da"))
	box.add_child(lab)

	var root := Node3D.new()
	svp.add_child(root)
	_add_environment(root)
	var asset := _instance_asset(tile)
	if asset == null:
		lab.text += " (MISSING)"
		lab.add_theme_color_override("font_color", Color("#ff6050"))
		return box
	root.add_child(asset)
	for n in tile.get("hide", []):
		var node := asset.find_child(n, true, false)
		if node:
			node.visible = false
	var aabb := _visual_aabb(asset, Transform3D.IDENTITY)
	if tile.get("cols", false):
		_show_colliders(asset)
	_add_ground(root, aabb)
	_add_camera(root, aabb, tile.get("yaw", YAW), tile_size, tile.get("ortho", 0.0))
	return box


func _instance_asset(tile: Dictionary) -> Node3D:
	if tile.asset == "street_kit":
		return _street_kit()
	if tile.asset == "street_scene":
		return _street_scene()
	var path: String = GEN + tile.asset + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var node: Node3D = load(path).instantiate()
	match tile.get("rig", ""):
		"car": _rig_car(node)
		"character": node = _rig_character(node)
	return node


func _rig_car(car: Node3D) -> void:
	var wheel_scene: PackedScene = load(GEN + "wheel.glb")
	var hubs: Dictionary = meta.car_sedan.wheel_hubs_godot
	for key in hubs:
		var w: Node3D = wheel_scene.instantiate()
		var p: Array = hubs[key]
		w.position = Vector3(p[0], p[1], p[2])
		car.add_child(w)


## Rebuilds the hierarchy from the joint table in asset_meta.json and poses it.
## Detached or intersecting limbs here mean a pivot or an offset is wrong.
func _rig_character(parts: Node3D) -> Node3D:
	var joints: Dictionary = meta.character_parts.joints
	var pose := {"UpperArm_L": Vector3(-60, 0, 0), "LowerArm_L": Vector3(-50, 0, 0),
		"UpperArm_R": Vector3(35, 0, 20), "UpperLeg_L": Vector3(-35, 0, 0),
		"LowerLeg_L": Vector3(50, 0, 0), "UpperLeg_R": Vector3(20, 0, 0), "Head": Vector3(0, 25, 0)}
	var rig := Node3D.new()
	var bones := {}
	for name in joints:
		var b := Node3D.new()
		b.name = name
		bones[name] = b
	for name in joints:
		var j: Dictionary = joints[name]
		var b: Node3D = bones[name]
		var off: Array = j.offset
		b.position = Vector3(off[0], off[1], off[2])
		b.rotation_degrees = pose.get(name, Vector3.ZERO)
		var parent: Node3D = bones[j.parent] if j.parent != "" else rig
		parent.add_child(b)
		var part := parts.get_node(name) as Node3D
		parts.remove_child(part)
		part.owner = null
		part.position = Vector3.ZERO
		b.add_child(part)
	parts.free()
	return rig


func _street_kit() -> Node3D:
	var kit := Node3D.new()
	var road: PackedScene = load(GEN + "road_tile.glb")
	var walk: PackedScene = load(GEN + "sidewalk_tile.glb")
	var cross: PackedScene = load(GEN + "crosswalk_tile.glb")
	for i in 3:
		var r: Node3D = (cross if i == 1 else road).instantiate()
		r.position = Vector3(0, 0, (i - 1) * 8.0)
		kit.add_child(r)
		for side in [-1, 1]:
			for k in 2:
				var s: Node3D = walk.instantiate()
				# curb edge faces the road: tile curb is on its -X edge (see ASSETS.md)
				s.position = Vector3(side * 6.0, 0, (i - 1) * 8.0 + (k - 0.5) * 4.0)
				s.rotation_degrees.y = 0.0 if side > 0 else 180.0
				kit.add_child(s)
	return kit


func _place(parent: Node3D, asset: String, pos: Vector3, yaw := 0.0) -> Node3D:
	var n: Node3D = load(GEN + asset + ".glb").instantiate()
	n.position = pos
	n.rotation_degrees.y = yaw
	parent.add_child(n)
	return n


## Everything at true scale around one block, to judge readability at game zoom.
## Yaw 90 turns an asset's front (-Z) to face -X.
func _street_scene() -> Node3D:
	var s := _street_kit()
	for z in [-16.0, 16.0]:
		_place(s, "road_tile", Vector3(0, 0, z))
		for side in [-1, 1]:
			for k in 2:
				_place(s, "sidewalk_tile", Vector3(side * 6.0, 0, z + (k - 0.5) * 4.0), 0.0 if side > 0 else 180.0)
	var shop := _place(s, "corner_shop", Vector3(12.3, 0.17, -3.0), 90.0)
	shop.find_child("Roof", true, false).visible = false
	_place(shop, "shelf", Vector3(-2.5, 0.05, 0.5))
	_place(shop, "shelf", Vector3(-2.5, 0.05, -1.5))
	_place(shop, "fridge", Vector3(-4.2, 0.05, 3.5))
	_place(shop, "fridge", Vector3(-2.8, 0.05, 3.5))
	_place(shop, "counter", Vector3(2.0, 0.05, 0.5), 180.0)
	_place(shop, "door", Vector3(2.4, 0.0, -4.125), -70.0)
	_place(shop, "chips_bag", Vector3(0.5, 0.05, 1.5))
	_place(shop, "watch_box", Vector3(1.5, 1.05, 0.5))
	var car := _place(s, "car_sedan", Vector3(-2.0, 0.02, 4.0))
	_rig_car(car)
	var car2 := _place(s, "car_sedan", Vector3(2.0, 0.02, -9.0), 180.0)
	_rig_car(car2)
	var npc := _rig_character(load(GEN + "character_parts.glb").instantiate())
	npc.position = Vector3(5.5, 0.17, -6.0)
	npc.rotation_degrees.y = 200.0
	s.add_child(npc)
	_place(s, "pistol", Vector3(5.2, 0.17, -5.0))
	for z in [-14.0, 2.0]:
		_place(s, "lamp_post", Vector3(4.6, 0.17, z), 90.0)
		_place(s, "lamp_post", Vector3(-4.6, 0.17, z + 6.0), -90.0)
	_place(s, "lamp_post_broken", Vector3(-4.6, 0.17, 0.0), 30.0)
	_place(s, "hydrant", Vector3(4.6, 0.17, -2.5))
	_place(s, "hydrant_broken", Vector3(-4.6, 0.17, -10.0))
	_place(s, "street_tree", Vector3(-6.0, 0.17, -5.0))
	_place(s, "street_tree", Vector3(6.0, 0.17, 10.0))
	_place(s, "bench", Vector3(-7.0, 0.17, -1.0), 90.0)
	_place(s, "trash_bin", Vector3(-4.8, 0.17, 4.0))
	_place(s, "newspaper_box", Vector3(5.0, 0.17, 6.0), 90.0)
	_place(s, "dumpster", Vector3(9.5, 0.17, -10.5))
	_place(s, "traffic_cone", Vector3(1.5, 0.02, 6.0))
	_place(s, "traffic_cone", Vector3(2.2, 0.02, 7.5))
	_place(s, "barrier", Vector3(2.0, 0.02, 12.0))
	_place(s, "soda_can", Vector3(6.5, 0.17, 1.0))
	_place(s, "cash_bundle", Vector3(-6.5, 0.17, 6.0))
	_place(s, "medkit", Vector3(6.8, 0.17, -12.0))
	_place(s, "apartment_a", Vector3(-15.0, 0, -12.0), -90.0)
	_place(s, "apartment_b", Vector3(-16.0, 0, 3.0), -90.0)
	_place(s, "office_c", Vector3(17.0, 0, -18.0), 90.0)
	return s


func _add_environment(root: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#3b4148")
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#8fb0cf")
	sky_mat.sky_horizon_color = Color("#d9d4c8")
	sky_mat.ground_horizon_color = Color("#a49c8e")
	sky_mat.ground_bottom_color = Color("#5d564c")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#ffe2b8")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 200.0
	sun.rotation_degrees = Vector3(-52, 150, 0)
	root.add_child(sun)


func _add_ground(root: Node3D, aabb: AABB) -> void:
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	var extent := maxf(aabb.size.x, aabb.size.z) * 8.0 + 10.0
	pm.size = Vector2(extent, extent)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#8a8d86")
	mat.roughness = 1.0
	pm.material = mat
	plane.mesh = pm
	plane.position = Vector3(aabb.get_center().x, minf(aabb.position.y, 0.0) - 0.002, aabb.get_center().z)
	root.add_child(plane)


func _add_camera(root: Node3D, aabb: AABB, yaw: float, tile_size: Vector2i, ortho: float) -> void:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.rotation_degrees = Vector3(PITCH, yaw, 0)
	var basis := cam.transform.basis
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var c := aabb.get_endpoint(i) - aabb.get_center()
		var p := Vector2(c.dot(basis.x), c.dot(basis.y))
		lo = lo.min(p)
		hi = hi.max(p)
	var span := hi - lo
	var aspect := float(tile_size.x) / tile_size.y
	cam.size = maxf(span.y, span.x / aspect) * 1.12 + 0.05
	var mid := (lo + hi) / 2.0
	if ortho > 0.0: # fixed game zoom, centered on the world origin
		cam.size = ortho
		mid = Vector2.ZERO
		aabb.position -= aabb.get_center()
	cam.position = aabb.get_center() + basis.x * mid.x + basis.y * mid.y + basis.z * (aabb.size.length() + 20.0)
	cam.far = aabb.size.length() * 2.0 + 60.0
	root.add_child(cam)
	cam.current = true


func _visual_aabb(node: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [[node, xf]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node = item[0]
		var t: Transform3D = item[1]
		if n is Node3D:
			if not (n as Node3D).visible:
				continue
			t = t * (n as Node3D).transform
		if n is MeshInstance3D:
			var box: AABB = t * (n as MeshInstance3D).get_aabb()
			out = box if first else out.merge(box)
			first = false
		for c in n.get_children():
			stack.append([c, t])
	return out


func _show_colliders(asset: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 0.15, 0.1, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	for cs in asset.find_children("*", "CollisionShape3D", true, false):
		var shape: Shape3D = (cs as CollisionShape3D).shape
		var mi := MeshInstance3D.new()
		if shape is ConcavePolygonShape3D or shape is ConvexPolygonShape3D:
			var faces: PackedVector3Array = shape.get_faces() if shape is ConcavePolygonShape3D else shape.points
			var am := ArrayMesh.new()
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = faces
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mi.mesh = am
		else:
			mi.mesh = shape.get_debug_mesh()
		mi.material_override = mat
		mi.transform = _rel_xform(cs, asset)
		asset.add_child(mi)


func _rel_xform(n: Node, ancestor: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != ancestor and n != null:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t
