# PRAL Reborn profile load order (0.9.5-lean.17). Installed over accessibility/game/manifest.rb.
#
# This build is the pathfinder plus a few summaries. Everything else the profile used to carry is not loaded:
#
#   own_voice      — it installs rv_common's relay to mute Reborn's own voice while the mod speaks. PRAL does the
#                    opposite (blindstep IS the voice), and on this install it also raised NameError: OwnVoiceRV.
#   fight_menu     — Reborn's fight menu reader; blindstep's Battle_Scene calls read the same rows. Raised
#                    NameError: FightRV on this install, which the hooks swallowed on every frame.
#   battle_box     — another battle reader.
#   puzzles/*      — 111 per-map declarations, 430 KB of Ruby (18% of everything this mod evaluates at startup),
#                    for a feature outside this build's scope. Nothing in core/ names them: they only call
#                    PokeAccess::Game.define("reborn") with mechanic()/name() declarations for their own map, so a
#                    missing one costs that map its assist hints, not a crash. The full list is kept in
#                    lean/game_puzzle_modules.txt; paste it back here to get the assist's per-map data again.
#                    The generic assist (core/puzzles: the answers, the phases, the reach rules) is still loaded.
#   credits        — only overrides PokeAccess::Credits#raw_lines, and lean does not load core/menus/credits (that
#                    file is the credits reader, and blindstep reads the roll itself). Loaded here it was an override
#                    with no method to override: every boot logged "enganches sin metodo: PokeAccess::Credits#raw_lines"
#                    and nothing ever called it. Put core/menus/credits back in the core manifest first, then this.
#
# Kept: the constants and blindstep bindings, skip_obelisks, move_tutor, documents, theme_teams and field_moves (the
# router and locator naming call FieldMoves), which together are 10 KB.
#
# No plugin readers: their screens are read by blindstep.
{
  :imports => %w[rv_common],
  :modules => %w[
    constants
    blindstep
    skip_obelisks
    move_tutor
    documents
    theme_teams
    field_moves
  ],
  :plugins => []
}
