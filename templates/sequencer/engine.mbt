///|
pub const VOICE_COUNT : Int32 = 6

///|
pub const STEP_COUNT : Int32 = 16

///|
pub const PATTERN_COUNT : Int32 = 4

///|
pub const BAND_COUNT : Int32 = 16

///|
pub const STEP_OFF : Int32 = 0

///|
pub const STEP_NORMAL : Int32 = 1

///|
pub const STEP_ACCENT : Int32 = 2

///|
/// Static metadata for each of the 6 SK-16 hardware drum voices.
#derive(Eq, Debug)
pub(all) struct VoiceSpec {
  id : String
  name : String
  short_name : String
  color : @ui_protocol.Color
  default_vol : Float
  default_decay : Int32
}

///|
/// Return the 6 SK-16 studio drum voice definitions with matte pastel-neon LED colors.
pub fn voice_specs() -> Array[VoiceSpec] {
  [
    {
      id: "kick",
      name: "KICK",
      short_name: "BD",
      color: @ui_protocol.Color::hex(0xE87D68U),
      default_vol: 0.80,
      default_decay: 16,
    },
    {
      id: "snare",
      name: "SNARE",
      short_name: "SD",
      color: @ui_protocol.Color::hex(0xE8AA5EU),
      default_vol: 0.80,
      default_decay: 16,
    },
    {
      id: "hat",
      name: "HAT",
      short_name: "CH",
      color: @ui_protocol.Color::hex(0xE8D56EU),
      default_vol: 0.80,
      default_decay: 16,
    },
    {
      id: "open",
      name: "OPEN HAT",
      short_name: "OH",
      color: @ui_protocol.Color::hex(0x6CC494U),
      default_vol: 0.80,
      default_decay: 16,
    },
    {
      id: "clap",
      name: "CLAP",
      short_name: "CP",
      color: @ui_protocol.Color::hex(0x6BB6E8U),
      default_vol: 0.80,
      default_decay: 16,
    },
    {
      id: "bass",
      name: "BASS",
      short_name: "BS",
      color: @ui_protocol.Color::hex(0xA58CE8U),
      default_vol: 0.80,
      default_decay: 16,
    },
  ]
}

///|
/// Single-letter pattern bank label (`"A"`, `"B"`, `"C"`, `"D"`).
pub fn pattern_name(idx : Int32) -> String {
  match idx {
    1 => "B"
    2 => "C"
    3 => "D"
    _ => "A"
  }
}

///|
fn preset_grid(idx : Int32) -> Array[Array[Int32]] {
  match idx {
    // Pattern B: Dense syncopated club break (exact SK-16 showcase groove)
    1 =>
      [
        [2, 0, 0, 1, 0, 0, 1, 0, 2, 0, 0, 1, 0, 0, 1, 0],
        [0, 0, 0, 0, 2, 0, 0, 1, 0, 0, 0, 0, 2, 0, 0, 0],
        [1, 1, 2, 1, 1, 1, 2, 1, 1, 1, 2, 1, 1, 1, 2, 1],
        [0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 1],
        [2, 0, 1, 0, 0, 2, 0, 1, 0, 0, 1, 0, 2, 0, 1, 0],
      ]
    // Pattern C: Driving 909/303 warehouse acid techno
    2 =>
      [
        [2, 0, 0, 0, 2, 0, 0, 0, 2, 0, 0, 0, 2, 0, 0, 1],
        [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0],
        [1, 1, 0, 1, 1, 1, 0, 1, 1, 1, 0, 1, 1, 1, 0, 1],
        [0, 0, 2, 0, 0, 0, 2, 0, 0, 0, 2, 0, 0, 0, 2, 0],
        [0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 1, 2, 0, 0, 0],
        [2, 1, 0, 2, 1, 0, 2, 0, 2, 0, 1, 2, 0, 2, 1, 0],
      ]
    // Pattern D: Minimal syncopated electro groove
    3 =>
      [
        [2, 0, 0, 0, 0, 0, 2, 0, 0, 0, 1, 0, 0, 1, 0, 0],
        [0, 0, 0, 0, 2, 0, 0, 0, 0, 1, 0, 0, 2, 0, 0, 1],
        [1, 0, 1, 1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1, 1, 1],
        [0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1],
        [0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 2, 0, 1, 0],
        [2, 0, 0, 2, 0, 1, 0, 0, 2, 0, 1, 0, 0, 2, 0, 1],
      ]
    // Pattern A: Classic Skathi four-on-the-floor groove
    _ =>
      [
        [2, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0, 1, 0, 1, 0],
        [0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0],
        [1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0],
        [0, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0],
        [2, 0, 0, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 1, 0, 0],
      ]
  }
}

