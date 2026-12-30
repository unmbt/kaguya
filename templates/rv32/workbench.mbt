///|
/// Reactive workbench controller coordinating the RV32IM machine, streaming
/// 320x200 CRT surface, telemetry rates, single-stepping diff highlights,
/// and timedemo benchmarking.
pub const TIMED_DEMO : String = "demo1"

///|
const SLICE_BUDGET : Int32 = 250000

///|
const TIC_MS : Double = 1000.0 / 35.0

///|
#derive(Eq, Debug)
pub(all) struct TimingResult {
  frames : Int32
  fps : Double
  mips : Double
}

///|
pub struct WorkbenchState {
  image : Bytes
  image_name : String
  wad : Bytes
  wad_name : String
  wad_subtitle : String
  demo_mode : Bool
  memory_size : Int32
  surface_id : UInt32
  mut machine : Machine
  before_x : FixedArray[Int32]
  mut shown_frames : Int32
  mut clock_ms : Double
  mut resumed_ms : Double
  mut rate_since_ms : Double
  mut panel_since_ms : Double
  mut rate_frames : Int32
  mut rate_insns : Int64
  mut rate_emulated_ms : Double
  mut timed_insns : Int64
  mut timed_ms : Double
  running : @ui_reactive.Signal[Bool]
  glass : @ui_reactive.Signal[Bool]
  timing : @ui_reactive.Signal[Bool]
  stepped : @ui_reactive.Signal[Bool]
  frame_rev : @ui_reactive.Signal[Int32]
  fps : @ui_reactive.Signal[Double]
  mips : @ui_reactive.Signal[Double]
  timed_result : @ui_reactive.Signal[TimingResult?]
  error_msg : @ui_reactive.Signal[String]
}

///|
pub fn map_platform_key_to_doom(key_code : UInt32) -> Int32? {
  match key_code {
    39U => Some(0xae) // ArrowRight
    37U => Some(0xac) // ArrowLeft
    38U => Some(0xad) // ArrowUp
    40U => Some(0xaf) // ArrowDown
    17U | 0xa2U | 0xa3U => Some(0xa3) // Ctrl (VK_CONTROL / LCONTROL / RCONTROL)
    32U => Some(0xa2) // Space
    16U | 0xa0U | 0xa1U => Some(0xb6) // Shift (VK_SHIFT / LSHIFT / RSHIFT)
    18U | 0xa4U | 0xa5U => Some(0xb8) // Alt (VK_MENU / LMENU / RMENU)
    13U => Some(13) // Enter
    27U => Some(27) // Escape
    9U => Some(9) // Tab
    89U => Some(0x79) // Y
    78U => Some(0x6e) // N
    49U => Some(0x31) // 1
    50U => Some(0x32) // 2
    51U => Some(0x33) // 3
    52U => Some(0x34) // 4
    53U => Some(0x35) // 5
    54U => Some(0x36) // 6
    55U => Some(0x37) // 7
    _ => None
  }
}

///|
fn build_machine(
  image : Bytes,
  wad : Bytes,
  wad_name : String,
  demo_mode : Bool,
  memory_size : Int32,
  timed : Bool,
  clock_ref : Ref[Double],
) -> Machine {
  let fake_clock : Ref[Int32] = Ref(0)
  let args : Array[String] = if timed { ["-timedemo", TIMED_DEMO] } else { [] }
  let now_fn : () -> Int32 = if timed {
    fn() {
      fake_clock.val = fake_clock.val + 29
      fake_clock.val
    }
  } else {
    fn() { clock_ref.val.to_int() }
  }
  let hook : ((Rv32, FixedArray[Byte]) -> Unit)? = if demo_mode {
    Some(render_demo_frame_from_guest)
  } else {
    None
  }
  Machine::new(
    image~,
    wad~,
    wad_name~,
    args~,
    memory_size~,
    now_fn~,
    demo_frame_hook=hook,
  )
}

