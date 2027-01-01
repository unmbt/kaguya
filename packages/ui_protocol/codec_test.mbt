///|
test "command batch round-trip across all opcodes" {
  let writer = @ui_protocol.CommandWriter::new(
    flags=@ui_protocol.BATCH_FLAG_HMR_TRANSACTION,
  )
  let commands : Array[@ui_protocol.Command] = [
    @ui_protocol.Command::BeginTx(tx_id=7U),
    @ui_protocol.Command::CreateNode(
      id=@ui_protocol.NodeId::new(1U),
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x03',
      component_slot_id=42U,
    ),
    @ui_protocol.Command::CreateNode(
      id=@ui_protocol.NodeId::new(2U),
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=42U,
    ),
    @ui_protocol.Command::InsertChild(
      parent=@ui_protocol.NodeId::new(1U),
      child=@ui_protocol.NodeId::new(2U),
      index=-1,
    ),
    @ui_protocol.Command::SetLayoutStyle(id=@ui_protocol.NodeId::new(1U), style={
      direction: Some(@ui_protocol.Direction::Column),
      gap: Some(12.0),
      padding: Some(@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=16.0)),
      align: Some(@ui_protocol.Align::Center),
      justify: Some(@ui_protocol.Justify::SpaceBetween),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(320.5)),
      flex_grow: Some(1.0),
      display: Some(@ui_protocol.DisplayMode::Grid),
      flex_wrap: Some(@ui_protocol.FlexWrap::Wrap),
      flex_shrink: Some(0.5),
      cross_gap: Some(6.0),
      margin: Some(@ui_protocol.Edge::only(top=4.0, bottom=8.0)),
      align_self: Some(@ui_protocol.Align::End),
      min_width: Some(@ui_protocol.Size::Px(120.0)),
      max_width: Some(@ui_protocol.Size::Px(640.0)),
      min_height: Some(@ui_protocol.Size::Px(40.0)),
      max_height: Some(@ui_protocol.Size::Px(500.0)),
      grid_columns: Some([
        @ui_protocol.GridTrack::Px(100.0),
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Auto,
      ]),
      grid_rows: Some([
        @ui_protocol.GridTrack::Auto,
        @ui_protocol.GridTrack::Fr(2.0),
      ]),
      grid_column_span: Some(2),
      grid_row_span: Some(1),
      position: Some(@ui_protocol.PositionMode::Absolute),
      top: Some(12.0),
      right: None,
      bottom: Some(24.0),
      left: Some(8.0),
      z_index: Some(250),
      grid_auto_fit_min: Some(280.0),
      scrollbar_mode: Some(@ui_protocol.ScrollbarMode::Fixed),
    }),
    @ui_protocol.Command::SetVisualStyle(id=@ui_protocol.NodeId::new(1U), style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::rgba(17, 25, 54, 0.9)),
      radius: Some(10.0),
      opacity: Some(0.95),
      border_width: Some(1.5),
      border_color: Some(@ui_protocol.Color::hex(0x38BDF8U)),
      shadow: Some(
        @ui_protocol.BoxShadow::new(
          offset_x=0.0,
          offset_y=6.0,
          blur=16.0,
          spread=1.0,
          color=@ui_protocol.Color::rgba(15, 23, 42, 0.35),
        ),
      ),
    }),
    @ui_protocol.Command::SetImage(
      id=@ui_protocol.NodeId::new(2U),
      image_id=42U,
      width=2,
      height=2,
      rgba=b"\xFF\x00\x00\xFF\x00\xFF\x00\xFF\x00\x00\xFF\xFF\xFF\xFF\xFF\x80",
    ),
    @ui_protocol.Command::SetTransform(id=@ui_protocol.NodeId::new(1U), transform={
      tx: 10.0,
      ty: -4.5,
      sx: 1.0,
      sy: 1.0,
      rotation: 0.25,
    }),
    @ui_protocol.Command::SetTransition(
      id=@ui_protocol.NodeId::new(1U),
      prop_bits=0x03U,
      transition=@ui_protocol.Transition::spring(stiffness=300.0, damping=26.0),
    ),
    @ui_protocol.Command::SetTransition(
      id=@ui_protocol.NodeId::new(2U),
      prop_bits=0x01U,
      transition=@ui_protocol.Transition::Tween(
        duration_ms=180.0,
        easing=@ui_protocol.Easing::EaseInOut,
      ),
    ),
    @ui_protocol.Command::SetText(
      id=@ui_protocol.NodeId::new(2U),
      content="Kaguya 辉夜 かぐや 🌙",
    ),
    @ui_protocol.Command::SetTextStyle(id=@ui_protocol.NodeId::new(2U), style={
      font_size: 24.0,
      weight: @ui_protocol.FontWeight::Bold,
      color: @ui_protocol.Color::rgb(255, 251, 235),
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }),
    @ui_protocol.Command::BindEvent(
      id=@ui_protocol.NodeId::new(1U),
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(99U),
    ),
    @ui_protocol.Command::MarkComponentBoundary(
      id=@ui_protocol.NodeId::new(1U),
      component_id="app/counter::counter",
      instance_path="root/counter#0",
    ),
    @ui_protocol.Command::SetTestId(
      id=@ui_protocol.NodeId::new(1U),
      test_id="counter-root",
    ),
    @ui_protocol.Command::ReplaceSubtree(
      parent=@ui_protocol.NodeId::new(1U),
      old_root=@ui_protocol.NodeId::new(2U),
      new_root=@ui_protocol.NodeId::new(3U),
    ),
    @ui_protocol.Command::RemoveNode(id=@ui_protocol.NodeId::new(2U)),
    @ui_protocol.Command::CommitTx(tx_id=7U),
  ]
  for cmd in commands {
    writer.write_command(cmd)
  }
  assert_eq(writer.command_count(), commands.length().reinterpret_as_uint())
  let encoded = writer.finish()
  let (header, decoded) = @ui_protocol.decode_batch(encoded)
  assert_eq(header.magic, @ui_protocol.PROTOCOL_MAGIC)
  assert_eq(header.version, @ui_protocol.PROTOCOL_VERSION)
  assert_eq(header.flags, @ui_protocol.BATCH_FLAG_HMR_TRANSACTION)
  assert_eq(header.cmd_count, commands.length().reinterpret_as_uint())
  assert_eq(decoded, commands)
}

