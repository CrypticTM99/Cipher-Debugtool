extends RefCounted
## Cipher profiler [WIP] I'll be adding more to this as time goes on so expect it to pick up more debug info

const MODULE_ID := "profiler"

var host: Node
var enabled := false
var _layer: CanvasLayer
var _label: Label
var _accum := 0.0
var _samples: Dictionary = {}  # id -> {ms, calls}
var _last_fps := 0.0


func module_id() -> String:
	return MODULE_ID


func on_register(h: Node) -> void:
	host = h
	host.log_line("module profiler online")


func set_enabled(on: bool) -> String:
	enabled = on
	if on:
		_ensure_ui()
		if _layer:
			_layer.visible = true
	else:
		if _layer:
			_layer.visible = false
	return "Profiler %s" % ("ON" if on else "OFF")


func toggle() -> String:
	return set_enabled(not enabled)


func tick(delta: float) -> void:
	if not enabled:
		return
	_ensure_ui()
	_accum += delta
	if _accum < 0.25:
		return
	_accum = 0.0
	_last_fps = Engine.get_frames_per_second()
	if _label:
		_label.text = _build_text()


func note_mod(id: String, ms: float) -> void:
	if not _samples.has(id):
		_samples[id] = {"ms": 0.0, "calls": 0}
	_samples[id]["ms"] = float(_samples[id]["ms"]) * 0.85 + ms * 0.15
	_samples[id]["calls"] = int(_samples[id]["calls"]) + 1


func _ensure_ui() -> void:
	if _layer != null and is_instance_valid(_layer):
		return
	_layer = CanvasLayer.new()
	_layer.name = "CipherProfilerLayer"
	_layer.layer = 100
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(_layer)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 8
	panel.offset_top = 8
	panel.offset_right = 320
	panel.offset_bottom = 280
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.02, 0.03, 0.05, 0.82)
	st.border_color = Color(0.85, 0.7, 0.25, 0.7)
	st.set_border_width_all(1)
	st.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", st)
	_layer.add_child(panel)
	var margin := MarginContainer.new()
	for s in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + s, 8)
	panel.add_child(margin)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 12)
	margin.add_child(_label)
	_layer.visible = enabled


func _build_text() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Cipher profiler")
	lines.append("FPS  %.0f" % _last_fps)
	lines.append("time_scale  %.2f" % Engine.time_scale)
	lines.append("process  %.1f ms" % (delta_ms_estimate()))
	lines.append("")
	lines.append("mods (loader if present)")
	var report := sample_loader_mods()
	if report.is_empty():
		lines.append("  (no HoodModLoader / no samples)")
	else:
		for line in report:
			lines.append("  " + line)
	if not _samples.is_empty():
		lines.append("")
		lines.append("cipher samples")
		for id in _samples.keys():
			var s: Dictionary = _samples[id]
			lines.append("  %s  ~%.2f ms" % [id, float(s.get("ms", 0.0))])
	return "\n".join(lines)


func delta_ms_estimate() -> float:
	# rough: 1000/fps
	if _last_fps <= 0.1:
		return 0.0
	return 1000.0 / _last_fps


func sample_loader_mods() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var loader = host.get_node_or_null(^"/root/HoodModLoader")
	if loader == null:
		return out
	# mods array + instances
	if "mods" in loader:
		var mods = loader.mods
		if mods is Array:
			for m in mods:
				if typeof(m) != TYPE_DICTIONARY:
					continue
				var id := str(m.get("id", "?"))
				var st := str(m.get("_state", m.get("enabled", "?")))
				var ver := str(m.get("version", "?"))
				out.append("%s v%s [%s]" % [id, ver, st])
	if "instances" in loader:
		var insts = loader.instances
		if insts is Dictionary:
			for id in insts.keys():
				var node = insts[id]
				var extra := ""
				if node is Node and is_instance_valid(node):
					extra = " node=%s" % (node as Node).name
				out.append("inst %s%s" % [str(id), extra])
	return out


func full_report() -> String:
	_last_fps = Engine.get_frames_per_second()
	return _build_text()
