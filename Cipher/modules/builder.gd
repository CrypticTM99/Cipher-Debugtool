extends RefCounted
## Cipher builder [WIP]

const MODULE_ID := "builder"
const MAX_PLACED := 10
const MAX_SEARCH := 200

var host: Node
var placed: Array = []
var selected: Node3D = null
var ghost: Node3D = null
var place_template: Node = null
var place_label := ""
var mode := "idle"
var _search_cache: Array = []
var _status := ""
var _ghost_yaw := 0.0
var _last_aim := Vector3.ZERO
var _aim_smooth := Vector3.ZERO


func module_id() -> String:
	return MODULE_ID


func on_register(h: Node) -> void:
	host = h
	host.log_line("module builder online (max %d)" % MAX_PLACED)


func status() -> String:
	return _status


func count_placed() -> int:
	_prune_placed()
	return placed.size()


func _prune_placed() -> void:
	var keep: Array = []
	for n in placed:
		if n != null and is_instance_valid(n) and n.is_inside_tree():
			keep.append(n)
	placed = keep
	if selected != null and not is_instance_valid(selected):
		selected = null


func search_objects(query: String) -> String:
	query = query.strip_edges().to_lower()
	_search_cache.clear()
	var tree := host.get_tree()
	if tree == null:
		return "No tree."
	var hits: Array = []
	for row in ProjectSettings.get_global_class_list():
		var cls := str(row.get("class", ""))
		var path := str(row.get("path", ""))
		var low := cls.to_lower()
		if query == "" or query in low or query in path.to_lower():
			if _looks_placeable_name(low) or query != "":
				hits.append({"name": cls, "path": path, "node": null, "kind": "class"})
	var roots: Array = []
	if tree.current_scene:
		roots.append(tree.current_scene)
	var p = tree.get_first_node_in_group(&"local_player")
	if p is Node and (p as Node).get_parent():
		roots.append((p as Node).get_parent())
	for r in roots:
		_walk_search(r, query, hits, 0)
	var seen := {}
	var uniq: Array = []
	for h in hits:
		var key := str(h.get("path", "")) + "|" + str(h.get("name", ""))
		if seen.has(key):
			continue
		seen[key] = true
		uniq.append(h)
		if uniq.size() >= MAX_SEARCH:
			break
	_search_cache = uniq
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Search '%s' (%d) ===" % [query, uniq.size()])
	for i in mini(uniq.size(), 80):
		var h2: Dictionary = uniq[i]
		lines.append("[%d] %s  (%s)  %s" % [i, h2.get("name", "?"), h2.get("kind", "?"), h2.get("path", "")])
	_status = "search %d hits" % uniq.size()
	return "\n".join(lines)


func _looks_placeable_name(low: String) -> bool:
	for s in ["building", "prop", "door", "crate", "box", "barrel", "chair", "table", "fence", "wall", "sign", "vehicle", "car", "trash", "dumpster", "lamp", "bin", "pallet", "container", "stash", "locker", "chest", "shop", "house"]:
		if s in low:
			return true
	return false


func _walk_search(n: Node, query: String, hits: Array, depth: int) -> void:
	if depth > 12 or hits.size() >= MAX_SEARCH:
		return
	if n is Node3D and not (n is Camera3D):
		var nm := String(n.name)
		var low := nm.to_lower()
		var path := str(n.get_path())
		var match_q := query == "" or query in low or query in path.to_lower()
		var placeable := n is MeshInstance3D or n is StaticBody3D or n is RigidBody3D or n is CSGShape3D or _looks_placeable_name(low)
		if "cipher" in low or n.is_in_group("local_player"):
			placeable = false
		if match_q and placeable:
			hits.append({"name": nm, "path": path, "node": n, "kind": n.get_class()})
	for c in n.get_children():
		_walk_search(c, query, hits, depth + 1)


func pick_search_index(i: int) -> String:
	if i < 0 or i >= _search_cache.size():
		return "Index out of range."
	var h: Dictionary = _search_cache[i]
	place_template = h.get("node")
	place_label = str(h.get("name", "?"))
	if place_template == null:
		return "No live node to duplicate for %s (class-only entry)." % place_label
	mode = "place"
	_ghost_yaw = 0.0
	_spawn_ghost()
	_status = "placing %s" % place_label
	return "Selected [%d] %s — aim, then Place here." % [i, place_label]


