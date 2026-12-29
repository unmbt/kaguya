///|
test "V8Buffer streams 1000 binary commands in a single host flush" {
  let host = @dev_host_v8.DevHostRuntime::new()
  let guest_script =
    #|(() => {
    #|  const view = new DataView(__UI_CMD_BUF__.buffer, __UI_CMD_BUF__.byteOffset, __UI_CMD_BUF__.byteLength);
    #|  let off = 0;
    #|  // 8-byte BatchHeader: magic=0x4B47 ("KG"), version=1, flags=0, cmd_count=1000
    #|  view.setUint16(off, 0x4B47, true); off += 2;
    #|  view.setUint8(off, 1); off += 1;
    #|  view.setUint8(off, 0); off += 1;
    #|  view.setUint32(off, 1000, true); off += 4;
    #|
    #|  // 1000 CreateNode commands (opcode 0x01, kind=Box=0, flags=0, slot=0)
    #|  for (let id = 1; id <= 1000; id++) {
    #|    view.setUint8(off, 0x01); off += 1;
    #|    view.setUint8(off, 0x00); off += 1;
    #|    view.setUint32(off, id, true); off += 4;
    #|    view.setUint8(off, 0x00); off += 1;
    #|    view.setUint8(off, 0x00); off += 1;
    #|    view.setUint32(off, 0, true); off += 4;
    #|  }
    #|  return __host_flush(off);
    #|})()
  let rc = host.eval_guest_js(guest_script, filename="batch_1000.js")
  assert_eq(rc, "0")
  assert_eq(host.flush_count(), 1)
  assert_eq(host.applied_command_count(), 1000)
  assert_eq(host.app().live_node_count(), 1000)
  assert_true(host.used_heap_bytes() > 0UL)
  host.dispose()
}

///|
test "V8Buffer builds a hierarchy with UTF-8 text and rejects malformed batches safely" {
  let host = @dev_host_v8.DevHostRuntime::new()
  let mount_script =
    #|(() => {
    #|  const buf = __UI_CMD_BUF__;
    #|  const view = new DataView(buf.buffer, buf.byteOffset, buf.byteLength);
    #|  const textBytes = [0x4B, 0x61, 0x67, 0x75, 0x79, 0x61]; // "Kaguya"
    #|  let off = 0;
    #|  // Header: 4 commands
    #|  view.setUint16(off, 0x4B47, true); off += 2;
    #|  view.setUint8(off, 1); off += 1;
    #|  view.setUint8(off, 0); off += 1;
    #|  view.setUint32(off, 4, true); off += 4;
    #|  // 1) CreateNode Box #1
    #|  view.setUint8(off++, 0x01); view.setUint8(off++, 0); view.setUint32(off, 1, true); off += 4;
    #|  view.setUint8(off++, 0x00); view.setUint8(off++, 0); view.setUint32(off, 0, true); off += 4;
    #|  // 2) CreateNode Text #2
    #|  view.setUint8(off++, 0x01); view.setUint8(off++, 0); view.setUint32(off, 2, true); off += 4;
    #|  view.setUint8(off++, 0x01); view.setUint8(off++, 0); view.setUint32(off, 0, true); off += 4;
    #|  // 3) InsertChild parent=1 child=2 index=-1
    #|  view.setUint8(off++, 0x03); view.setUint8(off++, 0); view.setUint32(off, 1, true); off += 4;
    #|  view.setUint32(off, 2, true); off += 4; view.setInt32(off, -1, true); off += 4;
    #|  // 4) SetText node=2 "Kaguya"
    #|  view.setUint8(off++, 0x20); view.setUint8(off++, 0); view.setUint32(off, 2, true); off += 4;
    #|  view.setUint32(off, textBytes.length, true); off += 4;
    #|  for (const b of textBytes) buf[off++] = b;
    #|  return __host_flush(off);
    #|})()
  assert_eq(host.eval_guest_js(mount_script, filename="mount.js"), "0")
  host.advance_frame()
  assert_eq(host.dump_tree(), "Box#1\n  Text#2 \"Kaguya\"\n")

  // Malformed magic returns error code -3 without crashing the native host.
  let bad_script =
    #|(() => {
    #|  const view = new DataView(__UI_CMD_BUF__.buffer, __UI_CMD_BUF__.byteOffset, __UI_CMD_BUF__.byteLength);
    #|  view.setUint16(0, 0xDEAD, true);
    #|  view.setUint8(2, 1);
    #|  view.setUint8(3, 0);
    #|  view.setUint32(4, 0, true);
    #|  return __host_flush(8);
    #|})()
  assert_eq(host.eval_guest_js(bad_script, filename="malformed.js"), "-3")
  assert_true(
    host.last_protocol_error()
    is Some(@ui_protocol.ProtocolError::InvalidMagic(..)),
  )
  // Previously committed tree remains intact.
  assert_eq(host.dump_tree(), "Box#1\n  Text#2 \"Kaguya\"\n")
  host.dispose()
}

