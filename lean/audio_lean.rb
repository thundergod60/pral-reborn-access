# PRAL: the mod's one-shot cues that Reborn already plays itself (wall bump, bump into an interactable, footsteps,
# grass/water steps, jumps, ledges) are dropped here. Everything positional — every :ping and :loop emitter, the
# guide's chime toward the selected target, the radar and puzzle earcons — is left untouched, because that is the
# part Reborn has no equivalent of.
#
# Only the mod's own sounds are involved: its catalog's pa_* files, played through PA3D or the flat SE channel.
# Reborn's effects never pass through here — they go to pbSEPlay, and the mod's one wrapper on that function is a
# pass-through while game_bump is on (see bump_audible? below).
#
# The switch settings stay as they are; this is a hard floor so no combination of sound_wall/sound_steps/sound_interact
# can bring a doubled step or bump back.
#
# Lean.13 adds one master switch (sound_extra, default off) over the whole sonar: what an extra sound marks is
# something the player meets by walking into it (a door, a person, an item), so the extra pings blur the guide instead
# of helping it. Off, only the guide's chime and the edge exits sound play; on, every family keeps its own switch and
# volume, exactly as upstream. The puzzle and minigame earcons are not sonar and always play.
module PokeAccess
  # The one switch over the sonar: off by default, so a fresh install hears the guide and the edge exits only. The
  # label and help are their own text, not lang keys: I18n.t answers a key it does not know with the key itself, so a
  # literal reads as itself in every language and the lang files stay upstream's.
  Config.define(:sound_extra, false, :flag, :audio,
                "Extra sounds",
                "Off: only the guide's chime and the edge exits sound. On: also the sonar (people, objects, doors " \
                "and the rest of Sounds on), the water, the wind and the radar. The guide and the exits always play.",
                :show_if => [:sound_nav, [:basic, :full]]) rescue nil

  module Sound
    # The duplicated one-shots, by catalog id. :bump is the wall's glossary alias.
    PRAL_SILENT_CUES = [:wall, :bump, :interact, :step, :grass, :fstep_water, :jump, :ledge].freeze

    # The three the free camera plays from its own cursor (Sound.cue with :at): while the camera is open the player
    # is not moving, so Reborn plays no bump of its own to double and these are the only feedback the cursor has.
    PRAL_CAMERA_CUES = [:wall, :bump, :interact].freeze

    # With the master switch off, the sounds of these families still play: the guide and the edge exits, plus the
    # puzzle and minigame earcons, which are the mod's own answers rather than a beacon on a tile.
    PRAL_KEPT_FAMILIES = [:guide, :exits, :grid, :minigame].freeze

    class << self
      unless method_defined?(:pral_cue)
        alias_method :pral_cue, :cue
        # Plays nothing for a duplicated cue, everything else through the mod's own cue.
        def cue(id, opts = {})
          return false if PRAL_SILENT_CUES.include?(id) && !pral_camera_open?
          pral_cue(id, opts)
        end
      end

      # Whether the free camera is open, so its own cursor sounds must not be dropped. False if the camera is not
      # loaded at all.
      def pral_camera_open?
        c = PokeAccess::Camera
        c.respond_to?(:active?) && c.active? ? true : false
      rescue StandardError
        false
      end

      unless method_defined?(:pral_earcon)
        alias_method :pral_earcon, :earcon
        # An earcon the master switch keeps out does not play (it takes a volume of its own, so the gate cannot
        # stop it at 0); the kept families and the puzzle and minigame earcons still do.
        def earcon(id, vol = nil, pitch = nil)
          return nil unless pral_heard?(id)
          pral_earcon(id, vol, pitch)
        end
      end

      unless method_defined?(:pral_bump_audible?)
        alias_method :pral_bump_audible?, :bump_audible?
        # The mod's bump never sounds, so nothing may be muted on its behalf: the game's own bump is the only one
        # heard, and Sound::Feedback leaves pbSEPlay alone (it asks this before taking the game's bump over).
        def bump_audible?(interact = false)
          false
        end
      end

      # Whether the master switch is on: every family plays at its own switch. A build whose Config lacks the key
      # plays everything, as upstream did, rather than going silent by accident.
      def pral_extra_on?
        return true unless PokeAccess::Config.respond_to?(:sound_extra)
        PokeAccess::Config.sound_extra ? true : false
      rescue StandardError
        true
      end

      # Whether a sound may play at all: everything with the master switch on; with it off, the kept families and
      # the free camera's own cursor bumps (no other feedback exists while the camera stands still).
      def pral_heard?(id)
        return true if pral_extra_on?
        e = Catalog.entry(id)
        return true if e.nil? || PRAL_KEPT_FAMILIES.include?(e.family)
        PRAL_CAMERA_CUES.include?(id) && pral_camera_open?
      rescue StandardError
        true
      end
    end

    module Mixer
      class << self
        unless method_defined?(:pral_volume)
          alias_method :pral_volume, :volume
          # A sound the master switch keeps out plays at 0, the volume the rest of the mod already treats as "does
          # not play": the pings skip it, the loops stop, the cues and earcons stay quiet.
          def volume(id)
            Sound.pral_heard?(id) ? pral_volume(id) : 0
          end
        end
      end
    end
  end
end
