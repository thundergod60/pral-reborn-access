# PRAL — Pokémon Reborn Access: Lean

**Version 0.9.5-lean.17.**

PRAL is an unofficial, Reborn-only patch for
[PokeEssentialsAccess](https://github.com/tiflojuegos-com/PokeEssentialsAccess) (version 0.9.5).

PokeEssentialsAccess speaks every menu, message and battle line through prism. Pokémon Reborn already speaks
through its own **blindstep** mode. On Reborn, both voices read the same line. PRAL keeps the part Reborn lacks —
the warp-aware pathfinder, the locator and guides, the 3D beacons and auto-walk — and lets Reborn's blindstep do
the talking.

Not affiliated with tiflojuegos-com, the Pokémon Reborn team, or pkreborn-access. See `NOTICE` and `LICENSE` for
credits and third-party licences.

---

## Requirements

- Pokémon Reborn **19.5** with mkxp-z.
- [PokeEssentialsAccess](https://github.com/tiflojuegos-com/PokeEssentialsAccess) **0.9.5** installed in the game
  folder, including `accessibility/common/rv_common/`.
- Blindstep enabled. It is on by default in 19.5, and its settings are the first pause-menu entry.
- Git Bash (or another Bash) on Windows to run the installer.

PRAL removes the mod's speech and duplicated sounds because Reborn speaks and plays them itself. On another
Essentials game it would leave a silent accessibility mod. `install.sh` therefore checks for Reborn's blindstep and
stops on any other game. Use unpatched PokeEssentialsAccess there.

## Install

Run from this folder. Give the game folder, where `Game.exe` and `accessibility/` are:

```bash
./install.sh "/path/to/Reborn-19.5.0-windows"
```

You can also set `PRAL_GAME="/path/to/Reborn-19.5.0-windows"` and run `./install.sh`.

The installer:

1. Copies the upstream files into `backup/<timestamp>/`.
2. Keeps a `*.full` copy of each replaced file beside it, once.
3. Applies the PRAL files under `lean/`.
4. Sets `sound_nav=full`, `key_route=80` (P), `key_config=117` (F6), `say_map_name=true` and `sound_extra=false`
   once. A reinstall does not turn back on a switch you turned off.
5. Archives an old `loader_error.txt` to `loader_error.pre-pral.txt`.

```bash
./install.sh --check  "/path/to/Reborn"   # report what is applied, change nothing
./install.sh --revert "/path/to/Reborn"   # restore the shipped files
./install.sh --force  "/path/to/Reborn"   # apply even without blindstep (not advised)
```

Close the game before you run `install.sh`. After a PokeEssentialsAccess update, run `install.sh` again: updates
overwrite patched files.

## Keys

| Key | Action |
|---|---|
| `J` / `L` | Previous / next target |
| `K` | Where you are / current target |
| **`P`** | Route to the selected target *(was `I`)*. With auto-walk on, it walks there; press again to stop |
| **`U`** | Turn auto-walk on or off; says the new state *(new; rebindable in F6 → Bind keys)* |
| **`O` / `I`** | Cycle event filters *(new)* |
| **`F5`** | Rebuild the target list *(new)* |
| **`F6`** | Settings menu *(was `O`; not `F7`, which is Reborn's Mute/Unmute)* |
| `M` | Coordinates of the target |
| `T` | Info key (focused move, item, Pokémon, trainer) |
| `H` | HP key in battle |
| `G` | Field key |
| `Shift+I` / `Ctrl+I` | Cane guide / step-by-step guide |
| `Ctrl+K` | Rename or hide an event |
| `Ctrl+G` | Place a marker |

## Auto-walk

Press **`U`** at any time. PRAL says **"Auto-walk on. Press the route key to walk."** or **"Auto-walk off."**,
saves the choice, and stops a running walk. The same switch is the **Auto-walk** row in F6 → Pathfinder and
`auto_walk=` in `settings.ini`.

With auto-walk on, press **`P`**:

- The player walks to the selected target on foot, using Reborn's own movement calls.
- It only walks a plain walking route. Surf, puzzle moves, assisted steps and no-route plans are spoken as before.
- It pauses for messages, battles, menus, the interpreter and the free camera.
- Wild encounters stay on. A battle pauses the walk until the battle ends.
- It stops silently if the map or the selected target changes.
- It says the arrived line on arrival. After repeated stalls it says **"Auto-walk stopped. The way is blocked."**
- Press `P` again to stop, or `U` to turn auto-walk off.

`U` is free in Reborn and in the mod. Rebind it in F6 → Bind keys (**Auto-walk on/off**).

## What PRAL changes

| File | Change |
|---|---|
| `core/speech/backend.rb` | prism replaced by a bridge to Reborn's `$tts`. Same API, one queue. A line the other voice said word for word in the last 1.5 s is dropped (`NoDoubleLine`). Every line reaching the voice is logged to `data/speech_log.txt`. |
| `core/dialogue/dialogue.rb` | Records lines for the repeat key; no longer speaks. |
| `core/manifest.rb` | Nav-only load order: engine, world, routes, sound, puzzles, summary. No menu, battle or field readers. |
| `game/manifest.rb` | Drops `own_voice`, `fight_menu`, `battle_box`, `credits` and the 111 per-map puzzle modules. |
| `common/rv_common/manifest.rb` | Keeps the data provider and world mechanics; drops the screen readers and voice relay. |
| `core/nav/pral_compat.rb` | **New.** O/I filter cycling and F5 refresh; fixes two hooks the cut left dangling. |
| `core/nav/pral_autowalk.rb` | **New.** Auto-walk, written from scratch against PokeAccess's MIT code. No GPL code is used. |
| `core/menus/pral_options.rb` | **New.** Option-row helpers without the spoken Options screen. |
| `core/menus/pral_settings.rb` | **New.** Hides settings rows for removed voices and sounds. Saved values still load. |
| `core/sound/pral_audio.rb` | **New.** Drops duplicated one-shot cues. **Extra sounds** (`sound_extra`, off by default) is the master switch for the rest. |
| `boot.rb` | Timed per file (`data/boot_timing.txt`), one `File.read` and `eval` per module, no bytecode cache. |

Nothing under the game's own `Scripts/` is touched, and nothing is deleted. Shipped files stay as `*.full`
beside the ones PRAL replaces. Full history is in `CHANGELOG.md`.

## Verify

Start the game once, then read these files under `accessibility/data/`:

- `pral_check.txt` — should show `backend=blindstep (Reborn tts)` and `compat=pral 0.9.5-lean.17 …`. Also shows
  `map_name=on|off`, `nodouble_dropped` and `loaded_ms`.
- `hook_loaded.txt` — the last line ends `backend=blindstep`, and should include
  `pral autowalk: ready`.
- `loader_error.txt` — must not name `OwnVoiceRV`, `FightRV`, `PokeAccess::Credits`,
  `import declarado pero ausente` or `PokeAccess::Data en modo emergencia`.
- `speech_log.txt` — the last 500 lines sent to the voice: time, side (`mod` or `game`), `cut` or `add`,
  `said` or `DROP`, then the words. A missing line was never asked for; a `DROP` line was stopped as a second copy.
- `launch_history.txt` — one line per launch, last 40, with the start-up split.
- `boot_timing.txt` and `pral_timing.txt` — per-file load times, slow frames and each map's worst frame.

To collect these logs for a bug report:

```bash
./report.sh "/path/to/Reborn-19.5.0-windows"
```

It copies the logs into `pral-report-<timestamp>/` and changes nothing in the game. Check the files for personal
text before you share the folder.

Quick play test: one map with warps (Mosswater Industrial), one map with many beacons, and one battle. You should
hear one voice everywhere. The guide chime and edge exits should sound. Open F6 and turn **Extra sounds** on to
hear the rest of the sonar.

For auto-walk: press `U` (it says **Auto-walk on**), pick a target on another part of the map, press `P`. The
player should walk there and say the arrived line. Press `P` again mid-walk to stop, or `U` to turn auto-walk off.

## Known limitations

- **Auto-walk only walks plain walking routes.** Water, assisted gates, puzzle moves, map exits and no-way plans
  are spoken, not walked. If it misbehaves, press `U` or turn **Auto-walk** off in F6.
- **No `ruby -c` was possible where this was built** (no Ruby on that machine). The patch files were reviewed by
  hand; the load marker catches a missing constant on the first launch.
- **The map name is optional.** `say_map_name` (F6 → Pathfinder) turns off the map-name line only. Caches,
  targets and hints still reset on a map change.
- **Double lines are compared as whole lines.** Two lines that only partly overlap are both said.
- **The settings menu only lists rows that still do something.** Volumes, tones, frequencies, ranges, the guide,
  the radar, the output mode and the puzzle earcons stay. A saved `settings.ini` with an old key still loads.
- **The per-map puzzle assist is not loaded.** Routing there uses the generic rules. Spoken puzzle answers,
  phases and reach rules are still present. The full list of removed modules is in `lean/game_puzzle_modules.txt`.
- **Trimming manifests can expose a missing dependency.** The marker file and `loader_error.txt` name it; restore
  `core/manifest.rb.full` and remove one entry from the keep-list to fix it.
- **Start-up is slower than unpatched.** Most of the wait is engine init before any mod code runs. See
  `CHANGELOG.md` for measured numbers; the patch cannot shorten engine init.
- **PRAL needs reinstalling after a PokeEssentialsAccess update**, and dies on a PokeAccess rewrite of the
  manifest shape.

## Credits

- **PokeEssentialsAccess** — tiflojuegos-com (MIT). The engine, router, world model, puzzles and audio are theirs.
- **pkreborn-access** — Lorenzo (fclorenzo). For the filter and key conventions and the earlier pathfinder. Its
  `pra-accessible-summary.rb` is GPL-3.0 and is **not** included here.
- **Malta10's accessibility modpack** — the original Reborn pathfinder.
- **The Pokémon Reborn team** — blindstep.

Pokémon and Pokémon character names are trademarks of Nintendo, Creatures Inc. and GAME FREAK inc. This project
is unofficial fan work and is not endorsed by them.
