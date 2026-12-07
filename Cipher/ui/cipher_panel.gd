extends CanvasLayer
## Cipher UI modular panel host

signal request_close

var host: Node  # cipher_core

var _root_panel: PanelContainer
var _title: Label
var _tab_row: HBoxContainer
var _body: VBoxContainer
var _status: Label

var _tabs: Dictionary = {}  # name -> Control
var _active: String = ""


func setup(h: Node) -> void:
	host = h
	_root_panel = get_node_or_null("Root") as PanelContainer
	_title = get_node_or_null("Root/Margin/VBox/Header/Title") as Label
	_tab_row = get_node_or_null("Root/Margin/VBox/Tabs") as HBoxContainer
	_body = get_node_or_null("Root/Margin/VBox/Body") as VBoxContainer
	_status = get_node_or_null("Root/Margin/VBox/Status") as Label
	if _title:
		_title.text = "Cipher  ·  CrypticTM"
	if _status:
		_status.text = "dev build v0.2.2, hooks may shift with HOOD patches"
	_build_tabs()
	show_tab("Teleport")


func _build_tabs() -> void:
	for c in _tab_row.get_children():
		c.queue_free()
	_tabs.clear()
	for c in _body.get_children():
		c.queue_free()

	_add_tab("Teleport", _make_teleport_page())
	_add_tab("Economy", _make_economy_page())
	_add_tab("Debug", _make_debug_page())
	_add_tab("Loader", _make_loader_page())


func _add_tab(name: String, page: Control) -> void:
	var btn := Button.new()
	btn.text = name
	btn.toggle_mode = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func(): show_tab(name))
	_tab_row.add_child(btn)
	page.visible = false
	_body.add_child(page)
	_tabs[name] = {"btn": btn, "page": page}


func show_tab(name: String) -> void:
	_active = name
	for k in _tabs.keys():
		var entry: Dictionary = _tabs[k]
		entry["page"].visible = (k == name)
		entry["btn"].button_pressed = (k == name)


func set_status(text: String) -> void:
	_status.text = text


func _make_teleport_page() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var hint := Label.new()
	hint.text = "Coordinates (x y z) or paste a /tp line"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)

	var row := HBoxContainer.new()
	var x_edit := LineEdit.new()
	x_edit.placeholder_text = "X"
	x_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var y_edit := LineEdit.new()
	y_edit.placeholder_text = "Y"
	y_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var z_edit := LineEdit.new()
	z_edit.placeholder_text = "Z"
	z_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(x_edit)
	row.add_child(y_edit)
	row.add_child(z_edit)
	box.add_child(row)

	var free := LineEdit.new()
	free.placeholder_text = "/tp 0 0 0   or   10.5 2  -30"
	free.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(free)

	var actions := HBoxContainer.new()
	var go := Button.new()
	go.text = "Teleport"
	go.pressed.connect(func():
		var msg := ""
		if free.text.strip_edges() != "":
			msg = host.mod_teleport().teleport_from_text(free.text)
		elif x_edit.text.is_valid_float() and y_edit.text.is_valid_float() and z_edit.text.is_valid_float():
			msg = host.mod_teleport().teleport_xyz(
				x_edit.text.to_float(), y_edit.text.to_float(), z_edit.text.to_float()
			)
		else:
			msg = "Enter coordinates first."
		set_status(msg)
	)
	var clip := Button.new()
	clip.text = "From clipboard"
	clip.pressed.connect(func():
		set_status(host.mod_teleport().clipboard_teleport())
	)
	var back := Button.new()
	back.text = "Back (F10)"
	back.pressed.connect(func():
		set_status(host.mod_teleport().go_back())
	)
	var here := Button.new()
	here.text = "Copy here"
	here.pressed.connect(func():
		var p: Vector3 = host.mod_teleport().current_position()
		var line := "/tp %s %s %s" % [p.x, p.y, p.z]
		DisplayServer.clipboard_set(line)
		x_edit.text = str(p.x)
		y_edit.text = str(p.y)
		z_edit.text = str(p.z)
		set_status("Copied: " + line)
	)
	var mark := Button.new()
	mark.text = "Bookmark"
	mark.pressed.connect(func():
		host.mod_teleport().bookmark_here()
		set_status("Bookmarked current position.")
	)
	actions.add_child(go)
	actions.add_child(clip)
	actions.add_child(back)
	actions.add_child(here)
	actions.add_child(mark)
	box.add_child(actions)

	var pos_lbl := Label.new()
	pos_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(pos_lbl)
	var refresh := Button.new()
	refresh.text = "Refresh position"
	refresh.pressed.connect(func():
		var p: Vector3 = host.mod_teleport().current_position()
		pos_lbl.text = "Player @ %s" % str(p)
	)
	box.add_child(refresh)
	return box


