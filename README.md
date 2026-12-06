# Cipher by CrypticTM

Modular HOOD toolkit (Godot 4.7 `override.cfg` autoload).

**Version:** 0.2.1

## Install

1. Steam -> HOOD -> Manage -> **Browse local files**
2. Copy **`override.cfg`** and the **`CrypticTM`** folder next to `HOOD.exe`
3. If `override.cfg` already exists, only add under `[autoload]`:

```ini
CrypticCipher="*res://CrypticTM/cipher_core.gd"
```

4. Launch HOOD, **load into the city**, press **F8**

### Keys
| Key / Action |

| **F8** Toggle Cipher UI |
| **F7**  Clipboard teleport / open Teleport |
| **F10**  Back to previous position |
| **F6**  Mods loaded list |
| **Esc**  Close UI |

### You can check if it loaded in the games log.
`%APPDATA%\Godot\app_userdata\HOOD\logs\godot.log` - search `[Cipher]`.

## What's in 0.2.1
- **Teleport**  XYZ, `/tp` lines
- **Economy** cash grant to player node
- **Visual** engine collisions, player/NPC hitboxes (rate-limited), look ray, velocity line
- **Inventory**  read-only dump, look storage
- **Debug**  root dump, search, property dump
- **Modder** autoloads, groups, classes, time scale, call method
- **Theme**  switchable palette for the menu
- **Loader**  modules + mod folder sizes
- **Credits**  attribution & status

## Not in 0.2.1
- Builder / object spawn


## Uninstall
Delete `CrypticTM/` and the `CrypticCipher=` line (or whole `override.cfg`).

MIT, see LICENSE. Not affiliated with AOZ / HOOD.
