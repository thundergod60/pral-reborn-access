# PRAL compat layer — the one file in this build that exists in neither project.
#
# pkreborn-access fans know two things by heart: O and I cycle the event filters, and F5 refreshes the list.
# PokeEssentialsAccess has the same idea under different keys and names. This module puts the PRA pair on the
# locator's own category cycle and speaks the filter name through blindstep, so the familiar muscle memory
# works without a second nav system.
#
# Everything here is defensive on purpose: it is loaded from core/nav/pral_compat.rb at the end of the core
# manifest, and a missing constant must never abort the boot. Every entry point rescues and every reference to
# the mod's internals is behind a respond_to? or defined? check.
#
# It is also where the lean build repairs what it cut: menus/command_help is not loaded (blindstep reads menus), and
# core/nav/locator.rb asks it a question every map frame, so a stand-in answers it; and the map name said on entering
# a map is a setting now (say_map_name) instead of a fixed line.
module PRAL
  VERSION = "0.9.5-lean.17"

  # Virtual-key codes (Windows) for the PRA pair and the refresh key.
  KEY_FILTER_NEXT = 0x4F # O  — cycle filters forward
  KEY_FILTER_PREV = 0x49 # I  — cycle filters backward
  KEY_REFRESH     = 0x74 # F5 — rebuild the target list

  # PokeAccess files events under these categories; PRA called the same things by these names.
  LABELS = {
    :all      => "All",
    :exits    => "Connections",
    :people   => "NPCs",
    :objects  => "Items",
    :signs    => "Signs",
    :extras   => "Extras",
    :surfaces => "Surfaces",
    :puzzles  => "Puzzles",
    :lens     => "Lens",
    :marks    => "Points of Interest"
  }

  @says = 0

  def self.mod
    (defined?(PokeAccess) && PokeAccess) ? PokeAccess : nil
  end

  # The spoken name of a locator category, in PRA's words where they agree.
  def self.label(cat)
    LABELS[cat] || (mod && mod::Locator.respond_to?(:cat_name) ? mod::Locator.cat_name(cat) : cat.to_s)
  rescue StandardError
    cat.to_s
  end

  # Says a line through the mod's dispatcher, which PRAL routes to blindstep.
  def self.say(text)
    mod.speak(text.to_s, true, :nav) if mod
    @says = @says.to_i + 1
  rescue StandardError
    nil
  end

  # Cycles the locator's filter and says where it landed. dir is +1 forward, -1 back.
  def self.cycle_filter(dir)
    loc = mod::Locator
    return unless loc.respond_to?(:cycle_category)
    # cycle_category says the category and its count by itself (including a count of zero), so nothing is added here.
    loc.cycle_category(dir)
    nil
  rescue StandardError => e
    (mod.swallowed(e) rescue nil)
    nil
  end

  # Upstream's step() calls Locator.back_to_all, which drops the chosen category for "all" the moment that category
  # comes out empty; the filter the player picked is thrown away by the first J/L. Here a category still in the cycle
  # is kept even when it holds nothing, so it stays said as empty and step() answers :loc_no_targets instead.
  def self.keep_filter
    return unless mod && mod.const_defined?(:Locator)
    loc = mod::Locator
    return unless loc.respond_to?(:back_to_all)
    return if loc.respond_to?(:pral_back_to_all)
    loc.singleton_class.send(:alias_method, :pral_back_to_all, :back_to_all)
    loc.define_singleton_method(:back_to_all) do
      cat = (category rescue nil)
      cats = (active_categories rescue [])
      return nil if cat == @cat_id && (cat == :all || cats.include?(cat))
      pral_back_to_all
    end
  rescue StandardError => e
    (mod.swallowed(e) rescue nil)
    nil
  end

  # Rebuilds the target list for the current map, as F5 does in PRA.
  def self.refresh
    loc = mod::Locator
    return unless loc.respond_to?(:rebuild_targets)
    loc.rebuild_targets
    loc.reselect if loc.respond_to?(:reselect)
    say("Map list refreshed")
  rescue StandardError => e
    (mod.swallowed(e) rescue nil)
    nil
  end

  # True when O and I are still unclaimed, so the compat pair cannot fire a second action on the same press.
  # install.sh moves the route key to P and the config key off O; if that did not take, this layer stays quiet
  # instead of fighting the mod's own bindings.
  def self.keys_free?
    cfg = mod::Config
    keys = cfg.respond_to?(:keys) ? cfg.keys : {}
    return false if keys[:config] == KEY_FILTER_NEXT
    return false if keys[:route] == KEY_FILTER_PREV
    true
  rescue StandardError
    false
  end

  # The mod's key module (PokeAccess::Keys), or nil.
  def self.keys_mod
    (mod && mod.const_defined?(:Keys)) ? mod::Keys : nil
  rescue StandardError
    nil
  end

  # True on the frame a key goes down. The game's Input#triggerex? is an edge already; the mod's Keys only
  # reports whether a key is down, so that path keeps the previous frame's state and compares.
  def self.pressed?(code)
    g = defined?(::Input) ? ::Input : nil
    return (g.triggerex?(code) ? true : false) if g && g.respond_to?(:triggerex?)
    k = keys_mod
    return false unless k && k.respond_to?(:raw_down?)
    @prev_down ||= {}
    now = k.raw_down?(code) ? true : false
    was = @prev_down[code] ? true : false
    @prev_down[code] = now
    now && !was
  rescue StandardError
    false
  end

  # True while the mod is not typing into a text box and has not handed the input away.
  def self.listening?
    k = keys_mod
    return true if k.nil?
    return false if k.respond_to?(:typing?) && k.typing?
    return false if k.respond_to?(:enabled) && !k.enabled
    true
  rescue StandardError
    true
  end

  # The map-frame poll: only on the map, only when the locator is listening.
  def self.tick
    return unless mod
    return unless mod::Control.respond_to?(:on_map?) && mod::Control.on_map?
    return unless listening?

    if pressed?(KEY_REFRESH)
      refresh
      return
    end
    return unless keys_free?
    if pressed?(KEY_FILTER_NEXT)
      cycle_filter(1)
    elsif pressed?(KEY_FILTER_PREV)
      cycle_filter(-1)
    end
  rescue StandardError => e
    (mod.swallowed(e) rescue nil)
    nil
  end

  # Lines the backend dropped as a second copy of the other voice (lean.11), or 0 when the gate is not loaded.
  def self.dropped
    (mod && mod.const_defined?(:NoDoubleLine) && mod::NoDoubleLine.respond_to?(:dropped)) ? mod::NoDoubleLine.dropped : 0
  rescue StandardError
    0
  end

  # For the diagnostic dump.
  def self.summary
    "pral #{VERSION} filters=#{keys_free? ? 'O/I' : 'off (keys taken)'} said=#{@says.to_i}"
  end

  # Whether the map name is announced on entering a map: the say_map_name setting, or true when the question cannot
  # be answered (a full install without the row).
  def self.says_map_name?
    cfg = mod ? mod::Config : nil
    cfg && cfg.respond_to?(:say_map_name) ? (cfg.say_map_name ? true : false) : true
  rescue StandardError
    true
  end

  # The voice in use, for the check file; "?" when the question could not be answered.
  def self.backend_name
    (mod && mod.respond_to?(:speech_backend)) ? mod.speech_backend.to_s : ""
  rescue StandardError
    "?"
  end

  # Milliseconds from the preload marker (the first frame the mod loader ran) to this file loading, i.e. what the
  # game spent evaluating its own scripts and the mod's core before the map frame began; nil without the marker.
  def self.loaded_ms
    m = File.mtime("#{mod::Paths::DATA}/preload_started.txt")
    ((Time.now - m) * 1000).to_i
  rescue StandardError
    nil
  end
