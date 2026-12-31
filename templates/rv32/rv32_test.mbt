///|
fn pack_words(words : Array[Int32]) -> Bytes {
  let out = FixedArray::make(words.length() * 4, b'\x00')
  for i in 0..<words.length() {
    let w = words[i]
    let p = i * 4
    out[p] = (w & 0xff).to_byte()
    out[p + 1] = ((w >> 8) & 0xff).to_byte()
    out[p + 2] = ((w >> 16) & 0xff).to_byte()
    out[p + 3] = ((w >> 24) & 0xff).to_byte()
  }
  Bytes::from_array(out)
}

///|
test "RV32IM CPU executes ALU, RV32M mul/div/rem edge cases, unaligned memory, branches, and jumps" {
  // Program at 0x10000:
  // 0: li a0, -100
  // 4: li a1, 7
  // 8: mul a2, a0, a1          -> -700
  // 12: div a3, a0, a1         -> -14
  // 16: rem a4, a0, a1         -> -2
  // 20: div a5, a0, zero       -> -1 (div by zero)
  // 24: rem a6, a0, zero       -> -100 (rem by zero)
  // 28: lui t0, 0x80000        -> INT_MIN (-2147483648)
  // 32: li t1, -1
  // 36: div t2, t0, t1         -> INT_MIN (overflow edge case)
  // 40: rem t3, t0, t1         -> 0
  // 44: mulhu t4, t1, t1       -> 0xfffffffe
  // 48: mulh t5, t1, t1        -> 0
  // 52: mulhsu t6, t1, t1      -> -1
  // 56: lui s0, 0x20           -> 0x20000 (RAM scratch)
  // 60: lui s1, 0x12345        -> 0x12345000
  // 64: addi s1, s1, 0x678     -> 0x12345678
  // 68: sw s1, 1(s0)           -> unaligned store at 0x20001
  // 72: lw s2, 1(s0)           -> unaligned load -> 0x12345678
  // 76: lhu s3, 1(s0)          -> unaligned half -> 0x5678
  // 80: lb s4, 2(s0)           -> 0x56
  // 84: li a7, 1               -> Exit
  // 88: li a0, 42
  // 92: ecall
  let prog = pack_words([
    @rv32.enc_li(10, -100),
    @rv32.enc_li(11, 7),
    @rv32.enc_mul(12, 10, 11),
    @rv32.enc_r(1, 11, 10, 4, 13, 0x33), // div
    @rv32.enc_r(1, 11, 10, 6, 14, 0x33), // rem
    @rv32.enc_r(1, 0, 10, 4, 15, 0x33), // div by 0
    @rv32.enc_r(1, 0, 10, 6, 16, 0x33), // rem by 0
    @rv32.enc_lui(5, -2147483648), // t0 = INT_MIN
    @rv32.enc_li(6, -1), // t1 = -1
    @rv32.enc_r(1, 6, 5, 4, 7, 0x33), // div INT_MIN / -1
    @rv32.enc_r(1, 6, 5, 6, 28, 0x33), // rem INT_MIN % -1
    @rv32.enc_r(1, 6, 6, 3, 29, 0x33), // mulhu(-1, -1)
    @rv32.enc_r(1, 6, 6, 1, 30, 0x33), // mulh(-1, -1)
    @rv32.enc_r(1, 6, 6, 2, 31, 0x33), // mulhsu(-1, -1)
    @rv32.enc_lui(8, 0x20000), // s0 = 0x20000
    @rv32.enc_lui(9, 0x12345000), // s1 = 0x12345000
    @rv32.enc_addi(9, 9, 0x678), // s1 = 0x12345678
    @rv32.enc_sw(9, 8, 1), // sw s1, 1(s0)
    @rv32.enc_lw(18, 8, 1), // lw s2, 1(s0)
    @rv32.enc_i(1, 8, 5, 19, 0x03), // lhu s3, 1(s0)
    @rv32.enc_i(2, 8, 0, 20, 0x03), // lb s4, 2(s0)
    @rv32.enc_li(17, 1), // a7 = Exit
    @rv32.enc_li(10, 42), // a0 = 42
    @rv32.enc_ecall(),
  ])
  let m = @rv32.Machine::new(
    image=prog,
    wad=Bytes::make(0, b'\x00'),
    wad_name="test.wad",
    memory_size=262144,
  )
  let ran = m.run(100)
  assert_eq(ran, 24)
  assert_eq(m.cpu.halted, true)
  assert_eq(m.cpu.fault, None)
  assert_eq(m.exit_code, Some(42))
  assert_eq(m.cpu.x[0], 0)
  assert_eq(m.cpu.x[12], -700)
  assert_eq(m.cpu.x[13], -14)
  assert_eq(m.cpu.x[14], -2)
  assert_eq(m.cpu.x[15], -1)
  assert_eq(m.cpu.x[16], -100)
  assert_eq(m.cpu.x[7], -2147483648)
  assert_eq(m.cpu.x[28], 0)
  assert_eq(m.cpu.x[29], -2) // 0xfffffffe
  assert_eq(m.cpu.x[30], 0)
  assert_eq(m.cpu.x[31], -1)
  assert_eq(m.cpu.x[18], 0x12345678)
  assert_eq(m.cpu.x[19], 0x5678)
  assert_eq(m.cpu.x[20], 0x56)
}

