# Prepared upstream reports (not filed)

Post these at https://github.com/tiflojuegos-com/PokeEssentialsAccess/issues if you want them fixed upstream.
Neither asks anyone to change what the mod does; they describe an install fault and a possible option.

---

## Issue 1 — `common/rv_common` is not installed for the Reborn profile (0.7.5)

**Version:** mod 0.7.5, launcher 1.3.0, installed with `install` on
`C:\Games\Reborn-19.5.0-windows` (profile "Pokemon Reborn"), game Pokémon Reborn 19.5.

**What happened:** `accessibility/game/manifest.rb` declares `:imports => %w[rv_common]`, but the install left
`accessibility/common/rv_common/` **empty** and `accessibility/data/installed.json` contains **zero** `"common/…"`
entries. The loader then logs, in `accessibility/data/loader_error.txt`:

- `import declarado pero ausente: accessibility/common/rv_common`
- `accessibility/game/own_voice.rb: NameError: uninitialized constant PokeAccess::OwnVoiceRV`
- `[diag] PokeAccess::Data en modo emergencia: ningun provider de motor registrado (datos = id crudo)`

**Why it matters:** `own_voice.rb` is the relay that mutes the game's own TTS while the mod speaks. With
`rv_common` missing, it never loads, so on Reborn every message is spoken twice — the game's `libTolk` bridge
(`Scripts/Messages.rb`, `tts(ttsText) if tts`) and the mod's prism bridge. `data_rv` (the Reborn data provider,
priority 15) is missing too, so item/species/move names come out as raw IDs, and `fight_menu.rb` raises
`NameError: FightRV` on every frame.

**Expected:** the launcher installs `accessibility/common/rv_common/` from `games/rv_common/` (24 files) for any
profile whose manifest imports it — as `docs/architecture/loading.md` describes ("`common/<name>/`, from each
shared profile `games/<name>/` that the profile imports").

**Evidence that 0.9.5 is fine:** running `update` to 0.9.5 installed the folder (24 files, 24 `common/` entries in
`installed.json`). The fault appears to be in the 0.7.5 launcher install path, not in the mod.

**Affects:** every profile importing a shared profile — Reborn, Rejuvenation and Desolation all import `rv_common`.

---

## Issue 2 (optional, feature request) — a way to hand speech to the game

**Problem:** on games whose engine already speaks (Pokémon Reborn's blindstep: `Scripts/TextToSpeech.rb` over
`libTolk.dll`), the mod's narration doubles every line, and its footstep/wall audio doubles the game's own. The
authors have said this cannot be fixed from the mod's side, because `core/` is game-agnostic and speaks by design.

**Suggestion:** a per-profile capability, beside `:imports`/`:plugins`, meaning "this game's engine owns the
voice": core readers stay unloaded for dialogue/menus, and the speech dispatcher hands lines to the game's TTS
(`tts()` / `$tts`) instead of prism. Reborn's profile would opt in; every other game is unaffected.

**Precedent:** a user-side patch for Reborn now does exactly this (voices `speak` through the game's `$tts`, keeps
the locator, guides, router and PA3D beacons, drops the readers). It works but has to re-apply after each release,
which is the usual cost of carrying a local patch.