///|
fn clamp01(v : Float) -> Float {
  if v < (0.0 : Float) {
    (0.0 : Float)
  } else if v > (1.0 : Float) {
    (1.0 : Float)
  } else {
    v
  }
}

///|
fn clamp_f(v : Float, lo : Float, hi : Float) -> Float {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn max_f(a : Float, b : Float) -> Float {
  if a > b {
    a
  } else {
    b
  }
}

///|
/// Reactive SK-16 drum machine state, 4-bank pattern store, deterministic step clock,
/// and 16-band audio spectrum synthesizer.
pub struct SequencerState {
  voices : Array[VoiceSpec]
  playing : @ui_reactive.Signal[Bool]
  bpm : @ui_reactive.Signal[Int32]
  swing : @ui_reactive.Signal[Float]
  master_drive : @ui_reactive.Signal[Float]
  master_echo : @ui_reactive.Signal[Float]
  master_room : @ui_reactive.Signal[Float]
  master_gain : @ui_reactive.Signal[Float]
  pattern_idx : @ui_reactive.Signal[Int32]
  chain : @ui_reactive.Signal[Bool]
  bar_index : @ui_reactive.Signal[Int32]
  current_step : @ui_reactive.Signal[Int32]
  clock_s : @ui_reactive.Signal[Float]
  kick_at : @ui_reactive.Signal[Float]
  quality_key : @ui_reactive.Signal[String]
  copied_feedback : @ui_reactive.Signal[Bool]
  steps : Array[Array[@ui_reactive.Signal[Int32]]]
  hit_times : Array[Array[@ui_reactive.Signal[Float]]]
  voice_muted : Array[@ui_reactive.Signal[Bool]]
  voice_gain : Array[@ui_reactive.Signal[Float]]
  voice_decay : Array[@ui_reactive.Signal[Int32]]
  voice_level : Array[@ui_reactive.Signal[Float]]
  spectrum_bands : @ui_reactive.Signal[Array[Float]]
  knob_touched : Array[@ui_reactive.Signal[Float]]
  play_started_at : @ui_reactive.Signal[Float]
  priv pattern_banks : Array[Array[Array[Int32]]]
  priv mut copied_timer_s : Float
  priv mut step_accum_s : Float
  priv mut rng_state : UInt32
}

///|
/// Construct a fresh `SequencerState` preloaded with all 4 patterns (`A..D`),
/// positioned on Pattern `B` (`118 BPM`), paused (`playing == false`) for deterministic tests.
pub fn SequencerState::new() -> SequencerState {
  let voices = voice_specs()
  let banks : Array[Array[Array[Int32]]] = []
  for p in 0..<PATTERN_COUNT {
    banks.push(preset_grid(p))
  }
  let initial_pat : Int32 = 1
  let initial_grid = banks[initial_pat]
  let steps : Array[Array[@ui_reactive.Signal[Int32]]] = []
  let hit_times : Array[Array[@ui_reactive.Signal[Float]]] = []
  let voice_muted : Array[@ui_reactive.Signal[Bool]] = []
  let voice_gain : Array[@ui_reactive.Signal[Float]] = []
  let voice_decay : Array[@ui_reactive.Signal[Int32]] = []
  let voice_level : Array[@ui_reactive.Signal[Float]] = []
  for v in 0..<VOICE_COUNT {
    let row_steps : Array[@ui_reactive.Signal[Int32]] = []
    let row_hits : Array[@ui_reactive.Signal[Float]] = []
    for s in 0..<STEP_COUNT {
      row_steps.push(@ui_reactive.use_signal(initial_grid[v][s]))
      row_hits.push(@ui_reactive.use_signal((-10000.0 : Float)))
    }
    steps.push(row_steps)
    hit_times.push(row_hits)
    voice_muted.push(@ui_reactive.use_signal(false))
    voice_gain.push(@ui_reactive.use_signal(voices[v].default_vol))
    voice_decay.push(@ui_reactive.use_signal(voices[v].default_decay))
    voice_level.push(@ui_reactive.use_signal((0.0 : Float)))
  }
  let knob_touched : Array[@ui_reactive.Signal[Float]] = []
  for _ in 0..<6 {
    knob_touched.push(@ui_reactive.use_signal((-10000.0 : Float)))
  }
  {
    voices,
    playing: @ui_reactive.use_signal(false),
    bpm: @ui_reactive.use_signal(118),
    swing: @ui_reactive.use_signal((0.12 : Float)),
    master_drive: @ui_reactive.use_signal((0.59 : Float)),
    master_echo: @ui_reactive.use_signal((0.52 : Float)),
    master_room: @ui_reactive.use_signal((0.18 : Float)),
    master_gain: @ui_reactive.use_signal((0.80 : Float)),
    pattern_idx: @ui_reactive.use_signal(initial_pat),
    chain: @ui_reactive.use_signal(false),
    bar_index: @ui_reactive.use_signal(1),
    current_step: @ui_reactive.use_signal(0),
    clock_s: @ui_reactive.use_signal((0.0 : Float)),
    kick_at: @ui_reactive.use_signal((-10000.0 : Float)),
    quality_key: @ui_reactive.use_signal("auto"),
    copied_feedback: @ui_reactive.use_signal(false),
    steps,
    hit_times,
    voice_muted,
    voice_gain,
    voice_decay,
    voice_level,
    spectrum_bands: @ui_reactive.use_signal(
      Array::make(BAND_COUNT, (0.0 : Float)),
    ),
    knob_touched,
    play_started_at: @ui_reactive.use_signal((-10000.0 : Float)),
    pattern_banks: banks,
    copied_timer_s: (0.0 : Float),
    step_accum_s: (0.0 : Float),
    rng_state: 0x5EED1616U,
  }
}

///|
fn SequencerState::next_rand_unit(self : SequencerState) -> Float {
  let mut s = if self.rng_state == 0U { 0xA3C59AC3U } else { self.rng_state }
  s = s ^ (s << 13)
  s = s ^ (s >> 17)
  s = s ^ (s << 5)
  self.rng_state = s
  let low = (s & 0xFFFFU).reinterpret_as_int()
  Float::from_int(low) / (65535.0 : Float)
}

///|
fn SequencerState::step_duration_s(
  self : SequencerState,
  step : Int32,
) -> Float {
  let bpm_f = Float::from_int(self.bpm.peek())
  let base_s = (15.0 : Float) / bpm_f
  let sw = clamp_f(self.swing.peek(), (0.0 : Float), (0.5 : Float))
  if step % 2 == 0 {
    base_s * ((1.0 : Float) + sw * (0.5 : Float))
  } else {
    base_s * ((1.0 : Float) - sw * (0.5 : Float))
  }
}

///|
/// Return `true` while any spectrum band or voice level is still visibly decaying.
pub fn SequencerState::has_active_meters(self : SequencerState) -> Bool {
  let bands = self.spectrum_bands.peek()
  for i in 0..<bands.length() {
    if bands[i] > (0.005 : Float) {
      return true
    }
  }
  for v in 0..<VOICE_COUNT {
    if self.voice_level[v].peek() > (0.005 : Float) {
      return true
    }
  }
  self.copied_timer_s > (0.0 : Float)
}

///|
fn add_band_energy(bands : Array[Float], idx : Int32, amt : Float) -> Unit {
  if idx >= 0 && idx < bands.length() {
    bands[idx] = clamp01(bands[idx] + amt)
  }
}

///|
fn SequencerState::trigger_step(self : SequencerState, step : Int32) -> Unit {
  let now = self.clock_s.peek()
  let drive = self.master_drive.peek()
  let echo = self.master_echo.peek()
  let room = self.master_room.peek()
  let gain = self.master_gain.peek()
  let prev_bands = self.spectrum_bands.peek()
  let next_bands = Array::make(BAND_COUNT, (0.0 : Float))
  for i in 0..<BAND_COUNT {
    // Keep decaying floor + gentle echo/room tail sustain
    let sustain = (0.72 : Float) + echo * (0.14 : Float) + room * (0.12 : Float)
    next_bands[i] = clamp01(prev_bands[i] * sustain)
  }
  let drive_scale = ((1.0 : Float) + drive * (0.42 : Float)) *
    ((0.40 : Float) + gain * (0.75 : Float))

  @ui_reactive.batch(fn() {
    self.current_step.set(step)
    for v in 0..<VOICE_COUNT {
      if !self.voice_muted[v].peek() {
        let lvl = self.steps[v][step].peek()
        if lvl > STEP_OFF {
          let base_vel : Float = if lvl >= STEP_ACCENT { 1.0 } else { 0.66 }
          let decay_k = Float::from_int(self.voice_decay[v].peek()) /
            (16.0 : Float)
          let vel = clamp01(
            base_vel *
            self.voice_gain[v].peek() *
            ((0.78 : Float) + decay_k * (0.24 : Float)),
          )
          self.hit_times[v][step].set(now)
          self.voice_level[v].set(max_f(self.voice_level[v].peek(), vel))
          let e = vel * drive_scale
          // Synthesize realistic 16-band FFT energy per drum voice
          match v {
            // 0: KICK -> sub-bass & chest punch (bands 0..4)
            0 => {
              self.kick_at.set(now)
              add_band_energy(next_bands, 0, e * (0.95 : Float))
              add_band_energy(next_bands, 1, e * (0.88 : Float))
              add_band_energy(next_bands, 2, e * (0.68 : Float))
              add_band_energy(next_bands, 3, e * (0.40 : Float))
              add_band_energy(next_bands, 4, e * (0.22 : Float))
            }
            // 1: SNARE -> warm body + wire snap (bands 3..11)
            1 => {
              add_band_energy(next_bands, 3, e * (0.42 : Float))
              add_band_energy(next_bands, 4, e * (0.74 : Float))
              add_band_energy(next_bands, 5, e * (0.86 : Float))
              add_band_energy(next_bands, 6, e * (0.78 : Float))
              add_band_energy(next_bands, 7, e * (0.66 : Float))
              add_band_energy(next_bands, 8, e * (0.56 : Float))
              add_band_energy(next_bands, 9, e * (0.44 : Float))
              add_band_energy(next_bands, 10, e * (0.34 : Float))
              add_band_energy(next_bands, 11, e * (0.24 : Float))
            }
            // 2: HAT -> crisp metallic upper shimmer (bands 9..15)
            2 => {
              add_band_energy(next_bands, 9, e * (0.32 : Float))
              add_band_energy(next_bands, 10, e * (0.50 : Float))
              add_band_energy(next_bands, 11, e * (0.70 : Float))
              add_band_energy(next_bands, 12, e * (0.82 : Float))
              add_band_energy(next_bands, 13, e * (0.86 : Float))
              add_band_energy(next_bands, 14, e * (0.74 : Float))
              add_band_energy(next_bands, 15, e * (0.56 : Float))
            }
            // 3: OPEN HAT -> wide airy sizzle (bands 8..15)
            3 => {
              add_band_energy(next_bands, 8, e * (0.36 : Float))
              add_band_energy(next_bands, 9, e * (0.54 : Float))
              add_band_energy(next_bands, 10, e * (0.72 : Float))
              add_band_energy(next_bands, 11, e * (0.84 : Float))
              add_band_energy(next_bands, 12, e * (0.88 : Float))
              add_band_energy(next_bands, 13, e * (0.82 : Float))
              add_band_energy(next_bands, 14, e * (0.70 : Float))
              add_band_energy(next_bands, 15, e * (0.52 : Float))
            }
            // 4: CLAP -> crisp mid-high burst (bands 5..12)
            4 => {
              add_band_energy(next_bands, 5, e * (0.44 : Float))
              add_band_energy(next_bands, 6, e * (0.74 : Float))
              add_band_energy(next_bands, 7, e * (0.86 : Float))
              add_band_energy(next_bands, 8, e * (0.80 : Float))
              add_band_energy(next_bands, 9, e * (0.68 : Float))
              add_band_energy(next_bands, 10, e * (0.54 : Float))
              add_band_energy(next_bands, 11, e * (0.38 : Float))
              add_band_energy(next_bands, 12, e * (0.24 : Float))
            }
            // 5: BASS -> sawtooth fundamental + resonant filter sweep (bands 1..7)
            _ => {
              add_band_energy(next_bands, 1, e * (0.74 : Float))
              add_band_energy(next_bands, 2, e * (0.90 : Float))
              add_band_energy(next_bands, 3, e * (0.82 : Float))
              add_band_energy(next_bands, 4, e * (0.62 : Float))
              add_band_energy(next_bands, 5, e * (0.44 : Float))
              add_band_energy(next_bands, 6, e * (0.28 : Float))
              add_band_energy(next_bands, 7, e * (0.18 : Float))
            }
          }
        }
      }
    }
    // Gentle spatial spread from Echo & Room sends so adjacent columns breathe smoothly
    let spread = echo * (0.10 : Float) + room * (0.12 : Float)
    if spread > (0.005 : Float) {
      let smoothed = Array::make(BAND_COUNT, (0.0 : Float))
      for i in 0..<BAND_COUNT {
        let l = if i > 0 { next_bands[i - 1] } else { next_bands[i] }
        let r = if i + 1 < BAND_COUNT {
          next_bands[i + 1]
        } else {
          next_bands[i]
        }
        smoothed[i] = clamp01(next_bands[i] + (l + r) * (0.5 : Float) * spread)
      }
      self.spectrum_bands.set(smoothed)
    } else {
      self.spectrum_bands.set(next_bands)
    }
  })
}

///|
/// Start or stop sequencer playback. Starting resets bar counter and triggers step 0.
pub fn SequencerState::toggle_play(self : SequencerState) -> Unit {
  let next = !self.playing.peek()
  self.playing.set(next)
  if next {
    if self.clock_s.peek() > (0.0 : Float) ||
      self.kick_at.peek() > (-9000.0 : Float) {
      self.clock_s.set(self.clock_s.peek() + (0.50 : Float))
    }
    self.play_started_at.set(self.clock_s.peek())
    self.bar_index.set(1)
    self.step_accum_s = (0.0 : Float)
    self.trigger_step(0)
  }
}

///|
/// Cycle step `(voice, step)` through `0 (Off) -> 1 (Normal) -> 2 (Accent) -> 0 (Off)`.
pub fn SequencerState::cycle_step(
  self : SequencerState,
  voice : Int32,
  step : Int32,
) -> Unit {
  if voice < 0 || voice >= VOICE_COUNT || step < 0 || step >= STEP_COUNT {
    return
  }
  let cur = self.steps[voice][step].peek()
  let next = if cur <= STEP_OFF {
    STEP_NORMAL
  } else if cur == STEP_NORMAL {
    STEP_ACCENT
  } else {
    STEP_OFF
  }
  self.steps[voice][step].set(next)
  let p = self.pattern_idx.peek()
  self.pattern_banks[p][voice][step] = next
}

///|
/// Toggle mute state for a drum voice (`0..5`).
pub fn SequencerState::toggle_mute(
  self : SequencerState,
  voice : Int32,
) -> Unit {
  if voice < 0 || voice >= VOICE_COUNT {
    return
  }
  self.voice_muted[voice].set(!self.voice_muted[voice].peek())
}

///|
/// Switch active pattern slot `0..3` (`A..D`) and load its saved 6x16 steps.
pub fn SequencerState::load_pattern(self : SequencerState, idx : Int32) -> Unit {
  let safe_idx = if idx < 0 {
    0
  } else if idx >= PATTERN_COUNT {
    PATTERN_COUNT - 1
  } else {
    idx
  }
  let bank = self.pattern_banks[safe_idx]
  @ui_reactive.batch(fn() {
    self.pattern_idx.set(safe_idx)
    for v in 0..<VOICE_COUNT {
      for s in 0..<STEP_COUNT {
        self.steps[v][s].set(bank[v][s])
      }
    }
  })
}

///|
/// Toggle automatic pattern chaining across non-empty banks (`A -> B -> C -> D`).
pub fn SequencerState::toggle_chain(self : SequencerState) -> Unit {
  self.chain.set(!self.chain.peek())
}

///|
/// Copy the active pattern into the next bank slot `(pattern_idx + 1) % 4` and select it.
pub fn SequencerState::duplicate_pattern(self : SequencerState) -> Unit {
  let src = self.pattern_idx.peek()
  let dst = (src + 1) % PATTERN_COUNT
  for v in 0..<VOICE_COUNT {
    for s in 0..<STEP_COUNT {
      self.pattern_banks[dst][v][s] = self.steps[v][s].peek()
    }
  }
  self.load_pattern(dst)
}

///|
/// Format the active pattern as compact ASCII text and trigger `"COPIED"` visual feedback.
pub fn SequencerState::copy_pattern_text(self : SequencerState) -> String {
  let sb = StringBuilder(capacity=256)
  let p = self.pattern_idx.peek()
  sb.write_string("[pattern.\{pattern_name(p)}]\n")
  sb.write_string("bpm = \{self.bpm.peek()}\n")
  for v in 0..<VOICE_COUNT {
    sb.write_string("\{self.voices[v].id} = \"")
    for s in 0..<STEP_COUNT {
      let lvl = self.steps[v][s].peek()
      let ch = if lvl >= STEP_ACCENT {
        "X"
      } else if lvl == STEP_NORMAL {
        "x"
      } else {
        "."
      }
      sb.write_string(ch)
    }
    sb.write_string("\"\n")
  }
  self.copied_feedback.set(true)
  self.copied_timer_s = (1.2 : Float)
  sb.to_string()
}

///|
/// Rotate a single voice row left (`dir < 0`) or right (`dir > 0`) by 1 step.
pub fn SequencerState::rotate_voice(
  self : SequencerState,
  voice : Int32,
  dir : Int32,
) -> Unit {
  if voice < 0 || voice >= VOICE_COUNT || dir == 0 {
    return
  }
  let p = self.pattern_idx.peek()
  let snap = Array::make(STEP_COUNT, STEP_OFF)
  for s in 0..<STEP_COUNT {
    snap[s] = self.steps[voice][s].peek()
  }
  let shift = if dir > 0 { 1 } else { -1 }
  @ui_reactive.batch(fn() {
    for s in 0..<STEP_COUNT {
      let src_idx = (s - shift + STEP_COUNT) % STEP_COUNT
      let val = snap[src_idx]
      self.steps[voice][s].set(val)
      self.pattern_banks[p][voice][s] = val
    }
  })
}

///|
/// Clear all 16 steps of a single voice row to `STEP_OFF`.
pub fn SequencerState::clear_voice(
  self : SequencerState,
  voice : Int32,
) -> Unit {
  if voice < 0 || voice >= VOICE_COUNT {
    return
  }
  let p = self.pattern_idx.peek()
  @ui_reactive.batch(fn() {
    for s in 0..<STEP_COUNT {
      self.steps[voice][s].set(STEP_OFF)
      self.pattern_banks[p][voice][s] = STEP_OFF
    }
  })
}

///|
/// Clear all 6x16 steps in the current pattern to `STEP_OFF`.
pub fn SequencerState::clear_pattern(self : SequencerState) -> Unit {
  let p = self.pattern_idx.peek()
  @ui_reactive.batch(fn() {
    for v in 0..<VOICE_COUNT {
      for s in 0..<STEP_COUNT {
        self.steps[v][s].set(STEP_OFF)
        self.pattern_banks[p][v][s] = STEP_OFF
      }
    }
  })
}

///|
/// Generate a deterministic musically weighted 16-step groove in the active bank.
pub fn SequencerState::randomize_pattern(self : SequencerState) -> Unit {
  let densities : Array[Float] = [0.30, 0.18, 0.58, 0.14, 0.16, 0.34]
  let p = self.pattern_idx.peek()
  @ui_reactive.batch(fn() {
    for v in 0..<VOICE_COUNT {
      let base_d = densities[v]
      for s in 0..<STEP_COUNT {
        let beat_weight : Float = if s % 4 == 0 {
          if v == 0 || v == 5 {
            1.75
          } else if v == 1 || v == 4 {
            if s == 4 || s == 12 {
              2.4
            } else {
              0.35
            }
          } else {
            1.1
          }
        } else if s % 2 == 0 {
          1.0
        } else {
          0.65
        }
        let prob = clamp01(base_d * beat_weight)
        let r1 = self.next_rand_unit()
        let lvl = if r1 < prob {
          let r2 = self.next_rand_unit()
          if r2 < (0.28 : Float) {
            STEP_ACCENT
          } else {
            STEP_NORMAL
          }
        } else {
          STEP_OFF
        }
        self.steps[v][s].set(lvl)
        self.pattern_banks[p][v][s] = lvl
      }
    }
  })
}

///|
/// Set tempo in BPM, clamped to `[60, 200]`.
pub fn SequencerState::set_bpm(self : SequencerState, bpm : Int32) -> Unit {
  let clamped = if bpm < 60 { 60 } else if bpm > 200 { 200 } else { bpm }
  self.bpm.set(clamped)
  self.knob_touched[0].set(self.clock_s.peek())
}

///|
/// Step the `TEMPO` dial smoothly across `[60..200]` BPM.
pub fn SequencerState::step_tempo(self : SequencerState) -> Unit {
  let cur = self.bpm.peek()
  let next = if cur >= 192 { 60 } else { cur + 10 }
  self.set_bpm(next)
}

///|
/// Step the `SWING` dial smoothly across `[0..50]%`.
pub fn SequencerState::step_swing(self : SequencerState) -> Unit {
  let cur = self.swing.peek()
  let next : Float = if cur >= (0.46 : Float) {
    0.0
  } else {
    clamp_f(cur + (0.08 : Float), (0.0 : Float), (0.50 : Float))
  }
  self.swing.set(next)
  self.knob_touched[1].set(self.clock_s.peek())
}

///|
/// Step the `DRIVE` dial smoothly across `[0..100]%`.
pub fn SequencerState::step_drive(self : SequencerState) -> Unit {
  let cur = self.master_drive.peek()
  let next : Float = if cur >= (0.94 : Float) {
    0.10
  } else {
    clamp01(cur + (0.14 : Float))
  }
  self.master_drive.set(next)
  self.knob_touched[2].set(self.clock_s.peek())
}

///|
/// Step the `ECHO` dial smoothly across `[0..70]%`.
pub fn SequencerState::step_echo(self : SequencerState) -> Unit {
  let cur = self.master_echo.peek()
  let next : Float = if cur >= (0.66 : Float) {
    0.0
  } else {
    clamp_f(cur + (0.10 : Float), (0.0 : Float), (0.70 : Float))
  }
  self.master_echo.set(next)
  self.knob_touched[3].set(self.clock_s.peek())
}

///|
/// Step the `ROOM` dial smoothly across `[0..60]%`.
pub fn SequencerState::step_room(self : SequencerState) -> Unit {
  let cur = self.master_room.peek()
  let next : Float = if cur >= (0.56 : Float) {
    0.0
  } else {
    clamp_f(cur + (0.10 : Float), (0.0 : Float), (0.60 : Float))
  }
  self.master_room.set(next)
  self.knob_touched[4].set(self.clock_s.peek())
}

///|
/// Step the `VOLUME` dial smoothly across `[0..100]%`.
pub fn SequencerState::step_volume(self : SequencerState) -> Unit {
  let cur = self.master_gain.peek()
  let next : Float = if cur >= (0.94 : Float) {
    0.20
  } else {
    clamp01(cur + (0.14 : Float))
  }
  self.master_gain.set(next)
  self.knob_touched[5].set(self.clock_s.peek())
}

///|
/// Adjust voice volume knob (`0..5`) by `delta`, clamped to `[0.0, 1.0]`.
pub fn SequencerState::adjust_knob_gain(
  self : SequencerState,
  voice : Int32,
  delta : Float,
) -> Unit {
  if voice < 0 || voice >= VOICE_COUNT {
    return
  }
  self.voice_gain[voice].set(clamp01(self.voice_gain[voice].peek() + delta))
}

///|
/// Step compact per-voice decay/steps dial (`0..5`) cleanly across `1..16`.
pub fn SequencerState::step_voice_decay(
  self : SequencerState,
  voice : Int32,
) -> Unit {
  if voice < 0 || voice >= VOICE_COUNT {
    return
  }
  let cur = self.voice_decay[voice].peek()
  let next : Int32 = if cur >= 16 { 8 } else if cur < 12 { 12 } else { 16 }
  self.voice_decay[voice].set(next)
}

///|
/// Cycle shader quality tier key: `"auto" -> "full" -> "reduced" -> "minimal" -> "auto"`.
pub fn SequencerState::cycle_quality(self : SequencerState) -> Unit {
  let next = match self.quality_key.peek() {
    "auto" => "full"
    "full" => "reduced"
    "reduced" => "minimal"
    _ => "auto"
  }
  self.quality_key.set(next)
}

///|
/// Set shader quality tier key (`"auto"`, `"full"`, `"reduced"`, or `"minimal"`).
pub fn SequencerState::set_quality(self : SequencerState, key : String) -> Unit {
  let norm = match key {
    "full" => "full"
    "reduced" => "reduced"
    "minimal" => "minimal"
    _ => "auto"
  }
  self.quality_key.set(norm)
}

///|
/// Resolve the active `@ui_protocol.EffectQuality` tier from `quality_key`.
pub fn SequencerState::effect_quality(
  self : SequencerState,
) -> @ui_protocol.EffectQuality {
  match self.quality_key.peek() {
    "full" => @ui_protocol.EffectQuality::Full
    "reduced" => @ui_protocol.EffectQuality::Reduced
    "minimal" => @ui_protocol.EffectQuality::Minimal
    _ => @ui_protocol.EffectQuality::Auto
  }
}

///|
fn SequencerState::next_chained_pattern(
  self : SequencerState,
  from : Int32,
) -> Int32 {
  for offset in 1..<(PATTERN_COUNT + 1) {
    let cand = (from + offset) % PATTERN_COUNT
    let bank = self.pattern_banks[cand]
    let mut has_note = false
    for v in 0..<VOICE_COUNT {
      for s in 0..<STEP_COUNT {
        if bank[v][s] > STEP_OFF {
          has_note = true
          break
        }
      }
      if has_note {
        break
      }
    }
    if has_note {
      return cand
    }
  }
  from
}

///|
/// Advance sequencer clock by `dt_s` seconds, stepping playhead according to BPM & swing,
/// updating `bar_index`, `hit_times`, `kick_at`, and driving smooth 16-band spectrum decay.
pub fn SequencerState::tick(self : SequencerState, dt_s : Float) -> Unit {
  if dt_s <= (0.0 : Float) {
    return
  }
  let decay_voice = Float::from_double(@math.exp(-dt_s.to_double() * 6.5))
  @ui_reactive.batch(fn() {
    self.clock_s.set(self.clock_s.peek() + dt_s)
    if self.copied_timer_s > (0.0 : Float) {
      self.copied_timer_s = self.copied_timer_s - dt_s
      if self.copied_timer_s <= (0.0 : Float) {
        self.copied_timer_s = (0.0 : Float)
        self.copied_feedback.set(false)
      }
    }
    for v in 0..<VOICE_COUNT {
      let lv = self.voice_level[v].peek() * decay_voice
      let clean = if lv < (0.005 : Float) { (0.0 : Float) } else { lv }
      if clean != self.voice_level[v].peek() {
        self.voice_level[v].set(clean)
      }
    }
    // Smooth exponential 16-band spectrum decay (treble decays slightly crisper than bass)
    let prev_bands = self.spectrum_bands.peek()
    let mut any_changed = false
    let decayed = Array::make(BAND_COUNT, (0.0 : Float))
    for i in 0..<BAND_COUNT {
      let prev = prev_bands[i]
      if prev > (0.0 : Float) {
        let rate = 4.6 + i.to_double() * 0.24
        let factor = Float::from_double(@math.exp(-dt_s.to_double() * rate))
        let nv = prev * factor
        let clean = if nv < (0.005 : Float) { (0.0 : Float) } else { nv }
        decayed[i] = clean
        if clean != prev {
          any_changed = true
        }
      }
    }
    if any_changed {
      self.spectrum_bands.set(decayed)
    }

    if self.playing.peek() {
      self.step_accum_s = self.step_accum_s + dt_s
      let mut guard_steps : Int32 = 0
      while guard_steps < 4 {
        let cur = self.current_step.peek()
        let dur = self.step_duration_s(cur)
        if self.step_accum_s >= dur {
          self.step_accum_s = self.step_accum_s - dur
          let next_step = (cur + 1) % STEP_COUNT
          if next_step == 0 {
            self.bar_index.set(self.bar_index.peek() + 1)
            if self.chain.peek() {
              let next_pat = self.next_chained_pattern(self.pattern_idx.peek())
              if next_pat != self.pattern_idx.peek() {
                self.load_pattern(next_pat)
              }
            }
          }
          self.trigger_step(next_step)
          guard_steps = guard_steps + 1
        } else {
          break
        }
      }
    }
  })
}
