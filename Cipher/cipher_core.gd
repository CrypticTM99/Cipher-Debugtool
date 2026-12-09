extends Node
## Cipher by CrypticTM
## Loader: mods/Cipher (entry main.gd). Workshop package.
##
## HOOD puts the world in a SubViewport. Godot delivers keys to /root children
## last-first, so a listener that stays the LAST child of /root sees F-keys
## before the game eats them. (Same approach as the working GamesOMG teleport mod.)

const VERSION := "0.2.3"
const TAG := "[Cipher]"

var key_toggle: int = KEY_F8
var key_tp: int = KEY_F7
var key_back: int = KEY_F10

var _modules: Dictionary = {}
var _keys: Node
var _last_key_frame := -1
var _dir := ""

# UI
var _layer: CanvasLayer
var _panel: PanelContainer
var _title: Label
var _status: Label
var _body: VBoxContainer
var _tab_btns: Dictionary = {}
var _pages: Dictionary = {}
var _active_tab := ""
var _ui_open := false
var _debug_out: TextEdit
var _tp_x: LineEdit
var _tp_y: LineEdit
var _tp_z: LineEdit
var _tp_free: LineEdit
var _money_edit: LineEdit
var _theme_name := "Cipher Cyan"
var _panel_style: StyleBoxFlat
var _theme_hint: Label




func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dir = (get_script() as Script).resource_path.get_base_dir()
	_load_cfg()
	_register_modules()
	_install_keys()
	_build_ui()
	log_line("Cipher %s READY — press %s for UI, %s teleport, %s back" % [
		VERSION, OS.get_keycode_string(key_toggle), OS.get_keycode_string(key_tp), OS.get_keycode_string(key_back)
	])


func _load_cfg() -> void:
	var cf := ConfigFile.new()
	var path := _dir.path_join("cipher.cfg")
	var err := cf.load(path)
	if err != OK:
		log_line("cipher.cfg missing or invalid (err %s) — defaults F8/F7/F10" % str(err))
		return
	var t_s := str(cf.get_value("keys", "toggle", "F8")).strip_edges()
	var tp_s := str(cf.get_value("keys", "teleport", "F7")).strip_edges()
	var bk_s := str(cf.get_value("keys", "back", "F10")).strip_edges()
	var t: int = OS.find_keycode_from_string(t_s)
	var tp: int = OS.find_keycode_from_string(tp_s)
	var bk: int = OS.find_keycode_from_string(bk_s)
	if t != KEY_NONE:
		key_toggle = t
	if tp != KEY_NONE:
		key_tp = tp
	if bk != KEY_NONE:
		key_back = bk


func _register_modules() -> void:
	for rel in ["modules/teleport.gd", "modules/economy.gd", "modules/debug_tools.gd", "modules/visual_debug.gd", "modules/inventory.gd", "modules/mods_info.gd", "modules/builder.gd", "modules/profiler.gd"]:
		var path := _dir.path_join(rel)
		if not ResourceLoader.exists(path):
			log_line("missing module %s" % path)
			continue
		var scr = load(path)
		if scr == null:
			log_line("failed load %s" % path)
			continue
		var inst = scr.new()
		if inst.has_method("module_id") and inst.has_method("on_register"):
			var id: String = inst.module_id()
			_modules[id] = inst
			inst.on_register(self)
		else:
			log_line("bad module API %s" % path)


func list_modules() -> Array:
	return _modules.keys()


func get_module(id: String) -> Object:
	return _modules.get(id, null)


func mod_teleport() -> Object:
	return get_module("teleport")


func mod_economy() -> Object:
	return get_module("economy")


func mod_debug() -> Object:
	return get_module("debug")


func mod_visual() -> Object:
	return get_module("visual")


func mod_inventory() -> Object:
	return get_module("inventory")


func mod_mods() -> Object:
	return get_module("mods")


func mod_builder() -> Object:
	return get_module("builder")


func mod_profiler() -> Object:
	return get_module("profiler")




var _pause_layer: CanvasLayer
var _pause_panel: PanelContainer
var _pause_label: Label
var _was_paused := false


func _process(delta: float) -> void:
	var vis = mod_visual()
	if vis != null and vis.has_method("tick"):
		vis.tick(delta)
	var bld = mod_builder()
	if bld != null and bld.has_method("tick"):
		bld.tick(delta)
	var prof = mod_profiler()
	if prof != null and prof.has_method("tick"):
		prof.tick(delta)
	_update_pause_mods_panel()


func _install_keys() -> void:
	var KeysScr = load(_dir.path_join("keys.gd"))
	if KeysScr == null:
		log_line("FATAL: keys.gd missing — F-keys will not work")
		return
	_keys = KeysScr.new()
	_keys.name = "CrypticCipherKeys"
	_keys.process_mode = Node.PROCESS_MODE_ALWAYS
	_keys.owner_node = self
	get_tree().root.add_child.call_deferred(_keys)
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.process_mode = Node.PROCESS_MODE_ALWAYS
	t.timeout.connect(_keep_keys_last)
	add_child(t)


func _keep_keys_last() -> void:
	if _keys == null or not is_instance_valid(_keys) or not _keys.is_inside_tree():
		return
	var root := get_tree().root
	if _keys.get_index() != root.get_child_count() - 1:
		root.move_child(_keys, root.get_child_count() - 1)


