# Cipher v0.2.2 -> v0.2.3

## Fixes
- GDScript parse error on themes
- Economy grants apply once and check player inv + bank
- Player hitbox uses the CollisionShape3D
- Ghost placement no longer respawns every frame
- **Mod Guard / Workshop:** removed OS.get_executable_path and override.cfg reads/writes so the static scanner no longer blocks the mod
- Map save/load is **user://cipher_maps only** (no game-folder writes)
- Loader tab reports HoodModLoader + Cipher modules only

## New / better
- Builder search filters: 3D / 2D / class / all
- 2D hits inspect-only; 3D can place
- Builder object limit 20
- Save map / Load map under user://cipher_maps
- Loader tab + Profiler toggle (WIP)
- Self-test on Debug
- HOOD UITheme / JuicyWindow shell when exposed
- mod.json + main.gd for HOOD Mod Loader / Steam Workshop
- permissions declared for user filesystem

## Expect
- First boot: log says `0.2.3 READY` or `[Cipher] modloader entry ok`
- Map load restores objects only if source nodes are still in the streamed world
- Profiler is a simple overlay (full profiler later)

## Install
Drop the `Cipher` folder into `HOOD/mods/` or subscribe on Workshop.