///|
test "compiled MoonBit Counter and Todo apps match Native Direct byte-for-byte and preserve HMR state" {
  // 1) Run Counter app natively via bridge_native.mbt
  let native_counter = @kaguya.HeadlessApp::new(width=420, height=280)
  let (_, native_counter_scope) = @kaguya.mount_headless_direct(
    native_counter,
    fn() { @demo_apps.counter_app() },
  )
  for _ in 0..<7 {
    native_counter.click_by_id("btn-inc")
    native_counter.advance()
  }
  let native_counter_dump = native_counter.dump_tree()
  let native_counter_png = native_counter.render_png_bytes()
  native_counter_scope.dispose()
  @ui_protocol.clear_direct_sink()

  // 2) Run the EXACT SAME compiled MoonBit JS bundle inside unmbt/v8 DevHostRuntime
  let v8_host = @dev_host_v8.DevHostRuntime::new(config={
    ..@dev_host_v8.DevHostConfig::default(),
    viewport_width: 420,
    viewport_height: 280,
  })
  let _ = v8_host.eval_guest_file(
    "../../_build/js/debug/build/cmd/guest_demo/guest_demo.js",
  )
  let _ = v8_host.eval_guest_js(
    "__kaguya_demo_mount_counter()",
    filename="mount_counter.js",
  )
  v8_host.advance_frame()
  for _ in 0..<7 {
    v8_host.click_by_id("btn-inc")
  }
  let v8_counter_dump = v8_host.dump_tree()
  let v8_counter_png = v8_host.render_png_bytes()

  // Dual-mode equivalence: identical retained tree dump AND identical RGBA PNG bytes.
  assert_eq(v8_counter_dump, native_counter_dump)
  assert_eq(v8_counter_png, native_counter_png)
  assert_true(v8_counter_dump.contains("Count: 7 (x2 = 14)"))
  assert_true(v8_counter_dump.contains("Milestone reached!"))

  // Hot-swap counter component with a new title and color -> count=7 MUST be preserved via HostStateStore!
  let swapped = v8_host.eval_guest_js(
    "__kaguya_demo_swap_counter('Kaguya Hot Reloaded', 0x10B981)",
    filename="hmr_swap_counter.js",
  )
  assert_eq(swapped, "1")
  v8_host.advance_frame()
  let after_hmr_dump = v8_host.dump_tree()
  assert_true(after_hmr_dump.contains("Kaguya Hot Reloaded"))
  assert_true(after_hmr_dump.contains("Count: 7 (x2 = 14)"))
  assert_true(after_hmr_dump.contains("Milestone reached!"))

  // 3) Run Todo app natively vs V8 DevHostRuntime with identical typing & add clicks
  let native_todo = @kaguya.HeadlessApp::new(width=460, height=320)
  let (_, native_todo_scope) = @kaguya.mount_headless_direct(native_todo, fn() {
    @demo_apps.todo_app()
  })
  native_todo.click_by_id("todo-input")
  assert_true(native_todo.type_text("Verify V8"))
  native_todo.advance()
  native_todo.click_by_id("todo-add")
  native_todo.advance()
  let native_todo_dump = native_todo.dump_tree()
  let native_todo_png = native_todo.render_png_bytes()
  native_todo_scope.dispose()
  @ui_protocol.clear_direct_sink()

  let v8_todo = @dev_host_v8.DevHostRuntime::new(config={
    ..@dev_host_v8.DevHostConfig::default(),
    viewport_width: 460,
    viewport_height: 320,
  })
  let _ = v8_todo.eval_guest_file(
    "../../_build/js/debug/build/cmd/guest_demo/guest_demo.js",
  )
  let _ = v8_todo.eval_guest_js(
    "__kaguya_demo_mount_todo()",
    filename="mount_todo.js",
  )
  v8_todo.advance_frame()
  v8_todo.click_by_id("todo-input")
  assert_true(v8_todo.type_text("Verify V8"))
  v8_todo.click_by_id("todo-add")

  assert_eq(v8_todo.dump_tree(), native_todo_dump)
  assert_eq(v8_todo.render_png_bytes(), native_todo_png)

  v8_host.dispose()
  v8_todo.dispose()
}