func key_event(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var code: int = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
	var handled := true
	if code == key_toggle and _once():
		toggle_ui()
	elif code == key_tp and _once():
		if _ui_open:
			# already open — try clipboard tp
			var msg: String = mod_teleport().clipboard_teleport()
			set_status(msg)
			log_line(msg)
		else:
			var clip := DisplayServer.clipboard_get().strip_edges()
			if clip != "" and mod_teleport().parse_tp_line(clip) != null:
				var msg2: String = mod_teleport().clipboard_teleport()
				log_line(msg2)
			else:
				toggle_ui()
				show_tab("Teleport")
	elif code == key_back and _once():
		var msg3: String = mod_teleport().go_back()
		set_status(msg3)
		log_line(msg3)
	elif code == KEY_F6 and _once():
		toggle_mods_panel()
	elif code == KEY_F9 and _once():
		toggle_builder()
	elif _ui_open and code == KEY_ESCAPE and _once():
		toggle_ui()
	else:
		handled = false
	if handled and _keys != null and is_instance_valid(_keys):
		_keys.get_viewport().set_input_as_handled()


func _once() -> bool:
	var f := Engine.get_process_frames()
	if f == _last_key_frame:
		return false
	_last_key_frame = f
	return true


func log_line(msg: String) -> void:
	print("%s %s" % [TAG, msg])


func set_status(msg: String) -> void:
	if _status != null and is_instance_valid(_status):
		_status.text = msg


func find_player_body() -> Node3D:
	var tree := get_tree()
	if tree == null:
		return null
	var p = tree.get_first_node_in_group(&"local_player")
	if p is Node3D:
		return p
	return _find_player_walk(tree.root, 0)


func _find_player_walk(n: Node, depth: int) -> Node3D:
	if depth > 14:
		return null
	var nm := String(n.name).to_lower()
	if n is CharacterBody3D and ("player" in nm or nm == "character" or nm == "pawn"):
		return n
	if n is Node3D and "player" in nm and (n is PhysicsBody3D or n.has_method("move_and_slide")):
		return n as Node3D
	for c in n.get_children():
		var r := _find_player_walk(c, depth + 1)
		if r:
			return r
	return null


# ---------- UI (always plain CanvasLayer — works even if JuicyWindow is missing) ----------

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "CrypticCipherLayer"
	_layer.layer = 120
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)

	_panel = PanelContainer.new()
	_panel.name = "CipherPanel"
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(680, 520)
	_panel.offset_left = -340
	_panel.offset_top = -260
	_panel.offset_right = 340
	_panel.offset_bottom = 260
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.06, 0.07, 0.10, 0.96)
	_panel_style.border_color = Color(0.30, 0.78, 0.88, 1.0)
	_panel_style.set_border_width_all(2)
	_panel_style.set_corner_radius_all(10)
	_panel.add_theme_stylebox_override("panel", _panel_style)
	apply_theme(_theme_name)
	_try_hood_theme()
	_layer.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	_title = Label.new()
	_title.text = "Cipher  ·  CrypticTM  ·  v%s" % VERSION
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 18)
	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(toggle_ui)
	header.add_child(_title)
	header.add_child(close_btn)
	vbox.add_child(header)

	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	vbox.add_child(tabs)

	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_body)

	_status = Label.new()
	_status.text = "F8 UI · F9 Builder · F7 tp · F10 back · F6 mods · Esc close"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_status)

	_add_tab(tabs, "Teleport", _page_teleport())
	_add_tab(tabs, "Economy", _page_economy())
	_add_tab(tabs, "Builder", _page_builder())
	_add_tab(tabs, "Visual", _page_visual())
	_add_tab(tabs, "Inventory", _page_inventory())
	_add_tab(tabs, "Debug", _page_debug())
	_add_tab(tabs, "Modder", _page_modder())
	_add_tab(tabs, "Theme", _page_theme())
	_add_tab(tabs, "Loader", _page_loader())
	_add_tab(tabs, "Credits", _page_credits())
	show_tab("Teleport")
	_build_pause_mods_panel()


func _add_tab(row: HBoxContainer, name: String, page: Control) -> void:
	var btn := Button.new()
	btn.text = name
	btn.toggle_mode = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func(): show_tab(name))
	row.add_child(btn)
	page.visible = false
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(page)
	_tab_btns[name] = btn
	_pages[name] = page


func show_tab(name: String) -> void:
	_active_tab = name
	for k in _pages.keys():
		_pages[k].visible = (k == name)
		_tab_btns[k].button_pressed = (k == name)


func toggle_ui() -> void:
	_ui_open = not _ui_open
	if _panel:
		_panel.visible = _ui_open
	if _ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh_pos_label()
		_try_hood_theme()
		_open_juicy_if_possible()
	else:
		_close_juicy_if_possible()
	log_line("UI %s" % ("OPEN" if _ui_open else "closed"))


func _page_teleport() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var hint := Label.new()
	hint.text = "Enter coordinates, paste a /tp line, or use clipboard (F7)."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)

	var row := HBoxContainer.new()
	_tp_x = LineEdit.new()
	_tp_x.placeholder_text = "X"
	_tp_x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tp_y = LineEdit.new()
	_tp_y.placeholder_text = "Y"
	_tp_y.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tp_z = LineEdit.new()
	_tp_z.placeholder_text = "Z"
	_tp_z.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_tp_x)
	row.add_child(_tp_y)
	row.add_child(_tp_z)
	box.add_child(row)

	_tp_free = LineEdit.new()
	_tp_free.placeholder_text = "/tp 0 1 0   or   10.5  2  -30"
	box.add_child(_tp_free)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	var go := Button.new()
	go.text = "Teleport"
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(_on_tp_go)
	var clip := Button.new()
	clip.text = "Clipboard"
	clip.focus_mode = Control.FOCUS_NONE
	clip.pressed.connect(func():
		set_status(mod_teleport().clipboard_teleport())
	)
	var back := Button.new()
	back.text = "Back"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func():
		set_status(mod_teleport().go_back())
	)
	var here := Button.new()
	here.text = "Copy here"
	here.focus_mode = Control.FOCUS_NONE
	here.pressed.connect(_on_copy_here)
	actions.add_child(go)
	actions.add_child(clip)
	actions.add_child(back)
	actions.add_child(here)
	box.add_child(actions)

	var pos := Label.new()
	pos.name = "PosLabel"
	pos.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(pos)
	var ref := Button.new()
	ref.text = "Refresh position"
	ref.focus_mode = Control.FOCUS_NONE
	ref.pressed.connect(_refresh_pos_label)
	box.add_child(ref)
	return box


