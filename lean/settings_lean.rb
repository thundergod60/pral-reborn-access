# PRAL: the settings menu rows this build has nothing left to configure.
#
# Reborn plays its own footstep, wall bump, jump and ledge sounds, and core/sound/pral_audio.rb drops the mod's
# copies outright — a volume or switch for a sound that can no longer play is a row that does nothing, and worse,
# one that promises the player the doubled bump can be turned back on. game_bump is hidden for the opposite
# reason: it is now always on (Reborn's bump is the one heard), and letting it be switched off would re-mute the
# game's own bump for the mod's silent one.
#
# The narration settings go too: this build loads no readers, so the speech detail level, the page-by-page
# dialogue mode, the mod's own message history and its menu help line have nothing to act on (Reborn's blindstep
# keeps its history on the arrow keys and reads the menus itself). read_help was already dead here, because it is
# consulted only from menus/command_help, which this build does not load.
#
# Only the menu is changed. The keys stay in Config and in settings.ini, so a saved profile still loads and
# nothing that reads them breaks; the values keep their defaults and the reset still restores them.
module PokeAccess
  module Config
    # Rows no longer listed: the five silenced sound families (steps, wall, interact, jumps, ledges) and the
    # settings that only fed the removed narration.
    PRAL_HIDDEN_ROWS = [
      :sound_steps, :footstep_volume, :footstep_tone,
      :sound_wall, :wall_volume, :wall_tone,
      :sound_interact, :interact_volume, :interact_tone,
      :sound_jumps, :jump_volume, :jump_tone, :sound_ledges,
      :game_bump, :verbosity, :history_size, :dialogue_pages, :read_help
    ].freeze

    class << self
      unless method_defined?(:pral_visible?)
        alias_method :pral_visible?, :visible?
        # Whether the menu lists a setting: never for one PRAL has nothing left to do with, else upstream's answer
        # (its capabilities and its show_if, which also hides a group left with no row of its own).
        def visible?(s, seen = nil)
          return false if PRAL_HIDDEN_ROWS.include?(s.key)
          pral_visible?(s, seen)
        end
      end

      # The hidden rows, for the diagnostic.
      def self.pral_hidden_rows; PRAL_HIDDEN_ROWS; end
    end
  end

  # --- the Personalization screen -------------------------------------------------------------
  # The screen stays: tags, marks and map names feed the locator, so their lists stay too. Its speech entries go —
  # the verbosity schemes and the import/export of the dictionaries only ever shaped the mod's narration, and this
  # build has none. Only the rows are dropped: the schemes and the dictionaries live on in data/ and settings.ini,
  # and the Personalization editor can be restored by deleting the override below.
  if defined?(PokeAccess::ConfigMenu) && PokeAccess::ConfigMenu.respond_to?(:personal_rows) &&
     !PokeAccess::ConfigMenu.singleton_class.method_defined?(:pral_personal_rows)
    cm = PokeAccess::ConfigMenu
    cm.singleton_class.send(:alias_method, :pral_personal_rows, :personal_rows)
    cm.define_singleton_method(:personal_rows) do
      pral_personal_rows.reject { |r| [:verbosity, :dict_import, :dict_export].include?(r[:group]) }
    end
  end
end