///|
/// Shared lightweight guest runtime bootstrap for ESM HMR subtree-swap, rollback, and 200-reload tests.
fn hmr_harness_bootstrap_js() -> String {
  let code =
    #|(() => {
    #|  const encoder = {
    #|    encode(str) {
    #|      const bytes = [];
    #|      for (let i = 0; i < str.length; i++) {
    #|        bytes.push(str.charCodeAt(i) & 0xFF);
    #|      }
    #|      return new Uint8Array(bytes);
    #|    }
    #|  };
    #|  const decoder = {
    #|    decode(arr) {
    #|      let s = "";
    #|      for (let i = 0; i < arr.length; i++) s += String.fromCharCode(arr[i]);
    #|      return s;
    #|    }
    #|  };
    #|  let nextId = 1;
    #|  const mounts = new Map();
    #|
    #|  function createWriter() {
    #|    const buf = __UI_CMD_BUF__;
    #|    const view = new DataView(buf.buffer, buf.byteOffset, buf.byteLength);
    #|    let off = 8;
    #|    let count = 0;
    #|    function prefix(op, id) {
    #|      view.setUint8(off++, op);
    #|      view.setUint8(off++, 0);
    #|      view.setUint32(off, id, true); off += 4;
    #|      count++;
    #|    }
    #|    function writeU16Str(str) {
    #|      const b = encoder.encode(str);
    #|      view.setUint16(off, b.length, true); off += 2;
    #|      buf.set(b, off); off += b.length;
    #|    }
    #|    return {
    #|      allocId() { return nextId++; },
    #|      createNode(id, kind) {
    #|        prefix(0x01, id);
    #|        view.setUint8(off++, kind);
    #|        view.setUint8(off++, 0);
    #|        view.setUint32(off, 0, true); off += 4;
    #|      },
    #|      insertChild(p, c, idx = -1) {
    #|        prefix(0x03, p);
    #|        view.setUint32(off, c, true); off += 4;
    #|        view.setInt32(off, idx, true); off += 4;
    #|      },
    #|      replaceSubtree(p, oldId, newId) {
    #|        prefix(0x04, p);
    #|        view.setUint32(off, oldId, true); off += 4;
    #|        view.setUint32(off, newId, true); off += 4;
    #|      },
    #|      setText(id, text) {
    #|        prefix(0x20, id);
    #|        const b = encoder.encode(text);
    #|        view.setUint32(off, b.length, true); off += 4;
    #|        buf.set(b, off); off += b.length;
    #|      },
    #|      setTestId(id, tid) {
    #|        prefix(0x41, id);
    #|        writeU16Str(tid);
    #|      },
    #|      markBoundary(id, cid, path) {
    #|        prefix(0x40, id);
    #|        writeU16Str(cid);
    #|        writeU16Str(path);
    #|      },
    #|      flush() {
    #|        view.setUint16(0, 0x4B47, true);
    #|        view.setUint8(2, 1);
    #|        view.setUint8(3, 0);
    #|        view.setUint32(4, count, true);
    #|        return __host_flush(off);
    #|      }
    #|    };
    #|  }
    #|
    #|  function stateKeyBytes(path, slot, tag, payload) {
    #|    const bp = encoder.encode(path);
    #|    const bs = encoder.encode(slot);
    #|    const bt = encoder.encode(tag);
    #|    const extra = payload ? (4 + payload.length) : 0;
    #|    const out = new Uint8Array(6 + bp.length + bs.length + bt.length + extra);
    #|    const v = new DataView(out.buffer);
    #|    let o = 0;
    #|    v.setUint16(o, bp.length, true); o += 2; out.set(bp, o); o += bp.length;
    #|    v.setUint16(o, bs.length, true); o += 2; out.set(bs, o); o += bs.length;
    #|    v.setUint16(o, bt.length, true); o += 2; out.set(bt, o); o += bt.length;
    #|    if (payload) {
    #|      v.setUint32(o, payload.length, true); o += 4;
    #|      out.set(payload, o);
    #|    }
    #|    return out;
    #|  }
    #|
    #|  function stateGetInt(path, slot, initial) {
    #|    const req = stateKeyBytes(path, slot, "Int32", null);
    #|    __UI_EVT_BUF__.set(req, 0);
    #|    const rc = __host_state_op(1, req.length);
    #|    if (rc === 4) {
    #|      const v = new DataView(__UI_EVT_BUF__.buffer, __UI_EVT_BUF__.byteOffset, 4);
    #|      return v.getInt32(0, true);
    #|    }
    #|    stateSetInt(path, slot, initial);
    #|    return initial;
    #|  }
    #|
    #|  function stateSetInt(path, slot, value) {
    #|    const p = new Uint8Array(4);
    #|    new DataView(p.buffer).setInt32(0, value | 0, true);
    #|    const req = stateKeyBytes(path, slot, "Int32", p);
    #|    __UI_EVT_BUF__.set(req, 0);
    #|    __host_state_op(2, req.length);
    #|  }
    #|
    #|  function stateGetStr(path, slot, initial) {
    #|    const req = stateKeyBytes(path, slot, "String", null);
    #|    __UI_EVT_BUF__.set(req, 0);
    #|    const rc = __host_state_op(1, req.length);
    #|    if (rc >= 0) {
    #|      return decoder.decode(__UI_EVT_BUF__.slice(0, rc));
    #|    }
    #|    const enc = encoder.encode(initial);
    #|    const setReq = stateKeyBytes(path, slot, "String", enc);
    #|    __UI_EVT_BUF__.set(setReq, 0);
    #|    __host_state_op(2, setReq.length);
    #|    return initial;
    #|  }
    #|
    #|  globalThis.__HMR_RT__ = {
    #|    createWriter,
    #|    mounts,
    #|    stateGetInt,
    #|    stateSetInt,
    #|    stateGetStr,
    #|  };
    #|})();
  code
}

///|
fn make_hmr_esm_source(
  sidebar_hash : String,
  counter_hash : String,
  counter_title : String,
  use_string_count~ : Bool = false,
) -> Bytes {
  let count_expr = if use_string_count {
    "rt.stateGetStr('root/counter#0', 'count', 'fallback')"
  } else {
    "rt.stateGetInt('root/counter#0', 'count', 0)"
  }
  let src = "export const manifest = [\n" +
    "  { id: 'app::sidebar', bodyHash: '\{sidebar_hash}' },\n" +
    "  { id: 'app::counter', bodyHash: '\{counter_hash}' },\n" +
    "];\n" +
    "function buildSidebar(w) {\n" +
    "  const box = w.allocId();\n" +
    "  const txt = w.allocId();\n" +
    "  w.createNode(box, 3);\n" +
    "  w.setTestId(box, 'sidebar');\n" +
    "  w.markBoundary(box, 'app::sidebar', 'root/sidebar#0');\n" +
    "  w.createNode(txt, 1);\n" +
    "  w.setText(txt, 'Sidebar Static');\n" +
    "  w.insertChild(box, txt, -1);\n" +
    "  return box;\n" +
    "}\n" +
    "function buildCounter(w) {\n" +
    "  const rt = globalThis.__HMR_RT__;\n" +
    "  const val = \{count_expr};\n" +
    "  const box = w.allocId();\n" +
    "  const txt = w.allocId();\n" +
    "  w.createNode(box, 0);\n" +
    "  w.setTestId(box, 'counter');\n" +
    "  w.markBoundary(box, 'app::counter', 'root/counter#0');\n" +
    "  w.createNode(txt, 1);\n" +
    "  w.setText(txt, '\{counter_title}: ' + val);\n" +
    "  w.insertChild(box, txt, -1);\n" +
    "  return box;\n" +
    "}\n" +
    "export function mount() {\n" +
    "  const rt = globalThis.__HMR_RT__;\n" +
    "  const w = rt.createWriter();\n" +
    "  const root = w.allocId();\n" +
    "  w.createNode(root, 0);\n" +
    "  const sb = buildSidebar(w);\n" +
    "  const ct = buildCounter(w);\n" +
    "  w.insertChild(root, sb, -1);\n" +
    "  w.insertChild(root, ct, -1);\n" +
    "  rt.mounts.set('root', root);\n" +
    "  rt.mounts.set('app::sidebar', sb);\n" +
    "  rt.mounts.set('app::counter', ct);\n" +
    "  w.flush();\n" +
    "}\n" +
    "export function swap(changedIds) {\n" +
    "  const rt = globalThis.__HMR_RT__;\n" +
    "  const w = rt.createWriter();\n" +
    "  const root = rt.mounts.get('root');\n" +
    "  for (const cid of changedIds) {\n" +
    "    if (cid === 'app::sidebar') {\n" +
    "      const oldId = rt.mounts.get('app::sidebar');\n" +
    "      const nextId = buildSidebar(w);\n" +
    "      w.replaceSubtree(root, oldId, nextId);\n" +
    "      rt.mounts.set('app::sidebar', nextId);\n" +
    "    } else if (cid === 'app::counter') {\n" +
    "      const oldId = rt.mounts.get('app::counter');\n" +
    "      const nextId = buildCounter(w);\n" +
    "      w.replaceSubtree(root, oldId, nextId);\n" +
    "      rt.mounts.set('app::counter', nextId);\n" +
    "    }\n" +
    "  }\n" +
    "  w.flush();\n" +
    "}\n"
  @utf8.encode(src)
}

