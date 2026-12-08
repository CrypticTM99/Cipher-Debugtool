extends RefCounted
## Cipher debug 0.2.3 — probes + testing helpers (2D/3D aware)

const MODULE_ID := "debug"

var host: Node
var buffer: PackedStringArray = PackedStringArray()
var _watch_path := ""
var _watch_prop := ""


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


func _dim_of(n: Node) -> String:
	var b = host.get_module("builder")
	if b != null and b.has_method("classify_node"):
		return str(b.classify_node(n))
	if n is Node3D:
		return "3d"
	if n is CanvasItem or n is Node2D:
		return "2d"
	return "other"


func dump_root() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== /root children ===")
	for c in host.get_tree().root.get_children():
		lines.append("- [%s] %s [%s] groups=%s" % [_dim_of(c).to_upper(), c.name, c.get_class(), str(c.get_groups())])
	var t := "\n".join(lines)
	push(t)
	return t


func dump_autoloads() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Autoload-like /root nodes ===")
	for c in host.get_tree().root.get_children():
		lines.append("[%s] %s  class=%s  script=%s" % [
			_dim_of(c).to_upper(), c.name, c.get_class(),
			str(c.get_script().resource_path) if c.get_script() else "(none)"
		])
	var t := "\n".join(lines)
	push(t)
	return t


func dump_groups() -> String:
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
			lines.append("  - [%s] %s (%s) %s" % [_dim_of(n).to_upper(), n.name, n.get_class(), str(n.get_path())])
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


func find_match_dim(substr: String, dim: String, limit: int = 60) -> String:
	dim = dim.to_lower()
	var needle := substr.to_lower()
	var found: PackedStringArray = PackedStringArray()
	_walk_dim(host.get_tree().root, needle, dim, found, limit)
	var t := ("No %s match for '%s'." % [dim, substr]) if found.is_empty() else ("Matches '%s' [%s]:\n%s" % [substr, dim, "\n".join(found)])
	push(t)
	return t


func _walk(n: Node, needle: String, out: PackedStringArray, limit: int) -> void:
	if out.size() >= limit:
		return
	var nm := String(n.name).to_lower()
	var cls := n.get_class().to_lower()
	if needle in nm or needle in cls:
		out.append("[%s] %s (%s) %s groups=%s" % [_dim_of(n).to_upper(), n.name, n.get_class(), str(n.get_path()), str(n.get_groups())])
	for c in n.get_children():
		_walk(c, needle, out, limit)


func _walk_dim(n: Node, needle: String, dim: String, out: PackedStringArray, limit: int) -> void:
	if out.size() >= limit:
		return
	var d := _dim_of(n)
	var nm := String(n.name).to_lower()
	var cls := n.get_class().to_lower()
	if d == dim and (needle == "" or needle in nm or needle in cls):
		out.append("[%s] %s (%s) %s" % [d.to_upper(), n.name, n.get_class(), str(n.get_path())])
	for c in n.get_children():
		_walk_dim(c, needle, dim, out, limit)


func dump_props(path: String) -> String:
	var n = host.get_tree().root.get_node_or_null(path)
	if n == null:
		n = host.get_node_or_null(path)
	if n == null:
		return "Not found: %s" % path
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== [%s] %s (%s) ===" % [_dim_of(n).to_upper(), n.name, n.get_class()])
	lines.append("path: %s" % str(n.get_path()))
	lines.append("groups: %s" % str(n.get_groups()))
	if n.get_script():
		lines.append("script: %s" % str(n.get_script().resource_path))
	if n is Node3D:
		lines.append("global_position: %s" % str((n as Node3D).global_position))
		lines.append("rotation_degrees: %s" % str((n as Node3D).rotation_degrees))
		lines.append("scale: %s" % str((n as Node3D).scale))
	if n is CanvasItem:
		lines.append("visible: %s" % str((n as CanvasItem).visible))
		if n is Control:
			var ctl := n as Control
			lines.append("size: %s  position: %s" % [str(ctl.size), str(ctl.position)])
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
	lines.append("--- methods ---")
	var mc := 0
	for m in n.get_method_list():
		var mname: String = m.get("name", "")
		if mname.begins_with("_"):
			continue
		lines.append("func %s" % mname)
		mc += 1
		if mc >= 80:
			lines.append("... methods truncated")
			break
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
		var cls := str(row.get("class", "?"))
		var dim := "other"
		var b = host.get_module("builder")
		if b != null and b.has_method("classify_class_name"):
			dim = str(b.classify_class_name(cls))
		lines.append("[%s] %s  →  %s" % [dim.to_upper(), cls, row.get("path", "?")])
		n += 1
		if n >= 150:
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
	var t := "current_scene=%s\npaused=%s\nnodes(approx root kids)=%d\nfps=%.0f" % [
		str(cur.get_path()) if cur else "null",
		str(tree.paused),
		tree.root.get_child_count(),
		Engine.get_frames_per_second()
	]
	push(t)
	return t


## Quick self-test for Cipher modules — useful when verifying a build
func self_test() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Cipher self-test ===")
	lines.append("host in tree: %s" % str(host.is_inside_tree()))
	var mods = host.list_modules() if host.has_method("list_modules") else []
	lines.append("modules: %s" % str(mods))
	var p = host.get_tree().get_first_node_in_group(&"local_player")
	lines.append("local_player: %s" % str(p))
	if p is Node3D:
		lines.append("  pos: %s" % str((p as Node3D).global_position))
	var ui = host.get_node_or_null(^"/root/UIManager")
	lines.append("UIManager: %s" % str(ui != null))
	var jw = false
	for row in ProjectSettings.get_global_class_list():
		if String(row.get("class", "")) == "JuicyWindow":
			jw = true
			break
	lines.append("JuicyWindow class: %s" % str(jw))
	var theme_ok := false
	for row in ProjectSettings.get_global_class_list():
		if String(row.get("class", "")) == "UITheme":
			theme_ok = true
			break
	lines.append("UITheme class: %s" % str(theme_ok))
	lines.append("fps: %.0f  time_scale: %.2f" % [Engine.get_frames_per_second(), Engine.time_scale])
	var t := "\n".join(lines)
	push(t)
	host.log_line("self_test done")
	return t


func set_watch(path: String, prop: String) -> String:
	_watch_path = path.strip_edges()
	_watch_prop = prop.strip_edges()
	return "Watching %s.%s (use Read watch)" % [_watch_path, _watch_prop]


func read_watch() -> String:
	if _watch_path == "" or _watch_prop == "":
		return "No watch set. Use path + property."
	var n = host.get_tree().root.get_node_or_null(_watch_path)
	if n == null:
		return "Watch node missing: %s" % _watch_path
	if not (_watch_prop in n):
		return "No property %s on %s" % [_watch_prop, _watch_path]
	return "%s.%s = %s" % [_watch_path, _watch_prop, str(n.get(_watch_prop))]


func viewport_stack() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Viewport / camera ===")
	var tree := host.get_tree()
	var p = tree.get_first_node_in_group(&"local_player")
	if p is Node and (p as Node).is_inside_tree():
		var vp := (p as Node).get_viewport()
		lines.append("player viewport: %s" % str(vp))
		if vp:
			lines.append("  camera_3d: %s" % str(vp.get_camera_3d()))
	lines.append("root viewport camera_3d: %s" % str(tree.root.get_viewport().get_camera_3d()))
	var t := "\n".join(lines)
	push(t)
	return t
