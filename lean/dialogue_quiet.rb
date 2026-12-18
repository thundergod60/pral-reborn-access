# PRAL replacement for accessibility/core/dialogue/dialogue.rb
#
# Reborn speaks every message itself: Scripts/Messages.rb, pbMessageDisplay, ends in
#   tts(ttsText) if tts
# over the game's own libTolk bridge. The mod used to speak the same line a second time here.
#
# This file keeps the state and helper API the rest of the mod calls (the repeat-key memory, the promised head
# and tail, the message depth that keeps deeper screens quiet) and drops the speech and the
# Kernel.pbMessageDisplay / Object#pbMessageDisplay hooks entirely. Blindstep is the only voice for dialogue,
# battle messages and screen messages.
module PokeAccess
  # Remembers the latest non-blank dialogue line for the repeat key.
  def self.note_dialogue(text)
    @last_dialogue = text unless text.nil? || text.to_s.strip.empty?
  end

  # The most recent dialogue line, or nil.
  def self.last_dialogue; @last_dialogue; end

  # How many messages are open now. Without the hook this stays 0, so nothing waits on a depth that never rises.
  def self.message_depth; @msg_depth || 0; end
  def self.message_enter; @msg_depth = (@msg_depth || 0) + 1; end
  def self.message_leave; @msg_depth = [(@msg_depth || 1) - 1, 0].max; end

  # The letterbyletter flag of a pbMessageDisplay call: the first argument, or true when there is none or it is
  # the options Hash a game passes as keywords.
  def self.letter_by_letter(args)
    return true if args.empty? || args[0].is_a?(Hash)
    args[0]
  end

  # Screen messages (a scene's own window outside pbMessageDisplay). Blindstep reads them from the screen text,
  # so this only remembers the line for the repeat key.
  def self.say_screen_message(args)
    text = args[0]
    note_dialogue(clean(text)) if text.is_a?(String) && !text.empty?
  rescue StandardError => e
    PokeAccess.swallowed(e)
  end

  # For the diagnostic.
  def self.dialogue_seen; @dialogue_seen || 0; end
  def self.note_dialogue_seen; @dialogue_seen = dialogue_seen + 1; end
  def self.dialogue_wraps; @dialogue_wraps ||= []; end
  def self.note_dialogue_wrap(form); dialogue_wraps.push(form) unless dialogue_wraps.include?(form); end

  # Records a line. Deliberately silent: blindstep says it.
  def self.say_dialogue(message)
    note_dialogue_seen
    t = dialogue_text(message)
    if recently_said?(t)
      note_dialogue(@last_led || t)
      return
    end
    @last_say = t
    @last_say_t = (clock rescue 0)
    empty = t.to_s.strip.empty?
    @last_led = empty ? t : led(take_head, t)
    note_dialogue(@last_led)
    # The head and tail are consumed so a stale promise cannot leak onto a later line.
    take_tail
    nil
  end

  # A message line cleaned the way the mod cleans text.
  def self.dialogue_text(message)
    PokeAccess::KeyHints.localize(clean(message), nil, true)
  rescue StandardError
    clean(message)
  end

  # The category a dialogue line would have had. Unused now that dialogue is silent, kept for callers.
  def self.dialogue_category
    (PokeAccess::Battle.in_battle? rescue false) ? :battle : :dialogue
  end

  # True if this exact cleaned line was recorded within the last half second.
  def self.recently_said?(t)
    now = (clock rescue 0)
    t == @last_say && @last_say_t && (now - @last_say_t) < 0.5 ? true : false
  end

  # Something to say once, right after the next dialogue line (unused: that line is blindstep's).
  def self.after_next_line(text); @tail = text; end

  # Appends to that promise, as puzzles/auto and puzzles/reach do.
  def self.also_after_next_line(text)
    @tail = @tail ? sentences([@tail, text]) : text
  end

  # The line promised for after the next dialogue line, handed over once.
  def self.take_tail
    t = @tail
    @tail = nil
    t
  end

  # A name window over the message: its name leads the next dialogue line.
  def self.before_next_line(text); @head = text; end

  def self.lead_with_name_window(win)
    name = win && (win.visible rescue false) ? clean((win.text rescue nil).to_s) : ""
    before_next_line(name.empty? ? nil : name)
  end

  # The head promised for the next dialogue line, handed over once.
  def self.take_head
    t = @head
    @head = nil
    t
  end

  # A line as said with its head, or the line alone.
  def self.led(head, line)
    head.nil? || head.to_s.empty? ? line : "#{head}: #{line}"
  end

  # Remembers a line without speaking it.
  def self.say_dialogue_skip(message, head = nil)
    t = dialogue_text(message)
    @last_led = head ? led(head, t) : nil
    note_dialogue(@last_led || t)
    @last_say = t
    @last_say_t = (clock rescue 0)
  end
end
