extends RefCounted
## Cipher teleport — local_player group + player.teleport() when present

const MODULE_ID := "teleport"

var host: Node
var back_pos = null
var last_pos = null


func module_id() -> String:
	return MODULE_ID


func on_register(h: Node) -> void:
	host = h
	host.log_line("module teleport online")


func player() -> Node3D:
	if host == null or not host.is_inside_tree():
		return null
	var p = host.get_tree().get_first_node_in_group(&"local_player")
	if p != null and is_instance_valid(p) and p is Node3D:
		return p
	return host.find_player_body()


func current_position() -> Vector3:
	var p := player()
	if p == null:
		return Vector3.ZERO
	return p.global_position


func blocked() -> String:
	var p := player()
	var u = host.get_node_or_null(^"/root/UIManager")
	if p == null:
		return "Load into the city first (no local_player)."
	if u != null and "gameplay_active" in u and not u.gameplay_active:
		return "Load into the city first."
	if u != null and "cinematic" in u and u.cinematic:
		return "Wait for the cutscene to end."
	if p.has_method("is_dead") and bool(p.call("is_dead")):
		return "You're down."
	if p.has_method("is_ragdolling") and bool(p.call("is_ragdolling")):
		return "Get back on your feet first."
	if p.has_method("is_in_vehicle") and bool(p.call("is_in_vehicle")):
		return "Get out of the car first."
	if p.has_method("is_sitting") and bool(p.call("is_sitting")):
		return "Stand up first."
	var heists = host.get_node_or_null(^"/root/Heists")
	if heists != null and heists.has_method("is_running") and bool(heists.call("is_running")):
		return "Not during a heist."
	return ""


func _move(p: Node3D, to: Vector3) -> void:
	if p.has_method("teleport"):
		p.call("teleport", to)
	else:
		p.global_position = to
		if "velocity" in p:
			p.velocity = Vector3.ZERO
		if p.has_method("reset_physics_interpolation"):
			p.reset_physics_interpolation()


func teleport_to(pos: Vector3) -> String:
	var why := blocked()
	if why != "":
		return why
	var p := player()
	var from: Vector3 = p.global_position
	_move(p, pos)
	back_pos = from
	last_pos = pos
	host.log_line("tp %s -> %s" % [str(from), str(pos)])
	return "Teleported. F10 = back."


func teleport_xyz(x: float, y: float, z: float) -> String:
	return teleport_to(Vector3(x, y, z))


func go_back() -> String:
	if back_pos == null:
		return "Nowhere to go back to yet."
	var why := blocked()
	if why != "":
		return why
	var p := player()
	var from: Vector3 = p.global_position
	var to: Vector3 = back_pos
	_move(p, to)
	back_pos = from
	host.log_line("back %s -> %s" % [str(from), str(to)])
	return "Back. F10 again swaps."


func parse_tp_line(text: String):
	var s := text.strip_edges()
	if s.begins_with("/tp"):
		s = s.substr(3).strip_edges()
	s = s.replace(",", " ")
	var parts := s.split(" ", false)
	if parts.size() < 3:
		return null
	if not (parts[0].is_valid_float() and parts[1].is_valid_float() and parts[2].is_valid_float()):
		return null
	return Vector3(parts[0].to_float(), parts[1].to_float(), parts[2].to_float())


func teleport_from_text(text: String) -> String:
	var pos = parse_tp_line(text)
	if pos == null:
		return "Could not parse. Use: x y z   or   /tp x y z"
	return teleport_to(pos)


func clipboard_teleport() -> String:
	var clip := DisplayServer.clipboard_get().strip_edges()
	if clip == "":
		return "Clipboard empty."
	return teleport_from_text(clip)
