# PRAL replacement for accessibility/core/speech/backend.rb
#
# Pokémon Reborn already speaks: Scripts/TextToSpeech.rb builds $tts over the shipped libTolk.dll and
# Scripts/Messages.rb calls tts() for every message. PokeEssentialsAccess used to speak the same line again
# through prism_pea.dll, which is the double speech this build removes.
#
# This file keeps the whole bridge API the rest of the mod calls, and sends every line to Reborn's own queue
# instead of prism. One engine, one voice.
#
# Lean.11 stops the doubles the dialogue cut could not: Reborn's signpost says the map name on entering an area
# (Scripts/Field.rb), its region map says the square under the cursor (Scripts/RegionMap.rb), and the mod says the same
# thing from its own side, so the same words reach $tts twice. NoDoubleLine drops the second copy when the other voice
# said it within 1.5 s. A repeat from the same voice is never touched: the repeat key, a re-read target and two equal
# level-up lines all still speak.
#
# Lean.12 writes every line that reaches the voice to data/speech_log.txt (side, interrupt, said or dropped), so a menu
# that went quiet can be read back instead of guessed at. It is the last 500 lines of the session and is overwritten.
#
# prism is never initialised here. The SetDllDirectoryA call is kept because PA3D_steam.dll (the 3D beacons)
# and phonon.dll live in accessibility/lib and are bound by name from core/sound/native.rb.
module PokeAccess
  (Win32API.new("kernel32", "SetDllDirectoryA", ["p"], "i").call(PokeAccess::Paths::LIB + "\0") rescue nil)

  # Reborn's TextToSpeech instance, or nil before the game builds it.
  def self.blindstep_voice
    (defined?($tts) && $tts) ? $tts : nil
  end

  # True once the game's own voice exists. Nothing to initialise: the game did it at load.
  def self.init_speech!
    !blindstep_voice.nil?
  rescue StandardError => e
    PokeAccess.swallowed(e)
    false
  end

  # Kept for the Ctrl+Alt+F8 toggle; the game's voice is already up or the game has no TTS at all.
  def self.retry_init!
    init_speech!
  end

  # Whether a voice is available. The diag reads this; readers never need to.
  def self.speech_ready?; init_speech!; end

  # The one place text leaves the mod: Reborn's queue, which lowers the case and honours interrupt exactly as
  # it does for the game's own lines. Queued lines wait; an interrupt cuts what is being read. The side marker tells
  # NoDoubleLine that this call is the mod's, not the game's.
  def self.voice_out(text, interrupt)
    voice = blindstep_voice
    return if voice.nil?
    @pral_voice_side = :mod
    begin
      voice.enqueue(text.to_s, interrupt ? true : false)
    ensure
      @pral_voice_side = nil
    end
  rescue StandardError => e
    write_marker("speak_error: #{format_error(e)}\n")
  end

  # Silences the reader immediately without speaking anything new. $tts.clear rebuilds the backend, which is
  # what TextToSpeech#clear is for.
  def self.stop_speech
    voice = blindstep_voice
    return false if voice.nil?
    voice.clear
    true
  rescue StandardError => e
    PokeAccess.swallowed(e)
    false
  end

  # Reborn's TTS has no pause of its own; dropping the queue is the closest truthful answer.
  def self.pause_speech
    stop_speech
  end

  def self.resume_speech; false; end

  # Reborn's backend cannot report whether it is still talking (nil is "cannot tell", never "silent").
  def self.speaking?; nil; end

  # No braille bridge without prism. Text still reaches the reader, which drives braille itself if set up.
  def self.braille(text); false; end

  def self.braille_codepoints(cps); false; end

  # The voice in use, for the diagnostics.
  def self.speech_backend
    blindstep_voice ? "blindstep (Reborn tts)" : ""
  end

  # One line, one voice: the same words from the other side, within SPAN seconds, are dropped before they reach $tts.
  # Both voices end in TextToSpeech#enqueue, so this is the one place a double can be caught. The side is carried by
  # the caller (voice_out for the mod, nothing for the game), which keeps a wanted repeat from being dropped.
  module NoDoubleLine
    SPAN = 1.5   # seconds a line is still a second copy of the other voice's
    KEEP = 12    # recent lines remembered

    # Seconds from the mod's clock; 0 when it cannot be read, which lets the line through rather than dropping it.
    def self.now
      (PokeAccess.clock rescue 0.0).to_f
    rescue StandardError
      0.0
    end

    # The line as compared: markup and colour codes out, spaces collapsed, lowercase, closing punctuation dropped.
    def self.norm(text)
      t = text.to_s.gsub(/<c3(?:=[0-9a-fA-F]+,[0-9a-fA-F]+)?>/, "")
      t = t.gsub(/\\[A-Za-z]/, "").gsub(/[[:space:]]+/, " ").strip.downcase
      t.sub(/[.!?]+\z/, "")
    rescue StandardError
      text.to_s
    end

    # True when this line may be said: the same words did not come from the other side in the last SPAN seconds.
    def self.allow?(text, side)
      n = norm(text)
      return true if n.length < 2
      t = now
      return true if t <= 0
      recent.reject! { |row| t - row[0] > SPAN * 4 }
      hit = recent.reverse.find { |row| (t - row[0]).abs <= SPAN && row[1] == n }
      recent.push([t, n, side])
      recent.shift while recent.length > KEEP
      return true if hit.nil? || hit[2] == side
      @dropped = dropped + 1
      false
    rescue StandardError
      true
    end

    # The lines remembered, oldest first: [seconds, normalized text, side].
    def self.recent; @recent ||= []; end

    # How many lines were dropped as a second copy, for the check file.
    def self.dropped; @dropped ||= 0; end

    # --- the session's speech log -------------------------------------------------------------
    # Every line that reaches the voice, said or dropped: when, which side, whether it cut the queue, and the words.
    # A menu that went quiet can then be read back from data/speech_log.txt: was the line asked for at all, and did the
    # gate stop it? The last LOG_MAX lines are kept and the file is overwritten, so it is always this session's.
    LOG_NAME = "speech_log.txt"
    LOG_MAX = 500
    LOG_FLUSH = 25

    # Adds one line to the log, writing the file every LOG_FLUSH lines. Never raises.
    def self.trace(side, text, interrupt, said)
      s = text.to_s.gsub(/[[:space:]]+/, " ").strip
      return if s.empty?
      rows = traces
      rows.push(format("%9.3f  %-4s  %-3s  %-4s  %s", now, side == :mod ? "mod" : "game",
                       interrupt ? "cut" : "add", said ? "said" : "DROP", s[0, 140]))
      rows.shift while rows.length > LOG_MAX
      write_trace if (rows.length % LOG_FLUSH).zero?
    rescue StandardError
      nil
    end

    # The rows kept so far, oldest first.
    def self.traces; @traces ||= []; end

    # Overwrites the log with the rows kept so far.
    def self.write_trace
      path = defined?(PokeAccess::Paths) && PokeAccess::Paths.const_defined?(:DATA) ? PokeAccess::Paths::DATA : nil
      return if path.nil?
      head = "pral speech log, last #{LOG_MAX} lines, #{Time.now.strftime('%Y-%m-%d %H:%M:%S')}"
      File.open("#{path}/#{LOG_NAME}", "w") { |f| f.write("#{head}\n#{traces.join("\n")}\n") }
    rescue StandardError
      nil
    end
  end

  # Kept because a few readers still call it to encode braille cells; harmless without a display.
  def self.codepoints_to_utf8(cps)
    bytes = []
    cps.each do |cp|
      next if cp.nil? || cp < 0 || cp > 0xFFFF
      if cp < 0x80
        bytes.push(cp)
      elsif cp < 0x800
        bytes.push(0xC0 | (cp >> 6), 0x80 | (cp & 0x3F))
      else
        bytes.push(0xE0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F))
      end
    end
    bytes.pack("C*")
  end
end

# The game's lines and the mod's both end in TextToSpeech#enqueue, so the gate sits there. The alias is on the class,
# so $tts.clear rebuilding the backend keeps it, and a game without TextToSpeech is skipped, not fatal.
begin
  if defined?(::TextToSpeech) && ::TextToSpeech.method_defined?(:enqueue) &&
     !::TextToSpeech.method_defined?(:enqueue__pral_nodouble)
    ::TextToSpeech.class_eval do
      alias_method :enqueue__pral_nodouble, :enqueue
      def enqueue(text, interrupt = false)
        side = PokeAccess.instance_variable_get(:@pral_voice_side) || :game
        ok = begin
               PokeAccess::NoDoubleLine.allow?(text, side)
             rescue StandardError
               true
             end
        begin
          PokeAccess::NoDoubleLine.trace(side, text, interrupt, ok)
        rescue StandardError
          nil
        end
        return nil unless ok
        enqueue__pral_nodouble(text, interrupt)
      end
    end
  end
rescue StandardError => e
  PokeAccess.write_marker("nodouble: no instalado (#{e.class}: #{e.message})\n")
end

PokeAccess.write_marker("cargado ruby=#{RUBY_VERSION rescue '?'} backend=blindstep\n")
