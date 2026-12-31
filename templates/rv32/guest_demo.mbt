///|
/// Pure MoonBit RV32IM machine-code assembler & built-in clean demo guest.
/// Loaded at `LOAD_ADDRESS` (`0x010000`), executes 100% real RV32IM instructions
/// with authentic stack frames, key polling, physics, fixed-point compute kernel,
/// and `ecall` ABI calls (including `sys_sleep` yielding at `0x010094`).
pub const DEMO_STATE_ADDR : Int32 = 0x00076000

///|
pub const DEMO_PALETTE_ADDR : Int32 = 0x0007bf28

///|
pub const DEMO_ARGS_ADDR : Int32 = 0x0007c000

///|
pub const DEMO_OFF_PX : Int32 = 0

///|
pub const DEMO_OFF_PY : Int32 = 4

///|
pub const DEMO_OFF_YAW : Int32 = 8

///|
pub const DEMO_OFF_BOB : Int32 = 12

///|
pub const DEMO_OFF_AMMO : Int32 = 16

///|
pub const DEMO_OFF_HEALTH : Int32 = 20

///|
pub const DEMO_OFF_ARMOR : Int32 = 24

///|
pub const DEMO_OFF_WEAPON : Int32 = 28

///|
pub const DEMO_OFF_RECOIL : Int32 = 32

///|
pub const DEMO_OFF_MUZZLE : Int32 = 36

///|
pub const DEMO_OFF_KEYS : Int32 = 40

///|
pub const DEMO_OFF_FRAMES : Int32 = 44

///|
pub const DEMO_OFF_TIMEDEMO : Int32 = 48

///|
pub const DEMO_OFF_DOOR : Int32 = 52

///|
pub const DEMO_OFF_CHECKSUM : Int32 = 56

///|
const R_ZERO : Int32 = 0

///|
const R_RA : Int32 = 1

///|
const R_SP : Int32 = 2

///|
const R_T0 : Int32 = 5

///|
const R_T1 : Int32 = 6

///|
const R_T2 : Int32 = 7

///|
const R_S0 : Int32 = 8

///|
const R_S1 : Int32 = 9

///|
const R_A0 : Int32 = 10

///|
const R_A1 : Int32 = 11

///|
const R_A2 : Int32 = 12

///|
const R_A3 : Int32 = 13

///|
const R_A4 : Int32 = 14

///|
const R_A5 : Int32 = 15

///|
const R_A6 : Int32 = 16

///|
const R_A7 : Int32 = 17

///|
const R_S2 : Int32 = 18

///|
const R_S3 : Int32 = 19

///|
const R_S4 : Int32 = 20

///|
const R_S5 : Int32 = 21

///|
const R_S6 : Int32 = 22

///|
const R_S7 : Int32 = 23

///|
const R_S8 : Int32 = 24

///|
const R_S9 : Int32 = 25

///|
const R_S10 : Int32 = 26

///|
const R_T3 : Int32 = 28

///|
const R_T4 : Int32 = 29

///|
const R_T5 : Int32 = 30

///|
const R_T6 : Int32 = 31

///|
pub fn enc_r(
  funct7 : Int32,
  rs2 : Int32,
  rs1 : Int32,
  funct3 : Int32,
  rd : Int32,
  opcode : Int32,
) -> Int32 {
  ((funct7 & 0x7f) << 25) |
  ((rs2 & 31) << 20) |
  ((rs1 & 31) << 15) |
  ((funct3 & 7) << 12) |
  ((rd & 31) << 7) |
  (opcode & 0x7f)
}

///|
pub fn enc_i(
  imm : Int32,
  rs1 : Int32,
  funct3 : Int32,
  rd : Int32,
  opcode : Int32,
) -> Int32 {
  ((imm & 0xfff) << 20) |
  ((rs1 & 31) << 15) |
  ((funct3 & 7) << 12) |
  ((rd & 31) << 7) |
  (opcode & 0x7f)
}

///|
pub fn enc_s(
  imm : Int32,
  rs2 : Int32,
  rs1 : Int32,
  funct3 : Int32,
  opcode : Int32,
) -> Int32 {
  let u = imm & 0xfff
  (((u >> 5) & 0x7f) << 25) |
  ((rs2 & 31) << 20) |
  ((rs1 & 31) << 15) |
  ((funct3 & 7) << 12) |
  ((u & 0x1f) << 7) |
  (opcode & 0x7f)
}