func pick_by_path(path: String) -> String:
	var n = host.get_tree().root.get_node_or_null(path.strip_edges())
	if n == null or not (n is Node3D):
		return "Need a Node3D path."
	place_template = n
	place_label = n.name
	mode = "place"
	_ghost_yaw = 0.0
	_spawn_ghost()
	return "Selected %s." % place_label


func _disable_physics_tree(n: Node) -> void:
	if n is CollisionShape3D:
		(n as CollisionShape3D).disabled = true
	if n is CollisionObject3D:
		(n as CollisionObject3D).collision_layer = 0
		(n as CollisionObject3D).collision_mask = 0
	if n is RigidBody3D:
		var rb := n as RigidBody3D
		rb.freeze = true
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
	if n is CharacterBody3D:
		(n as CharacterBody3D).velocity = Vector3.ZERO
	for c in n.get_children():
		_disable_physics_tree(c)


func _spawn_ghost() -> void:
	_clear_ghost()
	if place_template == null or not is_instance_valid(place_template):
		return
	if not (place_template is Node):
		return
	var d = (place_template as Node).duplicate()
	if not (d is Node3D):
		if d is Node:
			(d as Node).queue_free()
		return
	ghost = d as Node3D
	ghost.name = "CipherGhost"
	ghost.process_mode = Node.PROCESS_MODE_DISABLED
	_disable_physics_tree(ghost)
	_tint_ghost(ghost)
	var parent := _world_parent()
	if parent == null:
		ghost.queue_free()
		ghost = null
		return
	parent.add_child(ghost)
	# Start at aim once — tick only updates position, never re-duplicates
	var aim := _aim_point()
	_aim_smooth = aim
	_last_aim = aim
	ghost.global_position = aim
	ghost.rotation.y = _ghost_yaw


func _tint_ghost(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.85, 0.75, 0.35, 0.40)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = true
		mi.material_override = mat
	for c in n.get_children():
		_tint_ghost(c)


func _clear_ghost() -> void:
	if ghost != null and is_instance_valid(ghost):
		ghost.queue_free()
	ghost = null


func _world_parent() -> Node:
	var p = host.get_tree().get_first_node_in_group(&"local_player")
	if p is Node and (p as Node).get_parent():
		return (p as Node).get_parent()
	return host.get_tree().current_scene


func _aim_point() -> Vector3:
	var vis = host.get_module("visual")
	var origin: Vector3
	var dir: Vector3
	var cam: Camera3D = null
	if vis != null:
		cam = vis._active_camera()
	if cam != null:
		origin = cam.global_position
		dir = -cam.global_transform.basis.z
	else:
		var p = host.get_tree().get_first_node_in_group(&"local_player")
		if p is Node3D:
			origin = (p as Node3D).global_position + Vector3.UP * 1.5
			dir = -(p as Node3D).global_transform.basis.z
		else:
			return Vector3.ZERO
	var space: PhysicsDirectSpaceState3D = null
	if vis != null:
		space = vis._space_from(cam if cam else host.get_tree().get_first_node_in_group(&"local_player"))
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 80.0)
		# Ignore ghost and player
		var excl: Array = []
		if ghost != null and is_instance_valid(ghost) and ghost is CollisionObject3D:
			excl.append((ghost as CollisionObject3D).get_rid())
		var pl = host.get_tree().get_first_node_in_group(&"local_player")
		if pl is CollisionObject3D:
			excl.append((pl as CollisionObject3D).get_rid())
		q.exclude = excl
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return hit.position
	return origin + dir * 5.0


func tick(_delta: float) -> void:
	if mode != "place":
		return
	if ghost == null or not is_instance_valid(ghost):
		return
	# Smooth aim slightly to avoid flicker from ray noise; never respawn ghost here
	var aim := _aim_point()
	if aim.distance_to(_last_aim) > 0.02:
		_aim_smooth = _aim_smooth.lerp(aim, 0.45)
		_last_aim = aim
	ghost.global_position = _aim_smooth
	ghost.rotation.y = _ghost_yaw
	# Keep physics dead in case something re-enabled
	_disable_physics_tree(ghost)


func rotate_ghost(degrees: float) -> String:
	_ghost_yaw += deg_to_rad(degrees)
	if ghost != null and is_instance_valid(ghost):
		ghost.rotation.y = _ghost_yaw
	return "ghost yaw %.1f°" % rad_to_deg(_ghost_yaw)