func _on_tp_go() -> void:
	var msg := ""
	if _tp_free.text.strip_edges() != "":
		msg = mod_teleport().teleport_from_text(_tp_free.text)
	elif _tp_x.text.is_valid_float() and _tp_y.text.is_valid_float() and _tp_z.text.is_valid_float():
		msg = mod_teleport().teleport_xyz(_tp_x.text.to_float(), _tp_y.text.to_float(), _tp_z.text.to_float())
	else:
		msg = "Enter coordinates first."
	set_status(msg)


func _on_copy_here() -> void:
	var p: Vector3 = mod_teleport().current_position()
	var line := "/tp %s %s %s" % [p.x, p.y, p.z]
	DisplayServer.clipboard_set(line)
	_tp_x.text = str(p.x)
	_tp_y.text = str(p.y)
	_tp_z.text = str(p.z)
	_tp_free.text = line
	set_status("Copied " + line)


func _refresh_pos_label() -> void:
	var page = _pages.get("Teleport")
	if page == null:
		return
	var pos: Label = page.get_node_or_null("PosLabel")
	if pos == null:
		return
	var p: Vector3 = mod_teleport().current_position()
	var pl = mod_teleport().player()
	pos.text = "Player: %s\nPos: %s" % [str(pl), str(p)]


func _page_economy() -> Control:
	var box := VBoxContainer.new()
	var hint := Label.new()
	hint.text = "Best-effort cash grant. If nothing changes, use Debug → Probe money and report the field name."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	_money_edit = LineEdit.new()
	_money_edit.text = "10000"
	_money_edit.placeholder_text = "Amount"
	box.add_child(_money_edit)
	var row := HBoxContainer.new()
	for n: int in [1000, 10000, 100000, 1000000]:
		var b := Button.new()
		b.text = "+%s" % str(n)
		b.focus_mode = Control.FOCUS_NONE
		var amount: int = n
		b.pressed.connect(func():
			_money_edit.text = str(amount)
			set_status(mod_economy().grant(amount))
		)
		row.add_child(b)
	box.add_child(row)
	var grant := Button.new()
	grant.text = "Grant amount"
	grant.focus_mode = Control.FOCUS_NONE
	grant.pressed.connect(func():
		if not _money_edit.text.is_valid_int():
			set_status("Enter a whole number.")
			return
		set_status(mod_economy().grant(_money_edit.text.to_int()))
	)
	box.add_child(grant)
	var bal := Button.new()
	bal.text = "Read balance"
	bal.focus_mode = Control.FOCUS_NONE
	bal.pressed.connect(func(): set_status(mod_economy().read_balance()))
	box.add_child(bal)
	return box


func _page_debug() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tools := HBoxContainer.new()
	var b_root := Button.new()
	b_root.text = "Root"
	b_root.focus_mode = Control.FOCUS_NONE
	b_root.pressed.connect(func(): _debug_set(mod_debug().dump_root()))
	tools.add_child(b_root)
	var b_engine := Button.new()
	b_engine.text = "Engine"
	b_engine.focus_mode = Control.FOCUS_NONE
	b_engine.pressed.connect(func(): _debug_set(mod_debug().engine_info()))
	tools.add_child(b_engine)
	var b_player := Button.new()
	b_player.text = "Player"
	b_player.focus_mode = Control.FOCUS_NONE
	b_player.pressed.connect(func(): _debug_set(mod_debug().find_match("player")))
	tools.add_child(b_player)
	var b_money := Button.new()
	b_money.text = "Money"
	b_money.focus_mode = Control.FOCUS_NONE
	b_money.pressed.connect(func(): _debug_set(mod_debug().probe_money()))
	tools.add_child(b_money)
	var b_3d := Button.new()
	b_3d.text = "List 3D"
	b_3d.focus_mode = Control.FOCUS_NONE
	b_3d.pressed.connect(func(): _debug_set(mod_debug().find_match_dim("", "3d")))
	tools.add_child(b_3d)
	var b_2d := Button.new()
	b_2d.text = "List 2D"
	b_2d.focus_mode = Control.FOCUS_NONE
	b_2d.pressed.connect(func(): _debug_set(mod_debug().find_match_dim("", "2d")))
	tools.add_child(b_2d)
	var b_self := Button.new()
	b_self.text = "Self-test"
	b_self.focus_mode = Control.FOCUS_NONE
	b_self.pressed.connect(func(): _debug_set(mod_debug().self_test()))
	tools.add_child(b_self)
	box.add_child(tools)

	var srow := HBoxContainer.new()
	var search := LineEdit.new()
	search.placeholder_text = "Search node name…"
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := Button.new()
	sb.text = "Search"
	sb.focus_mode = Control.FOCUS_NONE
	sb.pressed.connect(func(): _debug_set(mod_debug().find_match(search.text)))
	srow.add_child(search)
	srow.add_child(sb)
	box.add_child(srow)

	var prow := HBoxContainer.new()
	var path_e := LineEdit.new()
	path_e.placeholder_text = "Node path for property dump"
	path_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pb := Button.new()
	pb.text = "Props"
	pb.focus_mode = Control.FOCUS_NONE
	pb.pressed.connect(func(): _debug_set(mod_debug().dump_props(path_e.text)))
	prow.add_child(path_e)
	prow.add_child(pb)
	box.add_child(prow)

	_debug_out = TextEdit.new()
	_debug_out.editable = false
	_debug_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_debug_out.custom_minimum_size = Vector2(0, 200)
	box.add_child(_debug_out)
	return box


