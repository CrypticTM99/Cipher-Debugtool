# Cipher - v0.2.3

Short list of what changed. No fluff.

## Fixes
- GDScript parse error on theme buttons
- Economy grants apply once and check player inv and bank
- Player hitbox uses CollisionShape3D
- Ghost placement no longer respawns every frame

## New / better
- Builder search filters: **3D / 2D / class / all** with tags in the list
- 2D hits are inspect-only (path for Debug); 3D can place
- Builder object limit **20**
- **Save map / Load map** -> `cipher_maps/<name>.json` next to HOOD.exe (and under user://)
- **Profiler** toggle — left-side overlay, FPS + mod list snapshot
- **Self-test** on Debug/Modder
- HOOD **UITheme** / **JuicyWindow** 
- **mod.json + main.gd** so it runs under workshop

## What to expect
- First boot: log should say `0.2.3 READY` or `[Cipher] entry ok` (loader)
- Map load only restores objects if the original source nodes are still in the session
- Profiler is a simple overlay, not a full engine profiler
- Money / inventory still depend on HOOD field names for your build

## Install (pick one)
1 **Steam Workshop** subscribe to the mod, and it will be in `HOOD/mods/`
2. **HOOD Mod Loader:** drop the `Cipher` folder into `HOOD/mods/`
3. **Classic:** `override.cfg` + `CrypticTM/` next to `HOOD.exe`

## Guides (WIP)
- Additional guides will be added over time, covering the mod's core functionality, its underlying structure, and what does what.
- A dedicated guide for builder.gd, explaining its functionality and how the builder system works.
- Instructions for anyone who wants to create and use their own custom tabs into the mod.
- A Map Load guide covering how the map save/loading system works.
