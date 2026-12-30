///|
test "sk16 custom shaders validate, compile cleanly to HLSL50, and render" {
  let plate = @sequencer.metal_plate_effect()
  let meter = @sequencer.sk16_meter_effect()
  let knob = @sequencer.sk16_knob_effect()
  let pad = @sequencer.sk16_pad_effect()

  assert_true(plate.validate() is Ok(_))
  assert_true(meter.validate() is Ok(_))
  assert_true(knob.validate() is Ok(_))
  assert_true(pad.validate() is Ok(_))

  let plate_hlsl = @ui_shader.compile_effect(
    plate,
    @ui_shader.EffectTarget::Hlsl50,
  )
  let meter_hlsl = @ui_shader.compile_effect(
    meter,
    @ui_shader.EffectTarget::Hlsl50,
  )
  let knob_hlsl = @ui_shader.compile_effect(
    knob,
    @ui_shader.EffectTarget::Hlsl50,
  )
  let pad_hlsl = @ui_shader.compile_effect(pad, @ui_shader.EffectTarget::Hlsl50)

  for hlsl in [plate_hlsl, meter_hlsl, knob_hlsl, pad_hlsl] {
    assert_true(hlsl.length() > 100)
    assert_true(hlsl.contains("ps_effect"))
    assert_true(hlsl.contains("SV_Target"))
  }

  let plate_rgba = @ui_shader.render_effect_rgba(
    plate,
    32,
    24,
    params=[0.0, 1.0, 0.42, 0.36],
    time=0.05,
    quality=@ui_protocol.EffectQuality::Full,
  )
  assert_eq(plate_rgba.length(), 32 * 24 * 4)

  let meter_params : Array[Float] = [
    0.92, 0.85, 0.72, 0.60, 0.78, 0.84, 0.70, 0.58, 0.46, 0.52, 0.66, 0.78, 0.88,
    0.80, 0.64, 0.45, 0.0, 1.0, 0.706, 0.361,
  ]
  let meter_rgba = @ui_shader.render_effect_rgba(
    meter,
    64,
    24,
    params=meter_params,
    time=0.04,
    quality=@ui_protocol.EffectQuality::Full,
  )
  assert_eq(meter_rgba.length(), 64 * 24 * 4)

  let knob_rgba = @ui_shader.render_effect_rgba(
    knob,
    48,
    48,
    params=[0.59, 0.0, 1.0, 0.42, 0.36],
    time=0.05,
    quality=@ui_protocol.EffectQuality::Full,
  )
  assert_eq(knob_rgba.length(), 48 * 48 * 4)

  let pad_rgba = @ui_shader.render_effect_rgba(
    pad,
    36,
    36,
    params=[1.0, 1.0, 0.0, 0.91, 0.49, 0.41, 10.0],
    time=0.03,
    radius=8.0,
    quality=@ui_protocol.EffectQuality::Full,
  )
  assert_eq(pad_rgba.length(), 36 * 36 * 4)
}