///|
test "ESM HMR swaps only changed component, preserves sibling NodeId/scroll/focus, and handles errors safely" {
  let host = @dev_host_v8.DevHostRuntime::new()
  let boot = hmr_harness_bootstrap_js()
  host.set_recycle_bootstrap(boot)
  let _ = host.eval_guest_js(boot, filename="bootstrap.js")

  // Initial mount
  let init_res = host.apply_hmr_esm(
    "app.js?v=0",
    make_hmr_esm_source("sb_v1", "ct_v1", "Counter V1"),
  )
  assert_true(init_res is @dev_host_v8.HmrOutcome::Applied(..))
  assert_true(host.dump_tree().contains("Counter V1: 0"))

  // Mutate state in HostStateStore (count = 7) and set sidebar scroll + focus.
  let _ = host.eval_guest_js(
    "__HMR_RT__.stateSetInt('root/counter#0', 'count', 7)",
    filename="set_count.js",
  )
  let sidebar_id_before = host
    .app()
    .arena()
    .node_id_by_test_id("sidebar")
    .unwrap()
  let counter_id_before = host
    .app()
    .arena()
    .node_id_by_test_id("counter")
    .unwrap()
  host.app().arena().set_scroll_offset(sidebar_id_before, 0.0, 96.0)
  host.app().arena().set_focus(sidebar_id_before)

  // Hot-reload ONLY app::counter (app::sidebar hash unchanged).
  let swap_res = host.apply_hmr_esm(
    "app.js?v=1",
    make_hmr_esm_source("sb_v1", "ct_v2", "Counter V2"),
  )
  assert_eq(
    swap_res,
    @dev_host_v8.HmrOutcome::Applied(
      changed_components=["app::counter"],
      recycled=false,
    ),
  )
  // Unchanged sibling kept its exact NodeId, scroll offset, and focus!
  assert_eq(
    host.app().arena().node_id_by_test_id("sidebar"),
    Some(sidebar_id_before),
  )
  assert_eq(host.app().arena().scroll_offset(sidebar_id_before), (0.0, 96.0))
  assert_eq(host.app().arena().focused_node_id(), Some(sidebar_id_before))
  // Changed counter replaced in place AND preserved count = 7!
  assert_true(
    host.app().arena().node_id_by_test_id("counter") != Some(counter_id_before),
  )
  assert_true(host.dump_tree().contains("Counter V2: 7"))
  let good_tree_before_errors = host.dump_tree()
  let good_fb = host.app().render_framebuffer()

  // Inject syntax error -> rolls back cleanly, shows ErrorOverlay, preserves old tree.
  let syntax_res = host.apply_hmr_esm(
    "app.js?v=2",
    @utf8.encode("export const manifest = [ { broken syntax !!!"),
  )
  assert_true(syntax_res is @dev_host_v8.HmrOutcome::RolledBack(..))
  assert_eq(host.dump_tree(), good_tree_before_errors)
  assert_true(host.app().error_overlay() is Some(_))
  let err_fb = host.app().render_framebuffer()
  assert_true(
    @engine_core.diff_framebuffer(good_fb, err_fb).different_pixels > 1000,
  )

  // Inject runtime exception during swap -> rolls back cleanly without crashing host.
  let runtime_err_src = @utf8.encode(
    "export const manifest = [\n" +
    "  { id: 'app::sidebar', bodyHash: 'sb_v1' },\n" +
    "  { id: 'app::counter', bodyHash: 'ct_throw' },\n" +
    "];\n" +
    "export function swap() { throw new Error('intentional swap crash'); }\n",
  )
  let runtime_res = host.apply_hmr_esm("app.js?v=3", runtime_err_src)
  assert_true(runtime_res is @dev_host_v8.HmrOutcome::RolledBack(..))
  assert_eq(host.dump_tree(), good_tree_before_errors)
  assert_true(host.app().error_overlay() is Some(_))

  // Recover cleanly with valid source -> ErrorOverlay clears and state is still 7!
  let recover_res = host.apply_hmr_esm(
    "app.js?v=4",
    make_hmr_esm_source("sb_v1", "ct_v3", "Recovered V3"),
  )
  assert_true(recover_res is @dev_host_v8.HmrOutcome::Applied(..))
  assert_true(host.app().error_overlay() is None)
  assert_true(host.dump_tree().contains("Recovered V3: 7"))

  // TypeTag mismatch (Int32 -> String on slot 'count') resets safely with non-blocking warning.
  let mismatch_res = host.apply_hmr_esm(
    "app.js?v=5",
    make_hmr_esm_source("sb_v1", "ct_v4", "Stringified", use_string_count=true),
  )
  assert_true(mismatch_res is @dev_host_v8.HmrOutcome::Applied(..))
  assert_true(host.dump_tree().contains("Stringified: fallback"))
  assert_eq(host.state_store().warnings().length(), 1)

  host.dispose()
}