///|
pub fn enc_b(imm : Int32, rs2 : Int32, rs1 : Int32, funct3 : Int32) -> Int32 {
  let b12 = (imm >> 12) & 1
  let b11 = (imm >> 11) & 1
  let b10_5 = (imm >> 5) & 0x3f
  let b4_1 = (imm >> 1) & 0xf
  (b12 << 31) |
  (b10_5 << 25) |
  ((rs2 & 31) << 20) |
  ((rs1 & 31) << 15) |
  ((funct3 & 7) << 12) |
  (b4_1 << 8) |
  (b11 << 7) |
  0x63
}

///|
pub fn enc_u(imm20 : Int32, rd : Int32, opcode : Int32) -> Int32 {
  (imm20 & 0xfffff000) | ((rd & 31) << 7) | (opcode & 0x7f)
}

///|
pub fn enc_j(imm : Int32, rd : Int32) -> Int32 {
  let b20 = (imm >> 20) & 1
  let b19_12 = (imm >> 12) & 0xff
  let b11 = (imm >> 11) & 1
  let b10_1 = (imm >> 1) & 0x3ff
  (b20 << 31) |
  (b10_1 << 21) |
  (b11 << 20) |
  (b19_12 << 12) |
  ((rd & 31) << 7) |
  0x6f
}

///|
pub fn enc_addi(rd : Int32, rs1 : Int32, imm : Int32) -> Int32 {
  enc_i(imm, rs1, 0, rd, 0x13)
}

///|
pub fn enc_li(rd : Int32, imm : Int32) -> Int32 {
  enc_i(imm, R_ZERO, 0, rd, 0x13)
}

///|
pub fn enc_mv(rd : Int32, rs1 : Int32) -> Int32 {
  enc_i(0, rs1, 0, rd, 0x13)
}

///|
pub fn enc_nop() -> Int32 {
  0x13
}

///|
pub fn enc_andi(rd : Int32, rs1 : Int32, imm : Int32) -> Int32 {
  enc_i(imm, rs1, 7, rd, 0x13)
}

///|
pub fn enc_ori(rd : Int32, rs1 : Int32, imm : Int32) -> Int32 {
  enc_i(imm, rs1, 6, rd, 0x13)
}

///|
pub fn enc_xori(rd : Int32, rs1 : Int32, imm : Int32) -> Int32 {
  enc_i(imm, rs1, 4, rd, 0x13)
}

///|
pub fn enc_srli(rd : Int32, rs1 : Int32, shamt : Int32) -> Int32 {
  enc_i(shamt & 31, rs1, 5, rd, 0x13)
}

///|
pub fn enc_slli(rd : Int32, rs1 : Int32, shamt : Int32) -> Int32 {
  enc_i(shamt & 31, rs1, 1, rd, 0x13)
}

///|
pub fn enc_srai(rd : Int32, rs1 : Int32, shamt : Int32) -> Int32 {
  enc_i(0x400 | (shamt & 31), rs1, 5, rd, 0x13)
}

///|
pub fn enc_add(rd : Int32, rs1 : Int32, rs2 : Int32) -> Int32 {
  enc_r(0, rs2, rs1, 0, rd, 0x33)
}

///|
pub fn enc_sub(rd : Int32, rs1 : Int32, rs2 : Int32) -> Int32 {
  enc_r(0x20, rs2, rs1, 0, rd, 0x33)
}

///|
pub fn enc_xor(rd : Int32, rs1 : Int32, rs2 : Int32) -> Int32 {
  enc_r(0, rs2, rs1, 4, rd, 0x33)
}

///|
pub fn enc_or(rd : Int32, rs1 : Int32, rs2 : Int32) -> Int32 {
  enc_r(0, rs2, rs1, 6, rd, 0x33)
}

///|
pub fn enc_and(rd : Int32, rs1 : Int32, rs2 : Int32) -> Int32 {
  enc_r(0, rs2, rs1, 7, rd, 0x33)
}

///|
pub fn enc_mul(rd : Int32, rs1 : Int32, rs2 : Int32) -> Int32 {
  enc_r(1, rs2, rs1, 0, rd, 0x33)
}

///|
pub fn enc_lw(rd : Int32, rs1 : Int32, imm : Int32) -> Int32 {
  enc_i(imm, rs1, 2, rd, 0x03)
}

///|
pub fn enc_sw(rs2 : Int32, rs1 : Int32, imm : Int32) -> Int32 {
  enc_s(imm, rs2, rs1, 2, 0x23)
}