///|
test "RV32IM disassembler spells ABI registers and pseudo-instructions faithfully" {
  assert_eq(@rv32.disassemble(@rv32.enc_nop(), 0x10000), "nop")
  assert_eq(@rv32.disassemble(@rv32.enc_li(13, 0), 0x1008c), "li a3, 0")
  assert_eq(@rv32.disassemble(@rv32.enc_ecall(), 0x10090), "ecall")
  assert_eq(@rv32.disassemble(@rv32.enc_lw(1, 2, 12), 0x10094), "lw ra, 12(sp)")
  assert_eq(@rv32.disassemble(@rv32.enc_lw(8, 2, 8), 0x10098), "lw s0, 8(sp)")
  assert_eq(
    @rv32.disassemble(@rv32.enc_addi(2, 2, 16), 0x1009c),
    "addi sp, sp, 16",
  )
  assert_eq(@rv32.disassemble(@rv32.enc_ret(), 0x100a0), "ret")
  assert_eq(@rv32.disassemble(@rv32.enc_mv(10, 19), 0x10100), "mv a0, s3")
  assert_eq(
    @rv32.disassemble(@rv32.enc_mul(10, 11, 12), 0x10104),
    "mul a0, a1, a2",
  )
  assert_eq(@rv32.disassemble(0x100073, 0x10108), "ebreak")
  assert_eq(@rv32.disassemble(0x0000000f, 0x1010c), "fence")
  assert_eq(@rv32.format_commas(264358472L), "264,358,472")
  assert_eq(@rv32.format_size(16 * 1024 * 1024), "16.0 MB")
  assert_eq(@rv32.format_size(409 * 1024), "409 KB")
}

///|
test "Machine 10-ecall ABI handles Open/Read/Size/Frame palette conversion and Key FIFO" {
  // Build a small program that opens "mini.wad", reads 4 bytes, presents a palette frame, reads a key, exits.
  let wad = b"IWAD"
  let prog = pack_words([
    // Write filename "mini.wad\0" at 0x20000 (done by host test setup below)
    @rv32.enc_lui(10, 0x20000), // a0 = "mini.wad"
    @rv32.enc_li(17, 3), // Open
    @rv32.enc_ecall(), // a0 = fd (0)
    @rv32.enc_mv(8, 10), // s0 = fd
    @rv32.enc_li(17, 5), // Size(fd)
    @rv32.enc_ecall(),
    @rv32.enc_mv(9, 10), // s1 = size (4)
    @rv32.enc_mv(10, 8), // a0 = fd
    @rv32.enc_lui(11, 0x21000), // a1 = dst
    @rv32.enc_li(12, 4), // a2 = count
    @rv32.enc_li(13, 0), // a3 = offset
    @rv32.enc_li(17, 4), // Read
    @rv32.enc_ecall(),
    @rv32.enc_lui(10, 0x22000), // a0 = framebuffer indices
    @rv32.enc_lui(11, 0x23000), // a1 = 256-entry palette
    @rv32.enc_li(17, 8), // Frame
    @rv32.enc_ecall(),
    @rv32.enc_li(17, 9), // Key
    @rv32.enc_ecall(),
    @rv32.enc_mv(18, 10), // s2 = key event
    @rv32.enc_li(10, 0),
    @rv32.enc_li(17, 1), // Exit(0)
    @rv32.enc_ecall(),
  ])
  let m = @rv32.Machine::new(
    image=prog,
    wad~,
    wad_name="mini.wad",
    memory_size=524288,
  )
  m.cpu.load_bytes(0x20000, b"mini.wad\x00")
  // Palette index 7 -> RGB(0xF2, 0xB3, 0x3D) = 0x00F2B33D
  m.cpu.write_i32(0x23000 + 7 * 4, 0x00f2b33d)
  // Pixel (0, 0) = palette index 7
  m.cpu.write_u8(0x22000, 7)
  m.push_key(0xad, true)
  // Run across Frame yield until Exit
  let _ = m.run(64)
  assert_eq(m.frames, 1)
  let _ = m.run(64)
  assert_eq(m.cpu.halted, true)
  assert_eq(m.exit_code, Some(0))
  assert_eq(m.cpu.x[8], 0) // fd
  assert_eq(m.cpu.x[9], 4) // size
  assert_eq(m.cpu.read_u8(0x21000), 'I'.to_int())
  assert_eq(m.cpu.read_u8(0x21003), 'D'.to_int())
  assert_eq(m.cpu.x[18], 0x1ad) // KeyDown 0xad
  assert_eq(m.keys_read, 1)
  // Check RGBA8 pixel 0
  assert_eq(m.rgba[0], b'\xf2')
  assert_eq(m.rgba[1], b'\xb3')
  assert_eq(m.rgba[2], b'\x3d')
  assert_eq(m.rgba[3], b'\xff')
}