///|
test "200 consecutive HMR reloads stay bounded in memory across silent Context recycles" {
  let host = @dev_host_v8.DevHostRuntime::new(config={
    ..@dev_host_v8.DevHostConfig::default(),
    recycle_after_reloads: 50,
    recycle_heap_threshold_bytes: 64UL * 1024UL * 1024UL,
  })
  let boot = hmr_harness_bootstrap_js()
  host.set_recycle_bootstrap(boot)
  let _ = host.eval_guest_js(boot, filename="bootstrap.js")

  let init_res = host.apply_hmr_esm(
    "app.js?v=0",
    make_hmr_esm_source("sb_v0", "ct_v0", "Iter 0"),
  )
  assert_eq(
    init_res,
    @dev_host_v8.HmrOutcome::Applied(
      changed_components=["app::sidebar", "app::counter"],
      recycled=false,
    ),
  )
  let _ = host.eval_guest_js(
    "__HMR_RT__.stateSetInt('root/counter#0', 'count', 42)",
    filename="seed_42.js",
  )
  let sb0 = host.app().arena().node_id_by_test_id("sidebar").unwrap()
  host.app().arena().set_scroll_offset(sb0, 0.0, 64.0)
  host.app().arena().set_focus(sb0)

  let mut max_heap : UInt64 = 0UL
  for i in 1..<=200 {
    let outcome = host.apply_hmr_esm(
      "app.js?v=\{i}",
      make_hmr_esm_source("sb_v0", "ct_v\{i}", "Iter \{i}"),
    )
    assert_true(outcome is @dev_host_v8.HmrOutcome::Applied(..))
    let used = host.used_heap_bytes()
    if used > max_heap {
      max_heap = used
    }
  }

  assert_eq(host.reload_count(), 200)
  assert_eq(host.recycle_count(), 4)
  assert_true(host.dump_tree().contains("Iter 200: 42"))
  // Scroll offset and focus survived all 4 silent V8 Context recycles!
  let sb_final = host.app().arena().node_id_by_test_id("sidebar").unwrap()
  assert_eq(host.app().arena().scroll_offset(sb_final), (0.0, 64.0))
  assert_eq(host.app().arena().focused_node_id(), Some(sb_final))
  // Heap remained tightly bounded well below 64 MiB across 200 HMR reloads.
  assert_true(max_heap < 64UL * 1024UL * 1024UL)

  host.dispose()
}

///|
test "HmrPipeline integrates hmr_injector 1:1 source rewrite with body vs signature hash diffing" {
  let pipeline = @dev_host_v8.HmrPipeline::new()
  let v1 =
    #|/// @component
    #|pub fn badge(label : String) -> Node {
    #|  let count = use_signal(0)
    #|  text("\{label}: \{count.get()}")
    #|}
  let v2_body =
    #|/// @component
    #|pub fn badge(label : String) -> Node {
    #|  let count = use_signal(0)
    #|  text("UPDATED \{label}: \{count.get()}")
    #|}
  let v3_sig =
    #|/// @component
    #|pub fn badge(label : String, accent~ : Bool = true) -> Node {
    #|  let count = use_signal(0)
    #|  text("UPDATED \{label}: \{count.get()}")
    #|}

  let d1 = pipeline.transform_source("app/badge", v1)
  assert_eq(d1.injected.preserved_line_count, d1.injected.original_line_count)
  assert_eq(d1.added_ids, ["app/badge::badge"])
  assert_eq(d1.body_changed_ids, [])
  assert_eq(d1.signature_changed_ids, [])

  let d2 = pipeline.transform_source("app/badge", v2_body)
  assert_eq(d2.added_ids, [])
  assert_eq(d2.body_changed_ids, ["app/badge::badge"])
  assert_eq(d2.signature_changed_ids, [])

  let d3 = pipeline.transform_source("app/badge", v3_sig)
  assert_eq(d3.added_ids, [])
  assert_eq(d3.body_changed_ids, [])
  assert_eq(d3.signature_changed_ids, ["app/badge::badge"])
}

