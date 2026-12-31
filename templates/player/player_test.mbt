///|
test "player custom shaders validate and compile cleanly to HLSL 5.0" {
  let aurora = @player.player_aurora_effect()
  assert_eq(aurora.validate(), Ok(()))
  let aurora_hlsl = @ui_shader.compile_effect(
    aurora,
    @ui_shader.EffectTarget::Hlsl50,
  )
  assert_true(aurora_hlsl.contains("ps_effect"))
  assert_true(aurora_hlsl.contains("kgy_fbm"))
  assert_true(aurora_hlsl.contains("kgy_hash21"))

  let spectrum = @player.player_spectrum_effect()
  assert_eq(spectrum.validate(), Ok(()))
  assert_eq(spectrum.caps.needs_history, true)
  assert_eq(spectrum.caps.bleed_px, (24.0 : Float))
  let spec_upd_hlsl = @ui_shader.compile_effect(
    spectrum,
    @ui_shader.EffectTarget::Hlsl50,
    update_pass=true,
  )
  assert_true(spec_upd_hlsl.contains("ps_effect_update"))
  let spec_shade_hlsl = @ui_shader.compile_effect(
    spectrum,
    @ui_shader.EffectTarget::Hlsl50,
  )
  assert_true(spec_shade_hlsl.contains("ps_effect"))
  assert_true(spec_shade_hlsl.contains("u_history"))
}

