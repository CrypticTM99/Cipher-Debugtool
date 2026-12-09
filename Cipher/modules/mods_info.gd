extends RefCounted
## Cipher mods info [this has been changed since 0.2.3-dev as the update changed the native loader again]

const MODULE_ID := "mods"

var host: Node
var _cache_text := ""
var _cache_msec := 0


func module_id() -> String:
	return MODULE_ID


func on_register(h: Node) -> void:
	host = h
	host.log_line("module mods online")


func list_report(force: bool = false) -> String:
	var now := Time.get_ticks_msec()
	if not force and _cache_text != "" and now - _cache_msec < 2000:
		return _cache_text
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Mods / performance snapshot ===")
	lines.append("FPS %.0f | frame ~%.1f ms" % [
		Engine.get_frames_per_second(),
		(1000.0 / maxf(Engine.get_frames_per_second(), 0.1))
	])
	lines.append("")
	lines.append(summary_line())
	lines.append("")
	var loader = host.get_node_or_null(^"/root/HoodModLoader")
	if loader != null:
		lines.append("--- HoodModLoader ---")
		if "VERSION" in loader or loader.get("VERSION") != null:
			lines.append("loader: present")
		if "mods" in loader and loader.mods is Array:
			for m in loader.mods:
				if typeof(m) != TYPE_DICTIONARY:
					continue
				var id := str(m.get("id", "?"))
				var name := str(m.get("name", id))
				var ver := str(m.get("version", "?"))
				var st := str(m.get("_state", "enabled=" + str(m.get("enabled", true))))
				lines.append("• %s  %s  v%s" % [id, name, ver])
				lines.append("    state: %s" % st)
		else:
			lines.append("(loader found, no mods array)")
	else:
		lines.append("Not running old cfg will only show modules loaded from cipher")
		lines.append("(Workshop / loader install - no classic scan)")
	lines.append("")
	lines.append("--- Cipher modules ---")
	if host.has_method("list_modules"):
		for id in host.list_modules():
			lines.append("• cipher module: %s" % str(id))
	_cache_text = "\n".join(lines)
	_cache_msec = now
	return _cache_text


func summary_line() -> String:
	var loader = host.get_node_or_null(^"/root/HoodModLoader")
	if loader != null and "mods" in loader and loader.mods is Array:
		var n := 0
		var on := 0
		for m in loader.mods:
			if typeof(m) != TYPE_DICTIONARY:
				continue
			n += 1
			if bool(m.get("enabled", true)):
				on += 1
		return "Mods loaded: %d  enabled: %d  FPS %.0f" % [n, on, Engine.get_frames_per_second()]
	return "Mods: loader not present  FPS %.0f" % Engine.get_frames_per_second()