func _debug_set(t: String) -> void:
	if _debug_out:
		_debug_out.text = t
	set_status("Debug updated.")


func _page_loader() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = "Mods + live performance. Works with HoodModLoader when present."
	box.add_child(l)
	var out := TextEdit.new()
	out.name = "ModsReport"
	out.editable = false
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	out.custom_minimum_size = Vector2(0, 180)
	box.add_child(out)
	var row := HBoxContainer.new()
	var ref := Button.new()
	ref.text = "Refresh"
	ref.focus_mode = Control.FOCUS_NONE
	ref.pressed.connect(func():
		var ids: PackedStringArray = PackedStringArray()
		for id in list_modules():
			ids.append("• " + str(id))
		var body := "Cipher modules:\n" + "\n".join(ids) + "\n\n"
		if mod_mods() != null:
			body += mod_mods().list_report(true)
		out.text = body
		set_status("Loader refreshed.")
	)
	row.add_child(ref)
	var b_prof := Button.new()
	b_prof.text = "Toggle profiler"
	b_prof.focus_mode = Control.FOCUS_NONE
	b_prof.pressed.connect(func():
		if mod_profiler() != null:
			set_status(mod_profiler().toggle())
			out.text = mod_profiler().full_report()
	)
	row.add_child(b_prof)
	var b_snap := Button.new()
	b_snap.text = "Perf snapshot"
	b_snap.focus_mode = Control.FOCUS_NONE
	b_snap.pressed.connect(func():
		var body := ""
		if mod_mods() != null:
			body = mod_mods().list_report(true)
		if mod_profiler() != null:
			body += "\n\n" + mod_profiler().full_report()
		out.text = body
		set_status("Perf snapshot.")
	)
	row.add_child(b_snap)
	box.add_child(row)
	# initial fill
	var ids2: PackedStringArray = PackedStringArray()
	for id in list_modules():
		ids2.append("• " + str(id))
	var init := "Cipher modules:\n" + "\n".join(ids2)
	if mod_mods() != null:
		init += "\n\n" + mod_mods().list_report(true)
	out.text = init
	return box