///|
test "end-to-end auto-inject + incremental JS build + fine-grained V8 ESM HMR preserves sibling NodeId and state" {
  let v1_src = @dev_host_v8.read_utf8_file("../../cmd/hmr_demo/app.mbt")
  let shadow = @dev_host_v8.ShadowHmrProject::new(
    "_build/hmr_e2e_test_shadow",
    "../..",
    module_path="hmr_demo/app",
    entry_fn="hmr_demo_app",
  )
  let js_v1 = match shadow.inject_and_build(v1_src) {
    Built(js_code~, diff~, ..) => {
      assert_eq(diff.added_ids.length(), 4)
      js_code
    }
    BuildFailed(exit_code~, diagnostics~, ..) => {
      println("v1 build failed (\{exit_code}): \{diagnostics}")
      assert_true(false)
      ""
    }
  }

  let host = @dev_host_v8.DevHostRuntime::new()
  let _ = host.eval_guest_js(js_v1, filename="hmr_v1.js")
  host.advance_frame()

  // Verify initial render & click +1 twice to populate HostStateStore count = 2.
  assert_true(host.app().dump_tree().contains("Kaguya V8 Live HMR"))
  assert_true(host.app().dump_tree().contains("Count: 0"))
  host.click_by_id("hmr-btn-inc")
  host.click_by_id("hmr-btn-inc")
  assert_true(host.app().dump_tree().contains("Count: 2"))

  // Record untouched sibling NodeId (`hmr-footer`) & counter card NodeId before HMR!
  let footer_id_before = host.app().arena().node_id_by_test_id("hmr-footer")
  let counter_id_before = host
    .app()
    .arena()
    .node_id_by_test_id("hmr-counter-card")
  assert_true(footer_id_before is Some(_))
  assert_true(counter_id_before is Some(_))

  // Edit ONLY `header_banner` body in `.mbt` (keeping original prop `subtitle` and sibling components untouched).
  let v2_src = v1_src.replace(
    old="Kaguya V8 Live HMR 实时热重载",
    new="Kaguya V8 Hot-Swapped v2!",
  )
  let (js_v2, gen_v2) = match shadow.inject_and_build(v2_src) {
    Built(js_code~, diff~, gen~) => {
      assert_eq(diff.body_changed_ids, ["hmr_demo/app::header_banner"])
      assert_eq(diff.signature_changed_ids, [])
      (js_code, gen)
    }
    BuildFailed(exit_code~, diagnostics~, ..) => {
      println("v2 build failed (\{exit_code}): \{diagnostics}")
      assert_true(false)
      ("", 0)
    }
  }

  // Apply fine-grained V8 ESM HMR inside the SAME live V8 Context (no Context recycle!).
  let (swapped, outcome) = host.apply_compiled_mbt_hmr(js_v2, gen=gen_v2)
  assert_eq(swapped, 1)
  assert_true(outcome is @dev_host_v8.HmrOutcome::Applied(..))
  assert_eq(host.recycle_count(), 0)

  // Verify:
  // 1) `header_banner` updated in place with preserved `subtitle` prop!
  let tree_v2 = host.app().dump_tree()
  assert_true(tree_v2.contains("Kaguya V8 Hot-Swapped v2!"))
  assert_true(tree_v2.contains("V8 15.9 JIT + GPU 2D"))
  // 2) Untouched siblings (`hmr-footer` and `hmr-counter-card`) kept their EXACT original NodeIds!
  assert_eq(
    host.app().arena().node_id_by_test_id("hmr-footer"),
    footer_id_before,
  )
  assert_eq(
    host.app().arena().node_id_by_test_id("hmr-counter-card"),
    counter_id_before,
  )
  // 3) `counter_card` preserved `Count: 2` AND clicking `+1` still increments live to `Count: 3`!
  assert_true(tree_v2.contains("Count: 2"))
  host.click_by_id("hmr-btn-inc")
  assert_true(host.app().dump_tree().contains("Count: 3"))

  // Also verify compile error does NOT corrupt live UI.
  let broken_src = v2_src + "\nfn broken( { !!!"
  match shadow.inject_and_build(broken_src) {
    BuildFailed(exit_code~, diagnostics~, ..) => {
      assert_true(exit_code != 0)
      assert_true(diagnostics.length() > 0)
    }
    Built(..) => assert_true(false)
  }
  assert_true(host.app().dump_tree().contains("Count: 3"))

  host.dispose()
}

///|
test "HostStateStore prunes stale orphan slots by epoch while preserving active slots" {
  let store = @dev_host_v8.HostStateStore::new()
  assert_eq(store.current_epoch(), 1U)
  store.set("root/counter#0", "count", "Int32", b"\x01\x00\x00\x00")
  store.set("root/counter#0", "old_temp", "Int32", b"\x02\x00\x00\x00")
  store.set("root/sidebar#0", "open", "Bool", b"\x01")
  assert_eq(store.len(), 3)

  // Advance 3 epochs; only `count` is refreshed during swaps, `old_temp` becomes orphaned.
  let _ = store.bump_epoch() // epoch 2
  let _ = store.get("root/counter#0", "count", "Int32")
  let _ = store.bump_epoch() // epoch 3
  let _ = store.get("root/counter#0", "count", "Int32")
  let _ = store.bump_epoch() // epoch 4
  let _ = store.get("root/counter#0", "count", "Int32")

  // Prefix-scoped prune drops ONLY `counter#0`'s orphaned `old_temp`, leaving untouched `sidebar#0` intact.
  let pruned_partial = store.prune_stale_for_prefix(
    "root/counter#0",
    max_age=2U,
  )
  assert_eq(pruned_partial, 1)
  assert_eq(store.len(), 2)
  assert_eq(
    store.get("root/counter#0", "old_temp", "Int32"),
    @ui_reactive.StateLookup::Miss,
  )
  assert_true(
    store.get("root/sidebar#0", "open", "Bool")
    is @ui_reactive.StateLookup::Hit(_),
  )

  // After full remount where `sidebar#0` was removed (not refreshed across 3 more epochs), global GC reclaims it.
  let _ = store.bump_epoch() // 5
  let _ = store.bump_epoch() // 6
  let _ = store.bump_epoch() // 7
  let _ = store.get("root/counter#0", "count", "Int32")
  let pruned_global = store.prune_stale_slots(max_age=2U)
  assert_eq(pruned_global, 1)
  assert_eq(store.len(), 1)
  assert_true(
    store.get("root/counter#0", "count", "Int32")
    is @ui_reactive.StateLookup::Hit(_),
  )

  // Initial-value hash change logs a clean initial-value reset diagnostic (distinct from type mismatch).
  store.set("root/counter#0", "step#0", "Int32@111", b"\x05\x00\x00\x00")
  assert_eq(
    store.get("root/counter#0", "step#0", "Int32@222"),
    @ui_reactive.StateLookup::TypeMismatch,
  )
  let warns = store.warnings()
  assert_true(warns.length() > 0)
  assert_true(warns[warns.length() - 1].contains("initial value changed"))
}

