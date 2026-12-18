# Changelog

All versions are **0.9.5-lean.N**, built for PokeEssentialsAccess 0.9.5 and Pokémon Reborn 19.5.

## 0.9.5-lean.17

- Fixed the `U` and `P` keys: auto-walk called `PokeAccess::Keys.enabled?`, but the method is `Keys.enabled`.
  The error was rescued as `false` every frame, so the key poll and the route-key interception were skipped.
- Tested in play: `U` turns auto-walk on and off with a spoken state, and `P` starts and stops the walk.

## 0.9.5-lean.14 to lean.16

- Added auto-walk (`core/nav/pral_autowalk.rb`), written from scratch against PokeAccess's MIT code. It replays
  the router's walking plan tile by tile through Reborn's own `move_down/left/right/up`, keeps the player on the
  track, replans after a warp landing, pauses for messages, battles, menus, the interpreter and the free camera,
  stops on a map or target change, and speaks the arrived line or "Auto-walk stopped. The way is blocked."
- Added the `U` key and the **Auto-walk** settings row (F6 → Pathfinder, default off).
- Fixed `FrozenError: can't modify frozen Hash` by building a merged frozen copy of the defaults instead of
  writing into `Config::KEY_DEFAULTS`.

## 0.9.5-lean.13

- Added the **Extra sounds** master switch (`sound_extra`, off by default). When off, the sonar, water, wind and
  radar families are silent and only the guide, edge exits, puzzle grid and minigame sound. When on, each family
  keeps its own switch and volume.

## 0.9.5-lean.12

- `speech_log.txt`: the last 500 lines sent to the voice, with time, side (`mod` or `game`), `cut` or `add`,
  `said` or `DROP`, then the words. A `DROP` line was stopped as a second copy.

## 0.9.5-lean.11

- `NoDoubleLine` in `core/speech/backend.rb`: both voices end in `TextToSpeech#enqueue`, so a line the other voice
  said word for word in the last 1.5 s is dropped there. A repeat from the same voice is never dropped.
- The count is written to `pral_check.txt` as `nodouble_dropped`.

## 0.9.5-lean.10

- Kept one line per launch in `data/launch_history.txt` (last 40), so launches can be compared.
- Dropped `credits` from the profile manifest: it only overrode `PokeAccess::Credits#raw_lines`, a module the
  lean load never loads.

## 0.9.5-lean.9

- Added the `launch:` block to `data/boot_timing.txt`. It splits the wall clock from the exe starting to the mod
  being loaded into `exe_to_preload_ms` (engine init), `preload_to_mod_ms` (Reborn's scripts), `mod_load_ms`
  (this patch), and `frames_waited` / `frame_cost_us` for the preload wrapper.
- The block cleared the wrapper as a suspect: `frames_waited=2` and `frame_cost_us=89` (0 ms over the wait).

## 0.9.5-lean.8

- Removed the compiled-bytecode cache from lean.7. The game runs `ruby=3.1.3 prism=true`, where compiling cost
  more than parsing: the cache took 14 s for the same 166 files that eval loads in about 2 s. `install.sh`
  deletes the old `data/iseq_cache/`.

## 0.9.5-lean.7

- Compiled files with `RubyVM::InstructionSequence` and cached the binary. Later removed in lean.8.

## 0.9.5-lean.6

- Dropped the 111 per-map puzzle modules from the profile manifest: 430 KB of Ruby, 18% of everything the mod
  parses at start-up. The generic assist (`core/puzzles`) stays loaded. The full list is kept in
  `lean/game_puzzle_modules.txt` so it can be pasted back.

## 0.9.5-lean.5

- Dropped `field/turbo` (it only announced speed changes) and `field/location_banner` (a hook nothing in this
  profile registers).

## 0.9.5-lean.4

- Added `say_map_name` (default on): entering a map says its name, and the F6 row turns that one line off.
  Caches, targets and later hints still run.

## 0.9.5-lean.1 to lean.3

- Replaced prism with a bridge to Reborn's `$tts` and silenced dialogue, menu, battle and field readers. The
  router, locator, guides, summary readers, puzzle assist and PA3D beacons remain.
- Added `core/nav/pral_compat.rb` for O/I filter cycling and F5 refresh, and repaired the `CommandHelp` stand-in
  and `puzzles/auto` load order.
- Added `core/menus/pral_options.rb` and `core/menus/pral_settings.rb` (pruned settings rows), and
  `core/sound/pral_audio.rb` (drops duplicated one-shot cues; reports the mod's bump as inaudible so Reborn's
  is not muted).
- Fixed the duplicated map name and region-map square lines.
- Moved the settings key to F6. F7 is Reborn's own Mute/Unmute, so opening the settings menu there muted the
  game.

## Startup and timing notes

Measured start-up is recorded in `data/boot_timing.txt` and `data/pral_timing.txt`.

- First measured launch: **26.6 s** engine init, **6.0 s** Reborn's own scripts, **4.4 s** this patch.
- A later launch: **22.9 s** engine init, **8.4 s** Reborn's scripts, **0.8 s** this patch.
- Most of the wait is before any mod code runs. Disk speed, antivirus scanning and free memory affect it more
  than PRAL does. A Defender exclusion for the game folder was the one outside change that helped in testing.

## Known limitations

See the end of `README.md`.