func _build_pause_mods_panel() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "CipherPauseModsLayer"
	_pause_layer.layer = 80
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_layer)
	_pause_panel = PanelContainer.new()
	_pause_panel.visible = false
	_pause_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_pause_panel.offset_left = -360
	_pause_panel.offset_top = 48
	_pause_panel.offset_right = -16
	_pause_panel.offset_bottom = 360
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.09, 0.92)
	style.border_color = Color(0.30, 0.78, 0.88, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	_pause_panel.add_theme_stylebox_override("panel", style)
	_pause_layer.add_child(_pause_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_pause_panel.add_child(margin)
	_pause_label = Label.new()
	_pause_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_label.add_theme_font_size_override("font_size", 13)
	_pause_label.text = "Cipher · Mods"
	margin.add_child(_pause_label)


func _is_game_paused() -> bool:
	var tree := get_tree()
	if tree != null and tree.paused:
		return true
	var u = get_node_or_null(^"/root/UIManager")
	if u == null:
		return false
	# HOOD-style heuristics
	if "gameplay_active" in u and not bool(u.gameplay_active):
		# menu / pause-ish — only count if something is open
		if "open_stack" in u:
			var stack = u.open_stack
			if stack != null and stack is Array and stack.size() > 0:
				return true
		return false
	if "open_stack" in u:
		var stack2 = u.open_stack
		if stack2 != null and stack2 is Array:
			for w in stack2:
				if w != null and is_instance_valid(w):
					var nm := str(w.name).to_lower() if w is Node else str(w).to_lower()
					if "pause" in nm or "menu" in nm or "settings" in nm:
						return true
					if "blocks_gameplay" in w and bool(w.blocks_gameplay):
						# could be our own UI — ignore Cipher panel
						if w is Node and "cipher" in str(w.name).to_lower():
							continue
						# pause-like
						if "pause" in nm or "esc" in nm:
							return true
	return false


var _mods_panel_forced := false


func toggle_mods_panel() -> void:
	_mods_panel_forced = not _mods_panel_forced
	if _mods_panel_forced:
		_refresh_pause_mods_text()
		if _pause_panel:
			_pause_panel.visible = true
		log_line("mods panel forced ON (F6)")
	else:
		if _pause_panel and not _is_game_paused():
			_pause_panel.visible = false
		log_line("mods panel forced OFF")


func _update_pause_mods_panel() -> void:
	if _pause_panel == null:
		return
	var paused := _is_game_paused()
	if paused and not _was_paused:
		_refresh_pause_mods_text()
	_was_paused = paused
	if _mods_panel_forced:
		_pause_panel.visible = not _ui_open
	else:
		_pause_panel.visible = paused and not _ui_open


func _refresh_pause_mods_text() -> void:
	if _pause_label == null:
		return
	var summary := "Mods loaded"
	var body := ""
	if mod_mods() != null:
		summary = mod_mods().summary_line()
		body = mod_mods().list_report(false)
	_pause_label.text = "Cipher · %s\n\n%s\n\n(F8 opens full toolkit)" % [summary, body]




func _page_visual() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var hint := Label.new()
	hint.text = "Overlays for mod testing. Engine collision shapes = Godot debug draw. Hitboxes = Cipher wireframe meshes on player/NPC colliders."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)

	var row1 := HBoxContainer.new()
	var b_col := Button.new()
	b_col.text = "Toggle engine collisions"
	b_col.focus_mode = Control.FOCUS_NONE
	b_col.pressed.connect(func(): set_status(mod_visual().toggle_engine_collisions()))
	row1.add_child(b_col)
	var b_lines := Button.new()
	b_lines.text = "Toggle debug lines"
	b_lines.focus_mode = Control.FOCUS_NONE
	b_lines.pressed.connect(func(): set_status(mod_visual().set_debug_lines(not mod_visual().show_debug_lines)))
	row1.add_child(b_lines)
	box.add_child(row1)

	var row2 := HBoxContainer.new()
	var b_ph := Button.new()
	b_ph.text = "Player hitbox"
	b_ph.focus_mode = Control.FOCUS_NONE
	b_ph.pressed.connect(func(): set_status(mod_visual().set_player_hitbox(not mod_visual().show_player_hitbox)))
	row2.add_child(b_ph)
	var b_nh := Button.new()
	b_nh.text = "NPC hitboxes"
	b_nh.focus_mode = Control.FOCUS_NONE
	b_nh.pressed.connect(func(): set_status(mod_visual().set_npc_hitboxes(not mod_visual().show_npc_hitboxes)))
	row2.add_child(b_nh)
	var b_look := Button.new()
	b_look.text = "Look ray"
	b_look.focus_mode = Control.FOCUS_NONE
	b_look.pressed.connect(func(): set_status(mod_visual().set_look_ray(not mod_visual().show_look_ray)))
	row2.add_child(b_look)
	var b_vel := Button.new()
	b_vel.text = "Velocity line"
	b_vel.focus_mode = Control.FOCUS_NONE
	b_vel.pressed.connect(func(): set_status(mod_visual().set_velocity_line(not mod_visual().show_velocity_line)))
	row2.add_child(b_vel)
	box.add_child(row2)

	var b_info := Button.new()
	b_info.text = "What am I looking at?"
	b_info.focus_mode = Control.FOCUS_NONE
	var out := TextEdit.new()
	out.editable = false
	out.custom_minimum_size = Vector2(0, 140)
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b_info.pressed.connect(func():
		out.text = mod_visual().look_target_info()
		set_status("Look target updated.")
	)
	box.add_child(b_info)
	box.add_child(out)
	return box


func _page_inventory() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var hint := Label.new()
	hint.text = "Read-only inventory tools. Capacity expand is not included in 0.2.1."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var out := TextEdit.new()
	out.editable = false
	out.custom_minimum_size = Vector2(0, 180)
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	var b_dump := Button.new()
	b_dump.text = "Dump inventory"
	b_dump.focus_mode = Control.FOCUS_NONE
	b_dump.pressed.connect(func():
		out.text = mod_inventory().dump_inventory()
		set_status("Inventory dump.")
	)
	row.add_child(b_dump)
	var b_look := Button.new()
	b_look.text = "Look storage"
	b_look.focus_mode = Control.FOCUS_NONE
	b_look.pressed.connect(func():
		out.text = mod_inventory().look_storage()
		set_status("Storage look.")
	)
	row.add_child(b_look)
	var b_open := Button.new()
	b_open.text = "Interact looked"
	b_open.focus_mode = Control.FOCUS_NONE
	b_open.pressed.connect(func():
		out.text = mod_inventory().interact_looked()
		set_status("Interact attempted.")
	)
	row.add_child(b_open)
	box.add_child(row)
	box.add_child(out)
	return box



func _page_modder() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var hint := Label.new()
	hint.text = "Tools for testing your own mods. Not in HOOD F3."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)

	var out := TextEdit.new()
	out.editable = false
	out.custom_minimum_size = Vector2(0, 160)
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var row := HBoxContainer.new()
	var b_al := Button.new()
	b_al.text = "Autoloads"
	b_al.focus_mode = Control.FOCUS_NONE
	b_al.pressed.connect(func(): out.text = mod_debug().dump_autoloads())
	row.add_child(b_al)
	var b_gr := Button.new()
	b_gr.text = "Groups"
	b_gr.focus_mode = Control.FOCUS_NONE
	b_gr.pressed.connect(func(): out.text = mod_debug().dump_groups())
	row.add_child(b_gr)
	var b_cl := Button.new()
	b_cl.text = "Classes"
	b_cl.focus_mode = Control.FOCUS_NONE
	b_cl.pressed.connect(func(): out.text = mod_debug().list_global_classes())
	row.add_child(b_cl)
	var b_sc := Button.new()
	b_sc.text = "Scene"
	b_sc.focus_mode = Control.FOCUS_NONE
	b_sc.pressed.connect(func(): out.text = mod_debug().scene_info())
	row.add_child(b_sc)
	box.add_child(row)

	var row2 := HBoxContainer.new()
	var b_ui := Button.new()
	b_ui.text = "UIManager"
	b_ui.focus_mode = Control.FOCUS_NONE
	b_ui.pressed.connect(func(): out.text = mod_debug().dump_uimanager())
	row2.add_child(b_ui)
	var b_pp := Button.new()
	b_pp.text = "Player props"
	b_pp.focus_mode = Control.FOCUS_NONE
	b_pp.pressed.connect(func(): out.text = mod_debug().dump_player_props())
	row2.add_child(b_pp)
	var b_en := Button.new()
	b_en.text = "Engine"
	b_en.focus_mode = Control.FOCUS_NONE
	b_en.pressed.connect(func(): out.text = mod_debug().engine_info())
	row2.add_child(b_en)
	var b_st := Button.new()
	b_st.text = "Self-test"
	b_st.focus_mode = Control.FOCUS_NONE
	b_st.pressed.connect(func(): out.text = mod_debug().self_test())
	row2.add_child(b_st)
	var b_vp := Button.new()
	b_vp.text = "Viewports"
	b_vp.focus_mode = Control.FOCUS_NONE
	b_vp.pressed.connect(func(): out.text = mod_debug().viewport_stack())
	row2.add_child(b_vp)
	box.add_child(row2)

	var row3 := HBoxContainer.new()
	var b_slow := Button.new()
	b_slow.text = "0.25x time"
	b_slow.focus_mode = Control.FOCUS_NONE
	b_slow.pressed.connect(func(): set_status(mod_debug().set_time_scale(0.25)))
	row3.add_child(b_slow)
	var b_norm := Button.new()
	b_norm.text = "1x time"
	b_norm.focus_mode = Control.FOCUS_NONE
	b_norm.pressed.connect(func(): set_status(mod_debug().set_time_scale(1.0)))
	row3.add_child(b_norm)
	var b_fast := Button.new()
	b_fast.text = "2x time"
	b_fast.focus_mode = Control.FOCUS_NONE
	b_fast.pressed.connect(func(): set_status(mod_debug().set_time_scale(2.0)))
	row3.add_child(b_fast)
	var b_mouse := Button.new()
	b_mouse.text = "Free mouse"
	b_mouse.focus_mode = Control.FOCUS_NONE
	b_mouse.pressed.connect(func(): set_status(mod_debug().free_mouse()))
	row3.add_child(b_mouse)
	var b_cap := Button.new()
	b_cap.text = "Capture mouse"
	b_cap.focus_mode = Control.FOCUS_NONE
	b_cap.pressed.connect(func(): set_status(mod_debug().capture_mouse()))
	row3.add_child(b_cap)
	box.add_child(row3)

	var call_row := HBoxContainer.new()
	var path_e := LineEdit.new()
	path_e.placeholder_text = "Node path"
	path_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var meth_e := LineEdit.new()
	meth_e.placeholder_text = "method_name"
	meth_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b_call := Button.new()
	b_call.text = "Call()"
	b_call.focus_mode = Control.FOCUS_NONE
	b_call.pressed.connect(func():
		out.text = mod_debug().call_test(path_e.text.strip_edges(), meth_e.text.strip_edges())
		set_status("Call finished.")
	)
	var b_sig := Button.new()
	b_sig.text = "Signals"
	b_sig.focus_mode = Control.FOCUS_NONE
	b_sig.pressed.connect(func():
		out.text = mod_debug().signal_list(path_e.text.strip_edges())
	)
	call_row.add_child(path_e)
	call_row.add_child(meth_e)
	call_row.add_child(b_call)
	call_row.add_child(b_sig)
	box.add_child(call_row)
	box.add_child(out)
	return box