///|
test "V8Buffer chunked transport handles oversized single command (> cmd_buf), atomic tx staging, and 256 KiB reverse event" {
  // Use a small 32 KiB cmd_buf and 64 KiB evt_buf to exercise multi-chunk streaming deterministically.
  let cfg : @dev_host_v8.DevHostConfig = {
    ..@dev_host_v8.DevHostConfig::default(),
    cmd_buf_bytes: 32 * 1024,
    evt_buf_bytes: 64 * 1024,
  }
  let host = @dev_host_v8.DevHostRuntime::new(config=cfg)

  // 1. Build a single command frame > 128 KiB (4x larger than 32 KiB cmd_buf): 192x192 RGBA SetImage (~144 KiB).
  let w = @ui_protocol.CommandWriter::new()
  let root = @ui_protocol.NodeId::new(1U)
  let img = @ui_protocol.NodeId::new(2U)
  let rgba = Bytes::make(192 * 192 * 4, b'\x7F')
  w.write_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  w.write_command(
    @ui_protocol.Command::CreateNode(
      id=img,
      kind=@ui_protocol.NodeKind::Image,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  w.write_command(@ui_protocol.Command::SetTestId(id=img, test_id="big-img"))
  w.write_command(
    @ui_protocol.Command::SetImage(
      id=img,
      image_id=99U,
      width=192,
      height=192,
      rgba~,
    ),
  )
  w.write_command(
    @ui_protocol.Command::InsertChild(parent=root, child=img, index=-1),
  )
  let big_frame = w.finish()
  assert_true(big_frame.length() > 128 * 1024)

  // Stream big_frame from JS across the 32 KiB __UI_CMD_BUF__ using __host_flush_chunk (mode 0 -> mode 2).
  let hex = StringBuilder()
  for i in 0..<big_frame.length() {
    let b = big_frame[i].to_int()
    let hi = (b >> 4) & 0xF
    let lo = b & 0xF
    let hc = if hi < 10 {
      (48 + hi).unsafe_to_char()
    } else {
      (87 + hi).unsafe_to_char()
    }
    let lc = if lo < 10 {
      (48 + lo).unsafe_to_char()
    } else {
      (87 + lo).unsafe_to_char()
    }
    hex.write_char(hc)
    hex.write_char(lc)
  }
  let stream_js = "(() => {\n" +
    "  const hex = '" +
    hex.to_string() +
    "';\n" +
    "  const bytes = new Uint8Array(hex.length / 2);\n" +
    "  for (let i = 0; i < bytes.length; i++) bytes[i] = parseInt(hex.substr(i * 2, 2), 16);\n" +
    "  const buf = globalThis.__UI_CMD_BUF__;\n" +
    "  const cap = buf.byteLength;\n" +
    "  let off = 0;\n" +
    "  while (off < bytes.length) {\n" +
    "    const n = Math.min(cap, bytes.length - off);\n" +
    "    buf.set(bytes.subarray(off, off + n), 0);\n" +
    "    const mode = (off + n >= bytes.length) ? 2 : 0;\n" +
    "    const rc = globalThis.__host_flush_chunk(n, mode);\n" +
    "    if (rc < 0) return rc;\n" +
    "    off += n;\n" +
    "  }\n" +
    "  return 0;\n" +
    "})();"
  assert_eq(host.eval_guest_js(stream_js, filename="stream_big.js"), "0")
  assert_true(host.app().arena().node_id_by_test_id("big-img") is Some(_))

  // 2. Atomic multi-frame transaction staging (mode 1 must NOT apply until mode 2 commits).
  let tx_w1 = @ui_protocol.CommandWriter::new()
  let staged_node = @ui_protocol.NodeId::new(3U)
  tx_w1.write_command(@ui_protocol.Command::BeginTx(tx_id=7U))
  tx_w1.write_command(
    @ui_protocol.Command::CreateNode(
      id=staged_node,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  tx_w1.write_command(
    @ui_protocol.Command::SetTestId(id=staged_node, test_id="staged-tx-node"),
  )
  let f1 = tx_w1.finish()
  let tx_w2 = @ui_protocol.CommandWriter::new()
  tx_w2.write_command(
    @ui_protocol.Command::SetText(
      id=staged_node,
      content="Committed Atomically",
    ),
  )
  tx_w2.write_command(
    @ui_protocol.Command::InsertChild(parent=root, child=staged_node, index=-1),
  )
  tx_w2.write_command(@ui_protocol.Command::CommitTx(tx_id=7U))
  let f2 = tx_w2.finish()

  let to_js_arr = fn(bs : Bytes) -> String {
    let sb = StringBuilder()
    sb.write_char('[')
    for i in 0..<bs.length() {
      if i > 0 {
        sb.write_char(',')
      }
      sb.write_string(bs[i].to_int().to_string())
    }
    sb.write_char(']')
    sb.to_string()
  }
  let stage_js = "(() => { const a = new Uint8Array(" +
    to_js_arr(f1) +
    "); globalThis.__UI_CMD_BUF__.set(a, 0); return globalThis.__host_flush_chunk(a.length, 1); })();"
  assert_eq(host.eval_guest_js(stage_js, filename="tx_stage.js"), "0")
  // Before mode 2 commit, staged_node must NOT be visible in arena!
  assert_true(host.app().arena().node_id_by_test_id("staged-tx-node") is None)

  let commit_js = "(() => { const a = new Uint8Array(" +
    to_js_arr(f2) +
    "); globalThis.__UI_CMD_BUF__.set(a, 0); return globalThis.__host_flush_chunk(a.length, 2); })();"
  assert_eq(host.eval_guest_js(commit_js, filename="tx_commit.js"), "0")
  assert_true(
    host.app().arena().node_id_by_test_id("staged-tx-node") is Some(_),
  )

  // 3. Reverse event > 64 KiB (256 KiB pasted text!) across 64 KiB evt_buf via __host_pull_event_chunk.
  let install_js =
    #|globalThis.__received_len = 0;
    #|globalThis.__received_head = "";
    #|globalThis.__received_tail = "";
    #|globalThis.__kaguya_dispatch = (handlerId, evtLen, payloadId, totalLen) => {
    #|  const evtBuf = globalThis.__UI_EVT_BUF__;
    #|  if (evtLen < 0 && totalLen > 0) {
    #|    const out = new Uint8Array(totalLen);
    #|    let off = 0;
    #|    while (off < totalLen) {
    #|      const n = globalThis.__host_pull_event_chunk(payloadId | 0, off | 0, evtBuf.byteLength | 0) | 0;
    #|      if (n <= 0) return -2;
    #|      out.set(evtBuf.subarray(0, n), off);
    #|      off += n;
    #|    }
    #|    globalThis.__received_len = out.byteLength;
    #|    // EventFrame::Text wire format: 1-byte kind (0x08), 4-byte LE str_len, UTF-8 bytes
    #|    const strLen = out[1] | (out[2] << 8) | (out[3] << 16) | (out[4] << 24);
    #|    globalThis.__received_str_len = strLen;
    #|    const dec = new TextDecoder();
    #|    globalThis.__received_head = dec.decode(out.subarray(5, 13));
    #|    globalThis.__received_tail = dec.decode(out.subarray(5 + strLen - 8, 5 + strLen));
    #|    return 1;
    #|  }
    #|  return -9;
    #|};
  let _ = host.eval_guest_js(install_js, filename="install_large_evt.js")
  let big_text_sb = StringBuilder()
  big_text_sb.write_string("HEAD_256")
  for _ in 0..<32770 {
    big_text_sb.write_string("ABCDEFGH")
  }
  big_text_sb.write_string("TAIL_256")
  let big_text = big_text_sb.to_string()
  assert_true(big_text.length() > 256 * 1024)
  let rc = host.dispatch_event(
    @ui_protocol.HandlerId::new(1U),
    @ui_protocol.EventFrame::Text(
      kind=@ui_protocol.EventKind::TextInput,
      content=big_text,
    ),
  )
  assert_eq(rc, 1)
  assert_eq(
    host.eval_guest_js("String(globalThis.__received_str_len)"),
    big_text.length().to_string(),
  )
  assert_eq(host.eval_guest_js("globalThis.__received_head"), "HEAD_256")
  assert_eq(host.eval_guest_js("globalThis.__received_tail"), "TAIL_256")

  host.dispose()
}

///|
test "Phase 10 dynamic HMR shadow manifest mirroring supports ui_svg, ui_lottie, ui_mcp, aliases, and filters native-only deps" {
  let pkg_dsl =
    #|import {
    #|  "unmbt/kaguya/packages/ui_dsl",
    #|  "unmbt/kaguya/packages/ui_svg",
    #|  "unmbt/kaguya/packages/ui_lottie" @lottie,
    #|  "unmbt/kaguya/packages/ui_mcp",
    #|  "unmbt/kaguya/packages/platform_window",
    #|  "unmbt/kaguya/packages/ui_mcp/native",
    #|  "acme/my_app/components" as @comp,
    #|}
    #|
    #|import {
    #|  "moonbitlang/core/env",
    #|} for "test"
    #|
  let parsed_pkg = @dev_host_v8.parse_moon_pkg_imports(pkg_dsl)
  assert_true(
    parsed_pkg.any(fn(i) {
      i.pkg == "unmbt/kaguya/packages/ui_svg" && i.pkg_alias is None
    }),
  )
  assert_true(
    parsed_pkg.any(fn(i) {
      i.pkg == "unmbt/kaguya/packages/ui_lottie" &&
      i.pkg_alias == Some("lottie")
    }),
  )
  assert_true(
    parsed_pkg.any(fn(i) {
      i.pkg == "acme/my_app/components" && i.pkg_alias == Some("comp")
    }),
  )
  // Test-only imports must NOT leak into shadow package imports.
  assert_eq(parsed_pkg.any(fn(i) { i.pkg == "moonbitlang/core/env" }), false)

  let rendered_pkg = @dev_host_v8.render_shadow_moon_pkg(parsed_pkg)
  assert_true(rendered_pkg.contains("\"unmbt/kaguya/packages/ui_svg\","))
  assert_true(
    rendered_pkg.contains("\"unmbt/kaguya/packages/ui_lottie\" @lottie,"),
  )
  assert_true(rendered_pkg.contains("\"unmbt/kaguya/packages/ui_mcp\","))
  assert_true(rendered_pkg.contains("\"acme/my_app/components\" @comp,"))
  // Native-only packages MUST be stripped for `--target js` shadow builds.
  assert_eq(rendered_pkg.contains("platform_window"), false)
  assert_eq(rendered_pkg.contains("ui_mcp/native"), false)

  // Legacy moon.pkg.json + moon.mod DSL support
  let legacy_json = "{\"import\":[\"unmbt/kaguya/packages/ui_svg\",{\"path\":\"unmbt/kaguya/packages/ui_webview\",\"alias\":\"wv\"}]}"
  let parsed_legacy = @dev_host_v8.parse_moon_pkg_imports(legacy_json)
  assert_eq(parsed_legacy.length(), 2)
  assert_eq(parsed_legacy[1].pkg_alias, Some("wv"))

  let mod_dsl =
    #|name = "acme/my_app"
    #|import {
    #|  "unmbt/kaguya@0.1.0",
    #|  "unmbt/v8@0.1.0",
    #|  "moonbitlang/x@0.4.0",
    #|}
    #|
  let parsed_mod = @dev_host_v8.parse_moon_mod_imports(mod_dsl)
  let rendered_mod = @dev_host_v8.render_shadow_moon_mod(parsed_mod)
  assert_true(rendered_mod.contains("\"unmbt/kaguya@0.1.0\","))
  assert_true(rendered_mod.contains("\"moonbitlang/x@0.4.0\","))
  assert_eq(rendered_mod.contains("unmbt/v8"), false)
}