///|
test "player template mounts cleanly with zero diagnostics, responds to controls, and renders RGBA" {
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.reset_bridge()
  let _ = @ui_reactive.take_diagnostics()

  let engine = @engine_core.HeadlessApp::new(width=1240, height=800)
  let state = @player.PlayerState::new()
  let (_, scope) = @kaguya.mount_headless_direct(
    engine,
    fn() { @player.build_player_app(state~, frameless=true) },
    diagnostics=true,
  )
  let _ = engine.settle(max_frames=12, step_ms=16.667)

  // Zero reactive diagnostics (no untracked reads, cycles, or disposed reads)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  // Verify core test_id nodes exist with positive laid-out geometry
  let required_ids = [
    "player-play-btn", "player-next-btn", "player-prev-btn", "player-fav-btn", "player-titlebar",
    "player-win-min", "player-win-max", "player-win-close", "player-spectrum", "player-disc",
    "player-controls-deck", "player-playlist", "player-sidebar", "player-add-music",
    "player-hero-title", "player-hero-subtitle", "player-seek-slider", "player-volume-slider",
  ]
  for tid in required_ids {
    let rect = engine.query_rect(tid)
    assert_true(rect is Some(_))
    if rect is Some(r) {
      assert_true(r.width > (0.0 : Float))
      assert_true(r.height > (0.0 : Float))
    }
  }

  // Clutter pills removed to match `player.png` faithfully
  assert_true(engine.query_rect("player-status-pill") is None)
  assert_true(engine.query_rect("player-bpm-chip") is None)

  // Verify hero spectrum (420x420) and circular cover disc (216x216) dimensions
  if engine.query_rect("player-spectrum") is Some(sr) {
    assert_true(sr.width >= (419.0 : Float) && sr.width <= (421.0 : Float))
    assert_true(sr.height >= (419.0 : Float) && sr.height <= (421.0 : Float))
  }
  if engine.query_rect("player-disc") is Some(dr) {
    assert_true(dr.width >= (215.0 : Float) && dr.width <= (217.0 : Float))
    assert_true(dr.height >= (215.0 : Float) && dr.height <= (217.0 : Float))
  }

  // Default initial track is 5 ("Demons..."), clicking Next wraps to 0, Prev returns to 5
  assert_eq(state.current_index.peek(), 5)
  assert_eq(state.current_track_peek().title, "Demons...")
  engine.click_by_id("player-next-btn")
  let _ = engine.settle(max_frames=6, step_ms=16.667)
  assert_eq(state.current_index.peek(), 0)
  engine.click_by_id("player-prev-btn")
  let _ = engine.settle(max_frames=6, step_ms=16.667)
  assert_eq(state.current_index.peek(), 5)

  // Click Play/Pause toggles playing state
  assert_eq(state.playing.peek(), true)
  engine.click_by_id("player-play-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.playing.peek(), false)
  engine.click_by_id("player-play-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.playing.peek(), true)

  // Click Favorite toggles current track membership
  let track_id = state.current_track_peek().id
  let fav_before = state.is_favorite_peek(track_id)
  engine.click_by_id("player-fav-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.is_favorite_peek(track_id), !fav_before)

  // Advancing playback clock updates elapsed_s, beat_time, and 24-bin FFT
  let before_elapsed = state.elapsed_s.peek()
  let before_beat = state.beat_time.peek()
  let before_bins = state.fft_bins.peek()
  state.tick((0.25 : Float))
  assert_true(state.elapsed_s.peek() > before_elapsed)
  assert_true(state.beat_time.peek() > before_beat)
  let after_bins = state.fft_bins.peek()
  assert_eq(after_bins.length(), 24)
  assert_true(@player.bass_energy(after_bins) > (0.05 : Float))
  assert_true(after_bins != before_bins)

  // Render full 1240x800 RGBA framebuffer and confirm non-empty, varied pixel output
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  let fb = engine.render_framebuffer(bg=@ui_protocol.Color::hex(0x17161EU))
  assert_eq(fb.width(), 1240)
  assert_eq(fb.height(), 800)
  assert_eq(fb.raw_pixels().length(), 1240 * 800 * 4)
  let p_corner = fb.pixel_at(8, 8)
  let p_center = fb.pixel_at(620, 340)
  let p_deck = fb.pixel_at(620, 760)
  assert_true(p_corner != p_center || p_center != p_deck)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_dsl.reset_dsl_mounts()
}

///|
test "PlayerState filtering, seek, volume, mute, repeat, and FFT helpers behave deterministically" {
  let state = @player.PlayerState::new(initial_track=0, initial_playing=false)
  assert_eq(state.playing.peek(), false)
  assert_eq(@player.bass_energy(state.fft_bins.peek()), (0.0 : Float))

  // Tick while paused does not advance elapsed_s
  state.tick((1.0 : Float))
  assert_eq(state.elapsed_s.peek(), (0.0 : Float))

  // Seek, volume clamp, and mute toggle
  state.seek_ratio((0.5 : Float))
  assert_true(state.elapsed_s.peek() > (20.0 : Float))
  state.set_volume((1.4 : Float))
  assert_eq(state.volume.peek(), (1.0 : Float))
  state.set_volume((-0.2 : Float))
  assert_eq(state.volume.peek(), (0.0 : Float))
  state.toggle_mute()
  assert_eq(state.muted.peek(), true)
  state.set_volume((0.5 : Float))
  assert_eq(state.muted.peek(), false)

  // Library filter views: all (6), liked (1), files (0)
  state.set_filter("all")
  assert_eq(state.filtered_tracks().length(), 6)
  state.set_filter("liked")
  assert_eq(state.filtered_tracks().length(), 1)
  state.set_filter("files")
  assert_eq(state.filtered_tracks().length(), 0)

  // Selecting track starts playing and updates recent list
  state.select_track(3)
  assert_eq(state.current_index.peek(), 3)
  assert_eq(state.playing.peek(), true)
  assert_eq(state.recent_ids.peek()[0], "skathi")

  // Repeat-one loops track duration on tick
  if !state.repeat_one.peek() {
    state.toggle_repeat()
  }
  assert_eq(state.repeat_one.peek(), true)
  let dur = state.current_track_peek().duration_s
  state.tick(dur + (1.0 : Float))
  assert_eq(state.current_index.peek(), 3)
  assert_true(state.elapsed_s.peek() < dur)

  // Format duration check
  assert_eq(@player.format_duration((0.0 : Float)), "0:00")
  assert_eq(@player.format_duration((44.6 : Float)), "0:44")
  assert_eq(@player.format_duration((65.0 : Float)), "1:05")
}

///|
test "Kaguya Player heart burst shader validates, triggers on like, and never blocks clicks" {
  let eff = @player.player_hearts_effect()
  assert_true(eff.validate() is Ok(_))
  let hlsl = @ui_shader.compile_effect(eff, @ui_shader.EffectTarget::Hlsl50)
  let glsl = @ui_shader.compile_effect(eff, @ui_shader.EffectTarget::Glsl330)
  assert_true(hlsl.contains("ps_effect"))
  assert_true(glsl.contains("#version 330 core"))

  // Verify the shader renders visible candy heart pixels during active burst window
  let params = Array::make(@ui_protocol.EFFECT_PARAM_SLOTS, (0.0 : Float))
  params[0] = (24.0 : Float)
  params[1] = (4.0 : Float)
  params[2] = (10.0 : Float)
  let rgba = @ui_shader.render_effect_rgba(
    eff,
    48,
    36,
    params~,
    time=(10.35 : Float),
  )
  let mut visible_px = 0
  let mut i = 3
  while i < rgba.length() {
    if rgba[i].to_int() > 16 {
      visible_px = visible_px + 1
    }
    i = i + 4
  }
  assert_true(visible_px > 5)

  // Verify clicking heart button through HeadlessApp triggers burst and overlay doesn't block clicks
  let _ = @ui_reactive.take_diagnostics()
  let engine = @engine_core.HeadlessApp::new(width=1240, height=800)
  let state = @player.PlayerState::new(initial_track=5, initial_playing=false)
  let (_, scope) = @kaguya.mount_headless_direct(
    engine,
    fn() { @player.build_player_app(state~, frameless=true) },
    diagnostics=true,
  )
  engine.advance(ms=16.667)
  assert_true(state.hearts_born.peek() < (0.0 : Float))

  // Click favorite button (demons is not initially liked -> triggers burst!)
  engine.click_by_id("player-fav-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(state.is_favorite_peek("demons"))
  assert_true(state.hearts_born.peek() > (0.0 : Float))

  // Clicking play button underneath z_index=50 hearts overlay still works
  engine.click_by_id("player-play-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.playing.peek(), true)

  // Verify fav button center aligns with default heart burst origin (263, 800-38)
  if engine.query_rect("player-fav-btn") is Some(fr) {
    let cx = fr.x + fr.width * (0.5 : Float)
    let cy_bottom = (800.0 : Float) - (fr.y + fr.height * (0.5 : Float))
    assert_true(cx > (245.0 : Float) && cx < (285.0 : Float))
    assert_true(cy_bottom > (24.0 : Float) && cy_bottom < (52.0 : Float))
  }

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_dsl.reset_dsl_mounts()
}