///|
pub fn WorkbenchState::new(
  image~ : Bytes? = None,
  image_name~ : String = "demo.rv32",
  wad~ : Bytes? = None,
  wad_name~ : String = "built-in raycaster",
  memory_size~ : Int32 = MEMORY_SIZE,
  initial_running~ : Bool = true,
  initial_glass~ : Bool = true,
) -> WorkbenchState {
  let (img, img_name, wad_bytes, w_name, w_sub, demo_mode) = match
    (image, wad) {
    (Some(bin), Some(w)) =>
      (
        bin,
        image_name,
        w,
        wad_name,
        "\{wad_name} \{format_size(w.length())}",
        false,
      )
    _ => {
      let demo_img = build_demo_rv32_image()
      (
        demo_img,
        "demo.rv32",
        Bytes::make(0, b'\x00'),
        "demo.wad",
        "built-in raycaster",
        true,
      )
    }
  }
  let surface_id = @engine_core.alloc_streaming_surface_id()
  let clock_ref : Ref[Double] = Ref(0.0)
  let mach = build_machine(
    img, wad_bytes, w_name, demo_mode, memory_size, false, clock_ref,
  )
  let state : WorkbenchState = {
    image: img,
    image_name: img_name,
    wad: wad_bytes,
    wad_name: w_name,
    wad_subtitle: w_sub,
    demo_mode,
    memory_size,
    surface_id,
    machine: mach,
    before_x: FixedArray::make(32, 0),
    shown_frames: -1,
    clock_ms: 0.0,
    resumed_ms: 0.0,
    rate_since_ms: 0.0,
    panel_since_ms: 0.0,
    rate_frames: 0,
    rate_insns: 0L,
    rate_emulated_ms: 0.0,
    timed_insns: 0L,
    timed_ms: 0.0,
    running: @ui_reactive.use_signal(initial_running),
    glass: @ui_reactive.use_signal(initial_glass),
    timing: @ui_reactive.use_signal(false),
    stepped: @ui_reactive.use_signal(false),
    frame_rev: @ui_reactive.use_signal(0),
    fps: @ui_reactive.use_signal(0.0),
    mips: @ui_reactive.use_signal(0.0),
    timed_result: @ui_reactive.use_signal(None),
    error_msg: @ui_reactive.use_signal(""),
  }
  // Boot initial frame immediately so CRT viewport and inspector start populated
  state.advance_to_first_frame()
  state
}

///|
fn WorkbenchState::advance_to_first_frame(self : WorkbenchState) -> Unit {
  if self.demo_mode {
    // Run until first frame + sleep yield (lands right at pc = 0x010094!)
    let mut guard_n = 0
    while self.machine.frames == 0 && !self.machine.cpu.halted && guard_n < 16 {
      let _ = self.machine.run(SLICE_BUDGET)
      guard_n = guard_n + 1
    }
    if !self.machine.cpu.halted && self.machine.sleep_ms == 0 {
      let _ = self.machine.run(64)
    }
  }
  let _ = self.publish_surface(force=true)
  self.bump_panel()
}

///|
fn WorkbenchState::publish_surface(
  self : WorkbenchState,
  force~ : Bool = false,
) -> Bool {
  if !force && self.machine.frames == self.shown_frames {
    return false
  }
  if self.shown_frames >= 0 && self.machine.frames > self.shown_frames {
    self.rate_frames = self.rate_frames +
      (self.machine.frames - self.shown_frames)
  }
  self.shown_frames = self.machine.frames
  let _ = @engine_core.update_streaming_surface(
    self.surface_id,
    FB_WIDTH,
    FB_HEIGHT,
    self.machine.framebuffer_bytes(),
  )
  true
}

///|
fn WorkbenchState::bump_panel(self : WorkbenchState) -> Unit {
  self.frame_rev.set(self.frame_rev.peek() + 1)
}

///|
fn WorkbenchState::boot(self : WorkbenchState, timed : Bool) -> Unit {
  let clock_ref : Ref[Double] = Ref(self.clock_ms)
  self.machine = build_machine(
    self.image,
    self.wad,
    self.wad_name,
    self.demo_mode,
    self.memory_size,
    timed,
    clock_ref,
  )
  self.shown_frames = -1
  self.rate_frames = 0
  self.rate_insns = 0L
  self.rate_emulated_ms = 0.0
  self.timed_insns = 0L
  self.timed_ms = 0.0
  self.stepped.set(false)
  self.timing.set(timed)
  self.fps.set(0.0)
  self.mips.set(0.0)
  if !timed {
    self.advance_to_first_frame()
  } else {
    let _ = self.publish_surface(force=true)
    self.bump_panel()
  }
}

