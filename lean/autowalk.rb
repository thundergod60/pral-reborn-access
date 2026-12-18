# PRAL auto-walk (lean.14), installed as accessibility/core/nav/pral_autowalk.rb.
#
# pkreborn-access shipped an auto-walk (pra-walk.rb): a toggle, then the route key moved the player along the planned
# route tile by tile. Its weakness was the route: its own router, with no live check that the way still exists, so a
# changed map or a moved event left it pushing into walls. This file keeps the mechanics (the player is moved with
# Reborn's own move_down/left/right/up, so blindstep's footstep, bump, ledge, slide, carry and warp logic all run as
# if the player had pressed the key), but takes the route from PokeAccess's router and only walks a plain walking
# plan (:walk). Assisted steps (a gate, the action button), surf and puzzle control routes are not walked: the route
# key then says the way, as it always did.
#
# Everything here was written from scratch against PokeAccess's MIT code; no line of the GPL-3.0 pra-walk.rb is used.
#
# How it works:
#   - U (keys[:auto_walk], rebindable in F6 -> Bind keys) flips the auto_walk setting at once, saves it and says the
#     state: "Auto-walk on. Press the route key to walk." or "Auto-walk off." The same row is in F6 -> Pathfinder.
#   - With it on, the route key (P by default) starts walking to the selected target; pressing it again stops.
#   - The plan's presses are replayed once with Routes::Moves.trace to get the tile after each press. Each frame the
#     player is located on that track; the next press is issued once per tile with the matching move_* call.
#   - The player is not moved while a message, battle, menu, interpreter or the free camera holds control, while the
#     player is moving, jumping or carried (slide, waterfall, spin), or while the world probe is unstable.
#   - A state change the track does not know (a warp landing, a push, a carry) waits DIVERGE_SEC for the engine to
#     settle, then plans again from the player's tile. A press that does nothing for STALL_SEC plans again, and after
#     MAX_STALL replans the walk stops with a line.
#   - Any map change (also a load) and a change of the selected target stop the walk. Arriving says the locator's
#     arrived line. Wild encounters are NOT switched off (pkreborn-access zeroed the encounter modifier and restored
#     it; skipping that keeps a save made mid-walk clean). A battle pauses the walk; it goes on when the battle ends.
module PRAL
  module AutoWalk
    # Seconds a state off the track may last before the route is planned again (a warp or carry in flight).
    DIVERGE_SEC = 0.6
    # Seconds one tile may stay unchanged after a press before the route is planned again.
    STALL_SEC = 1.6
    # How many stalled replans in a row are allowed before the walk gives up.
    MAX_STALL = 2
    # Least seconds between replans because the target moved.
    RECHECK_SEC = 0.5
    # RPG direction code => the Game_Player move method for it.
    DIR_MOVES = { 2 => :move_down, 4 => :move_left, 6 => :move_right, 8 => :move_up }.freeze
    # Default key of the Auto-walk toggle: U (VK 0x55), free in Reborn and in the mod's own keys; rebindable in the
    # mod's Bind keys screen (F6). One press flips the setting, saves it and says the new state.
    DEFAULT_KEY = 0x55
    KEY_LABEL = "Auto-walk on/off"

    @active = false

    def self.mod
      (defined?(PokeAccess) && PokeAccess) ? PokeAccess : nil
    end

    def self.active?; @active ? true : false; end

    def self.now
      (mod.clock rescue nil) || Time.now.to_f
    end

    # Whether the Auto-walk setting is on; false when the row is missing.
    def self.enabled?
      c = mod && mod::Config
      c && c.respond_to?(:auto_walk) ? (c.auto_walk ? true : false) : false
    rescue StandardError
      false
    end

    # The player's state as the routes count it: [x, y, flat level].
    def self.state
      [$game_player.x, $game_player.y, mod::Pathfinder.flat_level]
    rescue StandardError
      nil
    end

    # True on the frame the route key goes down alone (no Shift, no Ctrl), with the window in front, the keys free,
    # no menu and no free camera. The same conditions Locator.poll_keys uses, plus the camera check.
    def self.route_key?
      k = mod::Keys
      return false unless k.focused?
      return false if k.shift_down? || k.ctrl_down?
      return false if (mod::ConfigMenu.active? rescue false)
      return false if (mod::Camera.active? rescue false)
      k.key(:route) ? true : false
    rescue StandardError
      false
    end

    # Marks this frame's route-key press as taken, so Locator.poll_keys (registered after this step) does not also
    # announce the route on the same press.
    def self.consume_route_key
      code = (mod::Config.keys[:route] rescue nil)
      return unless code && mod::Keyboard.respond_to?(:consume)
      mod::Keyboard.consume(mod::Keyboard.key_of(code))
    rescue StandardError
      nil
    end

    # Adds the toggle to the mod's key table and the Bind keys screen: a mod key with default U, so settings.ini keeps
    # a rebound key (key_auto_walk=) and a default this version added never steals a key the player uses.
    def self.install_key
      cfg = mod::Config
      # KEY_DEFAULTS is frozen at class load, so replace the constant with a merged copy instead of mutating it.
      kd = (cfg.class.const_defined?(:KEY_DEFAULTS) ? cfg.class.const_get(:KEY_DEFAULTS) : nil)
      unless kd && kd.key?(:auto_walk)
        newkd = (kd || {}).merge(:auto_walk => DEFAULT_KEY)
        cfg.class.send(:remove_const, :KEY_DEFAULTS) if cfg.class.const_defined?(:KEY_DEFAULTS)
        cfg.class.const_set(:KEY_DEFAULTS, newkd.freeze)
      end
      cfg.key_defaults[:auto_walk] = DEFAULT_KEY unless cfg.key_defaults && cfg.key_defaults.key?(:auto_walk)
      cfg.keys[:auto_walk] = DEFAULT_KEY unless cfg.keys && cfg.keys.key?(:auto_walk)
      rm = mod::Remap
      rm::MOD_KEYS.push([:auto_walk, KEY_LABEL]) unless rm::MOD_KEYS.assoc(:auto_walk)
      true
    rescue StandardError => e
      (mod.write_marker("pral autowalk key: #{e.class}: #{e.message}\n") rescue nil)
      false
    end

    # The every-pulse poll of the Auto-walk key (Input.update runs it in every scene and modal loop too, so it works
    # in a message or a menu). Consumes the press so nothing reads it twice, then flips the setting.
    def self.key_poll
      return unless mod && (mod::Keys.enabled rescue false)
      return unless (mod::Keys.focused? rescue false)
      return if (mod::Keys.typing? rescue false)
      return if (mod::ConfigMenu.active? rescue false)
      code = (mod::Config.keys[:auto_walk] rescue nil)
      return unless code
      return unless (mod::Remap.code_pressed?(code) rescue false)
      mod::Keyboard.consume(mod::Keyboard.key_of(code)) if mod::Keyboard.respond_to?(:consume)
      toggle
    rescue StandardError => e
      (mod.swallowed(e) rescue nil)
      nil
    end

    # Flips the Auto-walk setting, saves it (so F6 and settings.ini follow the key), stops a running walk when it goes
    # off, and says the new state.
    def self.toggle
      val = !enabled?
      mod::Config.set(:auto_walk, val)
      (mod::Settings.write rescue nil)
      if val
        PokeAccess.speak("Auto-walk on. Press the route key to walk.", true)
      else
        stop(nil)
        PokeAccess.speak("Auto-walk off.", true)
      end
      val
    rescue StandardError => e
      (mod.swallowed(e) rescue nil)
      nil
    end

    # One map frame: the route key, then one walking step while a walk runs.
    def self.tick
      return unless mod && $game_player
      if (mod::Keys.enabled rescue false) && route_key? &&
         (mod::Control.on_map? rescue false) && (mod::Control.keys? rescue false)
        if @active
          consume_route_key
          return stop("Auto-walk stopped.")
        elsif enabled?
          consume_route_key
          return start
        end
      end
      return unless @active
      step_frame
    rescue StandardError => e
      (mod.swallowed(e) rescue nil)
      nil
    end

    # Route key with Auto-walk on and no walk running: plan the way to the selected target. A plain walking plan with
    # presses starts the walk; anything else (assisted, surf, no way, already there) is said as the route key says it.
    def self.start
      loc = mod::Locator
      loc.ensure_target
      t = loc.target
      return PokeAccess.speak(PokeAccess::I18n.t(:loc_nothing_selected), true) if t.nil?
      plan = loc.route_plan(t)
      unless plan && plan.kind == :walk && plan.route
        loc.announce_route
        return false
      end
      return PokeAccess.speak(loc.arrived_line(t), true) if plan.route.empty?
      mod::Guide.stop if (mod::Guide.on? rescue false)
      @stall_replans = 0
      unless adopt(plan, t)
        loc.announce_route
        return false
      end
      @active = true
      PokeAccess.speak("Auto-walking.", true)
      true
    rescue StandardError => e
      (mod.swallowed(e) rescue nil)
      false
    end

    # Stops walking, silently or with line, and forgets the route. Answers whether a walk was running.
    def self.stop(line = nil)
      was = @active ? true : false
      @active = false
      @target = nil
      @key = nil
      @goal = nil
      @start = nil
      @route = nil
      @track = nil
      @at = 0
      @planned_at = nil
      @diverged_at = nil
      @try_state = nil
      @stall_since = nil
      @stalled_state = nil
      @stall_replans = 0
      PokeAccess.speak(line, true) if line
      was
    rescue StandardError => e
      (mod.swallowed(e) rescue nil)
      was
    end

    # Takes plan for target t as the walk: the presses, and the tile after each press from Routes::Moves.trace.
    # Answers false when the route cannot be replayed now or ends in a press the trace leaves no state for that is
    # not a transfer press (a doorway into a map change), which is allowed and pressed from the track's end.
    def self.adopt(plan, t)
      st = state
      return false if st.nil?
      route = plan.route.dup
      return false if route.empty?
      moves = mod::Routes::Moves
      track = moves.trace(st[0], st[1], st[2], route, mod::Pathfinder.replay_mode, moves.picks_of(route))
      unless track.length == route.length
        return false unless track.length == route.length - 1
        e = track.empty? ? st : [track[-1].x, track[-1].y, track[-1].level]
        return false unless (mod::Routes::Planner.transfer_press?(e[0], e[1], e[2], route[-1]) rescue false)
      end
      @target = t
      @key = (mod::Locator.identity(t) rescue nil)
      @goal = [t.x, t.y]
      @start = st
      @route = route
      @track = track
      @at = 0
      @planned_at = now
      @diverged_at = nil
      @try_state = nil
      @stall_since = nil
      @stalled_state = nil
      true
    rescue StandardError => e
      (mod.swallowed(e) rescue nil)
      false
    end

    # One walking frame while a walk runs.
    def self.step_frame
      loc = mod::Locator
      return unless mod::Control.on_map?
      return if (mod::ConfigMenu.active? rescue false)
      return if (mod::Camera.active? rescue false)
      return unless mod::Control.free?
      return if (mod::World::Probe.stable? rescue true) == false
      st = state
      return stop(nil) if st.nil?
      return finish(loc) if @route.nil? || @at >= @route.length
      t = loc.target
      return stop(nil) if t.nil?
      return stop(nil) if (loc.identity(t) rescue nil) != @key
      # The route was planned for the target's old tile: plan again for the new one, at most every RECHECK_SEC.
      if @goal != [t.x, t.y] && (@planned_at.nil? || now - @planned_at >= RECHECK_SEC)
        return replan(loc, t)
      end
      unless sync(st)
        @diverged_at ||= now
        return if now - @diverged_at < DIVERGE_SEC
        return replan(loc, t)
      end
      @diverged_at = nil
      return finish(loc) if @at >= @route.length
      unless (loc.target_valid? rescue true)
        return stop(mod::I18n.t(:loc_target_lost))
      end
      p = $game_player
      return if p.moving? || p.jumping? || (p.move_route_forcing rescue false)
      tnow = now
      if @try_state != st
        @try_state = st
        @stall_since = tnow
      end
      if @stall_since && tnow - @stall_since > STALL_SEC
        @stall_replans = @stall_replans.to_i + 1
        return stop("Auto-walk stopped. The way is blocked.") if @stall_replans > MAX_STALL
        return replan(loc, t)
      end
      return if @stalled_state == st
      d = @route[@at]
      meth = DIR_MOVES[d]
      unless meth && p.respond_to?(meth)
        stop(nil)
        (loc.announce_route rescue nil)
        return nil
      end
      @stalled_state = st
      p.send(meth)
      nil
    rescue StandardError => e
      (mod.swallowed(e) rescue nil)
      nil
    end

    # The state [x, y, level] after n presses of the track, or nil.
    def self.at_state(n)
      return @start if n.to_i <= 0 || @start.nil?
      s = @track && @track[n.to_i - 1]
      s ? [s.x, s.y, s.level] : nil
    end

    # Moves the press cursor to where the player stands on the track: true on it (or at the start), false off it.
    # On track, the first tile at or after the cursor (then any tile, for a step back onto an earlier one) is taken.
    def self.sync(st)
      return false if @track.nil?
      return true if at_state(@at) == st
      i = @at.to_i > 0 ? @at.to_i - 1 : 0
      while i < @track.length
        s = @track[i]
        if s.x == st[0] && s.y == st[1] && s.level == st[2]
          @at = i + 1
          @try_state = nil
          @stall_since = nil
          @stalled_state = nil
          return true
        end
        i += 1
      end
      false
    end

    # Plans the way to t again from the player's tile. A plain walk is adopted (the stall count is kept, so a blocked
    # route still ends); otherwise the route key's line is said and the walk stops.
    def self.replan(loc, t)
      plan = (loc.route_plan(t) rescue nil)
      if plan && plan.kind == :walk && plan.route
        return finish(loc) if plan.route.empty?
        return true if adopt(plan, t)
      end
      stop(nil)
      (loc.announce_route rescue nil)
      false
    end

    # Arrived: says the locator's arrived line (or what to do there) and stops.
    def self.finish(loc)
      line = (loc.arrived_line(@target) rescue nil)
      stop(line.nil? || line.to_s.empty? ? "Destination reached." : line)
    end
  end