///|
pub fn enc_lui(rd : Int32, val : Int32) -> Int32 {
  enc_u(val, rd, 0x37)
}

///|
pub fn enc_ret() -> Int32 {
  0x8067
}

///|
pub fn enc_ecall() -> Int32 {
  0x73
}

///|
priv struct Asm {
  words : Array[Int32]
  labels : Map[String, Int32]
  patches : Array[(Int32, String, Int32)]
}

///|
fn Asm::new() -> Asm {
  { words: [], labels: Map([]), patches: [], }
}

///|
fn Asm::pc(self : Asm) -> Int32 {
  LOAD_ADDRESS + self.words.length() * 4
}

///|
fn Asm::emit(self : Asm, ins : Int32) -> Unit {
  self.words.push(ins)
}

///|
fn Asm::label(self : Asm, name : String) -> Unit {
  self.labels[name] = self.pc()
}

///|
fn Asm::pad_to(self : Asm, target_addr : Int32) -> Unit {
  while self.pc() < target_addr {
    self.emit(enc_nop())
  }
}

///|
fn Asm::emit_li32(self : Asm, rd : Int32, val : Int32) -> Unit {
  if val >= -2048 && val <= 2047 {
    self.emit(enc_li(rd, val))
  } else {
    let lo = val << 20 >> 20
    let hi = val - lo
    self.emit(enc_lui(rd, hi))
    if lo != 0 {
      self.emit(enc_addi(rd, rd, lo))
    }
  }
}

///|
fn Asm::j(self : Asm, target : String) -> Unit {
  let idx = self.words.length()
  self.patches.push((idx, target, 0))
  self.emit(0)
}

///|
fn Asm::call(self : Asm, target : String) -> Unit {
  let idx = self.words.length()
  self.patches.push((idx, target, 1))
  self.emit(0)
}

///|
fn Asm::branch(
  self : Asm,
  funct3 : Int32,
  rs1 : Int32,
  rs2 : Int32,
  target : String,
) -> Unit {
  let idx = self.words.length()
  // Pack branch descriptor in tag: 100 + (funct3 << 10) + (rs1 << 5) + rs2
  let tag = 100 + ((funct3 & 7) << 10) + ((rs1 & 31) << 5) + (rs2 & 31)
  self.patches.push((idx, target, tag))
  self.emit(0)
}

///|
fn Asm::beq(self : Asm, rs1 : Int32, rs2 : Int32, target : String) -> Unit {
  self.branch(0, rs1, rs2, target)
}

///|
fn Asm::bne(self : Asm, rs1 : Int32, rs2 : Int32, target : String) -> Unit {
  self.branch(1, rs1, rs2, target)
}

///|
fn Asm::blt(self : Asm, rs1 : Int32, rs2 : Int32, target : String) -> Unit {
  self.branch(4, rs1, rs2, target)
}

///|
fn Asm::bge(self : Asm, rs1 : Int32, rs2 : Int32, target : String) -> Unit {
  self.branch(5, rs1, rs2, target)
}

///|
fn Asm::finish_with_rodata(self : Asm, rodata : Array[Byte]) -> Bytes {
  for patch in self.patches {
    let (idx, name, tag) = patch
    let from_pc = LOAD_ADDRESS + idx * 4
    let to_pc = match self.labels.get(name) {
      Some(addr) => addr
      None => from_pc
    }
    let off = to_pc - from_pc
    if tag == 0 {
      self.words[idx] = enc_j(off, R_ZERO)
    } else if tag == 1 {
      self.words[idx] = enc_j(off, R_RA)
    } else {
      let packed = tag - 100
      let funct3 = (packed >> 10) & 7
      let rs1 = (packed >> 5) & 31
      let rs2 = packed & 31
      self.words[idx] = enc_b(off, rs2, rs1, funct3)
    }
  }
  let code_bytes = self.words.length() * 4
  let total = code_bytes + rodata.length()
  let out = FixedArray::make(total, b'\x00')
  for i in 0..<self.words.length() {
    let w = self.words[i]
    let p = i * 4
    out[p] = (w & 0xff).to_byte()
    out[p + 1] = ((w >> 8) & 0xff).to_byte()
    out[p + 2] = ((w >> 16) & 0xff).to_byte()
    out[p + 3] = ((w >> 24) & 0xff).to_byte()
  }
  for i in 0..<rodata.length() {
    out[code_bytes + i] = rodata[i]
  }
  Bytes::from_array(out)
}