///|
test "Built-in RV32IM demo guest boots to 0x010094, steps with register highlight, handles keys, and completes Time demo1" {
  let state = @rv32.WorkbenchState::new(
    memory_size=1048576,
    initial_running=false,
    initial_glass=true,
  )
  // Boots cleanly to sys_sleep yield at 0x010094 with authentic listing
  assert_eq(state.machine.frames, 1)
  assert_eq(state.machine.cpu.pc, 0x010094)
  assert_eq(state.machine.cpu.fault, None)
  let (a0, t0, cur0) = state.listing_row(0)
  let (a1, t1, cur1) = state.listing_row(1)
  let (a2, t2, cur2) = state.listing_row(2)
  assert_eq((a0, t0, cur0), ("01008c", "li a3, 0", false))
  assert_eq((a1, t1, cur1), ("010090", "ecall", false))
  assert_eq((a2, t2, cur2), ("010094", "lw ra, 12(sp)", true))

  // Console captured real guest stdout via ecall 2
  assert_true(state.machine.console_tail(4).length() >= 3)

  // Step 3 instructions: lw ra, lw s0, addi sp, sp, 16 -> sp changes and highlights!
  state.step()
  assert_eq(state.machine.cpu.pc, 0x010098)
  state.step()
  assert_eq(state.machine.cpu.pc, 0x01009c)
  state.step()
  assert_eq(state.machine.cpu.pc, 0x0100a0)
  assert_eq(state.register_changed(2), true) // sp changed by addi sp, sp, 16!
  assert_eq(state.register_changed(0), false) // zero never changes

  // Push Ctrl (fire = 0xa3) and advance Frame: guest RV32IM decrements ammo 50 -> 49!
  assert_eq(
    state.machine.cpu.read_i32(@rv32.DEMO_STATE_ADDR + @rv32.DEMO_OFF_AMMO),
    50,
  )
  state.push_key(0xa3, true)
  state.push_key(0xa3, false)
  state.step_frame()
  assert_eq(state.machine.frames, 2)
  assert_eq(state.machine.keys_read, 2)
  assert_eq(
    state.machine.cpu.read_i32(@rv32.DEMO_STATE_ADDR + @rv32.DEMO_OFF_AMMO),
    49,
  )

  // Reset restores ammo to 50 and frames to 1
  state.reset()
  assert_eq(state.machine.frames, 1)
  assert_eq(
    state.machine.cpu.read_i32(@rv32.DEMO_STATE_ADDR + @rv32.DEMO_OFF_AMMO),
    50,
  )

  // Run full Time demo1 benchmark through real RV32IM execution
  state.toggle_timing()
  assert_eq(state.timing.peek(), true)
  let fake_now : Ref[Double] = Ref(100.0)
  let mut guard_ticks = 0
  while state.timing.peek() && guard_ticks < 200 {
    let _ = state.tick(
      fn() {
        fake_now.val = fake_now.val + 1.5
        fake_now.val
      },
      budget_ms=50.0,
    )
    guard_ticks = guard_ticks + 1
  }
  assert_eq(state.timing.peek(), false)
  assert_true(state.timed_result.peek() is Some(_))
  if state.timed_result.peek() is Some(res) {
    assert_eq(res.frames, 180)
    assert_true(res.fps > 0.0)
    assert_true(res.mips > 0.0)
  }
}