func _theme_palettes() -> Dictionary:
	return {
		"Cipher Cyan": {
			"bg": Color(0.06, 0.07, 0.10, 0.96),
			"border": Color(0.30, 0.78, 0.88, 1.0),
			"title": Color(0.75, 0.95, 1.0, 1.0),
			"status": Color(0.70, 0.78, 0.82, 1.0),
		},
		"Midnight": {
			"bg": Color(0.04, 0.05, 0.09, 0.97),
			"border": Color(0.45, 0.40, 0.85, 1.0),
			"title": Color(0.85, 0.82, 1.0, 1.0),
			"status": Color(0.65, 0.65, 0.80, 1.0),
		},
		"Amber": {
			"bg": Color(0.09, 0.07, 0.04, 0.96),
			"border": Color(0.95, 0.65, 0.20, 1.0),
			"title": Color(1.0, 0.88, 0.55, 1.0),
			"status": Color(0.85, 0.75, 0.55, 1.0),
		},
		"Toxic": {
			"bg": Color(0.04, 0.08, 0.05, 0.96),
			"border": Color(0.35, 0.95, 0.40, 1.0),
			"title": Color(0.70, 1.0, 0.70, 1.0),
			"status": Color(0.55, 0.80, 0.55, 1.0),
		},
		"Paper": {
			"bg": Color(0.92, 0.90, 0.84, 0.97),
			"border": Color(0.25, 0.22, 0.18, 1.0),
			"title": Color(0.12, 0.10, 0.08, 1.0),
			"status": Color(0.25, 0.22, 0.18, 1.0),
		},
		"Crimson": {
			"bg": Color(0.10, 0.04, 0.05, 0.96),
			"border": Color(0.90, 0.25, 0.30, 1.0),
			"title": Color(1.0, 0.75, 0.78, 1.0),
			"status": Color(0.85, 0.60, 0.62, 1.0),
		},
	}


func apply_theme(name: String) -> String:
	var palettes := _theme_palettes()
	if not palettes.has(name):
		return "Unknown theme: %s" % name
	_theme_name = name
	var p: Dictionary = palettes[name]
	if _panel_style != null:
		_panel_style.bg_color = p["bg"]
		_panel_style.border_color = p["border"]
	if _title != null:
		_title.modulate = p["title"]
	if _status != null:
		_status.modulate = p["status"]
	if _theme_hint != null:
		_theme_hint.text = "Active palette: %s" % name
	# pause panel border if present
	if _pause_panel != null:
		var st = _pause_panel.get_theme_stylebox("panel")
		if st is StyleBoxFlat:
			(st as StyleBoxFlat).bg_color = p["bg"]
			(st as StyleBoxFlat).border_color = p["border"]
	log_line("theme -> %s" % name)
	return "Theme: %s" % name


func _page_theme() -> Control:
	var box := VBoxContainer.new()
	var hint := Label.new()
	hint.text = "Switch the Cipher menu palette. Choice applies immediately."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	_theme_hint = Label.new()
	_theme_hint.text = "Active palette: %s" % _theme_name
	box.add_child(_theme_hint)
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 6)
	for name in _theme_palettes().keys():
		var b := Button.new()
		b.text = str(name)
		b.focus_mode = Control.FOCUS_NONE
		var theme_name := str(name)
		b.pressed.connect(func(): set_status(apply_theme(theme_name)))
		grid.add_child(b)
	box.add_child(grid)
	var note := Label.new()
	note.text = "Themes only recolor Cipher UI — they do not change HOOD itself."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	box.add_child(note)
	return box