end

# The setting: F6 -> Pathfinder -> Auto-walk. Off by default. The label and help are literal English text, as with
# Extra sounds, so the upstream lang files stay untouched (I18n.t answers an unknown key with the key itself).
begin
  PokeAccess::Config.define(:auto_walk, false, :flag, :pathfinder,
                            "Auto-walk",
                            "On: the route key walks you to the selected target on foot. Press the route key again " \
                            "to stop. Only plain walking routes are walked; water, puzzle moves and assisted steps " \
                            "are said, not walked. Wild encounters stay on.")
rescue StandardError => e
  (PokeAccess.write_marker("pral autowalk config: #{e.class}: #{e.message}\n") rescue nil)
end

# Registration: a map change or a load stops the walk (Caches.reset_all runs on :map_changed), turning the setting off
# stops it, and the step runs in the map frame's :nav stage before the locator keys (order 60), so the route key is
# consumed here when Auto-walk handles it. Every part is guarded; a failure only leaves the walk unregistered.
begin
  PRAL::AutoWalk.install_key
rescue StandardError => e
  (PokeAccess.write_marker("pral autowalk key: not installed (#{e.class}: #{e.message})\n") rescue nil)
end

# Registration: a map change or a load stops the walk (Caches.reset_all runs on :map_changed), turning the setting off
# stops it, the toggle key is polled every pulse (key_poll), and the step runs in the map frame's :nav stage before the
# locator keys (order 60), so the route key is consumed here when Auto-walk handles it. Every part is guarded; a
# failure only leaves the walk unregistered.
begin
  PokeAccess::Caches.register(:pral_autowalk) { PRAL::AutoWalk.stop(nil) }
  PokeAccess::Events.on(:config_changed) do |key|
    PRAL::AutoWalk.stop(nil) if key == :auto_walk && !PRAL::AutoWalk.enabled?
  end
  PokeAccess::Frame.step(:nav, 55, :pral_autowalk) { PRAL::AutoWalk.tick }
  PokeAccess::Frame.each_pulse { PRAL::AutoWalk.key_poll }
  PokeAccess.write_marker("pral autowalk: ready (row auto_walk, toggle key U, default off)\n")
rescue StandardError => e
  (PokeAccess.write_marker("pral autowalk: not registered (#{e.class}: #{e.message})\n") rescue nil)
end
