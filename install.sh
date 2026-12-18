#!/usr/bin/env bash
# PRAL installer — applies the lean patch over an installed PokeEssentialsAccess (mkxp-z game folder).
#
#   ./install.sh <game folder>     apply (or set PRAL_GAME)
#   ./install.sh --revert <folder> put the shipped files back
#   ./install.sh --check <folder>  report what is applied, change nothing
#   ./install.sh --force <folder>  apply even when the game has no blindstep (not advised)
#   ./install.sh --help            show this text
#
# Idempotent: re-running after a PokeAccess update re-applies the patch. The .full copies are made once and are
# what --revert restores.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
MODE="install"
FORCE=0
usage() {
  printf 'usage: %s [--check|--revert|--force] <game folder>\n' "$0"
  printf 'the game folder can also be set with the PRAL_GAME variable.\n'
}
case "${1:-}" in
  --help|-h) usage; exit 0 ;;
  --revert) MODE="revert"; shift ;;
  --check)  MODE="check";  shift ;;
  --force)  FORCE=1;        shift ;;
esac
GAME="${1:-${PRAL_GAME:-}}"
if [ -z "$GAME" ]; then
  usage >&2
  printf 'error: give the folder where the game is installed.\n' >&2
  exit 1
fi
ACC="$GAME/accessibility"

say() { printf '%s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

[ -d "$ACC" ] || die "no accessibility/ in $GAME — install PokeEssentialsAccess first (launcher: install \"$GAME\")"
[ -f "$ACC/core/manifest.rb" ] || die "$ACC/core/manifest.rb missing"

# This patch removes the mod's voice and its duplicated footsteps. That only makes sense on a game that already
# speaks: on a plain Essentials fangame it would leave a silent accessibility mod, which is worse than the mod.
if [ "$MODE" = "install" ] && [ "$FORCE" != 1 ]; then
  if [ ! -f "$GAME/Scripts/Reborn/Blindstep.rb" ] && [ ! -f "$GAME/Scripts/TextToSpeech.rb" ]; then
    die "$GAME has no Reborn blindstep (Scripts/Reborn/Blindstep.rb).
       PRAL deletes PokeAccess's speech because Reborn speaks by itself; on another Essentials game that would
       leave you with no voice at all. Use PokeEssentialsAccess unpatched there.
       If you know what you are doing: ./install.sh --force \"$GAME\""
  fi
fi

# One backup per apply, in the repo, never inside the game folder.
BK="$HERE/backup/$(date +%Y%m%d-%H%M%S)-$MODE"
mkdir -p "$BK/core" "$BK/game" "$BK/common" "$BK/data"

# The shipped copies, kept once beside the file they replace.
once() { [ -f "$1.full" ] || cp "$1" "$1.full"; }

apply_file() { # src dst
  local src="$1" dst="$2"
  [ -f "$src" ] || die "patch file missing: $src"
  cp "$src" "$dst" || die "could not write $dst"
}

case "$MODE" in
  check)
    say "game:        $GAME"
    grep -q "PRAL" "$ACC/core/manifest.rb" 2>/dev/null && say "core manifest: PRAL" || say "core manifest: shipped"
    grep -q "PRAL" "$ACC/game/manifest.rb" 2>/dev/null && say "game manifest: PRAL" || say "game manifest: shipped"
    grep -q "backend=blindstep" "$ACC/core/speech/backend.rb" 2>/dev/null && say "speech backend: blindstep" || say "speech backend: prism"
    [ -f "$ACC/core/nav/pral_compat.rb" ] && say "compat layer: present" || say "compat layer: absent"
    [ -f "$ACC/core/nav/pral_autowalk.rb" ] && say "auto-walk layer: present" || say "auto-walk layer: absent"
    grep -q '^auto_walk=true' "$ACC/data/settings.ini" 2>/dev/null && say "auto-walk: on (route key walks to the target)" || say "auto-walk: off (route key says the way; F6 row Auto-walk)"
    [ -f "$ACC/core/menus/pral_settings.rb" ] && say "settings rows: pruned" || say "settings rows: shipped (all shown)"
    grep -q '^sound_extra=true' "$ACC/data/settings.ini" 2>/dev/null && say "extra sounds: on" || say "extra sounds: off (guide and exits only)"
    grep -q '^ *puzzles/' "$ACC/game/manifest.rb" && say "puzzle modules: loaded" || say "puzzle modules: not loaded (lean)"
    [ -f "$ACC/common/rv_common/own_voice_rv.rb" ] && say "rv_common: installed" || say "rv_common: MISSING (run launcher update)"
    grep -q "boot_timing" "$ACC/boot.rb" 2>/dev/null && say "boot loader: PRAL (timed, plain eval)" || say "boot loader: shipped"
    exit 0
    ;;
  revert)
    say "reverting in $GAME"
    for pair in "boot.rb" "core/speech/backend.rb" "core/dialogue/dialogue.rb" "core/manifest.rb" "game/manifest.rb" "common/rv_common/manifest.rb"; do
      if [ -f "$ACC/$pair.full" ]; then
        cp "$ACC/$pair.full" "$ACC/$pair" && say "restored $pair"
      else
        say "no .full copy for $pair (left as is)"
      fi
    done
    rm -f "$ACC/core/nav/pral_compat.rb" && say "removed core/nav/pral_compat.rb"
    rm -f "$ACC/core/nav/pral_autowalk.rb" && say "removed core/nav/pral_autowalk.rb"
    say "settings.ini left as the mod last wrote it; edit keys there if you moved any."
    exit 0
    ;;