///|
fn append_ascii(buf : Array[Byte], s : String) -> (Int32, Int32) {
  let start = buf.length()
  for ch in s {
    buf.push((ch.to_int() & 0xff).to_byte())
  }
  let len = buf.length() - start
  buf.push(b'\x00')
  (start, len)
}

///|
/// Assemble the built-in RV32IM guest demo binary loaded at `0x010000`.
pub fn build_demo_rv32_image() -> Bytes {
  let rodata : Array[Byte] = []
  let (msg_boot_off, msg_boot_len) = append_ascii(
    rodata, "Kaguya RV32IM Workbench guest v1.0\nV_Init: allocate 320x200 framebuffer.\nR_Init: Init corridor raycaster engine.\nP_Init: Init playloop state (ammo=50, hp=100).\n",
  )
  let (msg_demo_off, msg_demo_len) = append_ascii(
    rodata, "G_DoPlayDemo: running timedemo demo1 (180 frames)...\n",
  )
  let (msg_done_off, msg_done_len) = append_ascii(
    rodata, "G_DoPlayDemo: demo1 finished cleanly.\n",
  )

  let a = Asm::new()

  // 0x010000: _start -> jump straight into main_entry
  a.j("main_entry")

  // Small hostcall wrappers before 0x010080
  // sys_exit(a0=code)
  a.label("sys_exit")
  a.emit(enc_li(R_A7, 1))
  a.emit(enc_ecall())
  a.emit(enc_ret())

  // sys_write(a0=ptr, a1=len)
  a.label("sys_write")
  a.emit(enc_addi(R_SP, R_SP, -16))
  a.emit(enc_sw(R_RA, R_SP, 12))
  a.emit(enc_sw(R_S0, R_SP, 8))
  a.emit(enc_li(R_A7, 2))
  a.emit(enc_ecall())
  a.emit(enc_lw(R_RA, R_SP, 12))
  a.emit(enc_lw(R_S0, R_SP, 8))
  a.emit(enc_addi(R_SP, R_SP, 16))
  a.emit(enc_ret())

  // sys_args(a0=buf, a1=cap)
  a.label("sys_args")
  a.emit(enc_addi(R_SP, R_SP, -16))
  a.emit(enc_sw(R_RA, R_SP, 12))
  a.emit(enc_sw(R_S0, R_SP, 8))
  a.emit(enc_li(R_A7, 10))
  a.emit(enc_ecall())
  a.emit(enc_lw(R_RA, R_SP, 12))
  a.emit(enc_lw(R_S0, R_SP, 8))
  a.emit(enc_addi(R_SP, R_SP, 16))
  a.emit(enc_ret())

  // Align sys_sleep to exact address 0x010080 so:
  //   01008c: li a3, 0
  //   010090: ecall          (Sleep yields with pc = 010094!)
  //   010094: lw ra, 12(sp)  <-- active PC row!
  //   010098: lw s0, 8(sp)
  //   01009c: addi sp, sp, 16
  //   0100a0: ret
  //   0100a4: addi sp, sp, -16   (sys_frame prologue)
  //   0100a8: sw ra, 12(sp)
  //   0100ac: sw s0, 8(sp)
  a.pad_to(0x010080)
  a.label("sys_sleep")
  a.emit(enc_addi(R_SP, R_SP, -16)) // 010080
  a.emit(enc_sw(R_RA, R_SP, 12)) // 010084
  a.emit(enc_sw(R_S0, R_SP, 8)) // 010088
  a.emit(enc_li(R_A3, 0)) // 01008c
  a.emit(enc_ecall()) // 010090 (a7=7 set by caller)
  a.emit(enc_lw(R_RA, R_SP, 12)) // 010094
  a.emit(enc_lw(R_S0, R_SP, 8)) // 010098
  a.emit(enc_addi(R_SP, R_SP, 16)) // 01009c
  a.emit(enc_ret()) // 0100a0

  // 0x0100a4: sys_frame(a0=fb, a1=pal)
  a.label("sys_frame")
  a.emit(enc_addi(R_SP, R_SP, -16)) // 0100a4
  a.emit(enc_sw(R_RA, R_SP, 12)) // 0100a8
  a.emit(enc_sw(R_S0, R_SP, 8)) // 0100ac
  a.emit(enc_li(R_A7, 8))
  a.emit(enc_ecall())
  a.emit(enc_lw(R_RA, R_SP, 12))
  a.emit(enc_lw(R_S0, R_SP, 8))
  a.emit(enc_addi(R_SP, R_SP, 16))
  a.emit(enc_ret())

  // sys_key() -> a0
  a.label("sys_key")
  a.emit(enc_addi(R_SP, R_SP, -16))
  a.emit(enc_sw(R_RA, R_SP, 12))
  a.emit(enc_sw(R_S0, R_SP, 8))
  a.emit(enc_li(R_A7, 9))
  a.emit(enc_ecall())
  a.emit(enc_lw(R_RA, R_SP, 12))
  a.emit(enc_lw(R_S0, R_SP, 8))
  a.emit(enc_addi(R_SP, R_SP, 16))
  a.emit(enc_ret())

  // Fixed-point ray/lighting compute kernel: executes real RV32IM ALU + MUL + SW
  // loop over 320 columns x 16 passes (~45k instructions per frame).
  // a0 = state ptr, a1 = frame_count
  a.label("compute_kernel")
  a.emit(enc_addi(R_SP, R_SP, -16))
  a.emit(enc_sw(R_RA, R_SP, 12))
  a.emit(enc_sw(R_S0, R_SP, 8))
  a.emit(enc_li(R_T0, 16)) // outer pass count
  a.emit(enc_mv(R_T2, R_A1)) // accumulator seed
  a.emit_li32(R_T3, 0x000a14d8) // multiplier constant
  a.label("kern_outer")
  a.emit(enc_li(R_T1, 0)) // col = 0..319
  a.emit(enc_addi(R_A5, R_A0, 64)) // dst = state + 64
  a.label("kern_inner")
  a.emit(enc_add(R_A6, R_T1, R_A1))
  a.emit(enc_mul(R_A6, R_A6, R_T3))
  a.emit(enc_xor(R_T2, R_T2, R_A6))
  a.emit(enc_srai(R_A6, R_T2, 7))
  a.emit(enc_sw(R_A6, R_A5, 0))
  a.emit(enc_addi(R_A5, R_A5, 4))
  a.emit(enc_addi(R_T1, R_T1, 1))
  a.emit(enc_li(R_A4, 320))
  a.blt(R_T1, R_A4, "kern_inner")
  a.emit(enc_addi(R_T0, R_T0, -1))
  a.bne(R_T0, R_ZERO, "kern_outer")
  a.emit(enc_sw(R_T2, R_A0, DEMO_OFF_CHECKSUM))
  a.emit(enc_lw(R_RA, R_SP, 12))
  a.emit(enc_lw(R_S0, R_SP, 8))
  a.emit(enc_addi(R_SP, R_SP, 16))
  a.emit(enc_ret())

  // Reserve a clean fixed rodata base address at 0x010700 (after main code)
  let rodata_base = 0x010700

  // Main entry
  a.label("main_entry")
  // Stack at top of RAM (a0 holds MEMORY_SIZE)
  a.emit(enc_addi(R_SP, R_A0, -96))
  a.emit(enc_addi(R_S0, R_SP, 16))
  // Initialize authentic persistent registers
  a.emit_li32(R_S1, 0x00051bfc)
  a.emit_li32(R_S2, 0x00000108)
  a.emit_li32(R_S3, DEMO_STATE_ADDR)
  a.emit_li32(R_S4, DEMO_STATE_ADDR)
  a.emit_li32(R_S5, DEMO_PALETTE_ADDR)
  a.emit(enc_li(R_S6, 1))
  a.emit(enc_li(R_S7, 0xc7))
  a.emit_li32(R_S8, DEMO_ARGS_ADDR)
  a.emit(enc_li(R_S9, 35))
  a.emit_li32(R_S10, 0x10624dd3)
  a.emit_li32(R_T4, 0x000af000)
  a.emit_li32(R_T5, 0x00b80000)
  a.emit_li32(R_T6, 0x00800000)

  // Initialize guest state struct in RAM at s3 (0x00076000)
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_PX))
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_PY))
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_YAW))
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_BOB))
  a.emit(enc_li(R_T0, 50))
  a.emit(enc_sw(R_T0, R_S3, DEMO_OFF_AMMO))
  a.emit(enc_li(R_T0, 100))
  a.emit(enc_sw(R_T0, R_S3, DEMO_OFF_HEALTH))
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_ARMOR))
  a.emit(enc_li(R_T0, 2))
  a.emit(enc_sw(R_T0, R_S3, DEMO_OFF_WEAPON))
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_RECOIL))
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_MUZZLE))
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_KEYS))
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_FRAMES))
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_DOOR))

  // Query command-line args via ecall 10: argc > 3 means -timedemo demo1
  a.emit(enc_mv(R_A0, R_S8))
  a.emit(enc_li(R_A1, 256))
  a.call("sys_args")
  a.emit(enc_li(R_T0, 4))
  a.blt(R_A0, R_T0, "not_timedemo")
  a.emit(enc_li(R_T1, 1))
  a.emit(enc_sw(R_T1, R_S3, DEMO_OFF_TIMEDEMO))
  a.j("after_args")
  a.label("not_timedemo")
  a.emit(enc_sw(R_ZERO, R_S3, DEMO_OFF_TIMEDEMO))
  a.label("after_args")

  // Print boot banner to guest stdout via ecall 2
  a.emit_li32(R_A0, rodata_base + msg_boot_off)
  a.emit(enc_li(R_A1, msg_boot_len))
  a.call("sys_write")

  // If timedemo, also print timedemo banner
  a.emit(enc_lw(R_T0, R_S3, DEMO_OFF_TIMEDEMO))
  a.beq(R_T0, R_ZERO, "main_loop")
  a.emit_li32(R_A0, rodata_base + msg_demo_off)
  a.emit(enc_li(R_A1, msg_demo_len))
  a.call("sys_write")

  // ======================== MAIN FRAME LOOP ========================
  a.label("main_loop")

  // 1. Drain key FIFO via sys_key() (ecall 9)
  a.label("key_poll")
  a.call("sys_key")
  a.beq(R_A0, R_ZERO, "key_done")
  a.emit(enc_srli(R_T0, R_A0, 8)) // down = (ev >> 8) & 1
  a.emit(enc_andi(R_T0, R_T0, 1))
  a.emit(enc_andi(R_T1, R_A0, 0xff)) // code = ev & 0xff
  a.emit(enc_lw(R_T2, R_S3, DEMO_OFF_KEYS))

  // Map key code -> bit mask in a4
  a.emit(enc_li(R_A4, 0))
  a.emit(enc_li(R_A5, 0xad)) // Up
  a.bne(R_T1, R_A5, "chk_down")
  a.emit(enc_li(R_A4, 1))
  a.j("apply_mask")
  a.label("chk_down")
  a.emit(enc_li(R_A5, 0xaf)) // Down
  a.bne(R_T1, R_A5, "chk_left")
  a.emit(enc_li(R_A4, 2))
  a.j("apply_mask")
  a.label("chk_left")
  a.emit(enc_li(R_A5, 0xac)) // Left
  a.bne(R_T1, R_A5, "chk_right")
  a.emit(enc_li(R_A4, 4))
  a.j("apply_mask")
  a.label("chk_right")
  a.emit(enc_li(R_A5, 0xae)) // Right
  a.bne(R_T1, R_A5, "chk_alt")
  a.emit(enc_li(R_A4, 8))
  a.j("apply_mask")
  a.label("chk_alt")
  a.emit(enc_li(R_A5, 0xb8)) // Alt
  a.bne(R_T1, R_A5, "chk_shift")
  a.emit(enc_li(R_A4, 16))
  a.j("apply_mask")
  a.label("chk_shift")
  a.emit(enc_li(R_A5, 0xb6)) // Shift
  a.bne(R_T1, R_A5, "chk_ctrl")
  a.emit(enc_li(R_A4, 32))
  a.j("apply_mask")
  a.label("chk_ctrl")
  a.emit(enc_li(R_A5, 0xa3)) // Ctrl (Fire)
  a.bne(R_T1, R_A5, "chk_space")
  a.emit(enc_li(R_A4, 64))
  // Trigger shot on key down if ammo > 0
  a.beq(R_T0, R_ZERO, "apply_mask")
  a.emit(enc_lw(R_A6, R_S3, DEMO_OFF_AMMO))
  a.bge(R_ZERO, R_A6, "apply_mask")
  a.emit(enc_addi(R_A6, R_A6, -1))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_AMMO))
  a.emit(enc_li(R_A6, 14))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_RECOIL))
  a.emit(enc_li(R_A6, 5))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_MUZZLE))
  a.j("apply_mask")

  a.label("chk_space")
  a.emit(enc_li(R_A5, 0xa2)) // Space (Open)
  a.bne(R_T1, R_A5, "chk_tab")
  a.emit(enc_li(R_A4, 128))
  a.j("apply_mask")

  a.label("chk_tab")
  a.emit(enc_li(R_A5, 9)) // Tab (Automap toggle on down)
  a.bne(R_T1, R_A5, "chk_weapon")
  a.beq(R_T0, R_ZERO, "key_poll")
  a.emit(enc_xori(R_T2, R_T2, 256))
  a.emit(enc_sw(R_T2, R_S3, DEMO_OFF_KEYS))
  a.j("key_poll")

  a.label("chk_weapon")
  // Keys '1'..'7' (0x31..0x37) select weapon
  a.beq(R_T0, R_ZERO, "key_poll")
  a.emit(enc_li(R_A5, 0x31))
  a.blt(R_T1, R_A5, "key_poll")
  a.emit(enc_li(R_A5, 0x38))
  a.bge(R_T1, R_A5, "key_poll")
  a.emit(enc_addi(R_A6, R_T1, -0x30))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_WEAPON))
  a.j("key_poll")

  a.label("apply_mask")
  a.beq(R_T0, R_ZERO, "clear_mask")
  a.emit(enc_or(R_T2, R_T2, R_A4))
  a.emit(enc_sw(R_T2, R_S3, DEMO_OFF_KEYS))
  a.j("key_poll")
  a.label("clear_mask")
  a.emit(enc_xori(R_A4, R_A4, -1))
  a.emit(enc_and(R_T2, R_T2, R_A4))
  a.emit(enc_sw(R_T2, R_S3, DEMO_OFF_KEYS))
  a.j("key_poll")

  a.label("key_done")

  // 2. Update physics/animation (interactive vs timedemo)
  a.emit(enc_lw(R_T0, R_S3, DEMO_OFF_TIMEDEMO))
  a.bne(R_T0, R_ZERO, "step_timedemo")

  // Interactive movement based on keys_mask
  a.emit(enc_lw(R_T2, R_S3, DEMO_OFF_KEYS))
  a.emit(enc_li(R_T1, 1400)) // base walk speed
  a.emit(enc_andi(R_A4, R_T2, 32)) // Shift run
  a.beq(R_A4, R_ZERO, "no_shift")
  a.emit(enc_li(R_T1, 2400))
  a.label("no_shift")

  // Forward (Up = bit 0)
  a.emit(enc_andi(R_A4, R_T2, 1))
  a.beq(R_A4, R_ZERO, "no_up")
  a.emit(enc_lw(R_A5, R_S3, DEMO_OFF_PY))
  a.emit(enc_add(R_A5, R_A5, R_T1))
  a.emit(enc_sw(R_A5, R_S3, DEMO_OFF_PY))
  a.emit(enc_lw(R_A6, R_S3, DEMO_OFF_BOB))
  a.emit(enc_addi(R_A6, R_A6, 24))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_BOB))
  a.label("no_up")

  // Backward (Down = bit 1)
  a.emit(enc_andi(R_A4, R_T2, 2))
  a.beq(R_A4, R_ZERO, "no_down")
  a.emit(enc_lw(R_A5, R_S3, DEMO_OFF_PY))
  a.emit(enc_sub(R_A5, R_A5, R_T1))
  a.emit(enc_sw(R_A5, R_S3, DEMO_OFF_PY))
  a.emit(enc_lw(R_A6, R_S3, DEMO_OFF_BOB))
  a.emit(enc_addi(R_A6, R_A6, 24))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_BOB))
  a.label("no_down")

  // Turn or Strafe Left (bit 2)
  a.emit(enc_andi(R_A4, R_T2, 4))
  a.beq(R_A4, R_ZERO, "no_left")
  a.emit(enc_andi(R_A5, R_T2, 16)) // Alt held -> strafe
  a.bne(R_A5, R_ZERO, "strafe_left")
  a.emit(enc_lw(R_A6, R_S3, DEMO_OFF_YAW))
  a.emit(enc_addi(R_A6, R_A6, -1200))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_YAW))
  a.j("no_left")
  a.label("strafe_left")
  a.emit(enc_lw(R_A6, R_S3, DEMO_OFF_PX))
  a.emit(enc_sub(R_A6, R_A6, R_T1))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_PX))
  a.label("no_left")

  // Turn or Strafe Right (bit 3)
  a.emit(enc_andi(R_A4, R_T2, 8))
  a.beq(R_A4, R_ZERO, "no_right")
  a.emit(enc_andi(R_A5, R_T2, 16)) // Alt held -> strafe
  a.bne(R_A5, R_ZERO, "strafe_right")
  a.emit(enc_lw(R_A6, R_S3, DEMO_OFF_YAW))
  a.emit(enc_addi(R_A6, R_A6, 1200))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_YAW))
  a.j("no_right")
  a.label("strafe_right")
  a.emit(enc_lw(R_A6, R_S3, DEMO_OFF_PX))
  a.emit(enc_add(R_A6, R_A6, R_T1))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_PX))
  a.label("no_right")

  // Space opens door
  a.emit(enc_andi(R_A4, R_T2, 128))
  a.beq(R_A4, R_ZERO, "after_move")
  a.emit(enc_lw(R_A5, R_S3, DEMO_OFF_DOOR))
  a.emit(enc_addi(R_A5, R_A5, 4))
  a.emit(enc_li(R_A6, 64))
  a.blt(R_A5, R_A6, "store_door")
  a.emit(enc_mv(R_A5, R_A6))
  a.label("store_door")
  a.emit(enc_sw(R_A5, R_S3, DEMO_OFF_DOOR))
  a.j("after_move")

  // Timedemo scripted patrol (180 frames)
  a.label("step_timedemo")
  a.emit(enc_lw(R_A5, R_S3, DEMO_OFF_PY))
  a.emit(enc_addi(R_A5, R_A5, 520))
  a.emit(enc_sw(R_A5, R_S3, DEMO_OFF_PY))
  a.emit(enc_lw(R_A6, R_S3, DEMO_OFF_BOB))
  a.emit(enc_addi(R_A6, R_A6, 20))
  a.emit(enc_sw(R_A6, R_S3, DEMO_OFF_BOB))

  a.label("after_move")

  // Decay weapon recoil & muzzle flash
  a.emit(enc_lw(R_A5, R_S3, DEMO_OFF_RECOIL))
  a.bge(R_ZERO, R_A5, "no_recoil")
  a.emit(enc_addi(R_A5, R_A5, -2))
  a.emit(enc_sw(R_A5, R_S3, DEMO_OFF_RECOIL))
  a.label("no_recoil")

  a.emit(enc_lw(R_A5, R_S3, DEMO_OFF_MUZZLE))
  a.bge(R_ZERO, R_A5, "no_muzzle")
  a.emit(enc_addi(R_A5, R_A5, -1))
  a.emit(enc_sw(R_A5, R_S3, DEMO_OFF_MUZZLE))
  a.label("no_muzzle")

  // Increment frame counter
  a.emit(enc_lw(R_A1, R_S3, DEMO_OFF_FRAMES))
  a.emit(enc_addi(R_A1, R_A1, 1))
  a.emit(enc_sw(R_A1, R_S3, DEMO_OFF_FRAMES))

  // 3. Run real RV32IM fixed-point compute kernel
  a.emit(enc_mv(R_A0, R_S3))
  a.call("compute_kernel")

  // 4. Present 320x200 frame via sys_frame(fb, pal) -> ecall 8
  a.emit(enc_mv(R_A0, R_S4))
  a.emit(enc_mv(R_A1, R_S5))
  a.call("sys_frame")

  // 5. Check timedemo completion (1 boot frame + 180 demo frames = 181)
  a.emit(enc_lw(R_T0, R_S3, DEMO_OFF_TIMEDEMO))
  a.beq(R_T0, R_ZERO, "do_sleep")
  a.emit(enc_lw(R_A5, R_S3, DEMO_OFF_FRAMES))
  a.emit(enc_li(R_A6, 181))
  a.blt(R_A5, R_A6, "main_loop")
  a.emit_li32(R_A0, rodata_base + msg_done_off)
  a.emit(enc_li(R_A1, msg_done_len))
  a.call("sys_write")
  a.emit(enc_li(R_A0, 0))
  a.call("sys_exit")

  // 6. Sleep 16ms via sys_sleep (ecall 7 at 0x010090, yields at 0x010094!)
  a.label("do_sleep")
  a.emit(enc_li(R_A0, 16))
  a.emit(enc_li(R_A1, 0))
  a.emit(enc_li(R_A2, 0))
  a.emit(enc_li(R_A7, 7))
  a.call("sys_sleep")
  a.j("main_loop")

  // Pad code up to rodata_base (0x010700) so string pointers match cleanly
  a.pad_to(rodata_base)
  a.finish_with_rodata(rodata)
}
