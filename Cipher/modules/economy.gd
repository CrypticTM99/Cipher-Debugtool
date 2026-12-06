extends RefCounted
## Cipher economy

const MODULE_ID := "economy"

var host: Node
var last_hits: Array = []


func module_id() -> String:
	return MODULE_ID


func on_register(h: Node) -> void:
	host = h
	host.log_line("module economy online")


func grant(amount: int) -> String:
	if amount == 0:
		return "Amount is zero."
	var hits: Array = []
	var tree := host.get_tree()
	if tree == null:
		return "No scene tree."

	var p = tree.get_first_node_in_group(&"local_player")
	if p != null:
		_try_obj(p, amount, hits)

	for path in [
		"/root/PlayerData", "/root/Game", "/root/GameState", "/root/Global",
		"/root/Save", "/root/Economy", "/root/Inventory", "/root/Net",
		"/root/UIManager", "/root/Heists"
	]:
		var n = host.get_node_or_null(NodePath(path))
		if n:
			_try_obj(n, amount, hits)

	for c in tree.root.get_children():
		_try_obj(c, amount, hits)

	last_hits = hits
	if hits.is_empty():
		host.log_line("economy: no field matched for +%d" % amount)
		return "No money field matched. Open Debug → Probe money."
	host.log_line("economy +%d via %s" % [amount, ", ".join(hits)])
	return "Granted +%d via: %s" % [amount, ", ".join(hits)]


func _try_obj(obj: Object, amount: int, hits: Array) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	var label := str(obj)
	if obj is Node:
		label = (obj as Node).name
	for key in ["money", "cash", "cash_money", "player_money", "balance", "funds", "dollars", "wallet"]:
		if key in obj:
			var cur = obj.get(key)
			if typeof(cur) == TYPE_INT or typeof(cur) == TYPE_FLOAT:
				obj.set(key, cur + amount)
				hits.append("%s.%s" % [label, key])
	for m in ["add_money", "add_cash", "give_money", "grant_money", "modify_money"]:
		if obj.has_method(m):
			obj.call(m, amount)
			hits.append("%s.%s(+)" % [label, m])
