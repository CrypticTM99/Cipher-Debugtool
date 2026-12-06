extends RefCounted
## Cipher visual debug — hitboxes + look ray parented into the player's SubViewport world.
## NPC overlays are rate-limited + distance-capped so FPS stays usable.

const MODULE_ID := "visual"
const NPC_MAX := 20
const NPC_RANGE := 35.0
const NPC_REFRESH := 0.25

var host: Node
var show_collisions := false
var show_player_hitbox := false
var show_npc_hitboxes := false
var show_look_ray := false
var show_velocity_line := false
var show_debug_lines := false

var _overlay_root: Node3D
var _meshes: Dictionary = {}  # key -> {mi, tag, shape_id}
var _look_mi: MeshInstance3D
var _vel_mi: MeshInstance3D
var _npc_accum := 0.0
var _npc_cache: Array = []  # Node3D
var _mat_player: StandardMaterial3D
var _mat_npc: StandardMaterial3D
var _mat_look: StandardMaterial3D
var _mat_vel: StandardMaterial3D


func module_id() -> String:
	return MODULE_ID


func on_register(h: Node) -> void:
	host = h
	_mat_player = _make_mat(Color(0.15, 0.95, 1.0, 0.55))
	_mat_npc = _make_mat(Color(1.0, 0.3, 0.15, 0.45))
	_mat_look = _make_mat(Color(1.0, 0.92, 0.15, 0.95))
	_mat_vel = _make_mat(Color(0.25, 1.0, 0.35, 0.95))
	host.log_line("module visual online")


func _make_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	m.render_priority = 10
	# solid-ish translucent box is more visible than pure wireframe on many GPUs
	m.wireframe = false
	return m


func set_engine_collisions(on: bool) -> String:
	show_collisions = on
	var tree := host.get_tree()
	if tree == null:
		return "No tree."
	tree.debug_collisions_hint = on
	return "Engine collision shapes: %s" % ("ON" if on else "OFF")


func toggle_engine_collisions() -> String:
	return set_engine_collisions(not show_collisions)


func set_player_hitbox(on: bool) -> String:
	show_player_hitbox = on
	if not on:
		_clear_tag("player")
	return "Player hitbox overlay: %s" % ("ON" if on else "OFF")


func set_npc_hitboxes(on: bool) -> String:
	show_npc_hitboxes = on
	if not on:
		_clear_tag("npc")
		_npc_cache.clear()
	return "NPC hitboxes (max %d, %.0fm, every %.2fs): %s" % [NPC_MAX, NPC_RANGE, NPC_REFRESH, "ON" if on else "OFF"]


func set_look_ray(on: bool) -> String:
	show_look_ray = on
	if not on and _look_mi != null and is_instance_valid(_look_mi):
		_look_mi.visible = false
	return "Look ray: %s" % ("ON" if on else "OFF")


func set_velocity_line(on: bool) -> String:
	show_velocity_line = on
	if not on and _vel_mi != null and is_instance_valid(_vel_mi):
		_vel_mi.visible = false
	return "Velocity line: %s" % ("ON" if on else "OFF")


func set_debug_lines(on: bool) -> String:
	show_debug_lines = on
	show_look_ray = on
	show_velocity_line = on
	if not on:
		if _look_mi != null and is_instance_valid(_look_mi):
			_look_mi.visible = false
		if _vel_mi != null and is_instance_valid(_vel_mi):
			_vel_mi.visible = false
	return "Debug lines: %s" % ("ON" if on else "OFF")


func tick(delta: float) -> void:
	if host == null or not host.is_inside_tree():
		return
	if not (show_player_hitbox or show_npc_hitboxes or show_look_ray or show_velocity_line):
		return
	if not _ensure_root():
		return
	if show_player_hitbox:
		_update_body_hitboxes(_player_bodies(), "player", _mat_player)
	if show_npc_hitboxes:
		_npc_accum += delta
		if _npc_accum >= NPC_REFRESH:
			_npc_accum = 0.0
			_npc_cache = _npc_bodies_capped()
		_update_body_hitboxes(_npc_cache, "npc", _mat_npc)
	if show_look_ray:
		_draw_look_ray()
	if show_velocity_line:
		_draw_velocity()


func _player() -> Node3D:
	var tree := host.get_tree()
	if tree == null:
		return null
	var p = tree.get_first_node_in_group(&"local_player")
	if p is Node3D and is_instance_valid(p):
		return p
	p = tree.get_first_node_in_group(&"player")
	if p is Node3D and is_instance_valid(p):
		return p
	return null