end

# --- what the lean cuts left the engine asking for ---------------------------------------------
#
# core/nav/locator.rb asks CommandHelp.current every map frame, to know whether the info key is showing a menu's own
# help. This build loads no menus/command_help (blindstep reads the menus, so its help narration would be a second
# voice), which left the constant missing: the question raised NameError on every frame of every map — an exception
# per frame for nothing. The stand-in answers "no menu help" and does nothing else. A full install keeps its own.
if defined?(PokeAccess) && !PokeAccess.const_defined?(:CommandHelp)
  module PokeAccess
    module CommandHelp
      def self.current; nil; end
      def self.enter(_kind); nil; end
      def self.focus(_win); nil; end
      def self.row(_help); nil; end
      def self.leave; nil; end
      def self.note(_win, _serves, _raw); nil; end
      def self.release; nil; end
    end
  end
end

# The map ("scene") name said on entering one: a setting of its own now. Reborn's blindstep says where the player is
# too, so with both on the name is heard twice; off keeps everything else a map change does (the caches dropped, the
# target list cleared, :map_named for the arrivals that follow it) and says nothing. Upstream's announce_map_change is
# replaced rather than wrapped because the name is said in its middle, with the events on either side of it.
begin
  PokeAccess::Config.define(:say_map_name, true, :flag, :pathfinder,
                            "Say the map name",
                            "Say the name of the map you walk into. Turn it off when your screen reader names it too.")
  module PRALMapName
    def announce_map_change
      mid = ($game_map.map_id rescue nil)
      ref = ($game_map.__id__ rescue nil)
      return if mid.nil? || (mid == @last_map_id && ref == @last_map_ref)
      @last_map_id = mid
      @last_map_ref = ref
      PokeAccess::Events.emit(:map_changed, mid)
      clear_targets
      PokeAccess.speak((map_name(mid) rescue nil), false) if PRAL.says_map_name?
      PokeAccess::Events.emit(:map_named, mid)
    end
  end
  if PokeAccess::Locator.respond_to?(:announce_map_change) &&
     !PokeAccess::Locator.singleton_class.ancestors.include?(PRALMapName)
    PokeAccess::Locator.singleton_class.prepend(PRALMapName)
  end
