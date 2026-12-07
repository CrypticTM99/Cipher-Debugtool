extends RefCounted
## Cipher debug tools, this will be expanded later on, but for now its in a working condition.

const MODULE_ID := "debug"

var host: Node
var buffer: PackedStringArray = PackedStringArray()
var time_scale_save := 1.0


func module_id() -> String:
	return MODULE_ID


func on_register(h: Node) -> void:
	host = h
	host.log_line("module debug online")


func push(msg: String) -> void:
	buffer.append(msg)
	if buffer.size() > 400:
		buffer = buffer.slice(buffer.size() - 400)


func text() -> String:
	return "\n".join(buffer)


func clear() -> void:
	buffer.clear()


func dump_root() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== /root children ===")
	for c in host.get_tree().root.get_children():
		lines.append("- %s [%s] groups=%s" % [c.name, c.get_class(), str(c.get_groups())])
	var t := "\n".join(lines)
	push(t)
	return t


func dump_autoloads() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Autoload-like /root nodes ===")
	for c in host.get_tree().root.get_children():
		# Autoloads sit directly under root
		lines.append("%s  class=%s  script=%s" % [
			c.name, c.get_class(),
			str(c.get_script().resource_path) if c.get_script() else "(none)"
		])
	var t := "\n".join(lines)
	push(t)
	return t


func dump_groups() -> String:
	# Godot has no full group list API; sample known + scan
	var known := [
		"player", "local_player", "npc", "npcs", "ai", "enemy", "camera",
		"interactable", "vehicle", "heist", "pickup", "storage"
	]
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Groups (sampled) ===")
	var tree := host.get_tree()
	for g in known:
		var nodes := tree.get_nodes_in_group(g)
		lines.append("[%s] count=%d" % [g, nodes.size()])
		var i := 0
		for n in nodes:
			lines.append("  - %s (%s) %s" % [n.name, n.get_class(), str(n.get_path())])
			i += 1
			if i >= 8:
				if nodes.size() > 8:
					lines.append("  ... +%d more" % (nodes.size() - 8))
				break
	var t := "\n".join(lines)
	push(t)
	return t


func find_match(substr: String, limit: int = 60) -> String:
	var needle := substr.to_lower()
	var found: PackedStringArray = PackedStringArray()
	_walk(host.get_tree().root, needle, found, limit)
	var t := ("No match for '%s'." % substr) if found.is_empty() else ("Matches '%s':\n%s" % [substr, "\n".join(found)])
	push(t)
	return t


func _walk(n: Node, needle: String, out: PackedStringArray, limit: int) -> void:
	if out.size() >= limit:
		return
	var nm := String(n.name).to_lower()
	var cls := n.get_class().to_lower()
	if needle in nm or needle in cls:
		out.append("%s (%s) %s groups=%s" % [n.name, n.get_class(), str(n.get_path()), str(n.get_groups())])
	for c in n.get_children():
		_walk(c, needle, out, limit)


func dump_props(path: String) -> String:
	var n = host.get_tree().root.get_node_or_null(path)
	if n == null:
		n = host.get_node_or_null(path)
	if n == null:
		return "Not found: %s" % path
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== %s (%s) ===" % [n.name, n.get_class()])
	lines.append("path: %s" % str(n.get_path()))
	lines.append("groups: %s" % str(n.get_groups()))
	if n.get_script():
		lines.append("script: %s" % str(n.get_script().resource_path))
	for p in n.get_property_list():
		var pname: String = p.get("name", "")
		if pname.begins_with("_"):
			continue
		var usage: int = int(p.get("usage", 0))
		if usage & PROPERTY_USAGE_CATEGORY or usage & PROPERTY_USAGE_GROUP:
			continue
		var val = n.get(pname)
		if typeof(val) == TYPE_OBJECT:
			lines.append("%s = <%s>" % [pname, val])
		else:
			lines.append("%s = %s" % [pname, str(val)])
	# methods (name only)
	lines.append("--- methods ---")
	for m in n.get_method_list():
		var mname: String = m.get("name", "")
		if mname.begins_with("_"):
			continue
		lines.append("func %s" % mname)
	var t := "\n".join(lines)
	push(t)
	return t


func probe_money() -> String:
	return find_match("money") + "\n" + find_match("cash") + "\n" + find_match("wallet") + "\n" + find_match("player")


func call_test(path: String, method: String) -> String:
	var n = host.get_tree().root.get_node_or_null(path)
	if n == null:
		n = host.get_node_or_null(path)
	if n == null:
		return "Not found: %s" % path
	if not n.has_method(method):
		return "No method %s on %s" % [method, path]
	var result = n.call(method)
	var msg := "Called %s.%s → %s" % [path, method, str(result)]
	push(msg)
	return msg


func call_test_args(path: String, method: String, arg) -> String:
	var n = host.get_tree().root.get_node_or_null(path)
	if n == null:
		n = host.get_node_or_null(path)
	if n == null:
		return "Not found: %s" % path
	if not n.has_method(method):
		return "No method %s on %s" % [method, path]
	var result = n.call(method, arg)
	var msg := "Called %s.%s(%s) → %s" % [path, method, str(arg), str(result)]
	push(msg)
	return msg


func engine_info() -> String:
	var vi := Engine.get_version_info()
	var p = host.get_tree().get_first_node_in_group(&"local_player")
	var t := "Godot %s.%s.%s | fps=%.0f | time_scale=%.2f | player=%s" % [
		str(vi.get("major", "?")), str(vi.get("minor", "?")), str(vi.get("patch", "?")),
		Engine.get_frames_per_second(), Engine.time_scale, str(p)
	]
	push(t)
	return t


func set_time_scale(v: float) -> String:
	Engine.time_scale = clampf(v, 0.0, 5.0)
	return "time_scale = %.2f" % Engine.time_scale


func pause_tree(on: bool) -> String:
	host.get_tree().paused = on
	return "tree.paused = %s" % str(on)


func free_mouse() -> String:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return "mouse visible"


func capture_mouse() -> String:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return "mouse captured"


func dump_uimanager() -> String:
	var u = host.get_node_or_null(^"/root/UIManager")
	if u == null:
		return "No /root/UIManager"
	return dump_props("/root/UIManager")


func dump_player_props() -> String:
	var p = host.get_tree().get_first_node_in_group(&"local_player")
	if p == null:
		return "No local_player"
	return dump_props(str(p.get_path()))


func list_global_classes() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== ProjectSettings global classes ===")
	var n := 0
	for row in ProjectSettings.get_global_class_list():
		lines.append("%s  →  %s" % [row.get("class", "?"), row.get("path", "?")])
		n += 1
		if n >= 120:
			lines.append("... truncated")
			break
	var t := "\n".join(lines)
	push(t)
	return t


func signal_list(path: String) -> String:
	var n = host.get_tree().root.get_node_or_null(path)
	if n == null:
		return "Not found: %s" % path
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== signals on %s ===" % path)
	for s in n.get_signal_list():
		lines.append(str(s.get("name", "?")))
	var t := "\n".join(lines)
	push(t)
	return t


func scene_info() -> String:
	var tree := host.get_tree()
	var cur = tree.current_scene
	var t := "current_scene=%s\npaused=%s\nnodes(approx root kids)=%d" % [
		str(cur.get_path()) if cur else "null",
		str(tree.paused),
		tree.root.get_child_count()
	]
	push(t)
	return t