func _ensure_root() -> bool:
	var p := _player()
	if p == null or not p.is_inside_tree():
		return false
	# Must live in the same 3D world / SubViewport as the player (not under /root UI).
	var world_parent: Node = p.get_parent()
	if world_parent == null:
		world_parent = p
	if _overlay_root != null and is_instance_valid(_overlay_root):
		if _overlay_root.get_parent() != world_parent:
			_overlay_root.reparent(world_parent, true)
		return true
	_overlay_root = Node3D.new()
	_overlay_root.name = "CipherVisualOverlay"
	_overlay_root.process_mode = Node.PROCESS_MODE_ALWAYS
	world_parent.add_child(_overlay_root)
	host.log_line("visual overlay parented under %s" % str(world_parent.get_path()))
	return true


func _player_bodies() -> Array:
	var out: Array = []
	var p := _player()
	if p != null:
		out.append(p)
	return out


func _npc_bodies_capped() -> Array:
	var out: Array = []
	var tree := host.get_tree()
	if tree == null:
		return out
	var origin := Vector3.ZERO
	var p := _player()
	if p != null:
		origin = p.global_position
	var candidates: Array = []  # [dist, node]
	for g in ["npc", "npcs", "ai", "character", "pedestrian", "enemy"]:
		for n in tree.get_nodes_in_group(g):
			if not (n is Node3D) or not is_instance_valid(n):
				continue
			if n.is_in_group("local_player"):
				continue
			var d: float = origin.distance_to((n as Node3D).global_position)
			if d <= NPC_RANGE:
				candidates.append([d, n])
	# light name scan only near player branch if few group hits
	if candidates.size() < 4 and p != null and p.get_parent() != null:
		_collect_named_near(p.get_parent(), origin, candidates, 0)
	candidates.sort_custom(func(a, b): return a[0] < b[0])
	var i := 0
	while i < candidates.size() and out.size() < NPC_MAX:
		var n2: Node3D = candidates[i][1]
		if n2 not in out:
			out.append(n2)
		i += 1
	return out


func _collect_named_near(n: Node, origin: Vector3, candidates: Array, depth: int) -> void:
	if depth > 8 or candidates.size() > 60:
		return
	if n is CharacterBody3D or n is RigidBody3D:
		var nm := String(n.name).to_lower()
		if ("npc" in nm or "ped" in nm or "ai" in nm or "enemy" in nm or "civilian" in nm) and not n.is_in_group("local_player"):
			var d: float = origin.distance_to((n as Node3D).global_position)
			if d <= NPC_RANGE:
				candidates.append([d, n])
	for c in n.get_children():
		_collect_named_near(c, origin, candidates, depth + 1)


func _update_body_hitboxes(bodies: Array, tag: String, mat: StandardMaterial3D) -> void:
	var live: Dictionary = {}
	for body in bodies:
		if body == null or not is_instance_valid(body):
			continue
		_walk_shapes(body, body, tag, mat, live, 0)
	var dead: Array = []
	for k in _meshes.keys():
		var meta: Dictionary = _meshes[k]
		if meta.get("tag", "") != tag:
			continue
		if not live.has(k):
			dead.append(k)
	for k in dead:
		var mi: MeshInstance3D = _meshes[k].get("mi")
		if mi != null and is_instance_valid(mi):
			mi.queue_free()
		_meshes.erase(k)


func _walk_shapes(root_body: Node, n: Node, tag: String, mat: StandardMaterial3D, live: Dictionary, depth: int) -> void:
	if depth > 6:
		return
	if n is CollisionShape3D:
		var cs := n as CollisionShape3D
		if cs.shape != null and not cs.disabled:
			_sync_shape_mesh(cs, tag, mat, live)
	for c in n.get_children():
		_walk_shapes(root_body, c, tag, mat, live, depth + 1)


func _sync_shape_mesh(cs: CollisionShape3D, tag: String, mat: StandardMaterial3D, live: Dictionary) -> void:
	if _overlay_root == null or not is_instance_valid(_overlay_root):
		return
	var key := "%s_%d" % [tag, cs.get_instance_id()]
	live[key] = true
	var mi: MeshInstance3D
	if _meshes.has(key) and is_instance_valid(_meshes[key].get("mi")):
		mi = _meshes[key]["mi"]
	else:
		mi = MeshInstance3D.new()
		mi.name = "CipherHB_%s" % key
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = mat
		# slightly larger so it reads outside the mesh
		mi.scale = Vector3(1.05, 1.05, 1.05)
		_overlay_root.add_child(mi)
		var mesh := _mesh_from_shape(cs.shape)
		if mesh != null:
			mi.mesh = mesh
		_meshes[key] = {"mi": mi, "tag": tag}
	mi.visible = true
	mi.global_transform = cs.global_transform