///|
test "event frames round-trip across all kinds" {
  let events : Array[@ui_protocol.EventFrame] = [
    @ui_protocol.EventFrame::Pointer(
      kind=@ui_protocol.EventKind::Click,
      x=120.5,
      y=45.25,
      local_x=12.0,
      local_y=8.0,
      button=b'\x00',
      modifiers=b'\x01',
    ),
    @ui_protocol.EventFrame::Scroll(
      dx=0.0,
      dy=-36.0,
      scroll_x=0.0,
      scroll_y=144.0,
    ),
    @ui_protocol.EventFrame::Key(
      kind=@ui_protocol.EventKind::KeyDown,
      key_code=13U,
      modifiers=b'\x02',
      repeat=true,
    ),
    @ui_protocol.EventFrame::Text(
      kind=@ui_protocol.EventKind::ImeCommit,
      content="辉夜姬",
    ),
    @ui_protocol.EventFrame::Focus(focused=true),
    @ui_protocol.EventFrame::WindowResize(
      width=1440.0,
      height=900.0,
      scale_factor=2.0,
    ),
  ]
  for evt in events {
    let encoded = @ui_protocol.encode_event(evt)
    let decoded = @ui_protocol.decode_event(encoded)
    assert_eq(decoded, evt)
  }
}

