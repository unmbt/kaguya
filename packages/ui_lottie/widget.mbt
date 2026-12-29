///|
/// Declarative Lottie JSON vector animation player stepped on the 120Hz render thread
/// with **0 JS/reactive callbacks per frame** and in-place GPU RGBA8 atlas reuse.
pub fn lottie_view(
  json_str : String,
  width~ : Float = 96.0,
  height~ : Float = 96.0,
  playing~ : @ui_reactive.Signal[Bool]? = None,
  progress~ : @ui_reactive.Signal[Double]? = None,
  replay_trigger~ : @ui_reactive.Signal[Int32]? = None,
  loop_anim~ : Bool = true,
  speed~ : Double = 1.0,
  label~ : String? = None,
  test_id~ : String? = None,
) -> @ui_dsl.Node {
  let w_dip = if width < (8.0 : Float) { (8.0 : Float) } else { width }
  let h_dip = if height < (8.0 : Float) { (8.0 : Float) } else { height }
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Custom)
  @ui_protocol.emit_set_layout(id, {
    ..@ui_protocol.LayoutStyle::empty(),
    width: Some(@ui_protocol.Size::Px(w_dip)),
    height: Some(@ui_protocol.Size::Px(h_dip)),
  })
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  if label is Some(lbl) {
    @ui_protocol.emit_set_semantics(id, {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Image),
      label: Some(lbl),
    })
  }
  let anim_res : LottieAnimation? = Some(LottieAnimation::parse(json_str)) catch {
    _ => None
  }
  let anim = match anim_res {
    Some(a) => a
    None => return @ui_dsl.node_from_id(id)
  }

  let px_w = {
    let v = (w_dip + (0.5 : Float)).to_int()
    if v < 8 {
      8
    } else if v > 512 {
      512
    } else {
      v
    }
  }
  let px_h = {
    let v = (h_dip + (0.5 : Float)).to_int()
    if v < 8 {
      8
    } else if v > 512 {
      512
    } else {
      v
    }
  }
  let surface = @ui_svg.VectorCanvas::new(px_w, px_h)
  let dyn_image_id : UInt32 = 0x80000000U | (id.value & 0x7FFFFFFFU)
  let total_frames = anim.frame_count()
  let dur_ms = anim.duration_ms()
  let eff_speed = if speed <= 0.01 { 0.01 } else { speed }

  let playing_ref = Ref(
    match playing {
      Some(s) => s.peek()
      None => progress is None
    },
  )
  let scrub_ref : Ref[Double?] = Ref(
    match progress {
      Some(p) => Some(p.peek())
      None => None
    },
  )
  let elapsed_ms = Ref(0.0)
  let rev_counter : Ref[UInt32] = Ref(1U)

  let frame_at = fn() -> Double {
    if total_frames <= 0.0 {
      return anim.ip
    }
    match scrub_ref.val {
      Some(p) => {
        let clamped = if p < 0.0 { 0.0 } else if p > 1.0 { 1.0 } else { p }
        let f = anim.ip + clamped * total_frames
        if f >= anim.op {
          anim.op - 0.001
        } else {
          f
        }
      }
      None => {
        let raw = elapsed_ms.val / 1000.0 * anim.fps
        if loop_anim {
          anim.ip + raw % total_frames
        } else if raw >= total_frames {
          anim.op - 0.001
        } else {
          anim.ip + raw
        }
      }
    }
  }

  anim.render_to_canvas(surface, frame=frame_at())
  @ui_protocol.emit_set_image(
    id,
    dyn_image_id,
    px_w,
    px_h,
    surface.to_rgba_bytes(),
  )

  @engine_core.register_custom_animator(id, fn(dt_ms, _pw, _ph) {
    if scrub_ref.val is None && playing_ref.val && dt_ms > 0.0 {
      elapsed_ms.val = elapsed_ms.val + dt_ms * eff_speed
      if loop_anim && dur_ms > 1.0 {
        elapsed_ms.val = elapsed_ms.val % dur_ms
      }
    }
    anim.render_to_canvas(surface, frame=frame_at())
    let r = rev_counter.val
    rev_counter.val = r + 1U
    let still_active = scrub_ref.val is None &&
      playing_ref.val &&
      (loop_anim || elapsed_ms.val < dur_ms)
    Some({
      image_id: dyn_image_id,
      revision: r,
      width: px_w,
      height: px_h,
      rgba: surface.to_rgba_bytes(),
      still_active,
    })
  })

  if playing is Some(play_sig) {
    let _ = @ui_reactive.use_effect(fn() {
      let p = play_sig.get()
      if p != playing_ref.val {
        playing_ref.val = p
        @engine_core.wake_custom_animator(id)
      }
    })
  }
  if progress is Some(prog_sig) {
    let _ = @ui_reactive.use_effect(fn() {
      let p = prog_sig.get()
      scrub_ref.val = Some(p)
      @engine_core.wake_custom_animator(id)
    })
  }
  if replay_trigger is Some(rep_sig) {
    let last_rep = Ref(rep_sig.peek())
    let _ = @ui_reactive.use_effect(fn() {
      let v = rep_sig.get()
      if v != last_rep.val {
        last_rep.val = v
        elapsed_ms.val = 0.0
        @engine_core.wake_custom_animator(id)
      }
    })
  }
  @ui_reactive.on_cleanup(fn() { @engine_core.unregister_custom_animator(id) })
  @ui_dsl.node_from_id(id)
}