func _mesh_from_shape(shape: Shape3D) -> Mesh:
	if shape is BoxShape3D:
		var box := BoxMesh.new()
		box.size = (shape as BoxShape3D).size
		return box
	if shape is SphereShape3D:
		var sph := SphereMesh.new()
		var r: float = (shape as SphereShape3D).radius
		sph.radius = r
		sph.height = r * 2.0
		return sph
	if shape is CapsuleShape3D:
		var cap := CapsuleMesh.new()
		var c := shape as CapsuleShape3D
		cap.radius = c.radius
		cap.height = c.height
		return cap
	if shape is CylinderShape3D:
		var cyl := CylinderMesh.new()
		var cy := shape as CylinderShape3D
		cyl.top_radius = cy.radius
		cyl.bottom_radius = cy.radius
		cyl.height = cy.height
		return cyl
	var fb := CapsuleMesh.new()
	fb.radius = 0.35
	fb.height = 1.7
	return fb


func _clear_tag(tag: String) -> void:
	var dead: Array = []
	for k in _meshes.keys():
		if _meshes[k].get("tag", "") == tag:
			dead.append(k)
	for k in dead:
		var mi: MeshInstance3D = _meshes[k].get("mi")
		if mi != null and is_instance_valid(mi):
			mi.queue_free()
		_meshes.erase(k)


func _draw_look_ray() -> void:
	var origin := Vector3.ZERO
	var target := Vector3.ZERO
	var cam := _active_camera()
	var p := _player()
	if cam != null and is_instance_valid(cam):
		origin = cam.global_position
		target = origin + (-cam.global_transform.basis.z) * 10.0
	elif p != null:
		origin = p.global_position + Vector3.UP * 1.5
		target = origin + (-p.global_transform.basis.z) * 10.0
	else:
		return
	var space := _space_from(p if p != null else cam)
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(origin, target)
		if p != null:
			q.exclude = [p.get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			target = hit.position
	_look_mi = _line_mesh(_look_mi, "CipherLookRay", origin, target, _mat_look)


func _draw_velocity() -> void:
	var p := _player()
	if p == null:
		return
	var origin: Vector3 = p.global_position + Vector3.UP * 0.15
	var vel := Vector3.ZERO
	if "velocity" in p:
		vel = p.velocity
	var target: Vector3 = origin + vel
	if vel.length() < 0.05:
		target = origin + Vector3(0, 0.2, 0)
	_vel_mi = _line_mesh(_vel_mi, "CipherVelLine", origin, target, _mat_vel)


func _line_mesh(existing: MeshInstance3D, name: String, a: Vector3, b: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	if _overlay_root == null or not is_instance_valid(_overlay_root):
		return existing
	var mi := existing
	if mi == null or not is_instance_valid(mi):
		mi = MeshInstance3D.new()
		mi.name = name
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = mat
		_overlay_root.add_child(mi)
	# thick-ish line via thin box stretched between points (lines are easy to miss)
	var mid: Vector3 = (a + b) * 0.5
	var length: float = a.distance_to(b)
	if length < 0.01:
		length = 0.01
	var box := BoxMesh.new()
	box.size = Vector3(0.04, 0.04, length)
	mi.mesh = box
	mi.visible = true
	var basis := Basis()
	var dir: Vector3 = (b - a).normalized()
	if dir.length() > 0.001:
		basis = Basis.looking_at(dir, Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT)
	mi.global_transform = Transform3D(basis, mid)
	return mi


func _active_camera() -> Camera3D:
	var p := _player()
	if p != null and p.is_inside_tree():
		var vp := p.get_viewport()
		if vp != null:
			var c := vp.get_camera_3d()
			if c != null:
				return c
	var tree := host.get_tree()
	if tree == null:
		return null
	var c2 := tree.root.get_viewport().get_camera_3d()
	return c2


func _space_from(n: Node) -> PhysicsDirectSpaceState3D:
	if n is Node3D and (n as Node3D).is_inside_tree():
		var w: World3D = (n as Node3D).get_world_3d()
		if w != null:
			return w.direct_space_state
	return null


func look_target_info() -> String:
	var cam := _active_camera()
	var p := _player()
	var origin: Vector3
	var dir: Vector3
	if cam != null:
		origin = cam.global_position
		dir = -cam.global_transform.basis.z
	elif p != null:
		origin = p.global_position + Vector3.UP * 1.5
		dir = -p.global_transform.basis.z
	else:
		return "No camera / player."
	var space := _space_from(p if p != null else cam)
	if space == null:
		return "No physics space (is overlay in the world?)."
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 12.0)
	if p != null:
		q.exclude = [p.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return "Looking at: nothing (12m)\norigin=%s" % str(origin)
	var collider = hit.get("collider")
	var path := "?"
	if collider is Node:
		path = str((collider as Node).get_path())
	return "Looking at: %s\npath: %s\npos: %s\ndist: %.2f" % [
		str(collider), path, str(hit.get("position")), origin.distance_to(hit.get("position"))
	]
