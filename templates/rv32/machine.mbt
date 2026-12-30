///|
/// Emulated RV32IM machine with the 10-ecall bare-metal Doom ABI,
/// 320x200 RGBA8 framebuffer, key FIFO, and guest stdout ring buffer.
pub const FB_WIDTH : Int32 = 320

///|
pub const FB_HEIGHT : Int32 = 200

///|
pub const LOAD_ADDRESS : Int32 = 0x10000

///|
pub const MEMORY_SIZE : Int32 = 16 * 1024 * 1024

///|
const LOG_LINES : Int32 = 200

///|
const CALL_EXIT : Int32 = 1

///|
const CALL_WRITE : Int32 = 2

///|
const CALL_OPEN : Int32 = 3

///|
const CALL_READ : Int32 = 4

///|
const CALL_SIZE : Int32 = 5

///|
const CALL_TICKS : Int32 = 6

///|
const CALL_SLEEP : Int32 = 7

///|
const CALL_FRAME : Int32 = 8

///|
const CALL_KEY : Int32 = 9

///|
const CALL_ARGS : Int32 = 10

///|
pub struct MachineFile {
  name : String
  data : Bytes
}

///|
pub struct Machine {
  cpu : Rv32
  rgba : FixedArray[Byte]
  mut frames : Int32
  mut keys_read : Int32
  mut sleep_ms : Int32
  mut exit_code : Int32?
  log : Array[String]
  keys : Array[Int32]
  mut key_head : Int32
  palette_r : FixedArray[Byte]
  palette_g : FixedArray[Byte]
  palette_b : FixedArray[Byte]
  files : Array[MachineFile]
  args : Array[String]
  now_fn : () -> Int32
  demo_frame_hook : ((Rv32, FixedArray[Byte]) -> Unit)?
}