esac

command -v tasklist >/dev/null 2>&1 && tasklist 2>/dev/null | grep -qi '^Game.exe' && die "the game is running — close it first"

say "applying PRAL $(cat "$HERE/VERSION") to $GAME"
cp "$ACC/core/manifest.rb"          "$BK/core/manifest.rb"
cp "$ACC/game/manifest.rb"          "$BK/game/manifest.rb"
cp "$ACC/common/rv_common/manifest.rb" "$BK/common/rv_common-manifest.rb" 2>/dev/null
cp "$ACC/core/speech/backend.rb"    "$BK/core/backend.rb"
cp "$ACC/core/dialogue/dialogue.rb" "$BK/core/dialogue.rb"
cp "$ACC/boot.rb"                   "$BK/boot.rb"
cp "$ACC/data/settings.ini"         "$BK/data/settings.ini" 2>/dev/null
say "backup: $BK"

once "$ACC/core/manifest.rb"
once "$ACC/game/manifest.rb"
once "$ACC/common/rv_common/manifest.rb"
once "$ACC/core/speech/backend.rb"
once "$ACC/core/dialogue/dialogue.rb"
once "$ACC/boot.rb"

apply_file "$HERE/lean/boot.rb"                "$ACC/boot.rb"
apply_file "$HERE/lean/core_manifest.rb"       "$ACC/core/manifest.rb"
apply_file "$HERE/lean/game_manifest.rb"       "$ACC/game/manifest.rb"
apply_file "$HERE/lean/rv_common_manifest.rb"  "$ACC/common/rv_common/manifest.rb"
apply_file "$HERE/lean/speech_backend.rb"      "$ACC/core/speech/backend.rb"
apply_file "$HERE/lean/dialogue_quiet.rb"      "$ACC/core/dialogue/dialogue.rb"
apply_file "$HERE/lean/pra_compat.rb"          "$ACC/core/nav/pral_compat.rb"
apply_file "$HERE/lean/autowalk.rb"           "$ACC/core/nav/pral_autowalk.rb"
apply_file "$HERE/lean/options_helpers.rb"     "$ACC/core/menus/pral_options.rb"
apply_file "$HERE/lean/audio_lean.rb"          "$ACC/core/sound/pral_audio.rb"
apply_file "$HERE/lean/settings_lean.rb"       "$ACC/core/menus/pral_settings.rb"
# Lean.7 wrote a compiled-bytecode cache here; lean.8 removed it (it was slower than eval on this game's Ruby). The
# files are ours, not upstream's, so they are deleted rather than left to rot.
if [ -d "$ACC/data/iseq_cache" ]; then
  rm -rf "$ACC/data/iseq_cache"
  say "removed data/iseq_cache (lean.7 bytecode cache, slower than eval)"