///|
pub fn WorkbenchState::run(
  self : WorkbenchState,
  now_ms~ : Double = 0.0,
) -> Unit {
  if self.running.peek() || self.machine.cpu.halted {
    return
  }
  self.resumed_ms = now_ms
  self.rate_since_ms = now_ms
  self.panel_since_ms = now_ms
  self.rate_frames = 0
  self.rate_insns = 0L
  self.rate_emulated_ms = 0.0
  self.stepped.set(false)
  self.running.set(true)
  self.bump_panel()
}

///|
pub fn WorkbenchState::pause(
  self : WorkbenchState,
  now_ms~ : Double = 0.0,
) -> Unit {
  if self.running.peek() && now_ms > self.resumed_ms {
    self.clock_ms = self.clock_ms + (now_ms - self.resumed_ms)
  }
  self.running.set(false)
  self.fps.set(0.0)
  self.mips.set(0.0)
  self.bump_panel()
}

///|
pub fn WorkbenchState::toggle_run(self : WorkbenchState) -> Unit {
  if self.running.peek() {
    self.pause()
  } else {
    self.run()
  }
}

///|
pub fn WorkbenchState::toggle_glass(self : WorkbenchState) -> Unit {
  self.glass.set(!self.glass.peek())
}

///|
/// Execute exactly 1 RV32IM instruction and snapshot prior registers so modified
/// registers highlight in amber.
pub fn WorkbenchState::step(self : WorkbenchState) -> Unit {
  self.pause()
  for i in 0..<32 {
    self.before_x[i] = self.machine.cpu.x[i]
  }
  let _ = self.machine.run(1)
  self.stepped.set(true)
  let _ = self.publish_surface()
  self.bump_panel()
}

///|
/// Advance guest execution until the next `ecall 8` (`Frame`), advancing the
/// guest clock by one 35Hz tic.
pub fn WorkbenchState::step_frame(self : WorkbenchState) -> Unit {
  self.pause()
  self.clock_ms = self.clock_ms + TIC_MS
  let target = self.machine.frames
  let mut guard_n = 0
  while self.machine.frames == target &&
        !self.machine.cpu.halted &&
        guard_n < 64 {
    let _ = self.machine.run(SLICE_BUDGET)
    guard_n = guard_n + 1
  }
  if self.demo_mode && !self.machine.cpu.halted && self.machine.sleep_ms == 0 {
    // Settle cleanly onto sys_sleep yield at 0x010094
    let _ = self.machine.run(64)
  }
  self.stepped.set(false)
  let _ = self.publish_surface()
  self.bump_panel()
}

///|
pub fn WorkbenchState::reset(self : WorkbenchState) -> Unit {
  let was_running = self.running.peek()
  self.pause()
  self.clock_ms = 0.0
  self.boot(false)
  if was_running {
    self.run()
  }
}

///|
pub fn WorkbenchState::toggle_timing(self : WorkbenchState) -> Unit {
  let was_timing = self.timing.peek()
  self.pause()
  self.boot(!was_timing)
  self.run()
}

///|
pub fn WorkbenchState::push_key(
  self : WorkbenchState,
  doom_code : Int32,
  down : Bool,
) -> Unit {
  if !self.timing.peek() {
    self.machine.push_key(doom_code, down)
  }
}