func _page_credits() -> Control:
	var box := VBoxContainer.new()
	var title := Label.new()
	title.text = "Cipher by CrypticTM"
	title.add_theme_font_size_override("font_size", 20)
	box.add_child(title)
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = (
		"Version %s\n\n"
		+ "A modular HOOD toolkit for Mod Loader / Workshop.\n\n"
		+ "Credits\n"
		+ "• CrypticTM — design & maintenance\n"
		+ "• HOOD community modders\n"
		+ "• Not affiliated with AOZ / HOOD\n\n"
		+ "Status\n"
		+ "• In development — public source later\n"
		+ "• No AI is used to author Cipher\n"
		+ "• PRs (when public): less than 15%% AI-assisted\n\n"
		+ "License: MIT\n"
		+ "Keys: F8 menu · F7 teleport/clipboard · F10 back · F6 mods list"
	) % VERSION
	box.add_child(body)
	return box


func toggle_builder() -> void:
	if not _ui_open:
		toggle_ui()
	show_tab("Builder")
	log_line("Builder tab (F9)")


func _cls(name: String):
	for row in ProjectSettings.get_global_class_list():
		if String(row.get("class", "")) == name:
			var path := String(row.get("path", ""))
			if path != "":
				return load(path)
	return null


func _try_hood_theme() -> void:
	# Apply HOOD's UITheme to Cipher panel so controls match the game
	var theme_cls = _cls("UITheme")
	if theme_cls == null:
		return
	var th = null
	if theme_cls.has_method("get_theme"):
		th = theme_cls.get_theme()
	elif "theme" in theme_cls:
		th = theme_cls.get("theme")
	if th is Theme and _panel != null:
		_panel.theme = th
		log_line("applied HOOD UITheme to Cipher panel")


var _juicy_win = null


func _open_juicy_if_possible() -> void:
	# Prefer HOOD JuicyWindow so mouse/movement behave like native menus
	if _juicy_win != null and is_instance_valid(_juicy_win):
		if _juicy_win.has_method("open"):
			_juicy_win.call("open")
		elif "is_open" in _juicy_win:
			pass
		return
	var jw = _cls("JuicyWindow")
	var ui = get_node_or_null(^"/root/UIManager")
	if jw == null or ui == null or _panel == null:
		return
	# Keep our CanvasLayer panel; register a lightweight JuicyWindow shell for input focus
	_juicy_win = jw.new()
	_juicy_win.name = "CipherJuicyShell"
	_juicy_win.set("window_id", &"cryptic_cipher")
	_juicy_win.set("pauses_game", false)
	_juicy_win.set("closable", true)
	_juicy_win.set("exclusive", false)
	_juicy_win.set("blocks_gameplay", true)
	_juicy_win.set("allows_movement", false)
	_juicy_win.set("dither_background", false)
	if _layer:
		_layer.add_child(_juicy_win)
	if _juicy_win.has_method("open"):
		_juicy_win.call("open")
	log_line("JuicyWindow shell open")


func _close_juicy_if_possible() -> void:
	if _juicy_win == null or not is_instance_valid(_juicy_win):
		_juicy_win = null
		return
	if _juicy_win.has_method("close"):
		_juicy_win.call("close")
	_juicy_win.queue_free()
	_juicy_win = null


