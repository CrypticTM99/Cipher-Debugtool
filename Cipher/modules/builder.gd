extends RefCounted
## Cipher builder 0.2.3 - workshop fix

const MODULE_ID := "builder"
const MAX_PLACED := 100
const MAX_SEARCH := 250

var host: Node
var placed: Array = []
var selected: Node3D = null
var ghost: Node3D = null
var place_template: Node = null
var place_label := ""
var mode := "idle"
var dim_filter := "3d"  # "3d" | "2d" | "class" | "all"
var _search_cache: Array = []
var _status := ""
var _ghost_yaw := 0.0
var _last_aim := Vector3.ZERO
var _aim_smooth := Vector3.ZERO


func module_id() -> String:
	return MODULE_ID


func on_register(h: Node) -> void:
	host = h
	host.log_line("module builder online (max %d, dim filter)" % MAX_PLACED)


func status() -> String:
	return _status


func set_dim_filter(f: String) -> String:
	f = f.strip_edges().to_lower()
	if f not in ["3d", "2d", "class", "all"]:
		return "Filter must be 3d, 2d, class, or all."
	dim_filter = f
	_status = "dim_filter=%s" % dim_filter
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


## Classify a node (or class name) as 2d / 3d / other
func classify_node(n: Object) -> String:
	if n == null:
		return "other"
	if n is Node3D or n is VisualInstance3D or n is MeshInstance3D or n is GeometryInstance3D:
		return "3d"
	if n is CollisionObject3D or n is CSGShape3D or n is Camera3D or n is Light3D:
		return "3d"
	if n is Node2D or n is CanvasItem or n is Control or n is CollisionObject2D:
		return "2d"
	if n is Node:
		var cls := (n as Node).get_class()
		return classify_class_name(cls)
	return "other"


func classify_class_name(cls: String) -> String:
	var c := cls
	if c.ends_with("3D") or c.ends_with("3d"):
		return "3d"
	if c.ends_with("2D") or c.ends_with("2d"):
		return "2d"
	if c in ["Control", "Panel", "Button", "Label", "CanvasLayer", "TextureRect", "ColorRect"]:
		return "2d"
	if c in ["Node3D", "MeshInstance3D", "StaticBody3D", "RigidBody3D", "CharacterBody3D", "Area3D"]:
		return "3d"
	return "other"


func search_objects(query: String, filter_override: String = "") -> String:
	query = query.strip_edges().to_lower()
	var filt := dim_filter
	if filter_override.strip_edges() != "":
		filt = filter_override.strip_edges().to_lower()
	_search_cache.clear()
	var tree := host.get_tree()
	if tree == null:
		return "No tree."
	var hits: Array = []

	# Global classes
	if filt in ["class", "all"]:
		for row in ProjectSettings.get_global_class_list():
			var cls := str(row.get("class", ""))
			var path := str(row.get("path", ""))
			var low := cls.to_lower()
			var dim := classify_class_name(cls)
			if query != "" and not (query in low or query in path.to_lower()):
				continue
			if filt == "class" or _looks_placeable_name(low) or query != "":
				hits.append({
					"name": cls,
					"path": path,
					"node": null,
					"kind": "class",
					"dim": dim,
				})

	# Live scene nodes
	if filt != "class":
		var roots: Array = []
		if tree.current_scene:
			roots.append(tree.current_scene)
		var p = tree.get_first_node_in_group(&"local_player")
		if p is Node and (p as Node).get_parent():
			roots.append((p as Node).get_parent())
		# Also scan UI roots for 2D testing
		if filt in ["2d", "all"]:
			roots.append(tree.root)
			var ui = host.get_node_or_null(^"/root/UIManager")
			if ui:
				roots.append(ui)
		for r in roots:
			_walk_search(r, query, filt, hits, 0)

	# Dedupe + cap
	var seen := {}
	var uniq: Array = []
	var counts := {"3d": 0, "2d": 0, "class": 0, "other": 0}
	for h in hits:
		var key := str(h.get("path", "")) + "|" + str(h.get("name", "")) + "|" + str(h.get("kind", ""))
		if seen.has(key):
			continue
		seen[key] = true
		uniq.append(h)
		var d := str(h.get("dim", "other"))
		if counts.has(d):
			counts[d] = int(counts[d]) + 1
		else:
			counts["other"] = int(counts.get("other", 0)) + 1
		if uniq.size() >= MAX_SEARCH:
			break
	_search_cache = uniq

	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Search '%s' filter=%s  hits=%d  (3d:%d 2d:%d class/other tracked) ===" % [
		query, filt, uniq.size(), counts.get("3d", 0), counts.get("2d", 0)
	])
	for i in mini(uniq.size(), 100):
		var h2: Dictionary = uniq[i]
		lines.append("[%d] [%s] %s  (%s)  %s" % [
			i,
			str(h2.get("dim", "?")).to_upper(),
			h2.get("name", "?"),
			h2.get("kind", "?"),
			h2.get("path", ""),
		])
	if uniq.size() > 100:
		lines.append("... +%d more" % (uniq.size() - 100))
	_status = "search %d (%s)" % [uniq.size(), filt]
	return "\n".join(lines)


