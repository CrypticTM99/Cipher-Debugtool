extends Node
## Cipher entry for HOOD Mod Loader (mod.json -> entry: "main.gd").
## Boots the same cipher_core host used under Mod Loader / Workshop.

const CORE := "cipher_core.gd"

var _core: Node


func _mod_init(_hood, manifest: Dictionary) -> void:
	_boot()
	print("[Cipher] modloader entry ok id=%s v%s" % [manifest.get("id", "?"), manifest.get("version", "?")])


func _ready() -> void:
	# Classic autoload may already be cipher_core; when we ARE the entry, boot core as child.
	if get_script() and (get_script() as Script).resource_path.ends_with("main.gd"):
		if _core == null:
			_boot()


func _boot() -> void:
	if _core != null and is_instance_valid(_core):
		return
	var base := (get_script() as Script).resource_path.get_base_dir()
	var path := base.path_join(CORE)
	if not ResourceLoader.exists(path):
		push_error("[Cipher] missing " + path)
		return
	var scr = load(path)
	if scr == null or not scr.can_instantiate():
		push_error("[Cipher] cannot instance cipher_core")
		return
	_core = scr.new()
	_core.name = "CrypticCipher"
	add_child(_core)
