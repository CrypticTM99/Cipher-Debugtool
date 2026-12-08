# Contributing to Cipher (CrypticTM)

## Ground rules

1. **Human ownership first.** PRs with more than ~15% AI-assisted bulk generation will be closed. Light autocomplete is fine; pasting whole features from a model is not.
2. **MIT only.** Do not contribute code you cannot licence under MIT.
3. **No game redistribution.** Never include `HOOD.pck`, executables, or assets from the commercial game.
4. **Stability over cleverness.** Prefer probes that fail safely and log clearly.

## Module layout

```
CrypticTM/
  cipher_core.gd      # host / autoload
  cipher.cfg          # keys + toggles
  ui/                 # panel scenes/scripts
  modules/            # feature modules
  data/               # optional place lists, bookmarks
```

New modules should:

- `extends RefCounted` or `Node` as appropriate
- expose `module_id() -> String`
- expose `on_register(host: Node) -> void`
- avoid hard crashes if HOOD renames nodes

## Testing

1. Install against a disposable HOOD save.
2. Confirm `[Cipher]` lines in `godot.log`.
3. Verify F8 UI, teleport, and economy paths without breaking the pause menu.