func _make_economy_page() -> Control:
	var box := VBoxContainer.new()
	var hint := Label.new()
	hint.text = "Grants cash to player. Verify with Debug if nothing changes."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)

	var amount := LineEdit.new()
	amount.placeholder_text = "Amount"
	amount.text = "10000"
	box.add_child(amount)

	var row := HBoxContainer.new()
	for preset in [1000, 10000, 100000, 1000000]:
		var b := Button.new()
		b.text = "+%s" % _fmt(preset)
		b.pressed.connect(func():
			amount.text = str(preset)
			set_status(host.mod_economy().grant(preset))
		)
		row.add_child(b)
	box.add_child(row)

	var grant := Button.new()
	grant.text = "Grant amount"
	grant.pressed.connect(func():
		if not amount.text.is_valid_int():
			set_status("Enter a whole number.")
			return
		set_status(host.mod_economy().grant(amount.text.to_int()))
	)
	box.add_child(grant)

	var probe := Button.new()
	probe.text = "Probe money-related nodes"
	probe.pressed.connect(func():
		set_status("See Debug log.")
		host.mod_debug().probe_money_fields()
		show_tab("Debug")
	)
	box.add_child(probe)
	return box


func _make_debug_page() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var tools := HBoxContainer.new()
	var b_root := Button.new()
	b_root.text = "Root children"
	b_root.pressed.connect(func():
		_set_debug_out(host.mod_debug().dump_root_children())
	)
	var b_engine := Button.new()
	b_engine.text = "Engine info"
	b_engine.pressed.connect(func():
		_set_debug_out(host.mod_debug().engine_info())
	)
	var b_player := Button.new()
	b_player.text = "Find player"
	b_player.pressed.connect(func():
		_set_debug_out(host.mod_debug().find_nodes_matching("player"))
	)
	var b_money := Button.new()
	b_money.text = "Find money"
	b_money.pressed.connect(func():
		_set_debug_out(host.mod_debug().probe_money_fields())
	)
	tools.add_child(b_root)
	tools.add_child(b_engine)
	tools.add_child(b_player)
	tools.add_child(b_money)
	box.add_child(tools)

	var search_row := HBoxContainer.new()
	var search := LineEdit.new()
	search.placeholder_text = "Node name contains…"
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sbtn := Button.new()
	sbtn.text = "Search"
	sbtn.pressed.connect(func():
		_set_debug_out(host.mod_debug().find_nodes_matching(search.text))
	)
	search_row.add_child(search)
	search_row.add_child(sbtn)
	box.add_child(search_row)

	var prop_row := HBoxContainer.new()
	var path_edit := LineEdit.new()
	path_edit.placeholder_text = "Node path for property dump"
	path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pbtn := Button.new()
	pbtn.text = "Dump props"
	pbtn.pressed.connect(func():
		_set_debug_out(host.mod_debug().dump_properties(path_edit.text))
	)
	prop_row.add_child(path_edit)
	prop_row.add_child(pbtn)
	box.add_child(prop_row)

	var call_row := HBoxContainer.new()
	var call_path := LineEdit.new()
	call_path.placeholder_text = "Node path"
	call_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var call_method := LineEdit.new()
	call_method.placeholder_text = "method_name"
	call_method.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cbtn := Button.new()
	cbtn.text = "Call()"
	cbtn.pressed.connect(func():
		_set_debug_out(host.mod_debug().call_test(call_path.text, call_method.text, []))
	)
	call_row.add_child(call_path)
	call_row.add_child(call_method)
	call_row.add_child(cbtn)
	box.add_child(call_row)

	var out := TextEdit.new()
	out.editable = false
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	out.custom_minimum_size = Vector2(0, 180)
	out.name = "DebugOut"
	box.add_child(out)
	return box


func _set_debug_out(text: String) -> void:
	var page: Control = _tabs["Debug"]["page"]
	var out := page.get_node_or_null("DebugOut")
	if out:
		out.text = text
	set_status("Debug updated.")


func _make_loader_page() -> Control:
	var box := VBoxContainer.new()
	var title := Label.new()
	title.text = "Cipher Loader"
	box.add_child(title)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = "Cipher hosts modules from res://CrypticTM/modules/. Core ships Teleport, Economy, and Debug. Drop additional *.gd module scripts that implement module_id() + on_register(host); they will be picked up on the next load once registered in cipher_core."
	box.add_child(body)

	var list := Label.new()
	list.name = "ModList"
	list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(list)

	var refresh := Button.new()
	refresh.text = "Refresh module list"
	refresh.pressed.connect(func():
		var ids: PackedStringArray = PackedStringArray()
		for id in host.list_modules():
			ids.append("- " + id)
		list.text = "Registered:\n" + "\n".join(ids)
		set_status("Module list refreshed.")
	)
	box.add_child(refresh)

	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "Still in development. Public source later. PRs (when open) must stay under the 15% AI-assist guideline — see docs/STATUS.md."
	box.add_child(note)
	return box


func _fmt(n: int) -> String:
	if n >= 1000000:
		return "%sM" % str(n / 1000000)
	if n >= 1000:
		return "%sK" % str(n / 1000)
	return str(n)
