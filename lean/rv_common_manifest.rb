# PRAL shared-profile load order (0.9.5-lean.1). Installed over accessibility/common/rv_common/manifest.rb.
#
# rv_common is the Reborn engine's profile, shared with Rejuvenation and Desolation. It is where the Reborn data
# provider lives (data_rv: species, items, moves through the game's $cache) and where the engine's passability,
# conveyors and field-move rules live. Those four are what the router needs, so they stay.
#
# The rest of rv_common is screen readers for the Reborn engine's own screens. Blindstep reads those screens, and
# their narration is the other half of the double speech, so they are not loaded.
#
# own_voice_rv is deliberately absent: it is the relay that mutes Reborn's voice while the mod speaks. PRAL wants
# exactly the opposite.
%w[
  data_rv
  summary_rv
  region_map_rv
  passability_rv
  conveyors_rv
  field_moves_rv
]