func confirm_place() -> String:
	if place_template == null or not is_instance_valid(place_template):
		return "No template selected."
	_prune_placed()
	if placed.size() >= MAX_PLACED:
		return "Limit %d placed. Delete one first." % MAX_PLACED
	var inst = (place_template as Node).duplicate()
	if not (inst is Node3D):
		if inst is Node:
			inst.queue_free()
		return "Duplicate was not Node3D."
	var body := inst as Node3D
	body.name = "CipherPlaced_%d_%s" % [placed.size(), place_label]
	var parent := _world_parent()
	if parent == null:
		body.queue_free()
		return "No world parent."
	parent.add_child(body)
	if ghost != null and is_instance_valid(ghost):
		body.global_transform = ghost.global_transform
	else:
		body.global_position = _aim_point()
	placed.append(body)
	selected = body
	_clear_ghost()
	mode = "move"
	_status = "placed %s (%d/%d)" % [place_label, placed.size(), MAX_PLACED]
	host.log_line(_status)
	return _status


func cancel_place() -> String:
	_clear_ghost()
	mode = "idle"
	_status = "place cancelled"
	return _status


func list_placed() -> String:
	_prune_placed()
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Placed (%d/%d) ===" % [placed.size(), MAX_PLACED])
	for i in placed.size():
		var n: Node3D = placed[i]
		var mark := " *" if n == selected else ""
		lines.append("[%d]%s %s  pos=%s" % [i, mark, n.name, str(n.global_position)])
	return "\n".join(lines)


func select_placed(i: int) -> String:
	_prune_placed()
	if i < 0 or i >= placed.size():
		return "No placed object at %d" % i
	selected = placed[i]
	mode = "move"
	return "Selected [%d] %s" % [i, selected.name]


func delete_selected() -> String:
	if selected == null or not is_instance_valid(selected):
		return "Nothing selected."
	var nm := selected.name
	placed.erase(selected)
	selected.queue_free()
	selected = null
	mode = "idle"
	return "Deleted %s" % nm


func clear_all_placed() -> String:
	_prune_placed()
	for n in placed:
		if n != null and is_instance_valid(n):
			n.queue_free()
	placed.clear()
	selected = null
	_clear_ghost()
	mode = "idle"
	return "Cleared all placed."


func nudge(axis: String, amount: float) -> String:
	if selected == null or not is_instance_valid(selected):
		return "Select a placed object first."
	mode = "move"
	match axis:
		"x": selected.global_position.x += amount
		"y": selected.global_position.y += amount
		"z": selected.global_position.z += amount
		_: return "axis x/y/z"
	return "pos %s" % str(selected.global_position)


func move_to_aim() -> String:
	if selected == null or not is_instance_valid(selected):
		return "Select a placed object first."
	mode = "move"
	selected.global_position = _aim_point()
	return "Moved to %s" % str(selected.global_position)


func rotate_axis(axis: String, degrees: float) -> String:
	if selected == null or not is_instance_valid(selected):
		return "Select a placed object first."
	mode = "rotate"
	var r := deg_to_rad(degrees)
	match axis:
		"x": selected.rotate_x(r)
		"y": selected.rotate_y(r)
		"z": selected.rotate_z(r)
		_: return "axis x/y/z"
	return "rot %s" % str(selected.rotation_degrees)


func scale_by(factor: float) -> String:
	if selected == null or not is_instance_valid(selected):
		return "Select a placed object first."
	mode = "scale"
	selected.scale *= Vector3(factor, factor, factor)
	return "scale %s" % str(selected.scale)


func set_scale_uniform(v: float) -> String:
	if selected == null or not is_instance_valid(selected):
		return "Select a placed object first."
	mode = "scale"
	selected.scale = Vector3(v, v, v)
	return "scale %s" % str(selected.scale)


func snap_y_to_ground() -> String:
	if selected == null or not is_instance_valid(selected):
		return "Select a placed object first."
	var from: Vector3 = selected.global_position + Vector3.UP * 2.0
	var to: Vector3 = selected.global_position + Vector3.DOWN * 50.0
	var vis = host.get_module("visual")
	var space: PhysicsDirectSpaceState3D = null
	if vis != null:
		space = vis._space_from(selected)
	if space == null:
		return "No physics space."
	var q := PhysicsRayQueryParameters3D.create(from, to)
	if selected is CollisionObject3D:
		q.exclude = [(selected as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return "No ground under object."
	selected.global_position = hit.position
	return "Snapped to %s" % str(hit.position)