func _looks_placeable_name(low: String) -> bool:
	for s in ["building", "prop", "door", "crate", "box", "barrel", "chair", "table", "fence", "wall", "sign", "vehicle", "car", "trash", "dumpster", "lamp", "bin", "pallet", "container", "stash", "locker", "chest", "shop", "house", "window", "panel", "button"]:
		if s in low:
			return true
	return false


func _walk_search(n: Node, query: String, filt: String, hits: Array, depth: int) -> void:
	if depth > 14 or hits.size() >= MAX_SEARCH:
		return
	if n == null or not is_instance_valid(n):
		return
	var nm := String(n.name)
	var low := nm.to_lower()
	if "cipher" in low or n.is_in_group("local_player"):
		for c in n.get_children():
			_walk_search(c, query, filt, hits, depth + 1)
		return
	var dim := classify_node(n)
	var path := str(n.get_path())
	var match_q := query == "" or query in low or query in path.to_lower() or query in n.get_class().to_lower()
	var placeable := false
	if dim == "3d":
		placeable = n is MeshInstance3D or n is StaticBody3D or n is RigidBody3D or n is CSGShape3D or n is AnimatableBody3D or n is Area3D or _looks_placeable_name(low)
	elif dim == "2d":
		placeable = n is Control or n is Node2D or n is Sprite2D or n is CollisionObject2D or _looks_placeable_name(low)
	if filt == "3d" and dim != "3d":
		placeable = false
	elif filt == "2d" and dim != "2d":
		placeable = false
	elif filt == "all":
		placeable = placeable or match_q
	if match_q and placeable:
		hits.append({
			"name": nm,
			"path": path,
			"node": n,
			"kind": n.get_class(),
			"dim": dim,
		})
	for c in n.get_children():
		_walk_search(c, query, filt, hits, depth + 1)


func pick_search_index(i: int) -> String:
	if i < 0 or i >= _search_cache.size():
		return "Index out of range (0..%d)." % maxi(_search_cache.size() - 1, 0)
	var h: Dictionary = _search_cache[i]
	var dim := str(h.get("dim", "?"))
	place_template = h.get("node")
	place_label = str(h.get("name", "?"))
	if place_template == null:
		return "[%s] class-only entry — no live node to duplicate: %s" % [dim.to_upper(), place_label]
	if dim == "2d":
		# 2D nodes can be selected for testing but not world-placed as Node3D ghosts
		mode = "idle"
		_clear_ghost()
		_status = "selected 2D (inspect only)"
		return "Selected 2D node [%d] %s — path %s\n2D/UI nodes are for testing/search, not 3D place. Use Debug → Props on this path." % [
			i, place_label, str((place_template as Node).get_path())
		]
	if not (place_template is Node3D):
		return "Selected node is not Node3D — cannot place in world."
	mode = "place"
	_ghost_yaw = 0.0
	_spawn_ghost()
	_status = "placing %s" % place_label
	return "Selected 3D [%d] %s — aim, Place here. Ghost yaw with button." % [i, place_label]


func pick_by_path(path: String) -> String:
	var n = host.get_tree().root.get_node_or_null(path.strip_edges())
	if n == null:
		return "Not found: %s" % path
	var dim := classify_node(n)
	place_template = n
	place_label = n.name
	if dim == "2d":
		mode = "idle"
		_clear_ghost()
		return "2D node %s (%s) — inspect only.\n%s" % [n.name, n.get_class(), str(n.get_path())]
	if not (n is Node3D):
		return "Not a Node3D: %s [%s]" % [path, dim]
	mode = "place"
	_ghost_yaw = 0.0
	_spawn_ghost()
	return "Selected 3D %s for place." % place_label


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
	if not (place_template is Node3D):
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
	var aim := _aim_point()
	if aim.distance_to(_last_aim) > 0.02:
		_aim_smooth = _aim_smooth.lerp(aim, 0.45)
		_last_aim = aim
	ghost.global_position = _aim_smooth
	ghost.rotation.y = _ghost_yaw
	_disable_physics_tree(ghost)


func rotate_ghost(degrees: float) -> String:
	_ghost_yaw += deg_to_rad(degrees)
	if ghost != null and is_instance_valid(ghost):
		ghost.rotation.y = _ghost_yaw
	return "ghost yaw %.1f°" % rad_to_deg(_ghost_yaw)