func _page_builder() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var hint := Label.new()
	hint.text = "Filter 3D for placement. 2D hits are inspect-only (paths for Debug). Ghost is collision-free."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)

	var out := TextEdit.new()
	out.editable = false
	out.custom_minimum_size = Vector2(0, 120)
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var frow := HBoxContainer.new()
	for fname in ["3d", "2d", "class", "all"]:
		var fb := Button.new()
		fb.text = fname.to_upper()
		fb.focus_mode = Control.FOCUS_NONE
		var fcopy: String = str(fname)
		fb.pressed.connect(func():
			set_status(mod_builder().set_dim_filter(fcopy))
		)
		frow.add_child(fb)
	box.add_child(frow)

	var srow := HBoxContainer.new()
	var search_e := LineEdit.new()
	search_e.placeholder_text = "Search name / class…"
	search_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b_search := Button.new()
	b_search.text = "Search"
	b_search.focus_mode = Control.FOCUS_NONE
	b_search.pressed.connect(func():
		out.text = mod_builder().search_objects(search_e.text)
		set_status(mod_builder().status())
	)
	srow.add_child(search_e)
	srow.add_child(b_search)
	box.add_child(srow)

	var prow := HBoxContainer.new()
	var idx_e := LineEdit.new()
	idx_e.placeholder_text = "#"
	idx_e.custom_minimum_size = Vector2(50, 0)
	var b_pick := Button.new()
	b_pick.text = "Pick"
	b_pick.focus_mode = Control.FOCUS_NONE
	b_pick.pressed.connect(func():
		if idx_e.text.is_valid_int():
			out.text = mod_builder().pick_search_index(idx_e.text.to_int())
	)
	var path_e := LineEdit.new()
	path_e.placeholder_text = "node path"
	path_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b_path := Button.new()
	b_path.text = "Path"
	b_path.focus_mode = Control.FOCUS_NONE
	b_path.pressed.connect(func(): out.text = mod_builder().pick_by_path(path_e.text))
	prow.add_child(idx_e)
	prow.add_child(b_pick)
	prow.add_child(path_e)
	prow.add_child(b_path)
	box.add_child(prow)

	var act := HBoxContainer.new()
	var b_place := Button.new()
	b_place.text = "Place here"
	b_place.focus_mode = Control.FOCUS_NONE
	b_place.pressed.connect(func(): out.text = mod_builder().confirm_place())
	var b_gy := Button.new()
	b_gy.text = "Ghost yaw +15"
	b_gy.focus_mode = Control.FOCUS_NONE
	b_gy.pressed.connect(func(): out.text = mod_builder().rotate_ghost(15.0))
	var b_cancel := Button.new()
	b_cancel.text = "Cancel"
	b_cancel.focus_mode = Control.FOCUS_NONE
	b_cancel.pressed.connect(func(): out.text = mod_builder().cancel_place())
	var b_list := Button.new()
	b_list.text = "List"
	b_list.focus_mode = Control.FOCUS_NONE
	b_list.pressed.connect(func(): out.text = mod_builder().list_placed())
	act.add_child(b_place)
	act.add_child(b_gy)
	act.add_child(b_cancel)
	act.add_child(b_list)
	box.add_child(act)

	var sel := HBoxContainer.new()
	var sel_e := LineEdit.new()
	sel_e.placeholder_text = "placed #"
	sel_e.custom_minimum_size = Vector2(60, 0)
	var b_sel := Button.new()
	b_sel.text = "Select"
	b_sel.focus_mode = Control.FOCUS_NONE
	b_sel.pressed.connect(func():
		if sel_e.text.is_valid_int():
			out.text = mod_builder().select_placed(sel_e.text.to_int())
	)
	var b_del := Button.new()
	b_del.text = "Delete"
	b_del.focus_mode = Control.FOCUS_NONE
	b_del.pressed.connect(func(): out.text = mod_builder().delete_selected())
	var b_clr := Button.new()
	b_clr.text = "Clear all"
	b_clr.focus_mode = Control.FOCUS_NONE
	b_clr.pressed.connect(func(): out.text = mod_builder().clear_all_placed())
	sel.add_child(sel_e)
	sel.add_child(b_sel)
	sel.add_child(b_del)
	sel.add_child(b_clr)
	box.add_child(sel)

	var trow := HBoxContainer.new()
	var b_aim := Button.new()
	b_aim.text = "Move to aim"
	b_aim.focus_mode = Control.FOCUS_NONE
	b_aim.pressed.connect(func(): out.text = mod_builder().move_to_aim())
	trow.add_child(b_aim)
	var b_snap := Button.new()
	b_snap.text = "Snap ground"
	b_snap.focus_mode = Control.FOCUS_NONE
	b_snap.pressed.connect(func(): out.text = mod_builder().snap_y_to_ground())
	trow.add_child(b_snap)
	for label_ax_am in [["X-", "x", -0.5], ["X+", "x", 0.5], ["Y-", "y", -0.5], ["Y+", "y", 0.5], ["Z-", "z", -0.5], ["Z+", "z", 0.5]]:
		var b := Button.new()
		b.text = label_ax_am[0]
		b.focus_mode = Control.FOCUS_NONE
		var ax: String = str(label_ax_am[1])
		var am: float = float(label_ax_am[2])
		b.pressed.connect(func(): out.text = mod_builder().nudge(ax, am))
		trow.add_child(b)
	box.add_child(trow)

	var rrow := HBoxContainer.new()
	for lab_ax_deg in [["RotY-15", "y", -15.0], ["RotY+15", "y", 15.0], ["RotX-15", "x", -15.0], ["RotZ+15", "z", 15.0]]:
		var b2 := Button.new()
		b2.text = lab_ax_deg[0]
		b2.focus_mode = Control.FOCUS_NONE
		var ax2: String = str(lab_ax_deg[1])
		var deg: float = float(lab_ax_deg[2])
		b2.pressed.connect(func(): out.text = mod_builder().rotate_axis(ax2, deg))
		rrow.add_child(b2)
	box.add_child(rrow)

	var scrow := HBoxContainer.new()
	var b_sdown := Button.new()
	b_sdown.text = "Scale 0.9"
	b_sdown.focus_mode = Control.FOCUS_NONE
	b_sdown.pressed.connect(func(): out.text = mod_builder().scale_by(0.9))
	scrow.add_child(b_sdown)
	var b_sup := Button.new()
	b_sup.text = "Scale 1.1"
	b_sup.focus_mode = Control.FOCUS_NONE
	b_sup.pressed.connect(func(): out.text = mod_builder().scale_by(1.1))
	scrow.add_child(b_sup)
	var b_s1 := Button.new()
	b_s1.text = "Scale 1"
	b_s1.focus_mode = Control.FOCUS_NONE
	b_s1.pressed.connect(func(): out.text = mod_builder().set_scale_uniform(1.0))
	scrow.add_child(b_s1)
	box.add_child(scrow)
	var map_row := HBoxContainer.new()
	var map_e := LineEdit.new()
	map_e.text = "default"
	map_e.placeholder_text = "map name"
	map_e.custom_minimum_size = Vector2(100, 0)
	var b_save := Button.new()
	b_save.text = "Save map"
	b_save.focus_mode = Control.FOCUS_NONE
	b_save.pressed.connect(func(): out.text = mod_builder().save_map(map_e.text))
	var b_load := Button.new()
	b_load.text = "Load map"
	b_load.focus_mode = Control.FOCUS_NONE
	b_load.pressed.connect(func(): out.text = mod_builder().load_map(map_e.text))
	var b_maps := Button.new()
	b_maps.text = "List maps"
	b_maps.focus_mode = Control.FOCUS_NONE
	b_maps.pressed.connect(func(): out.text = mod_builder().list_maps())
	map_row.add_child(map_e)
	map_row.add_child(b_save)
	map_row.add_child(b_load)
	map_row.add_child(b_maps)
	box.add_child(map_row)
	box.add_child(out)
	return box
