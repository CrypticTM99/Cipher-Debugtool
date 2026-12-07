extends RefCounted
## Cipher mods info — list override.cfg autoloads + on-disk folder sizes

const MODULE_ID := "mods"

var host: Node
var _cache_text := ""
var _cache_msec := 0


func module_id() -> String:
	return MODULE_ID


func on_register(h: Node) -> void:
	host = h
	host.log_line("module mods online")


func game_dir() -> String:
	return OS.get_executable_path().get_base_dir()


func list_report(force: bool = false) -> String:
	var now := Time.get_ticks_msec()
	if not force and _cache_text != "" and now - _cache_msec < 3000:
		return _cache_text
	var gdir := game_dir()
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== Mods loaded (override.cfg) ===")
	lines.append("Game folder: %s" % gdir)
	var cfg_path := gdir.path_join("override.cfg")
	var cf := ConfigFile.new()
	var err := cf.load(cfg_path)
	if err != OK:
		lines.append("(no override.cfg or unreadable — err %s)" % str(err))
		_cache_text = "\n".join(lines)
		_cache_msec = now
		return _cache_text
	var total: int = 0
	var count := 0
	if cf.has_section("autoload"):
		for key in cf.get_section_keys("autoload"):
			var val := str(cf.get_value("autoload", key, ""))
			# "*res://Folder/script.gd" or "res://..."
			var path := val.lstrip("*").strip_edges()
			var folder := _folder_from_res(path)
			var bytes := 0
			var note := ""
			if folder != "":
				var abs_folder := gdir.path_join(folder)
				if DirAccess.dir_exists_absolute(abs_folder):
					bytes = _dir_size(abs_folder)
					note = abs_folder
				else:
					note = "(folder missing: %s)" % abs_folder
			else:
				note = path
			total += bytes
			count += 1
			lines.append("• %s" % key)
			lines.append("    script: %s" % path)
			lines.append("    size:   %s" % _fmt_bytes(bytes))
			if folder != "":
				lines.append("    folder: %s" % folder)
	else:
		lines.append("(no [autoload] section)")
	# also flag known mod folders on disk even if not in cfg
	lines.append("")
	lines.append("--- Folders beside HOOD.exe ---")
	var da := DirAccess.open(gdir)
	if da:
		da.list_dir_begin()
		var fn := da.get_next()
		while fn != "":
			if da.current_is_dir() and not fn.begins_with(".") and fn != "data_HOOD_windows_x86_64":
				# skip engine-ish dirs; list small mod-like names
				var low := fn.to_lower()
				if low in ["cryptictm", "gamesomg", "mods", "mod"] or low.contains("mod") or low.contains("cipher"):
					var b2 := _dir_size(gdir.path_join(fn))
					lines.append("• %s/  %s" % [fn, _fmt_bytes(b2)])
			fn = da.get_next()
		da.list_dir_end()
	lines.append("")
	lines.append("Autoload entries: %d" % count)
	lines.append("Tracked size sum: %s" % _fmt_bytes(total))
	_cache_text = "\n".join(lines)
	_cache_msec = now
	return _cache_text


func summary_line() -> String:
	var gdir := game_dir()
	var cf := ConfigFile.new()
	if cf.load(gdir.path_join("override.cfg")) != OK:
		return "Mods: none (no override.cfg)"
	var count := 0
	var total := 0
	if cf.has_section("autoload"):
		for key in cf.get_section_keys("autoload"):
			count += 1
			var val := str(cf.get_value("autoload", key, ""))
			var path := val.lstrip("*").strip_edges()
			var folder := _folder_from_res(path)
			if folder != "":
				var abs_folder := gdir.path_join(folder)
				if DirAccess.dir_exists_absolute(abs_folder):
					total += _dir_size(abs_folder)
	return "Mods loaded: %d  ·  %s" % [count, _fmt_bytes(total)]


func _folder_from_res(res_path: String) -> String:
	# res://CrypticTM/cipher_core.gd -> CrypticTM
	var s := res_path
	if s.begins_with("res://"):
		s = s.substr(6)
	var slash := s.find("/")
	if slash <= 0:
		return ""
	return s.substr(0, slash)


func _dir_size(path: String) -> int:
	var total := 0
	var da := DirAccess.open(path)
	if da == null:
		return 0
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn == "." or fn == "..":
			fn = da.get_next()
			continue
		var full := path.path_join(fn)
		if da.current_is_dir():
			total += _dir_size(full)
		else:
			var f := FileAccess.open(full, FileAccess.READ)
			if f:
				total += f.get_length()
				f.close()
			else:
				# fallback
				var sz := FileAccess.get_file_as_bytes(full).size()
				total += sz
		fn = da.get_next()
	da.list_dir_end()
	return total


func _fmt_bytes(b: int) -> String:
	if b < 1024:
		return "%d B" % b
	if b < 1024 * 1024:
		return "%.1f KB" % (b / 1024.0)
	return "%.2f MB" % (b / (1024.0 * 1024.0))