///|
test "RV32 Workbench UI mounts with zero diagnostics, lays out cleanly at 1200x880, and handles toolbar clicks" {
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.reset_bridge()
  let _ = @ui_reactive.take_diagnostics()

  let engine = @engine_core.HeadlessApp::new(width=1200, height=880)
  let state = @rv32.WorkbenchState::new(
    memory_size=1048576,
    initial_running=true,
    initial_glass=true,
  )
  let (_, scope) = @kaguya.mount_headless_direct(
    engine,
    fn() { @rv32.build_rv32_app(state~, frameless=true) },
    diagnostics=true,
  )
  let _ = engine.settle(max_frames=6, step_ms=16.667)

  // Zero reactive diagnostics (ZERO UntrackedRead!)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  let required_ids = [
    "rv32-root", "rv32-titlebar", "rv32-win-min", "rv32-win-max", "rv32-win-close",
    "rv32-toolbar", "rv32-run-btn", "rv32-step-btn", "rv32-frame-btn", "rv32-reset-btn",
    "rv32-glass-btn", "rv32-telemetry", "rv32-bezel", "rv32-tube", "rv32-screen",
    "rv32-legend", "rv32-console", "rv32-inspector", "rv32-status", "rv32-counter-pc",
    "rv32-counter-frames", "rv32-counter-keys", "rv32-counter-insns", "rv32-registers",
    "rv32-reg-zero", "rv32-reg-sp", "rv32-reg-t6", "rv32-listing", "rv32-ins-0",
    "rv32-ins-2", "rv32-ins-8", "rv32-time-btn",
  ]
  for tid in required_ids {
    let rect = engine.query_rect(tid)
    assert_true(rect is Some(_))
    if rect is Some(r) {
      assert_true(r.width > (0.0 : Float))
      assert_true(r.height > (0.0 : Float))
      assert_true(r.x + r.width <= (1201.0 : Float))
      assert_true(r.y + r.height <= (881.0 : Float))
    }
  }

  // Click Pause -> running becomes false; Step -> pc advances; Frame -> frames increases; Glass toggles
  assert_eq(state.running.peek(), true)
  engine.click_by_id("rv32-run-btn")
  let _ = engine.settle(max_frames=3, step_ms=16.667)
  assert_eq(state.running.peek(), false)

  let pc_before = state.machine.cpu.pc
  engine.click_by_id("rv32-step-btn")
  let _ = engine.settle(max_frames=3, step_ms=16.667)
  assert_eq(state.machine.cpu.pc, pc_before + 4)

  let frames_before = state.machine.frames
  engine.click_by_id("rv32-frame-btn")
  let _ = engine.settle(max_frames=3, step_ms=16.667)
  assert_eq(state.machine.frames, frames_before + 1)

  assert_eq(state.glass.peek(), true)
  engine.click_by_id("rv32-glass-btn")
  let _ = engine.settle(max_frames=3, step_ms=16.667)
  assert_eq(state.glass.peek(), false)
  engine.click_by_id("rv32-glass-btn")
  let _ = engine.settle(max_frames=3, step_ms=16.667)
  assert_eq(state.glass.peek(), true)

  // Render full 1200x880 RGBA framebuffer and confirm CRT + HUD + inspector pixels
  let fb = engine.render_framebuffer(bg=@ui_protocol.Color::hex(0x111214U))
  assert_eq(fb.width(), 1200)
  assert_eq(fb.height(), 880)
  let p_bg = fb.pixel_at(4, 4)
  let p_crt = fb.pixel_at(380, 360)
  let p_hud = fb.pixel_at(380, 620)
  assert_true(p_bg != p_crt || p_crt != p_hud)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_dsl.reset_dsl_mounts()
}