fi
# The 0.7.5 errors are still in loader_error.txt; archive them once so the next launch starts a clean file.
ERRFILE="$ACC/data/loader_error.txt"
if [ -f "$ERRFILE" ] && [ ! -f "$ACC/data/loader_error.pre-pral.txt" ]; then
  mv "$ERRFILE" "$ACC/data/loader_error.pre-pral.txt"
  say "archived the 0.7.5 loader errors to data/loader_error.pre-pral.txt"
fi

say "patched: core speech (blindstep), dialogue (silent), 3 manifests, options helpers, compat layer, auto-walk, quiet audio, pruned settings"
say "cut: the mod's menu readers, battle readers, speech leftovers (turbo announcement, zone banner, menu help)"
say "auto-walk: F6 -> Pathfinder -> Auto-walk (off by default). On: the route key walks to the selected target on foot; press it again to stop"
say "speech: one line, one voice — a line the other voice said within 1.5 s is dropped (nodouble_dropped in pral_check.txt)"
say "      every line sent to the voice is in data/speech_log.txt (last 500; said or DROPped), for a silent menu"
say "cut: 111 per-map puzzle modules (430 KB of Ruby parsed at startup); list kept in lean/game_puzzle_modules.txt"
say "boot: timed per file plus the exe->mod launch split (data/boot_timing.txt); plain eval, no bytecode cache"
say "      one line per launch is kept in data/launch_history.txt (last 40), so two starts can be compared"

# Settings: beacons on, PRA-ish keys where the mod has the action, and the new map-name switch once.
SET="$ACC/data/settings.ini"
if [ -f "$SET" ]; then
  tmp="$SET.pral.tmp"
  tr -d '\r' < "$SET" > "$tmp"
  put() { # key value
    if grep -q "^$1=" "$tmp"; then
      sed -i "s|^$1=.*|$1=$2|" "$tmp"
    else
      printf '%s=%s\n' "$1" "$2" >> "$tmp"
    fi
  }
  put sound_nav    full
  put key_route    80     # P   — PRA says the route with P (mod default was I)
  # F6, not F7: Reborn's own Controls screen binds F7 to Mute/Unmute, so a settings key on F7 silenced the game
  # every time the menu was opened. F6 is unused by Reborn and free in the mod's remap (which reserves
  # F1/F2/F8/F9/F10/F12). The rows for the silenced sound families and the narration are hidden, so their keys
  # are no longer written here either; the values keep their defaults.
  put key_config   117    # F6
  # The map-name announcement is new in lean.4: written once with its default, then left to the player (the F6
  # row, or this line) — a reinstall must not switch a name they turned off back on.
  grep -q '^say_map_name=' "$tmp" || printf 'say_map_name=true\n' >> "$tmp"
  # Lean.13: one master switch over the sonar, off by default. Written once for the same reason — a reinstall must
  # not bring the extra beeps back to a player who turned them off.
  grep -q '^sound_extra=' "$tmp" || printf 'sound_extra=false\n' >> "$tmp"
  mv "$tmp" "$SET"
  say "settings: sound_nav=full (once), route=P, config=F6, map name on, extra sounds off (sound_extra)"
else
  say "settings.ini not found — the mod will create it on first run with its defaults"
fi

say ""
say "done. Next: start the game, then check"
say "  $ACC/data/loader_error.txt   (must not name OwnVoiceRV, FightRV, or 'modo emergencia')"
say "  $ACC/data/hook_loaded.txt    (last line should read backend=blindstep)"
say "  $ACC/data/pral_check.txt     (written on the next launch: modules, backend, compat state)"
say "  $ACC/data/boot_timing.txt    (launch: engine init / Reborn scripts / this patch, then per-file load times)"
say "  $ACC/data/launch_history.txt (the same split, one line per launch, last 40)"
say "  $ACC/data/pral_timing.txt    (frames, slowest frames, and per-map worst frame)"