///|
test "high-volume 1000-command batch round-trip" {
  let writer = @ui_protocol.CommandWriter::new(capacity=32768)
  for i in 1..<=1000 {
    let id = @ui_protocol.NodeId::new(i.reinterpret_as_uint())
    writer.write_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  let bytes = writer.finish()
  let (header, decoded) = @ui_protocol.decode_batch(bytes)
  assert_eq(header.cmd_count, 1000U)
  assert_eq(decoded.length(), 1000)
  assert_eq(
    decoded[0],
    @ui_protocol.Command::CreateNode(
      id=@ui_protocol.NodeId::new(1U),
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  assert_eq(
    decoded[999],
    @ui_protocol.Command::CreateNode(
      id=@ui_protocol.NodeId::new(1000U),
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
}

///|
test "malformed and truncated binary frames return typed protocol errors" {
  let decode_res = fn(
    raw : Bytes,
  ) -> Result[
    (@ui_protocol.BatchHeader, Array[@ui_protocol.Command]),
    @ui_protocol.ProtocolError,
  ] {
    Ok(@ui_protocol.decode_batch(raw)) catch {
      e => Err(e)
    }
  }
  // Too short for header
  let short_res = decode_res(b"\x47\x4B\x01")
  assert_true(short_res is Err(@ui_protocol.ProtocolError::UnexpectedEof(..)))

  // Invalid magic
  let bad_magic = b"\x00\x00\x01\x00\x00\x00\x00\x00"
  let magic_res = decode_res(bad_magic)
  assert_true(magic_res is Err(@ui_protocol.ProtocolError::InvalidMagic(..)))

  // Unsupported protocol version
  let bad_ver = b"\x47\x4B\x99\x00\x00\x00\x00\x00"
  let ver_res = decode_res(bad_ver)
  assert_true(
    ver_res is Err(@ui_protocol.ProtocolError::UnsupportedVersion(version=153)),
  )

  // Unknown opcode
  let bad_op = b"\x47\x4B\x01\x00\x01\x00\x00\x00\xFE\x00\x01\x00\x00\x00"
  let op_res = decode_res(bad_op)
  assert_true(
    op_res is Err(@ui_protocol.ProtocolError::UnknownOpcode(opcode=254)),
  )

  // Truncated UTF-8 length payload (claims 100 bytes but provides only 2)
  let trunc_text = b"\x47\x4B\x01\x00\x01\x00\x00\x00\x20\x00\x01\x00\x00\x00\x64\x00\x00\x00hi"
  let trunc_res = decode_res(trunc_text)
  assert_true(trunc_res is Err(@ui_protocol.ProtocolError::UnexpectedEof(..)))

  // Header cmd_count mismatch (claims 2 commands, contains 1 RemoveNode)
  let mismatch = b"\x47\x4B\x01\x00\x02\x00\x00\x00\x02\x00\x01\x00\x00\x00"
  let mm_res = decode_res(mismatch)
  assert_true(
    mm_res
    is Err(@ui_protocol.ProtocolError::CountMismatch(expected=2U, actual=1U)),
  )
}

///|
test "bridge batches commands and flushes through batch sink" {
  @ui_protocol.reset_bridge()
  @ui_protocol.clear_direct_sink()
  let flushed : Array[Bytes] = []
  @ui_protocol.set_batch_sink(fn(bytes) {
    flushed.push(bytes)
    0
  })
  let n1 = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(n1, @ui_protocol.NodeKind::Text)
  @ui_protocol.emit_set_text(n1, "Moonlit")
  assert_eq(@ui_protocol.flush_frame(), 0)
  @ui_protocol.clear_batch_sink()
  assert_eq(flushed.length(), 1)
  let (_, cmds) = @ui_protocol.decode_batch(flushed[0])
  assert_eq(cmds.length(), 2)
}

///|
test "bridge automatically flushes segments when threshold is exceeded" {
  @ui_protocol.reset_bridge()
  @ui_protocol.clear_direct_sink()
  @ui_protocol.set_auto_flush_threshold(96)
  let batches : Array[Bytes] = []
  @ui_protocol.set_batch_sink(fn(bytes) {
    batches.push(bytes)
    0
  })
  for _ in 0..<20 {
    let nid = @ui_protocol.alloc_node_id()
    @ui_protocol.emit_create_node(nid, @ui_protocol.NodeKind::Box)
  }
  assert_eq(@ui_protocol.flush_frame(), 0)
  @ui_protocol.clear_batch_sink()
  @ui_protocol.reset_bridge()
  assert_true(batches.length() >= 2)
  let mut total_cmds = 0
  for b in batches {
    let (_, cmds) = @ui_protocol.decode_batch(b)
    total_cmds = total_cmds + cmds.length()
  }
  assert_eq(total_cmds, 20)
}

///|
test "dispatch_event_bytes decodes event, invokes handler, and flushes commands" {
  @ui_protocol.reset_bridge()
  @ui_protocol.clear_direct_sink()
  let flushed : Array[Bytes] = []
  @ui_protocol.set_batch_sink(fn(bytes) {
    flushed.push(bytes)
    0
  })
  let clicked : Ref[Bool] = Ref(false)
  let nid = @ui_protocol.alloc_node_id()
  let hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) => {
        clicked.val = true
        @ui_protocol.emit_set_text(nid, "Clicked!")
      }
      _ => ()
    }
  })
  let encoded_evt = @ui_protocol.encode_event(
    @ui_protocol.EventFrame::Pointer(
      kind=@ui_protocol.EventKind::Click,
      x=10.0,
      y=20.0,
      local_x=2.0,
      local_y=3.0,
      button=b'\x00',
      modifiers=b'\x00',
    ),
  )
  let rc = @ui_protocol.dispatch_event_bytes(hid.value, encoded_evt)
  @ui_protocol.clear_batch_sink()
  assert_eq(rc, 1)
  assert_true(clicked.val)
  assert_eq(flushed.length(), 1)
  let (_, cmds) = @ui_protocol.decode_batch(flushed[0])
  assert_eq(cmds, [@ui_protocol.Command::SetText(id=nid, content="Clicked!")])
}

///|
test "NodeKind::Group and Transition::spring_duration round-trip cleanly" {
  let writer = @ui_protocol.CommandWriter::new()
  let grp = @ui_protocol.NodeId::new(99U)
  let smooth = @ui_protocol.Transition::spring_duration(
    duration_s=0.3,
    bounce=0.0,
  )
  let snappy = @ui_protocol.Transition::spring_duration(
    duration_s=0.22,
    bounce=0.25,
  )
  let heavy = @ui_protocol.Transition::spring_duration(
    duration_s=0.3,
    bounce=-0.5,
  )
  match (smooth, snappy, heavy) {
    (
      @ui_protocol.Transition::Spring(stiffness=k0, damping=d0, mass=m0),
      @ui_protocol.Transition::Spring(stiffness=k1, damping=d1, ..),
      @ui_protocol.Transition::Spring(stiffness=k2, damping=d2, ..),
    ) => {
      assert_eq(m0, (1.0 : Float))
      assert_true(k0 > (100.0 : Float))
      assert_eq(k2, k0)
      assert_true(k1 > k0)
      assert_true(d2 > d0)
      assert_true(d1 > (0.0 : Float))
    }
    _ => assert_true(false)
  }
  writer.write_command(
    @ui_protocol.Command::CreateNode(
      id=grp,
      kind=@ui_protocol.NodeKind::Group,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  writer.write_command(
    @ui_protocol.Command::SetTransition(
      id=grp,
      prop_bits=0xFFU,
      transition=smooth,
    ),
  )
  let (_, cmds) = @ui_protocol.decode_batch(writer.finish())
  assert_eq(cmds.length(), 2)
  assert_eq(
    cmds[0],
    @ui_protocol.Command::CreateNode(
      id=grp,
      kind=@ui_protocol.NodeKind::Group,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  assert_eq(
    cmds[1],
    @ui_protocol.Command::SetTransition(
      id=grp,
      prop_bits=0xFFU,
      transition=smooth,
    ),
  )
}

///|
test "SetTextSelection binary roundtrip and pluggable clipboard hooks" {
  let writer = @ui_protocol.CommandWriter::new()
  let tid = @ui_protocol.NodeId::new(77U)
  writer.write_command(
    @ui_protocol.Command::SetTextSelection(
      id=tid,
      caret=9,
      sel_start=3,
      sel_end=9,
    ),
  )
  let (_, cmds) = @ui_protocol.decode_batch(writer.finish())
  assert_eq(cmds.length(), 1)
  assert_eq(
    cmds[0],
    @ui_protocol.Command::SetTextSelection(
      id=tid,
      caret=9,
      sel_start=3,
      sel_end=9,
    ),
  )

  @ui_protocol.reset_bridge()
  assert_eq(@ui_protocol.clipboard_get_text(), "")
  @ui_protocol.clipboard_set_text("Kaguya 辉夜")
  assert_eq(@ui_protocol.clipboard_get_text(), "Kaguya 辉夜")

  let custom : Ref[String] = Ref("host-init")
  @ui_protocol.set_clipboard_backend(fn() { custom.val }, fn(s) {
    custom.val = "wrapped:" + s
  })
  assert_eq(@ui_protocol.clipboard_get_text(), "host-init")
  @ui_protocol.clipboard_set_text("abc")
  assert_eq(@ui_protocol.clipboard_get_text(), "wrapped:abc")
  @ui_protocol.clear_clipboard_backend()
}

///|
test "SetSemantics binary roundtrip encodes full and delta A11y properties" {
  let writer = @ui_protocol.CommandWriter::new()
  let n1 = @ui_protocol.NodeId::new(10U)
  let n2 = @ui_protocol.NodeId::new(11U)
  let full_props : @ui_protocol.A11yProps = {
    role: Some(@ui_protocol.A11yRole::TextInput),
    label: Some("Username"),
    value: Some("kaguya"),
    description: Some("Enter your handle"),
    state_bits: Some(
      @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_LIVE_POLITE,
    ),
  }
  let delta_props : @ui_protocol.A11yProps = {
    ..@ui_protocol.A11yProps::empty(),
    value: Some("kaguya_2026"),
  }
  writer.write_command(
    @ui_protocol.Command::SetSemantics(id=n1, props=full_props),
  )
  writer.write_command(
    @ui_protocol.Command::SetSemantics(id=n2, props=delta_props),
  )
  let (_, cmds) = @ui_protocol.decode_batch(writer.finish())
  assert_eq(cmds.length(), 2)
  assert_eq(
    cmds[0],
    @ui_protocol.Command::SetSemantics(id=n1, props=full_props),
  )
  assert_eq(
    cmds[1],
    @ui_protocol.Command::SetSemantics(id=n2, props=delta_props),
  )
}

///|
test "Phase 13: DisplayMode::None and EventFrame::LayoutChanged binary roundtrip" {
  let writer = @ui_protocol.CommandWriter::new()
  let nid = @ui_protocol.NodeId::new(77U)
  let style : @ui_protocol.LayoutStyle = {
    ..@ui_protocol.LayoutStyle::empty(),
    display: Some(@ui_protocol.DisplayMode::None),
  }
  writer.write_command(@ui_protocol.Command::SetLayoutStyle(id=nid, style~))
  let (_, cmds) = @ui_protocol.decode_batch(writer.finish())
  assert_eq(cmds.length(), 1)
  assert_eq(cmds[0], @ui_protocol.Command::SetLayoutStyle(id=nid, style~))

  let evt = @ui_protocol.EventFrame::LayoutChanged(
    x=12.5,
    y=24.0,
    width=320.0,
    height=64.0,
  )
  let bytes = @ui_protocol.encode_event(evt)
  assert_eq(@ui_protocol.decode_event(bytes), evt)
}

///|
test "Phase 17: FLIP VisualStyle metadata, SetTransformWithVelocity, and SetEffectParams roundtrip" {
  let writer = @ui_protocol.CommandWriter::new()
  let nid = @ui_protocol.NodeId::new(88U)
  let vs : @ui_protocol.VisualStyle = {
    ..@ui_protocol.VisualStyle::empty(),
    animate_layout: Some(true),
    shared_id: Some("album-cover"),
    transition_delay_ms: Some(45.0),
  }
  let cmd_vs = @ui_protocol.Command::SetVisualStyle(id=nid, style=vs)
  let cmd_vel = @ui_protocol.Command::SetTransformWithVelocity(
    id=nid,
    transform=@ui_protocol.Transform2D::translate(12.0, -8.0),
    vx=1200.0,
    vy=-340.0,
    delay_ms=25.0,
  )
  let cmd_fx = @ui_protocol.Command::SetEffectParams(
    id=nid,
    effect_id=0x12345678U,
    slot_offset=4,
    values=[0.25, 0.5, 0.75, 1.0],
  )
  writer.write_command(cmd_vs)
  writer.write_command(cmd_vel)
  writer.write_command(cmd_fx)
  let (_, cmds) = @ui_protocol.decode_batch(writer.finish())
  assert_eq(cmds, [cmd_vs, cmd_vel, cmd_fx])
}

///|
test "Phase 18: SetStreamingSurface and SetExternalTexture binary roundtrip" {
  let writer = @ui_protocol.CommandWriter::new()
  let n1 = @ui_protocol.NodeId::new(101U)
  let n2 = @ui_protocol.NodeId::new(102U)
  let c1 = @ui_protocol.Command::SetStreamingSurface(
    id=n1,
    surface_id=7U,
    width=320,
    height=200,
    filter=@ui_protocol.FilterMode::Nearest,
  )
  let c2 = @ui_protocol.Command::SetExternalTexture(
    id=n2,
    handle=0x1122334455667788UL,
    generation=42UL,
    width=1920,
    height=1080,
    opacity=0.95,
  )
  writer.write_command(c1)
  writer.write_command(c2)
  let (_, cmds) = @ui_protocol.decode_batch(writer.finish())
  assert_eq(cmds, [c1, c2])
}

///|
test "CursorIcon and TextOverflow wire roundtrip and invalid tags" {
  let cursors : Array[@ui_protocol.CursorIcon] = [
    @ui_protocol.CursorIcon::Auto,
    @ui_protocol.CursorIcon::Default,
    @ui_protocol.CursorIcon::Pointer,
    @ui_protocol.CursorIcon::Text,
    @ui_protocol.CursorIcon::Grab,
    @ui_protocol.CursorIcon::Grabbing,
    @ui_protocol.CursorIcon::NotAllowed,
    @ui_protocol.CursorIcon::Move,
    @ui_protocol.CursorIcon::Crosshair,
    @ui_protocol.CursorIcon::EwResize,
    @ui_protocol.CursorIcon::NsResize,
    @ui_protocol.CursorIcon::Wait,
  ]
  for i in 0..<cursors.length() {
    let icon = cursors[i]
    let tag = icon.to_byte()
    assert_eq(tag, i.to_byte())
    assert_eq(icon.to_int(), i)
    assert_eq(@ui_protocol.CursorIcon::from_byte(tag), icon)
  }
  let bad_cursor : Result[@ui_protocol.CursorIcon, @ui_protocol.ProtocolError] = Ok(
    @ui_protocol.CursorIcon::from_byte(b'\x0C'),
  ) catch {
    e => Err(e)
  }
  assert_true(
    bad_cursor
    is Err(
      @ui_protocol.ProtocolError::InvalidEnumTag(kind="CursorIcon", tag=12),
    ),
  )
  let bad_cursor_ff : Result[
    @ui_protocol.CursorIcon,
    @ui_protocol.ProtocolError,
  ] = Ok(@ui_protocol.CursorIcon::from_byte(b'\xFF')) catch { e => Err(e) }
  assert_true(
    bad_cursor_ff
    is Err(
      @ui_protocol.ProtocolError::InvalidEnumTag(kind="CursorIcon", tag=255),
    ),
  )

  let overflows : Array[@ui_protocol.TextOverflow] = [
    @ui_protocol.TextOverflow::Wrap,
    @ui_protocol.TextOverflow::Clip,
    @ui_protocol.TextOverflow::Ellipsis,
  ]
  for i in 0..<overflows.length() {
    let mode = overflows[i]
    let tag = mode.to_byte()
    assert_eq(tag, i.to_byte())
    assert_eq(@ui_protocol.TextOverflow::from_byte(tag), mode)
  }
  let bad_overflow : Result[
    @ui_protocol.TextOverflow,
    @ui_protocol.ProtocolError,
  ] = Ok(@ui_protocol.TextOverflow::from_byte(b'\x03')) catch { e => Err(e) }
  assert_true(
    bad_overflow
    is Err(
      @ui_protocol.ProtocolError::InvalidEnumTag(kind="TextOverflow", tag=3),
    ),
  )
  let bad_overflow_ff : Result[
    @ui_protocol.TextOverflow,
    @ui_protocol.ProtocolError,
  ] = Ok(@ui_protocol.TextOverflow::from_byte(b'\xFF')) catch { e => Err(e) }
  assert_true(
    bad_overflow_ff
    is Err(
      @ui_protocol.ProtocolError::InvalidEnumTag(kind="TextOverflow", tag=255),
    ),
  )
}

///|
test "SetVisualStyle cursor/text_overflow and SetLayoutStyle grid_auto_fit_min roundtrip" {
  let writer = @ui_protocol.CommandWriter::new()
  let n1 = @ui_protocol.NodeId::new(201U)
  let n2 = @ui_protocol.NodeId::new(202U)
  let cmd_vs = @ui_protocol.Command::SetVisualStyle(id=n1, style={
    ..@ui_protocol.VisualStyle::empty(),
    cursor: Some(@ui_protocol.CursorIcon::Pointer),
    text_overflow: Some(@ui_protocol.TextOverflow::Ellipsis),
  })
  let cmd_ls = @ui_protocol.Command::SetLayoutStyle(id=n2, style={
    ..@ui_protocol.LayoutStyle::empty(),
    display: Some(@ui_protocol.DisplayMode::Grid),
    grid_auto_fit_min: Some(320.0),
  })
  writer.write_command(cmd_vs)
  writer.write_command(cmd_ls)
  let (_, cmds) = @ui_protocol.decode_batch(writer.finish())
  assert_eq(cmds, [cmd_vs, cmd_ls])
}

///|
test "TextStyle monospace flag round-trips cleanly via SetTextStyle binary codec" {
  let writer = @ui_protocol.CommandWriter::new()
  let n_sans = @ui_protocol.NodeId::new(201U)
  let n_mono = @ui_protocol.NodeId::new(202U)
  let c_sans = @ui_protocol.Command::SetTextStyle(id=n_sans, style={
    ..@ui_protocol.TextStyle::default(),
    font_size: 13.0,
    monospace: false,
  })
  let c_mono = @ui_protocol.Command::SetTextStyle(id=n_mono, style={
    font_size: 13.0,
    weight: @ui_protocol.FontWeight::Medium,
    color: @ui_protocol.Color::hex(0x22C55EU),
    align: @ui_protocol.TextAlign::Right,
    monospace: true,
  })
  writer.write_command(c_sans)
  writer.write_command(c_mono)
  let (_, cmds) = @ui_protocol.decode_batch(writer.finish())
  assert_eq(cmds, [c_sans, c_mono])
}

///|
test "Easing::CubicBezier round-trips losslessly through CommandWriter and decode_batch" {
  let writer = @ui_protocol.CommandWriter::new()
  let nid = @ui_protocol.NodeId::new(77U)
  let tr = @ui_protocol.Transition::Tween(
    duration_ms=260.0,
    easing=@ui_protocol.Easing::CubicBezier(0.4, 0.0, 0.2, 1.0),
  )
  writer.write_command(
    @ui_protocol.Command::SetTransition(id=nid, prop_bits=0xFFU, transition=tr),
  )
  let (_, cmds) = @ui_protocol.decode_batch(writer.finish())
  assert_eq(cmds, [
    @ui_protocol.Command::SetTransition(id=nid, prop_bits=0xFFU, transition=tr),
  ])
}