///|
/// Advance the emulator for one display frame using a monotonic wall clock
/// (`now_ms_fn`). Returns `true` when the CRT streaming surface was updated.
pub fn WorkbenchState::tick(
  self : WorkbenchState,
  now_ms_fn : () -> Double,
  budget_ms~ : Double = 12.0,
) -> Bool {
  if !self.running.peek() {
    return false
  }
  let began = now_ms_fn()
  if self.rate_since_ms <= 0.0 {
    self.rate_since_ms = began
    self.panel_since_ms = began
    self.resumed_ms = began
  }
  let mut now = began
  let mut ran_any = false
  let mut iters = 0
  let is_timing = self.timing.peek()
  while !self.machine.cpu.halted && iters < 32 {
    let playing = self.machine.frames > 0
    let ran = self.machine.run(SLICE_BUDGET)
    let then = now_ms_fn()
    let slice_ms = if then > now { then - now } else { 0.001 }
    self.rate_insns = self.rate_insns + ran.to_int64()
    if playing {
      self.timed_insns = self.timed_insns + ran.to_int64()
      self.timed_ms = self.timed_ms + slice_ms
    }
    now = then
    ran_any = true
    iters = iters + 1
    if !is_timing && self.machine.sleep_ms > 0 {
      break
    }
    if now - began >= budget_ms {
      break
    }
  }
  let elapsed = if now > began { now - began } else { 0.05 }
  self.rate_emulated_ms = self.rate_emulated_ms + elapsed
  let surface_changed = self.publish_surface()

  if now - self.rate_since_ms >= 450.0 {
    let wall = now - self.rate_since_ms
    let measured_fps = self.rate_frames.to_double() * 1000.0 / wall
    let denom = if self.rate_emulated_ms > 0.5 {
      self.rate_emulated_ms
    } else {
      0.5
    }
    let measured_mips = self.rate_insns.to_double() / denom / 1000.0
    self.fps.set(measured_fps)
    self.mips.set(measured_mips)
    self.rate_since_ms = now
    self.rate_frames = 0
    self.rate_insns = 0L
    self.rate_emulated_ms = 0.0
  }
  if now - self.panel_since_ms >= 200.0 || !ran_any {
    self.panel_since_ms = now
    self.bump_panel()
  }

  if self.machine.cpu.halted {
    if is_timing && self.machine.cpu.fault is None {
      let played = if self.machine.frames > 1 {
        self.machine.frames - 1
      } else {
        self.machine.frames
      }
      let denom_ms = if self.timed_ms > 1.0 { self.timed_ms } else { 1.0 }
      self.timed_result.set(
        Some({
          frames: played,
          fps: played.to_double() * 1000.0 / denom_ms,
          mips: self.timed_insns.to_double() / denom_ms / 1000.0,
        }),
      )
      self.pause(now_ms=now)
      self.boot(false)
      self.run(now_ms=now)
    } else {
      self.pause(now_ms=now)
    }
  }
  surface_changed
}

///|
/// Compute deterministic initial telemetry for Headless / screenshot captures
/// where real wall-clock sleep does not accumulate.
pub fn WorkbenchState::seed_capture_telemetry(
  self : WorkbenchState,
  fps_val : Double,
  mips_val : Double,
) -> Unit {
  self.fps.set(fps_val)
  self.mips.set(mips_val)
  self.bump_panel()
}

///|
pub fn WorkbenchState::status_text(self : WorkbenchState) -> String {
  let _ = self.frame_rev.get()
  let err = self.error_msg.get()
  if err.length() > 0 {
    return err
  }
  if self.machine.cpu.fault is Some(f) {
    return f
  }
  if self.machine.exit_code is Some(code) {
    return "The guest exited with \{code}"
  }
  if self.timing.get() {
    return "Timing \{TIMED_DEMO}"
  }
  if self.running.get() {
    "Running"
  } else {
    "Paused at \{hex_u32(self.machine.cpu.pc)}"
  }
}

///|
pub fn WorkbenchState::is_halted_banner(self : WorkbenchState) -> Bool {
  let _ = self.frame_rev.get()
  self.error_msg.get().length() > 0 || self.machine.cpu.halted
}

///|
pub fn WorkbenchState::register_changed(
  self : WorkbenchState,
  index : Int32,
) -> Bool {
  let _ = self.frame_rev.get()
  self.stepped.get() && self.machine.cpu.x[index] != self.before_x[index]
}

///|
pub fn WorkbenchState::listing_row(
  self : WorkbenchState,
  row : Int32,
) -> (String, String, Bool) {
  let _ = self.frame_rev.get()
  let pc = self.machine.cpu.pc
  let raw_first = pc - 8
  let first = if raw_first < LOAD_ADDRESS { LOAD_ADDRESS } else { raw_first }
  let addr = first + row * 4
  let ins = self.machine.cpu.read_i32(addr)
  (hex_u32(addr, digits=6), disassemble(ins, addr), addr == pc)
}
