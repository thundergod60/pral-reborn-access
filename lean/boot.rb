# The mod loader that preload_access.rb evaluates: evals core and the game profile in manifest order, the declared
# plugin readers and the commons the profile imports between them, then applies user settings. eval only runs the
# mod's own files.
#
# PRAL lean addition: every file is timed and the report goes to accessibility/data/boot_timing.txt, so a slow
# startup can be read instead of guessed at. The timing is one clock read per file and one small write at the end;
# a failure in it is swallowed and never stops the mod from loading. Lean.8 removed lean.7's compiled-bytecode cache:
# on this game's Ruby it was ~7x slower than eval, which is why the loader is back to one File.read and one eval.
#
# Lean.9 adds the launch split. The loader alone can only time itself, so the two stretches before it were guessed at:
# the engine's own initialization (nothing of ours runs yet) and the game's scripts (the mod may not start before
# them). The process's creation time comes from Windows, the preload marker's mtime from the shipped preload script,
# and the frame count from that wrapper's own counter, so one launch now says which of the three the wait belongs to.
#
# Lean.10 keeps one line per launch in data/launch_history.txt (last 40). One launch says what happened once; a run of
# them says what always happens, e.g. whether a slow first start repeats after a reinstall or a reboot.
module PokeAccessBoot
  ROOT = "accessibility"

  # Monotonic milliseconds, or wall clock where the engine's Ruby has no clock_gettime. nil only if both fail.
  def self.now_ms
    (Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000.0 rescue nil) || (Time.now.to_f * 1000.0)
  rescue StandardError
    nil
  end

  # [[path, ms], ...] for this boot, filled by load_module.
  def self.times; @times ||= []; end

  # Loads core, the declared plugin readers, the commons the game profile imports and then the profile itself (both
  # after the plugins, so they can override one), and applies user settings over the per-game defaults.
  def self.run
    t0 = now_ms
    wall = Time.now
    load_manifest("#{ROOT}/core")
    game = "#{ROOT}/game"
    commons = imported_dirs(game)
    load_plugins(declared_plugins(game, commons))
    commons.each { |dir| load_manifest(dir) }
    load_manifest(game)
    (PokeAccess::Settings.apply rescue nil) if defined?(PokeAccess) && PokeAccess.const_defined?(:Settings)
    miss = (PokeAccess::Hooks.missing.dup.concat(PokeAccess::Hooks.unbound) rescue [])
    log("[diag] enganches sin metodo (posible typo): #{miss.join(', ')}") if miss && !miss.empty?
    if defined?(PokeAccess::Data) && (PokeAccess::Data.active_priority rescue nil).to_i <= 0
      log("[diag] PokeAccess::Data en modo emergencia: ningun provider de motor registrado (datos = id crudo)")
    end
    write_timing(t0, wall)
  end

  # Writes boot_timing.txt: how long the edition took, how much of that was waiting for the game's own scripts, the
  # launch split (engine init / game scripts / this patch), the total per folder and the 20 slowest files. Never raises.
  def self.write_timing(t0, wall)
    total = t0 ? (now_ms - t0).to_i : nil
    rows = times.sort { |a, b| b[1] <=> a[1] }
    per_dir = {}
    times.each do |path, ms|
      key = path.to_s.sub(/\A#{Regexp.escape(ROOT)}\//, "").split("/")[0, 2].join("/")
      per_dir[key] = (per_dir[key] || 0) + ms
    end
    dirs = per_dir.sort { |a, b| b[1] <=> a[1] }
    lines = []
    lines.push("mod_load_ms=#{total || '?'} files=#{times.length}")
    lines.push("preload_wait_ms=#{preload_wait_ms(wall) || '?'}")
    lines.concat(launch_lines(wall, total))
    append_history(wall, total)
    lines.push("slowest:")
    rows[0, 20].each { |path, ms| lines.push("  #{ms.to_i} ms  #{path}") }
    lines.push("per folder:")
    dirs[0, 20].each { |key, ms| lines.push("  #{ms.to_i} ms  #{key}") }
    File.open("#{ROOT}/data/boot_timing.txt", "w") { |f| f.write("#{lines.join("\n")}\n") }
  rescue StandardError
    nil
  end

  # Milliseconds from the preload marker (written on the game's first frame) to the mod starting, i.e. what the game
  # spent evaluating its own scripts before the mod could load.
  def self.preload_wait_ms(wall)
    return nil unless wall
    m = File.mtime("#{ROOT}/data/preload_started.txt")
    ((wall - m) * 1000).to_i
  rescue StandardError
    nil
  end

  # The launch split, as boot_timing lines: engine init, the game's own scripts, this patch, and what the per-frame
  # wrapper checks cost while the mod waited. Every part is optional; a missing one is printed as ? rather than left
  # out, so a line that disappears is never mistaken for a fast one.
  def self.launch_lines(wall, total)
    out = ["launch:                (exe start -> mod loaded, wall clock)"]
    start = process_start
    pre = preload_mtime
    frames = frames_waited
    cost = frame_cost_us
    if start && wall
      out.push("  exe_to_preload_ms=#{(((pre || wall) - start) * 1000.0).to_i}   engine init: window, graphics, audio, Ruby (no mod code yet)")
      if pre
        out.push("  preload_to_mod_ms=#{((wall - pre) * 1000.0).to_i}   Reborn's Scripts.rxdata + first frames; the mod cannot start earlier")
      end
      out.push("  total_to_mod_ms=#{((wall - start) * 1000.0).to_i}   exe start -> first mod file")
      out.push("  total_to_done_ms=#{((wall - start) * 1000.0 + (total || 0)).to_i}   exe start -> last mod file")
    else
      out.push("  exe_to_preload_ms=?   GetProcessTimes unavailable")
    end
    out.push("  mod_load_ms=#{total || '?'}   this patch")
    out.push("  frames_waited=#{frames}   frames the preload wrapper ran before it loaded the mod") if frames
    if cost
      out.push("  frame_cost_us=#{cost.round}   ready? + EarlyLanguage caller scan, per waiting frame (a floor)")
      out.push("  frame_cost_total_ms=#{(cost * frames / 1000.0).round}   those checks over every waiting frame") if frames
    end
    out
  rescue StandardError
    ["launch: unreadable"]
  end

  # Appends this launch's split to data/launch_history.txt, keeping the last 40 lines. An append cannot raise out of
  # the loader; a failed one costs the history, not the boot.
  def self.append_history(wall, total)
    start = process_start
    pre = preload_mtime
    frames = frames_waited
    parts = []
    parts.push((wall || Time.now).strftime("%Y-%m-%d %H:%M:%S"))
    parts.push("exe_to_preload_ms=#{start && pre ? ((pre - start) * 1000.0).to_i : '?'}")
    parts.push("preload_to_mod_ms=#{pre && wall ? ((wall - pre) * 1000.0).to_i : '?'}")
    parts.push("mod_load_ms=#{total || '?'}")
    parts.push("frames_waited=#{frames || '?'}")
    path = "#{ROOT}/data/launch_history.txt"
    old = (File.readlines(path) rescue [])
    old = old.last(39)
    old.push("#{parts.join('  ')}\n")
    File.open(path, "w") { |f| f.write(old.join) }
  rescue StandardError
    nil
  end

  # The mtime of the marker preload_access.rb writes when it starts, or nil.
  def self.preload_mtime
    File.mtime("#{ROOT}/data/preload_started.txt")
  rescue StandardError
    nil
  end

  # When this process started, from GetProcessTimes. mkxp-z ships the same Win32API the preload script uses; where the
  # call is unavailable the split is skipped, never fatal.
  def self.process_start
    return @process_start if @start_probed
    @start_probed = true
    @process_start = read_process_start
  rescue StandardError
    nil
  end

  # GetProcessTimes on the current process: its creation FILETIME (100 ns units from 1601-01-01 UTC) -> Time.
  def self.read_process_start
    handle = Win32API.new("kernel32", "GetCurrentProcess", "", "l").call
    get    = Win32API.new("kernel32", "GetProcessTimes", "lpppp", "i")
    created = "\0" * 8
    exited  = "\0" * 8
    kernel  = "\0" * 8
    user    = "\0" * 8
    return nil if get.call(handle, created, exited, kernel, user) == 0
    ft = created.unpack("Q")[0]
    Time.at(ft / 10_000_000.0 - 11_644_473_600.0)
  rescue Exception
    nil
  end

  # Frames the preload wrapper ran before it loaded the mod, from its own counter; nil without the wrapper.
  def self.frames_waited
    return nil unless defined?(AccessPreload)
    n = AccessPreload.instance_variable_get(:@frames)
    n.is_a?(Integer) ? n : nil
  rescue Exception
    nil
  end

  # What one waiting frame costs the wrapper: the two checks it makes every frame before the mod may load, ready? and
  # the EarlyLanguage caller scan, measured here over n calls. A floor: called from this shallow stack, the scan is
  # cheaper than from inside Graphics.update.
  def self.frame_cost_us(n = 200)
    return nil unless defined?(AccessPreload) && AccessPreload.respond_to?(:ready?)
    t0 = now_ms
    return nil unless t0
    n.times do
      AccessPreload.ready?
      (AccessPreload::EarlyLanguage.prompt? rescue nil) if defined?(AccessPreload::EarlyLanguage)
    end
    ((now_ms - t0) * 1000.0) / n
  rescue Exception
    nil
  end

  # Evals each <dir>/<entry>.rb in the order <dir>/manifest.rb lists them, never the filesystem's order.
  def self.load_manifest(dir)
    mf = "#{dir}/manifest.rb"
    unless File.exist?(mf)
      log("#{dir}: sin manifest.rb")
      return
    end
    list = modules_of(read_manifest(mf), mf)
    return if list.nil?
    list.each { |entry| load_module("#{dir}/#{entry}.rb") }
  end

  # The manifest's evaluated value, or nil (logged): a module Array, or {:modules => [...], :plugins => [...],
  # :imports => [...]} for a profile that declares plugin readers or imports commons; both shapes are in use.
  def self.read_manifest(mf)
    eval(File.read(mf), TOPLEVEL_BINDING, mf)
  rescue Exception => e
    raise if e.is_a?(SystemExit)
    log("#{mf}: #{e.class}: #{e.message}")
    nil
  end

  # The module list out of either manifest shape, or nil (logged) when it is neither.
  def self.modules_of(value, mf)
    return value if value.is_a?(Array)
    if value.is_a?(Hash)
      mods = value[:modules]
      return mods if mods.is_a?(Array)
      log("#{mf}: la clave :modules no es una lista")
      return nil
    end
    log("#{mf}: no devolvio una lista de modulos ni un hash con :modules")
    nil
  end

  # The evaluated manifest of dir, or nil when it has none or it fails (logged).
  def self.manifest_value(dir)
    mf = "#{dir}/manifest.rb"
    File.exist?(mf) ? read_manifest(mf) : nil
  end

  # The folders of the commons the profile at dir imports (:imports), in its order and once each. A common is
  # installed in <base>/<name> and imports nothing itself; one with no manifest is logged and skipped, not fatal.
  def self.imported_dirs(dir, base = "#{ROOT}/common")
    value = manifest_value(dir)
    names = (value.is_a?(Hash) && value[:imports].is_a?(Array)) ? value[:imports].map { |n| n.to_s }.uniq : []
    dirs = names.map { |n| "#{base}/#{n}" }
    dirs.select do |d|
      found = File.exist?("#{d}/manifest.rb")
      log("import declarado pero ausente: #{d}") unless found
      found
    end
  end

  # The plugin readers the profile declares, joined by those its commons declare: a list of names, :auto (detect
  # them; the generic profile) or []. Never inferred otherwise: two games can ship the same plugin class with
  # different internals.
  def self.declared_plugins(dir, commons = [])
    own = plugins_of(dir)
    return :auto if own == :auto
    commons.each do |c|
      extra = plugins_of(c)
      own |= extra if extra.is_a?(Array)
    end
    own
  end

  # One manifest's own :plugins: a list of names, :auto, or [] without the key or a Hash manifest.
  def self.plugins_of(dir)
    value = manifest_value(dir)
    return [] unless value.is_a?(Hash)
    list = value[:plugins]
    return :auto if list == :auto
    list.is_a?(Array) ? list : []
  end

  # Loads the named plugin readers (detected ones for :auto); a missing file is logged and skipped, not fatal.
  def self.load_plugins(names)
    table = read_manifest("#{ROOT}/plugins/manifest.rb") if File.exist?("#{ROOT}/plugins/manifest.rb")
    PokeAccess::Plugins.table = table if table && defined?(PokeAccess::Plugins)
    names = detected_plugins(table) if names == :auto
    names.each do |name|
      path = "#{ROOT}/plugins/#{name}.rb"
      if File.exist?(path)
        load_module(path)
        (PokeAccess::Plugins.note_loaded(name) rescue nil)
      else
        log("plugin declarado pero ausente: #{path}")
      end
    end
  end

  # The plugins the running game has, by the detection table (plugin => the class or "Class#method" that gives it
  # away), sorted by name.
  def self.detected_plugins(table)
    return [] unless table.is_a?(Hash)
    found = table.keys.select { |name| (PokeAccess::Engine.has?(table[name].to_s) rescue false) }
    found = found.map { |n| n.to_s }.sort
    log("plugins detectados: #{found.join(', ')}") unless found.empty?
    found
  rescue StandardError
    []
  end

  # No bytecode cache (lean.8). Lean.7 compiled every file with RubyVM::InstructionSequence and read the binary back
  # on later launches. Measured in the game: the same 166 files took 14 s of wall clock through that path against 2 s
  # with the plain eval, and the game reports ruby=3.1.3 prism=true — compiling here is far more expensive than
  # parsing, not less. The cache was removed and eval is the only path again.

  # Evaluates one module file, recording any error to the log instead of aborting the rest. Timed for boot_timing.
  def self.load_module(path)
    t0 = now_ms
    eval(File.read(path), TOPLEVEL_BINDING, path)
  rescue Exception => e
    raise if e.is_a?(SystemExit)
    log("#{path}: #{e.class}: #{e.message}\n#{(e.backtrace || []).join("\n")}")
  ensure
    if t0
      ms = now_ms
      (times.push([path, ms - t0]) rescue nil)
    end
  end

  # Appends msg to loader_error.txt in the data dir (Paths::DATA once Paths has loaded, else accessibility/data).
  def self.log(msg)
    dir = (defined?(PokeAccess::Paths) && PokeAccess::Paths.const_defined?(:DATA)) ? PokeAccess::Paths::DATA : "#{ROOT}/data"
    File.open("#{dir}/loader_error.txt", "a") { |fh| fh.write("#{msg}\n\n") }
  rescue StandardError
  end
end

PokeAccessBoot.run