rescue StandardError => e
  (PokeAccess.write_marker("pral map name: not gated (#{e.class}: #{e.message})\n") rescue nil)
end

# --- where the frames and the map changes go ------------------------------------------------------
#
# Startup and map changes could only be guessed at, so they are measured: every frame is timed through the one
# Graphics.update wrapper this file installs, and data/pral_timing.txt keeps the boot line, the slowest frames and a
# per-map line (max frame, frames over 120 ms). One clock read per frame; every write is rescued.
module PRALTiming
  SLOW_MS = 120

  def self.now
    ((Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000.0) rescue nil) || (Time.now.to_f * 1000.0)
  rescue StandardError
    nil
  end

  def self.frames; @frames ||= 0; end
  def self.slow; @slow ||= []; end
  def self.maps; @maps ||= {}; end
  def self.total; @total ||= 0.0; end

  # One frame's cost in ms: counted, added to its map's worst, kept in the slowest six, written out every 600 frames.
  def self.frame(ms)
    return if ms.nil?
    @frames = frames + 1
    @total = total + ms
    mid = ($game_map.map_id rescue nil)
    row = maps[mid] || [0.0, 0, 0]
    row[0] = ms if ms > row[0]
    row[1] += 1 if ms >= SLOW_MS
    row[2] += 1
    maps[mid] = row
    if ms >= SLOW_MS
      slow.push([ms, mid, @frames])
      slow.sort! { |a, b| b[0] <=> a[0] }
      slow.slice!(6, slow.length - 6) if slow.length > 6
    end
    write if (@frames % 600).zero?
  rescue StandardError
    nil
  end

  # boot line, slowest frames so far, per-map worst. Overwritten each time, so the file is always this session's.
  def self.write
    seen = frames.to_i
    avg = seen > 0 ? (total / seen) : 0.0
    lines = ["pral #{PRAL::VERSION}",
             "frames=#{seen} total_ms=#{total.to_i} avg_ms=#{format('%.2f', avg)}",
             "map=#{($game_map.map_id rescue '?')} map_name=#{($game_map.name rescue '?')}"]
    unless slow.empty?
      lines.push("slowest frames:")
      slow.each { |ms, mid, n| lines.push("  #{ms.to_i} ms  frame #{n}  map #{mid ? mid : '?'}") }
    end
    lines.push("per map (max_ms, frames_over_#{SLOW_MS}ms, frames):")
    maps.each { |mid, row| lines.push("  map #{mid ? mid : '?'}: #{row[0].to_i} ms, #{row[1]}, #{row[2]}") }
    File.open("#{PokeAccess::Paths::DATA}/pral_timing.txt", "w") { |f| f.write("#{lines.join("\n")}\n") }
  rescue StandardError => e
    (PokeAccess.write_marker("pral timing: #{e.class}: #{e.message}\n") rescue nil)
  end
end

begin
  class << Graphics
    unless method_defined?(:update__pral_time)
      alias_method :update__pral_time, :update
      def update(*a)
        t0 = PRALTiming.now
        r = update__pral_time(*a)
        PRALTiming.frame(t0 ? (PRALTiming.now - t0) : nil)
        r
      end
    end
  end
  PRALTiming.write
rescue StandardError => e
  (PokeAccess.write_marker("pral timing: not installed (#{e.class}: #{e.message})\n") rescue nil)
end

# Registered last in the core manifest; the step runs in the map frame's :nav stage, after the guide.
begin
  PRAL.keep_filter
  PokeAccess::Frame.step(:nav, 45, :pral_compat) { PRAL.tick }
  PokeAccess.write_marker("pral compat: #{PRAL.summary}\n")
  # One-line check the installer points at: proves the patched build really loaded, without needing a playtest.
  # Each part is guarded and the line is built before the file is opened: a raise between open and write used to
  # leave an empty file, which said less than nothing.
  begin
    lines = ["pral #{PRAL::VERSION}", "backend=#{PRAL.backend_name}", "compat=#{PRAL.summary}",
             "map_name=#{PRAL.says_map_name? ? 'on' : 'off'}", "nodouble_dropped=#{PRAL.dropped}",
             "loaded_ms=#{PRAL.loaded_ms || '?'}", "manifests=lean"]
    File.open("#{PokeAccess::Paths::DATA}/pral_check.txt", "w") { |f| f.write("#{lines.join("\n")}\n") }
  rescue StandardError => e
    (PokeAccess.write_marker("pral check: #{e.class}: #{e.message}\n") rescue nil)
  end
rescue StandardError => e
  (PokeAccess.write_marker("pral compat: not registered (#{e.class}: #{e.message})\n") rescue nil)
end