///|
fn to_lower_ascii(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      buf.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
pub fn Machine::new(
  image~ : Bytes,
  wad~ : Bytes,
  wad_name~ : String,
  args~ : Array[String] = [],
  memory_size~ : Int32 = MEMORY_SIZE,
  now_fn~ : () -> Int32 = fn() { 0 },
  demo_frame_hook~ : ((Rv32, FixedArray[Byte]) -> Unit)? = None,
) -> Machine {
  let full_args : Array[String] = ["doom", "-iwad", wad_name]
  for a in args {
    full_args.push(a)
  }
  let files : Array[MachineFile] = [
    { name: to_lower_ascii(wad_name), data: wad, },
  ]
  let rgba = FixedArray::make(FB_WIDTH * FB_HEIGHT * 4, b'\x00')
  // Initialize alpha channel to opaque black
  let mut p = 3
  while p < rgba.length() {
    rgba[p] = b'\xff'
    p = p + 4
  }
  let m_ref : Ref[Machine?] = Ref(None)
  let code_end = LOAD_ADDRESS + image.length()
  let cpu = Rv32::new(memory_size, code_end, fn(_c) {
    if m_ref.val is Some(m) {
      m.handle_ecall()
    }
  })
  cpu.load_bytes(LOAD_ADDRESS, image)
  cpu.reset(LOAD_ADDRESS)
  cpu.x[10] = memory_size
  let m : Machine = {
    cpu,
    rgba,
    frames: 0,
    keys_read: 0,
    sleep_ms: 0,
    exit_code: None,
    log: [""],
    keys: [],
    key_head: 0,
    palette_r: FixedArray::make(256, b'\x00'),
    palette_g: FixedArray::make(256, b'\x00'),
    palette_b: FixedArray::make(256, b'\x00'),
    files,
    args: full_args,
    now_fn,
    demo_frame_hook,
  }
  m_ref.val = Some(m)
  m
}

///|
pub fn Machine::run(self : Machine, budget : Int32) -> Int32 {
  self.sleep_ms = 0
  self.cpu.run(budget)
}

///|
pub fn Machine::push_key(self : Machine, key_code : Int32, down : Bool) -> Unit {
  let ev = (if down { 0x100 } else { 0 }) | (key_code & 0xff)
  self.keys.push(ev)
}

///|
pub fn Machine::framebuffer_bytes(self : Machine) -> Bytes {
  Bytes::from_array(self.rgba)
}

///|
pub fn Machine::console_tail(
  self : Machine,
  max_lines : Int32,
) -> Array[String] {
  let non_empty : Array[String] = []
  for line in self.log {
    if line.trim().length() > 0 {
      non_empty.push(line)
    }
  }
  let start = if non_empty.length() > max_lines {
    non_empty.length() - max_lines
  } else {
    0
  }
  let out : Array[String] = []
  for i in start..<non_empty.length() {
    out.push(non_empty[i])
  }
  out
}

///|
fn Machine::handle_ecall(self : Machine) -> Unit {
  let cpu = self.cpu
  let x = cpu.x
  let a0 = x[10]
  let a1 = x[11]
  let a2 = x[12]
  let a3 = x[13]
  match x[17] {
    CALL_EXIT => {
      self.exit_code = Some(a0)
      cpu.halted = true
    }
    CALL_WRITE => self.write_log(a0, a1)
    CALL_OPEN => x[10] = self.open_file(to_lower_ascii(self.read_cstr(a0)))
    CALL_READ =>
      if a0 >= 0 && a0 < self.files.length() {
        let data = self.files[a0].data
        let avail = data.length() - a3
        let count = if a3 < 0 || avail <= 0 || a2 <= 0 {
          0
        } else if a2 < avail {
          a2
        } else {
          avail
        }
        let dst = a1
        for i in 0..<count {
          cpu.write_u8(dst + i, data[a3 + i].to_int())
        }
        x[10] = count
      } else {
        x[10] = 0
      }
    CALL_SIZE =>
      x[10] = if a0 >= 0 && a0 < self.files.length() {
        self.files[a0].data.length()
      } else {
        0
      }
    CALL_TICKS => x[10] = (self.now_fn)()
    CALL_SLEEP => {
      self.sleep_ms = a0
      cpu.yielded = true
    }
    CALL_FRAME => {
      match self.demo_frame_hook {
        Some(hook) => hook(cpu, self.rgba)
        None => self.present_palette(a0, a1)
      }
      self.frames = self.frames + 1
      cpu.yielded = true
    }
    CALL_KEY =>
      if self.key_head < self.keys.length() {
        let ev = self.keys[self.key_head]
        self.key_head = self.key_head + 1
        if self.key_head >= self.keys.length() {
          self.keys.clear()
          self.key_head = 0
        }
        self.keys_read = self.keys_read + 1
        x[10] = ev
      } else {
        x[10] = 0
      }
    CALL_ARGS => {
      let mut off = 0
      for arg in self.args {
        for ch in arg {
          if off < a1 {
            cpu.write_u8(a0 + off, ch.to_int() & 0xff)
            off = off + 1
          }
        }
        if off < a1 {
          cpu.write_u8(a0 + off, 0)
          off = off + 1
        }
      }
      if off < a1 {
        cpu.write_u8(a0 + off, 0)
      }
      x[10] = self.args.length()
    }
    other => {
      cpu.fault = Some("unknown host call \{other}")
      cpu.halted = true
    }
  }
}

///|
fn Machine::open_file(self : Machine, path : String) -> Int32 {
  for i in 0..<self.files.length() {
    let name = self.files[i].name
    if path == name ||
      path.has_suffix("/\{name}") ||
      path.has_suffix("\\\{name}") {
      return i
    }
  }
  -1
}

///|
fn Machine::present_palette(
  self : Machine,
  frame_addr : Int32,
  colors_addr : Int32,
) -> Unit {
  let cpu = self.cpu
  for i in 0..<256 {
    let c = cpu.read_i32(colors_addr + i * 4)
    self.palette_r[i] = ((c >> 16) & 0xff).to_byte()
    self.palette_g[i] = ((c >> 8) & 0xff).to_byte()
    self.palette_b[i] = (c & 0xff).to_byte()
  }
  let mem = cpu.mem
  let mem_len = mem.length()
  let count = FB_WIDTH * FB_HEIGHT
  let rgba = self.rgba
  let pr = self.palette_r
  let pg = self.palette_g
  let pb = self.palette_b
  if frame_addr >= 0 && frame_addr + count <= mem_len {
    for i in 0..<count {
      let idx = mem[frame_addr + i].to_int()
      let di = i * 4
      rgba[di] = pr[idx]
      rgba[di + 1] = pg[idx]
      rgba[di + 2] = pb[idx]
      rgba[di + 3] = b'\xff'
    }
  }
}

///|
fn Machine::read_cstr(self : Machine, at : Int32) -> String {
  let buf = StringBuilder()
  let mut p = at
  let limit = self.cpu.mem.length()
  let mut n = 0
  while p >= 0 && p < limit && n < 512 {
    let b = self.cpu.mem[p].to_int()
    if b == 0 {
      break
    }
    buf.write_char(b.unsafe_to_char())
    p = p + 1
    n = n + 1
  }
  buf.to_string()
}

///|
fn Machine::write_log(self : Machine, at : Int32, length : Int32) -> Unit {
  if length <= 0 {
    return
  }
  let limit = self.cpu.mem.length()
  let mut cur = self.log[self.log.length() - 1]
  let buf = StringBuilder()
  buf.write_string(cur)
  for i in 0..<length {
    let p = at + i
    if p < 0 || p >= limit {
      break
    }
    let b = self.cpu.mem[p].to_int()
    if b == 10 {
      self.log[self.log.length() - 1] = buf.to_string()
      self.log.push("")
      buf.reset()
      cur = ""
    } else if b >= 32 && b < 127 {
      buf.write_char(b.unsafe_to_char())
    }
  }
  self.log[self.log.length() - 1] = buf.to_string()
  while self.log.length() > LOG_LINES {
    let _ = self.log.remove(0)
  }
}