func confirm_place() -> String:
	if place_template == null or not is_instance_valid(place_template):
		return "No 3D template selected."
	if not (place_template is Node3D):
		return "Template is not 3D — cannot place."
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
	if place_template is Node:
		body.set_meta("cipher_source_path", str((place_template as Node).get_path()))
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



## Save placed Cipher objects to a JSON map (user://cipher_maps only..
func save_map(map_name: String = "default") -> String:
	_prune_placed()
	map_name = map_name.strip_edges()
	if map_name == "":
		map_name = "default"
	var entries: Array = []
	for n in placed:
		if n == null or not is_instance_valid(n) or not (n is Node3D):
			continue
		var body := n as Node3D
		var src_path := ""
		# name format CipherPlaced_i_label — store label; path if we tracked it
		var meta_path = body.get_meta("cipher_source_path", "") if body.has_meta("cipher_source_path") else ""
		src_path = str(meta_path)
		entries.append({
			"name": String(body.name),
			"source_path": src_path,
			"label": place_label if src_path == "" else String(body.name),
			"position": [body.global_position.x, body.global_position.y, body.global_position.z],
			"rotation": [body.rotation.x, body.rotation.y, body.rotation.z],
			"scale": [body.scale.x, body.scale.y, body.scale.z],
		})
	var data := {
		"cipher_map": true,
		"version": 1,
		"name": map_name,
		"saved_at": Time.get_datetime_string_from_system(),
		"objects": entries,
	}
	var dir := "user://cipher_maps"
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(map_name + ".json")
	var json := JSON.stringify(data, "\t")
	if not _write_text(path, json):
		return "Failed to write map.json under user://"
	_status = "saved map '%s' (%d objects)" % [map_name, entries.size()]
	host.log_line(_status + " -> " + path)
	return "%s\n%s" % [_status, path]


func _write_text(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


func load_map(map_name: String = "default") -> String:
	map_name = map_name.strip_edges()
	if map_name == "":
		map_name = "default"
	var candidates := [
		"user://cipher_maps".path_join(map_name + ".json"),
		"user://cipher_maps".path_join("map.json"),
	]
	var raw := ""
	var used := ""
	for c in candidates:
		if FileAccess.file_exists(c):
			raw = FileAccess.get_file_as_string(c)
			used = c
			break
	if raw == "":
		return "No map file found for '%s'. Put map.json in HOOD/cipher_maps/." % map_name
	var data = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return "Invalid JSON in %s" % used
	var objects = data.get("objects", [])
	if typeof(objects) != TYPE_ARRAY:
		return "No objects array in map."
	# Clear current placed first
	clear_all_placed()
	var loaded := 0
	var failed := 0
	for o in objects:
		if typeof(o) != TYPE_DICTIONARY:
			failed += 1
			continue
		if placed.size() >= MAX_PLACED:
			failed += 1
			continue
		var src := str(o.get("source_path", ""))
		var template: Node = null
		if src != "":
			template = host.get_tree().root.get_node_or_null(src)
		if template == null or not (template is Node3D):
			# cannot recreate without a live template still in the world
			failed += 1
			continue
		var inst = (template as Node).duplicate()
		if not (inst is Node3D):
			if inst is Node:
				inst.queue_free()
			failed += 1
			continue
		var body := inst as Node3D
		body.name = "CipherPlaced_%d_map" % placed.size()
		body.set_meta("cipher_source_path", src)
		var parent := _world_parent()
		if parent == null:
			body.queue_free()
			failed += 1
			continue
		parent.add_child(body)
		var pos = o.get("position", [0,0,0])
		var rot = o.get("rotation", [0,0,0])
		var scl = o.get("scale", [1,1,1])
		if typeof(pos) == TYPE_ARRAY and pos.size() >= 3:
			body.global_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		if typeof(rot) == TYPE_ARRAY and rot.size() >= 3:
			body.rotation = Vector3(float(rot[0]), float(rot[1]), float(rot[2]))
		if typeof(scl) == TYPE_ARRAY and scl.size() >= 3:
			body.scale = Vector3(float(scl[0]), float(scl[1]), float(scl[2]))
		placed.append(body)
		loaded += 1
	selected = placed.back() if placed.size() > 0 else null
	_status = "loaded map from %s (%d ok, %d skipped)" % [used, loaded, failed]
	host.log_line(_status)
	return _status + "\nNote: objects need their source nodes still present in the streamed world."


func list_maps() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== cipher maps ===")
	for d in [
		"user://cipher_maps",
	]:
		lines.append("dir: %s" % d)
		var da := DirAccess.open(d)
		if da == null:
			lines.append("  (missing)")
			continue
		da.list_dir_begin()
		var fn := da.get_next()
		while fn != "":
			if not da.current_is_dir() and fn.ends_with(".json"):
				lines.append("  • " + fn)
			fn = da.get_next()
		da.list_dir_end()
	return "\n".join(lines)
