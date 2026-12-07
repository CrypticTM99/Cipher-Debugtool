extends RefCounted
## Cipher inventory — read-only dump + storage look/interact (no capacity expand in 0.2.1)

const MODULE_ID := "inventory"

var host: Node
var last_dump := ""
var last_storage = null


func module_id() -> String:
	return MODULE_ID


func on_register(h: Node) -> void:
	host = h
	host.log_line("module inventory online (read-only)")


func player() -> Node:
	if host == null or not host.is_inside_tree():
		return null
	return host.get_tree().get_first_node_in_group(&"local_player")


func dump_inventory() -> String:
	var p := player()
	if p == null:
		return "No local_player — load into the city."
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Inventory dump (read-only) ===")
	lines.append("player: %s  path: %s" % [p.name, str(p.get_path())])
	_scan_object(p, str(p.get_path()), lines, 0)
	for path in ["/root/Inventory", "/root/PlayerData", "/root/Game", "/root/Global", "/root/Save"]:
		var n = host.get_node_or_null(NodePath(path))
		if n:
			lines.append("")
			lines.append("--- singleton %s ---" % path)
			_scan_object(n, path, lines, 0)
	for c in p.get_children():
		var nm := String(c.name).to_lower()
		if "inv" in nm or "bag" in nm or "item" in nm or "pocket" in nm or "storage" in nm:
			lines.append("")
			lines.append("--- child %s ---" % str(c.get_path()))
			_scan_object(c, str(c.get_path()), lines, 0)
	last_dump = "\n".join(lines)
	return last_dump


func _scan_object(obj: Object, path: String, lines: PackedStringArray, depth: int) -> void:
	if obj == null or not is_instance_valid(obj) or depth > 2:
		return
	for key in [
		"inventory", "inv", "player_inventory", "backpack", "bag", "items", "item_list",
		"slots", "hotbar", "quick_slots", "pockets", "storage", "contents",
		"max_slots", "slot_count", "capacity", "max_weight", "weight", "max_capacity"
	]:
		if key in obj:
			var val = obj.get(key)
			lines.append("%s.%s = %s" % [path, key, _short(val)])
			if typeof(val) == TYPE_OBJECT and val != null and depth == 0:
				_scan_object(val, path + "." + key, lines, depth + 1)
			elif typeof(val) == TYPE_ARRAY:
				lines.append("  items: " + _preview_items(val))


func _short(val) -> String:
	match typeof(val):
		TYPE_ARRAY:
			return "Array(size=%d)" % val.size()
		TYPE_DICTIONARY:
			return "Dict(keys=%d)" % val.size()
		TYPE_OBJECT:
			return "<%s>" % str(val)
		_:
			return str(val)


func _preview_items(arr: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for i in mini(arr.size(), 10):
		var it = arr[i]
		if it == null:
			parts.append("[%d]=empty" % i)
		elif typeof(it) == TYPE_OBJECT:
			var name := ""
			for k in ["name", "item_name", "id", "item_id"]:
				if k in it:
					name = str(it.get(k))
					break
			var qty := ""
			for k2 in ["count", "amount", "qty", "quantity", "stack"]:
				if k2 in it:
					qty = " x" + str(it.get(k2))
					break
			parts.append("[%d]=%s%s" % [i, name if name else str(it), qty])
		else:
			parts.append("[%d]=%s" % [i, str(it)])
	if arr.size() > 10:
		parts.append("...+%d" % (arr.size() - 10))
	return " | ".join(parts)


func look_storage() -> String:
	var storage = _ray_storage()
	last_storage = storage
	var vis = host.get_module("visual")
	var aim := ""
	if vis != null:
		aim = vis.look_target_info()
	if storage == null:
		return aim + "\n\nNo storage-like node under crosshair."
	var lines: PackedStringArray = PackedStringArray()
	lines.append(aim)
	lines.append("")
	lines.append("=== Storage candidate ===")
	var path := str(storage.get_path()) if storage is Node else str(storage)
	lines.append("%s (%s)" % [path, storage.get_class() if storage is Object else "?"])
	_scan_object(storage, path, lines, 0)
	return "\n".join(lines)


func interact_looked() -> String:
	var storage = _ray_storage()
	last_storage = storage
	if storage == null:
		return "Nothing storage-like under crosshair."
	var tried: PackedStringArray = PackedStringArray()
	for m in ["interact", "open", "open_storage", "use", "toggle", "activate"]:
		if storage is Object and storage.has_method(m):
			storage.call(m)
			tried.append(m + "()")
	if tried.is_empty():
		return "Found %s — no interact/open method. Path: %s" % [
			str(storage), str(storage.get_path()) if storage is Node else "?"
		]
	return "Called on %s: %s" % [str(storage), ", ".join(tried)]


func _ray_storage() -> Object:
	var vis = host.get_module("visual")
	if vis == null:
		return null
	var cam: Camera3D = vis._active_camera()
	var origin: Vector3
	var dir: Vector3
	var p := player()
	if cam != null:
		origin = cam.global_position
		dir = -cam.global_transform.basis.z
	elif p is Node3D:
		origin = (p as Node3D).global_position + Vector3.UP * 1.5
		dir = -(p as Node3D).global_transform.basis.z
	else:
		return null
	var space: PhysicsDirectSpaceState3D = vis._space_from(p if p is Node3D else cam)
	if space == null:
		return null
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 6.0)
	if p is CollisionObject3D:
		q.exclude = [(p as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return null
	var col = hit.get("collider")
	if col == null:
		return null
	var n: Node = col as Node
	var depth := 0
	var best: Node = null
	var best_score := -1
	while n != null and depth < 10:
		var nm := String(n.name).to_lower()
		var score := 0
		for s in ["stash", "locker", "chest", "crate", "trunk", "container", "storage", "dumpster", "mailbox", "safe", "cabinet", "wardrobe", "drawer"]:
			if s in nm:
				score += 5
		for s in ["fridge", "freezer", "oven", "shelf", "box", "bin", "inventory"]:
			if s in nm:
				score += 2
		for key in ["inventory", "storage", "items", "slots", "loot", "contents"]:
			if key in n:
				score += 4
		for m in ["open_storage", "get_inventory", "open_loot", "interact"]:
			if n.has_method(m):
				score += 3
		if score > best_score:
			best_score = score
			best = n
		n = n.get_parent()
		depth += 1
	if best != null and best_score > 0:
		return best
	if col is Object:
		for m2 in ["interact", "open", "use"]:
			if col.has_method(m2):
				return col
	return null
