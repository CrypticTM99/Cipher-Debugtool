extends RefCounted
## Cipher economy — grant exact amount once, verify readback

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
	var tree := host.get_tree()
	if tree == null:
		return "No scene tree."

	# Priority targets — stop at first verified success so we don't multi-apply
	var targets: Array = []
	var p = tree.get_first_node_in_group(&"local_player")
	if p != null:
		targets.append(p)
		_collect_nested_money_holders(p, targets, 0)
	for path in [
		"/root/PlayerData", "/root/Game", "/root/GameState", "/root/Global",
		"/root/Save", "/root/Economy", "/root/Inventory", "/root/Net"
	]:
		var n = host.get_node_or_null(NodePath(path))
		if n != null and n not in targets:
			targets.append(n)

	var reports: PackedStringArray = PackedStringArray()
	for obj in targets:
		var r := _try_grant_once(obj, amount)
		if r != "":
			reports.append(r)
			last_hits = [r]
			host.log_line("economy grant %d OK: %s" % [amount, r])
			return "Granted +%d  (%s)" % [amount, r]

	# Last resort: root children, still one success only
	for c in tree.root.get_children():
		if c in targets:
			continue
		var r2 := _try_grant_once(c, amount)
		if r2 != "":
			last_hits = [r2]
			host.log_line("economy grant %d OK: %s" % [amount, r2])
			return "Granted +%d  (%s)" % [amount, r2]

	host.log_line("economy: no verified money field for +%d" % amount)
	return "No money field accepted +%d. Debug → Probe money and report the path." % amount


func _collect_nested_money_holders(n: Node, out: Array, depth: int) -> void:
	if depth > 4:
		return
	for c in n.get_children():
		var nm := String(c.name).to_lower()
		if "money" in nm or "cash" in nm or "wallet" in nm or "economy" in nm or "stats" in nm or "data" in nm:
			if c not in out:
				out.append(c)
		_collect_nested_money_holders(c, out, depth + 1)


func _try_grant_once(obj: Object, amount: int) -> String:
	if obj == null or not is_instance_valid(obj):
		return ""
	var label := str(obj)
	if obj is Node:
		label = "%s:%s" % [(obj as Node).name, (obj as Node).get_path()]

	# Methods first — games often route UI through these
	for m in ["add_money", "add_cash", "give_money", "grant_money", "modify_money", "change_money"]:
		if obj.has_method(m):
			var before = _read_money(obj)
			obj.call(m, amount)
			var after = _read_money(obj)
			if before != null and after != null and int(after) == int(before) + amount:
				return "%s.%s(+%d) %s→%s" % [label, m, amount, str(before), str(after)]
			if before == null:
				# method exists; trust single call
				return "%s.%s(+%d)" % [label, m, amount]

	# Properties — set exactly cur+amount and verify
	for key in [
		"money", "cash", "cash_money", "player_money", "balance", "funds",
		"dollars", "wallet", "soft_currency", "currency", "bank_money"
	]:
		if key in obj:
			var cur = obj.get(key)
			if typeof(cur) == TYPE_INT or typeof(cur) == TYPE_FLOAT:
				var want = int(cur) + amount
				obj.set(key, want)
				var got = obj.get(key)
				if int(got) == want:
					return "%s.%s %s→%s" % [label, key, str(cur), str(got)]
				# some games clamp or use setter that needs float
				obj.set(key, float(want))
				got = obj.get(key)
				if int(got) == want:
					return "%s.%s %s→%s" % [label, key, str(cur), str(got)]
	return ""


func _read_money(obj: Object):
	if obj == null:
		return null
	for key in ["money", "cash", "cash_money", "player_money", "balance", "funds", "dollars", "wallet"]:
		if key in obj:
			var cur = obj.get(key)
			if typeof(cur) == TYPE_INT or typeof(cur) == TYPE_FLOAT:
				return cur
	return null


func read_balance() -> String:
	var tree := host.get_tree()
	if tree == null:
		return "No tree."
	var lines: PackedStringArray = PackedStringArray()
	var p = tree.get_first_node_in_group(&"local_player")
	if p:
		for key in ["money", "cash", "cash_money", "player_money", "balance", "funds", "wallet"]:
			if key in p:
				lines.append("player.%s = %s" % [key, str(p.get(key))])
	for path in ["/root/PlayerData", "/root/Game", "/root/Global", "/root/Economy"]:
		var n = host.get_node_or_null(NodePath(path))
		if n == null:
			continue
		for key in ["money", "cash", "balance", "funds", "wallet"]:
			if key in n:
				lines.append("%s.%s = %s" % [path, key, str(n.get(key))])
	if lines.is_empty():
		return "No balance fields found."
	return "\n".join(lines)