///|
test "sk16 headless mount at 1220x780, zero overflow, pad cycling, A/B/C/D bank, row actions, and 16-band meter" {
  @ui_protocol.reset_bridge()
  let _ = @ui_reactive.take_diagnostics()

  let app = @engine_core.HeadlessApp::new(width=1220, height=780)
  let state = @sequencer.SequencerState::new()
  let (_, scope) = @kaguya.mount_headless_direct(
    app,
    fn() { @sequencer.build_sequencer_app(state~, frameless=true) },
    diagnostics=true,
  )

  let _ = app.settle(max_frames=30, step_ms=16.0)
  let diags = @ui_reactive.take_diagnostics()
  assert_eq(diags.length(), 0)

  // Verify zero horizontal or vertical overflow across key controls at 1220x780
  for
    tid in [
      "seq-play-btn", "seq-spectrum-meter", "seq-knob-volume", "seq-pad-5-15", "seq-clear-row-5",
    ] {
    match app.query_rect(tid) {
      Some(r) => {
        assert_true(r.width > (16.0 : Float))
        assert_true(r.height > (16.0 : Float))
        assert_true(r.x >= (0.0 : Float))
        assert_true(r.y >= (0.0 : Float))
        assert_true(r.x + r.width <= (1220.0 : Float))
        assert_true(r.y + r.height <= (780.0 : Float))
      }
      None => fail("Expected layout rect for \{tid}")
    }
  }

  // Default state is Pattern B (idx 1), 118 BPM, paused for determinism
  assert_eq(state.pattern_idx.peek(), 1)
  assert_eq(state.bpm.peek(), 118)
  assert_eq(state.playing.peek(), false)

  // Click step pad (voice 0, step 1): initially 0 -> 1 -> 2 -> 0
  assert_eq(state.steps[0][1].peek(), @sequencer.STEP_OFF)
  app.click_by_id("seq-pad-0-1")
  assert_eq(state.steps[0][1].peek(), @sequencer.STEP_NORMAL)
  app.click_by_id("seq-pad-0-1")
  assert_eq(state.steps[0][1].peek(), @sequencer.STEP_ACCENT)
  app.click_by_id("seq-pad-0-1")
  assert_eq(state.steps[0][1].peek(), @sequencer.STEP_OFF)

  // A/B/C/D pattern bank switching
  app.click_by_id("seq-pat-0")
  assert_eq(state.pattern_idx.peek(), 0)
  assert_eq(state.steps[0][4].peek(), @sequencer.STEP_NORMAL)
  app.click_by_id("seq-pat-2")
  assert_eq(state.pattern_idx.peek(), 2)
  assert_eq(state.steps[5][3].peek(), @sequencer.STEP_ACCENT)
  app.click_by_id("seq-pat-3")
  assert_eq(state.pattern_idx.peek(), 3)
  assert_eq(state.steps[0][6].peek(), @sequencer.STEP_ACCENT)
  app.click_by_id("seq-pat-1")
  assert_eq(state.pattern_idx.peek(), 1)

  // Row rotate right (>), rotate left (<), and clear row (x)
  let kick_s0 = state.steps[0][0].peek()
  let kick_s1 = state.steps[0][1].peek()
  app.click_by_id("seq-shift-right-0")
  assert_eq(state.steps[0][1].peek(), kick_s0)
  app.click_by_id("seq-shift-left-0")
  assert_eq(state.steps[0][0].peek(), kick_s0)
  assert_eq(state.steps[0][1].peek(), kick_s1)

  app.click_by_id("seq-clear-row-4")
  let mut clap_active : Int32 = 0
  for s in 0..<@sequencer.STEP_COUNT {
    if state.steps[4][s].peek() > @sequencer.STEP_OFF {
      clap_active = clap_active + 1
    }
  }
  assert_eq(clap_active, 0)

  // Toggle voice mute button
  assert_eq(state.voice_muted[0].peek(), false)
  app.click_by_id("seq-mute-0")
  assert_eq(state.voice_muted[0].peek(), true)
  app.click_by_id("seq-mute-0")
  assert_eq(state.voice_muted[0].peek(), false)

  // Start playback and verify 16-band spectrum meter updates on tick
  app.click_by_id("seq-play-btn")
  assert_eq(state.playing.peek(), true)
  assert_eq(state.current_step.peek(), 0)
  assert_true(state.kick_at.peek() >= (0.0 : Float))
  let bands0 = state.spectrum_bands.peek()
  assert_eq(bands0.length(), @sequencer.BAND_COUNT)
  assert_true(bands0[0] > (0.1 : Float))
  assert_true(bands0[12] > (0.05 : Float))

  state.tick((0.15 : Float))
  assert_eq(state.current_step.peek(), 1)
  let bands1 = state.spectrum_bands.peek()
  let mut max_band : Float = 0.0
  for i in 0..<bands1.length() {
    if bands1[i] > max_band {
      max_band = bands1[i]
    }
  }
  assert_true(max_band > (0.05 : Float))

  let _ = app.settle(max_frames=10, step_ms=16.0)
  let fb = app.render_framebuffer(bg=@ui_protocol.Color::hex(0x0F0D0CU))
  assert_eq(fb.width(), 1220)
  assert_eq(fb.height(), 780)
  assert_eq(fb.raw_pixels().length(), 1220 * 780 * 4)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "sk16 engine controls: 6 dials, chain, duplicate, copy, clear, randomize, quality cycle" {
  let state = @sequencer.SequencerState::new()

  state.set_bpm(40)
  assert_eq(state.bpm.peek(), 60)
  state.set_bpm(260)
  assert_eq(state.bpm.peek(), 200)
  state.set_bpm(118)
  state.step_tempo()
  assert_eq(state.bpm.peek(), 128)

  let prev_swing = state.swing.peek()
  state.step_swing()
  assert_true(state.swing.peek() > prev_swing)

  let prev_drive = state.master_drive.peek()
  state.step_drive()
  assert_true(state.master_drive.peek() > prev_drive)

  let prev_echo = state.master_echo.peek()
  state.step_echo()
  assert_true(state.master_echo.peek() > prev_echo)

  let prev_room = state.master_room.peek()
  state.step_room()
  assert_true(state.master_room.peek() > prev_room)

  let prev_vol = state.master_gain.peek()
  state.step_volume()
  assert_true(state.master_gain.peek() > prev_vol)

  // Compact voice knobs
  let prev_vgain = state.voice_gain[0].peek()
  state.adjust_knob_gain(0, (-0.25 : Float))
  assert_true(state.voice_gain[0].peek() < prev_vgain)
  assert_eq(state.voice_decay[0].peek(), 16)
  state.step_voice_decay(0)
  assert_eq(state.voice_decay[0].peek(), 8)
  state.step_voice_decay(0)
  assert_eq(state.voice_decay[0].peek(), 12)
  state.step_voice_decay(0)
  assert_eq(state.voice_decay[0].peek(), 16)

  // Chain & Duplicate pattern (B -> C)
  assert_eq(state.chain.peek(), false)
  state.toggle_chain()
  assert_eq(state.chain.peek(), true)

  state.load_pattern(1)
  state.cycle_step(0, 1) // make step (0,1) Normal in Pattern B
  state.duplicate_pattern()
  assert_eq(state.pattern_idx.peek(), 2)
  assert_eq(state.steps[0][1].peek(), @sequencer.STEP_NORMAL)

  // Copy pattern feedback & auto-reset via tick
  let dumped = state.copy_pattern_text()
  assert_true(dumped.contains("[pattern.C]"))
  assert_eq(state.copied_feedback.peek(), true)
  state.tick((1.5 : Float))
  assert_eq(state.copied_feedback.peek(), false)

  // Clear & Randomize
  state.clear_pattern()
  let mut active_after_clear : Int32 = 0
  for v in 0..<@sequencer.VOICE_COUNT {
    for s in 0..<@sequencer.STEP_COUNT {
      if state.steps[v][s].peek() > @sequencer.STEP_OFF {
        active_after_clear = active_after_clear + 1
      }
    }
  }
  assert_eq(active_after_clear, 0)

  state.randomize_pattern()
  let mut active_after_rand : Int32 = 0
  for v in 0..<@sequencer.VOICE_COUNT {
    for s in 0..<@sequencer.STEP_COUNT {
      if state.steps[v][s].peek() > @sequencer.STEP_OFF {
        active_after_rand = active_after_rand + 1
      }
    }
  }
  assert_true(active_after_rand > 0)

  // 4-mode quality cycle: auto -> full -> reduced -> minimal -> auto
  assert_eq(state.effect_quality(), @ui_protocol.EffectQuality::Auto)
  state.cycle_quality()
  assert_eq(state.effect_quality(), @ui_protocol.EffectQuality::Full)
  state.cycle_quality()
  assert_eq(state.effect_quality(), @ui_protocol.EffectQuality::Reduced)
  state.cycle_quality()
  assert_eq(state.effect_quality(), @ui_protocol.EffectQuality::Minimal)
  state.cycle_quality()
  assert_eq(state.effect_quality(), @ui_protocol.EffectQuality::Auto)
}
