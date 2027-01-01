///|
/// Default shared command buffer size (4 MiB).
pub const DEFAULT_CMD_BUF_BYTES : Int32 = 4 * 1024 * 1024

///|
/// Default shared event buffer size (64 KiB).
pub const DEFAULT_EVT_BUF_BYTES : Int32 = 64 * 1024

///|
/// Threshold above which reverse events switch to handle-based chunked pull (16 KiB).
pub const LARGE_EVENT_PULL_THRESHOLD : Int32 = 16 * 1024

///|
/// Staging queues for multi-slice oversized frames, atomic cross-chunk transactions,
/// and handle-based large reverse event payloads.
struct TransportStaging {
  raw_slice_buf : Array[Byte]
  staged_frames : Array[Bytes]
  pending_event_payloads : Map[Int32, Bytes]
  mut next_payload_id : Int32
  mut chunk_count : Int32
}

///|
fn TransportStaging::new() -> TransportStaging {
  {
    raw_slice_buf: [],
    staged_frames: [],
    pending_event_payloads: {},
    next_payload_id: 1,
    chunk_count: 0,
  }
}

///|
fn TransportStaging::clear(self : TransportStaging) -> Unit {
  self.raw_slice_buf.clear()
  self.staged_frames.clear()
  self.pending_event_payloads.clear()
}

///|
/// Default V8 execution watchdog timeout in milliseconds.
pub const DEFAULT_TIMEOUT_MS : Int32 = 500

///|
/// Default HMR reload count threshold triggering silent V8 Context recycling.
pub const DEFAULT_RECYCLE_AFTER_RELOADS : Int32 = 50

///|
/// Default V8 used heap threshold (128 MiB) triggering silent Context recycling.
pub const DEFAULT_RECYCLE_HEAP_BYTES : UInt64 = 128UL * 1024UL * 1024UL

///|
/// Default detached context threshold triggering silent Context recycling.
pub const DEFAULT_RECYCLE_DETACHED_CONTEXTS : UInt64 = 8UL

///|
#borrow(path_bytes)
extern "c" fn c_read_file_bytes(path_bytes : Bytes) -> Bytes = "kaguya_read_file_bytes"

///|
#borrow(path_bytes)
extern "c" fn c_file_mtime_ms(path_bytes : Bytes) -> Int64 = "kaguya_file_mtime_ms"

///|
#borrow(cmd_bytes)
extern "c" fn c_run_shell_cmd(cmd_bytes : Bytes) -> Int32 = "kaguya_run_shell_cmd"

///|
#borrow(path_bytes)
extern "c" fn c_watcher_start(path_bytes : Bytes, wake_handle : Int64) -> Int64 = "kaguya_watcher_start"

///|
extern "c" fn c_watcher_take_changed(handle : Int64) -> Int32 = "kaguya_watcher_take_changed"

///|
extern "c" fn c_watcher_stop(handle : Int64) -> Unit = "kaguya_watcher_stop"

///|
/// OS-native zero-polling file watcher (`ReadDirectoryChangesW` on Windows, `inotify` on Linux)
/// that signals a window's OS wake handle whenever the watched directory receives a file save.
pub struct FileWatcher {
  mut handle : Int64
}

///|
/// Start watching the directory containing `file_path` and wake `wake_os_handle` on change.
pub fn FileWatcher::start(
  file_path : String,
  wake_os_handle : Int64,
) -> FileWatcher {
  { handle: c_watcher_start(@utf8.encode(file_path), wake_os_handle), }
}

///|
/// Return whether the OS file watcher is active.
pub fn FileWatcher::is_active(self : FileWatcher) -> Bool {
  self.handle != 0L
}

///|
/// Atomically consume and return whether any file change event occurred since the last check.
pub fn FileWatcher::take_changed(self : FileWatcher) -> Bool {
  if self.handle == 0L {
    return false
  }
  c_watcher_take_changed(self.handle) != 0
}

///|
/// Stop the background file watcher thread and release OS handles.
pub fn FileWatcher::stop(self : FileWatcher) -> Unit {
  if self.handle != 0L {
    c_watcher_stop(self.handle)
    self.handle = 0L
  }
}

///|
/// Return the file modification timestamp in milliseconds (or `-1` if missing).
pub fn file_mtime_ms(path : String) -> Int64 {
  c_file_mtime_ms(@utf8.encode(path))
}

///|
/// Execute an external shell build command (e.g. `moon build --target js ...`) and return exit code.
pub fn run_build_command(cmd : String) -> Int32 {
  c_run_shell_cmd(@utf8.encode(cmd))
}

///|
/// Read a UTF-8 file from disk into a `String` for loading compiled JS guest bundles.
pub fn read_utf8_file(path : String) -> String raise DevHostError {
  let raw = c_read_file_bytes(@utf8.encode(path))
  if raw.length() == 0 {
    raise DevHostError::IoFailure(path~)
  }
  @utf8.decode(raw[:]) catch {
    _ => raise DevHostError::IoFailure(path~)
  }
}

///|
/// Configuration for the native V8 development host runtime.
#derive(Eq, Debug)
pub(all) struct DevHostConfig {
  cmd_buf_bytes : Int32
  evt_buf_bytes : Int32
  timeout_ms : Int32
  max_heap_mb : Int32
  viewport_width : Int32
  viewport_height : Int32
  recycle_after_reloads : Int32
  recycle_heap_threshold_bytes : UInt64
  recycle_detached_contexts : UInt64
  trace_enabled : Bool
}

///|
/// Construct default development host configuration.
pub fn DevHostConfig::default() -> DevHostConfig {
  {
    cmd_buf_bytes: DEFAULT_CMD_BUF_BYTES,
    evt_buf_bytes: DEFAULT_EVT_BUF_BYTES,
    timeout_ms: DEFAULT_TIMEOUT_MS,
    max_heap_mb: 256,
    viewport_width: 800,
    viewport_height: 600,
    recycle_after_reloads: DEFAULT_RECYCLE_AFTER_RELOADS,
    recycle_heap_threshold_bytes: DEFAULT_RECYCLE_HEAP_BYTES,
    recycle_detached_contexts: DEFAULT_RECYCLE_DETACHED_CONTEXTS,
    trace_enabled: false,
  }
}

///|
/// Runtime errors surfaced by the V8 development host bridge.
#derive(Eq, Debug)
pub(all) suberror DevHostError {
  V8Failure(message~ : String)
  ProtocolFailure(err~ : @ui_protocol.ProtocolError)
  IoFailure(path~ : String)
  Disposed
}

///|
/// Outcome of an HMR update attempt.
#derive(Eq, Debug)
pub(all) enum HmrOutcome {
  Applied(changed_components~ : Array[String], recycled~ : Bool)
  NoChanges
  RolledBack(overlay~ : @engine_core.ErrorOverlay)
}

///|
/// Component metadata entry used for `(ComponentId, BodyHash)` HMR diffing.
#derive(Eq, Debug)
pub(all) struct ComponentManifestEntry {
  id : String
  body_hash : String
}

///|
/// Convert a `V8Error` into a structured `ErrorOverlay` for non-crashing dev feedback.
fn overlay_from_v8_error(
  err : @v8.V8Error,
  fallback_file : String,
) -> @engine_core.ErrorOverlay {
  match err {
    @v8.V8Error::SyntaxError(message~, stack~, line~, column~) =>
      {
        title: "HMR Syntax Error",
        message,
        location: "\{fallback_file}:\{line}:\{column}",
        details: stack,
      }
    @v8.V8Error::ModuleError(message~, stack~, line~, column~) =>
      {
        title: "HMR Module Error",
        message,
        location: "\{fallback_file}:\{line}:\{column}",
        details: stack,
      }
    @v8.V8Error::RuntimeError(message~, stack~, line~, column~) =>
      {
        title: "HMR Runtime Error",
        message,
        location: "\{fallback_file}:\{line}:\{column}",
        details: stack,
      }
    @v8.V8Error::ExecutionTerminated(message~) =>
      {
        title: "HMR Execution Timeout",
        message,
        location: fallback_file,
        details: "Guest execution exceeded timeout_ms watchdog and was safely terminated.",
      }
    other =>
      {
        title: "HMR V8 Error",
        message: "\{other}",
        location: fallback_file,
        details: "",
      }
  }
}

///|
/// Cached V8 handles for `globalThis` and `globalThis.__kaguya_dispatch` within a single Context lifecycle.
priv struct DispatchCache {
  mut global : @v8.V8Value?
  mut dispatch_fn : @v8.V8Value?
}

///|
fn DispatchCache::new() -> DispatchCache {
  { global: None, dispatch_fn: None, }
}

///|
fn DispatchCache::clear_fn(self : DispatchCache) -> Unit {
  if self.dispatch_fn is Some(f) {
    f.dispose()
    self.dispatch_fn = None
  }
}

///|
fn DispatchCache::clear(self : DispatchCache) -> Unit {
  self.clear_fn()
  if self.global is Some(g) {
    g.dispose()
    self.global = None
  }
}

///|
/// Persistent native V8 host managing shared `V8Buffer` transport, `HostStateStore`,
/// reverse event dispatch, subtree HMR, error overlays, and silent Context recycling.
pub struct DevHostRuntime {
  config : DevHostConfig
  isolate : @v8.Isolate
  context_ref : Ref[@v8.Context]
  priv dispatch_cache : DispatchCache
  cmd_buf : @v8.V8Buffer
  evt_buf : @v8.V8Buffer
  app : @engine_core.HeadlessApp
  state_store : HostStateStore
  hmr_pipeline : HmrPipeline
  component_hashes : Map[String, String]
  mut last_good_esm_specifier : String
  mut last_good_esm_source : Bytes
  mut last_good_bootstrap_js : String
  mut reload_count : Int32
  mut reloads_since_recycle : Int32
  mut recycle_count : Int32
  mut render_frozen : Bool
  epoch_ref : Ref[UInt32]
  stale_drops_ref : Ref[Int32]
  flush_counter : Ref[Int32]
  command_counter : Ref[Int32]
  last_protocol_error : Ref[@ui_protocol.ProtocolError?]
  last_dispatch_error : Ref[String?]
  reactive_diagnostics : Array[String]
  pending_signal_traces : Array[@engine_core.CausalMutation]
  staging : TransportStaging
  mut disposed : Bool
}

///|

///|
/// Spec-compliant UTF-8 `TextEncoder` / `TextDecoder` polyfill for bare V8 contexts
/// so MoonBit's `moonbitlang/core/encoding/utf8` JS target works with zero Node.js dependency.
let v8_web_utf8_polyfill : String =
  #|(() => {
  #|  if (typeof globalThis.TextEncoder !== "function") {
  #|    globalThis.TextEncoder = class TextEncoder {
  #|      encode(str) {
  #|        const s = String(str);
  #|        const out = [];
  #|        for (let i = 0; i < s.length; i++) {
  #|          let cp = s.charCodeAt(i);
  #|          if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < s.length) {
  #|            const lo = s.charCodeAt(i + 1);
  #|            if (lo >= 0xDC00 && lo <= 0xDFFF) {
  #|              cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
  #|              i++;
  #|            }
  #|          }
  #|          if (cp < 0x80) {
  #|            out.push(cp);
  #|          } else if (cp < 0x800) {
  #|            out.push(0xC0 | (cp >> 6), 0x80 | (cp & 0x3F));
  #|          } else if (cp < 0x10000) {
  #|            out.push(0xE0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F));
  #|          } else {
  #|            out.push(
  #|              0xF0 | (cp >> 18),
  #|              0x80 | ((cp >> 12) & 0x3F),
  #|              0x80 | ((cp >> 6) & 0x3F),
  #|              0x80 | (cp & 0x3F)
  #|            );
  #|          }
  #|        }
  #|        return new Uint8Array(out);
  #|      }
  #|    };
  #|  }
  #|  if (typeof globalThis.TextDecoder !== "function") {
  #|    globalThis.TextDecoder = class TextDecoder {
  #|      constructor(_label, opts) {
  #|        this.fatal = !!(opts && opts.fatal);
  #|        this.ignoreBOM = !!(opts && opts.ignoreBOM);
  #|      }
  #|      decode(input) {
  #|        const bytes = input instanceof Uint8Array
  #|          ? input
  #|          : new Uint8Array(input.buffer || input, input.byteOffset || 0, input.byteLength || input.length || 0);
  #|        let i = 0;
  #|        if (!this.ignoreBOM && bytes.length >= 3 && bytes[0] === 0xEF && bytes[1] === 0xBB && bytes[2] === 0xBF) {
  #|          i = 3;
  #|        }
  #|        let out = "";
  #|        while (i < bytes.length) {
  #|          const b0 = bytes[i++];
  #|          if (b0 < 0x80) {
  #|            out += String.fromCharCode(b0);
  #|          } else if ((b0 & 0xE0) === 0xC0) {
  #|            if (i >= bytes.length) { if (this.fatal) throw new TypeError("Invalid UTF-8"); out += "\uFFFD"; break; }
  #|            const b1 = bytes[i++];
  #|            if ((b1 & 0xC0) !== 0x80) { if (this.fatal) throw new TypeError("Invalid UTF-8"); out += "\uFFFD"; continue; }
  #|            const cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F);
  #|            if (cp < 0x80) { if (this.fatal) throw new TypeError("Overlong UTF-8"); out += "\uFFFD"; continue; }
  #|            out += String.fromCharCode(cp);
  #|          } else if ((b0 & 0xF0) === 0xE0) {
  #|            if (i + 1 >= bytes.length) { if (this.fatal) throw new TypeError("Invalid UTF-8"); out += "\uFFFD"; break; }
  #|            const b1 = bytes[i++], b2 = bytes[i++];
  #|            if ((b1 & 0xC0) !== 0x80 || (b2 & 0xC0) !== 0x80) { if (this.fatal) throw new TypeError("Invalid UTF-8"); out += "\uFFFD"; continue; }
  #|            const cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F);
  #|            if (cp < 0x800 || (cp >= 0xD800 && cp <= 0xDFFF)) { if (this.fatal) throw new TypeError("Invalid UTF-8"); out += "\uFFFD"; continue; }
  #|            out += String.fromCharCode(cp);
  #|          } else if ((b0 & 0xF8) === 0xF0) {
  #|            if (i + 2 >= bytes.length) { if (this.fatal) throw new TypeError("Invalid UTF-8"); out += "\uFFFD"; break; }
  #|            const b1 = bytes[i++], b2 = bytes[i++], b3 = bytes[i++];
  #|            if ((b1 & 0xC0) !== 0x80 || (b2 & 0xC0) !== 0x80 || (b3 & 0xC0) !== 0x80) { if (this.fatal) throw new TypeError("Invalid UTF-8"); out += "\uFFFD"; continue; }
  #|            let cp = ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F);
  #|            if (cp < 0x10000 || cp > 0x10FFFF) { if (this.fatal) throw new TypeError("Invalid UTF-8"); out += "\uFFFD"; continue; }
  #|            cp -= 0x10000;
  #|            out += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
  #|          } else {
  #|            if (this.fatal) throw new TypeError("Invalid UTF-8");
  #|            out += "\uFFFD";
  #|          }
  #|        }
  #|        return out;
  #|      }
  #|    };
  #|  }
  #|})();

///|
fn configure_context(
  isolate : @v8.Isolate,
  cmd_buf : @v8.V8Buffer,
  evt_buf : @v8.V8Buffer,
  app : @engine_core.HeadlessApp,
  state_store : HostStateStore,
  staging : TransportStaging,
  reactive_diagnostics : Array[String],
  pending_signal_traces : Array[@engine_core.CausalMutation],
  trace_enabled : Bool,
  timeout_ms : Int32,
  epoch_ref : Ref[UInt32],
  stale_drops_ref : Ref[Int32],
  flush_counter : Ref[Int32],
  command_counter : Ref[Int32],
  last_protocol_error : Ref[@ui_protocol.ProtocolError?],
) -> @v8.Context raise DevHostError {
  let context = @v8.Context::new(isolate) catch {
    e => raise DevHostError::V8Failure(message="\{e}")
  }
  let _ = context.eval_js(
    v8_web_utf8_polyfill,
    filename="kaguya_utf8_polyfill.js",
    timeout_ms~,
  ) catch {
    e => {
      context.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  cmd_buf.attach_global(context, "__UI_CMD_BUF__") catch {
    e => {
      context.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  evt_buf.attach_global(context, "__UI_EVT_BUF__") catch {
    e => {
      context.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  let commit_staged_frames = fn(final_frame : Bytes?) -> Int32 {
    if final_frame is Some(f) {
      staging.staged_frames.push(f)
    }
    let frames = staging.staged_frames.copy()
    staging.staged_frames.clear()
    let mut total_applied = 0
    try {
      for frame in frames {
        total_applied = total_applied + app.apply_binary_batch(frame)
      }
      flush_counter.val = flush_counter.val + 1
      command_counter.val = command_counter.val + total_applied
      last_protocol_error.val = None
      0
    } catch {
      err => {
        last_protocol_error.val = Some(err)
        -3
      }
    }
  }
  context.register_value_fn("__host_flush", (ctx, args) => {
    if args.length() < 1 {
      return ctx.new_int32(-1)
    }
    if args.length() >= 2 {
      let req_epoch = args[1].to_int32(ctx, timeout_ms~).reinterpret_as_uint()
      if req_epoch != epoch_ref.val {
        stale_drops_ref.val = stale_drops_ref.val + 1
        return ctx.new_int32(-4)
      }
    }
    let byte_len = args[0].to_int32(ctx, timeout_ms~)
    if byte_len <= 0 || byte_len > cmd_buf.length() {
      return ctx.new_int32(-2)
    }
    let slice = cmd_buf.read_bytes(offset=0, length=byte_len)
    let status = if staging.raw_slice_buf.length() == 0 &&
      staging.staged_frames.length() == 0 {
      try {
        let applied = app.apply_binary_batch(slice)
        flush_counter.val = flush_counter.val + 1
        command_counter.val = command_counter.val + applied
        last_protocol_error.val = None
        0
      } catch {
        err => {
          last_protocol_error.val = Some(err)
          -3
        }
      }
    } else {
      let frame = if staging.raw_slice_buf.length() > 0 {
        for i in 0..<slice.length() {
          staging.raw_slice_buf.push(slice[i])
        }
        let full = Bytes::from_array(staging.raw_slice_buf)
        staging.raw_slice_buf.clear()
        full
      } else {
        slice
      }
      commit_staged_frames(Some(frame))
    }
    ctx.new_int32(status)
  }) catch {
    e => {
      context.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  context.register_value_fn("__host_flush_chunk", (ctx, args) => {
    if args.length() < 2 {
      return ctx.new_int32(-1)
    }
    if args.length() >= 3 {
      let req_epoch = args[2].to_int32(ctx, timeout_ms~).reinterpret_as_uint()
      if req_epoch != epoch_ref.val {
        stale_drops_ref.val = stale_drops_ref.val + 1
        return ctx.new_int32(-4)
      }
    }
    let byte_len = args[0].to_int32(ctx, timeout_ms~)
    let mode = args[1].to_int32(ctx, timeout_ms~)
    if byte_len <= 0 || byte_len > cmd_buf.length() {
      return ctx.new_int32(-2)
    }
    let slice = cmd_buf.read_bytes(offset=0, length=byte_len)
    staging.chunk_count = staging.chunk_count + 1
    if mode == 0 {
      // Intermediate slice of a frame exceeding cmd_buf capacity.
      for i in 0..<slice.length() {
        staging.raw_slice_buf.push(slice[i])
      }
      return ctx.new_int32(0)
    }
    let frame = if staging.raw_slice_buf.length() > 0 {
      for i in 0..<slice.length() {
        staging.raw_slice_buf.push(slice[i])
      }
      let full = Bytes::from_array(staging.raw_slice_buf)
      staging.raw_slice_buf.clear()
      full
    } else {
      slice
    }
    if mode == 1 {
      // Completed frame belonging to an open transaction: stage without committing yet.
      staging.staged_frames.push(frame)
      return ctx.new_int32(0)
    }
    let status = commit_staged_frames(Some(frame))
    ctx.new_int32(status)
  }) catch {
    e => {
      context.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  context.register_value_fn("__host_pull_event_chunk", (ctx, args) => {
    if args.length() < 3 {
      return ctx.new_int32(-1)
    }
    let pid = args[0].to_int32(ctx, timeout_ms~)
    let offset = args[1].to_int32(ctx, timeout_ms~)
    let max_len = args[2].to_int32(ctx, timeout_ms~)
    match staging.pending_event_payloads.get(pid) {
      None => ctx.new_int32(-2)
      Some(payload) => {
        if offset < 0 || offset >= payload.length() || max_len <= 0 {
          return ctx.new_int32(0)
        }
        let cap = if max_len < evt_buf.length() {
          max_len
        } else {
          evt_buf.length()
        }
        let rem = payload.length() - offset
        let take = if rem < cap { rem } else { cap }
        let chunk = payload[offset:offset + take].to_owned()
        evt_buf.write_bytes(chunk, offset=0)
        ctx.new_int32(take)
      }
    }
  }) catch {
    e => {
      context.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  context.register_value_fn("__host_state_op", (ctx, args) => {
    if args.length() < 2 {
      return ctx.new_int32(-3)
    }
    let op = args[0].to_int32(ctx, timeout_ms~)
    let req_len = args[1].to_int32(ctx, timeout_ms~)
    if req_len < 0 || req_len > evt_buf.length() {
      return ctx.new_int32(-3)
    }
    let req_bytes = evt_buf.read_bytes(offset=0, length=req_len)
    let rc = state_store.handle_wire_op(op, req_bytes, evt_buf)
    ctx.new_int32(rc)
  }) catch {
    e => {
      context.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  context.register_value_fn("__host_reactive_diagnostic", (ctx, args) => {
    if args.length() >= 1 {
      let msg = args[0].to_string(ctx)
      if reactive_diagnostics.length() < 256 {
        reactive_diagnostics.push(msg)
      }
      println(msg)
    }
    ctx.new_int32(0)
  }) catch {
    e => {
      context.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  context.register_value_fn("__host_signal_trace", (ctx, args) => {
    if args.length() >= 4 {
      let label = args[0].to_string(ctx)
      let instance_path = args[1].to_string(ctx)
      let source_loc = args[2].to_string(ctx)
      let effects_ran = args[3].to_int32(ctx) catch { _ => 0 }
      if pending_signal_traces.length() < 64 {
        pending_signal_traces.push({
          label,
          instance_path,
          source_loc,
          effects_ran,
        })
      }
    }
    ctx.new_int32(0)
  }) catch {
    e => {
      context.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  let trace_flag_js = if trace_enabled { "true" } else { "false" }
  let prelude_body =
    #|globalThis.__kaguya_map_seed = (Math.random() * 0x100000000) >>> 0;
    #|globalThis.__kaguya_lock_hash_seed = () => {
    #|  globalThis.__kaguya_prev_crypto = globalThis.crypto;
    #|  globalThis.crypto = {
    #|    getRandomValues(arr) {
    #|      for (let i = 0; i < arr.length; i++) arr[i] = globalThis.__kaguya_map_seed;
    #|      return arr;
    #|    }
    #|  };
    #|};
    #|globalThis.__kaguya_unlock_hash_seed = () => {
    #|  globalThis.crypto = globalThis.__kaguya_prev_crypto;
    #|  delete globalThis.__kaguya_prev_crypto;
    #|};
    #|
  let prelude_js = "globalThis.__kaguya_dev_diagnostics = true;\n" +
    "globalThis.__kaguya_trace_enabled = \{trace_flag_js};\n" +
    prelude_body
  let _ = context.eval_js(
    prelude_js,
    filename="kaguya_hmr_prelude.js",
    timeout_ms~,
  ) catch {
    e => {
      context.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  context
}

///|
fn dispatch_event_via_v8(
  context : @v8.Context,
  dispatch_cache : DispatchCache,
  evt_buf : @v8.V8Buffer,
  staging : TransportStaging,
  timeout_ms : Int32,
  handler_id : @ui_protocol.HandlerId,
  event : @ui_protocol.EventFrame,
) -> Int32 raise @v8.V8Error {
  let encoded = @ui_protocol.encode_event(event)
  let use_pull = encoded.length() > LARGE_EVENT_PULL_THRESHOLD ||
    encoded.length() > evt_buf.length()
  let mut payload_id : Int32 = 0
  if use_pull {
    payload_id = staging.next_payload_id
    staging.next_payload_id = payload_id + 1
    staging.pending_event_payloads[payload_id] = encoded
  } else {
    evt_buf.write_bytes(encoded, offset=0)
  }
  let global = match dispatch_cache.global {
    Some(g) => g
    None => {
      let g = context.global_object()
      dispatch_cache.global = Some(g)
      g
    }
  }
  let dispatch_fn = match dispatch_cache.dispatch_fn {
    Some(f) => f
    None => {
      let f = global.get_property(context, "__kaguya_dispatch", timeout_ms~)
      if f.kind() == @v8.V8ValueKind::Function {
        dispatch_cache.dispatch_fn = Some(f)
        f
      } else {
        f.dispose()
        if use_pull {
          staging.pending_event_payloads.remove(payload_id)
        }
        return -1
      }
    }
  }
  let result : Result[Int32, @v8.V8Error] = try {
    let arg_hid = context.new_number(handler_id.value.to_double())
    let rc = if use_pull {
      let arg_neg = context.new_int32(-1)
      let arg_pid = context.new_int32(payload_id)
      let arg_total = context.new_int32(encoded.length())
      let ret = dispatch_fn.call(
        context,
        global,
        [arg_hid, arg_neg, arg_pid, arg_total],
        timeout_ms~,
      )
      let code = ret.to_int32(context, timeout_ms~)
      ret.dispose()
      arg_neg.dispose()
      arg_pid.dispose()
      arg_total.dispose()
      code
    } else {
      let arg_len = context.new_int32(encoded.length())
      let ret = dispatch_fn.call(
        context,
        global,
        [arg_hid, arg_len],
        timeout_ms~,
      )
      let code = ret.to_int32(context, timeout_ms~)
      ret.dispose()
      arg_len.dispose()
      code
    }
    arg_hid.dispose()
    context.perform_microtask_checkpoint(timeout_ms~)
    Ok(rc)
  } catch {
    err => Err(err)
  }
  if use_pull {
    staging.pending_event_payloads.remove(payload_id)
  }
  match result {
    Ok(v) => v
    Err(e) => raise e
  }
}

///|
/// Initialize a V8 isolate, attach shared `V8Buffer`s, wire `__host_flush`, `__host_state_op`,
/// and reverse event dispatch into `engine_core`.
pub fn DevHostRuntime::new(
  config~ : DevHostConfig = DevHostConfig::default(),
) -> DevHostRuntime raise DevHostError {
  @v8.init_v8()
  let isolate = @v8.Isolate::new(max_heap_mb=config.max_heap_mb) catch {
    e => raise DevHostError::V8Failure(message="\{e}")
  }
  let cmd_buf = isolate.new_buffer(config.cmd_buf_bytes) catch {
    e => {
      isolate.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  let evt_buf = isolate.new_buffer(config.evt_buf_bytes) catch {
    e => {
      cmd_buf.dispose()
      isolate.dispose()
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  let app = @engine_core.HeadlessApp::new(
    width=config.viewport_width,
    height=config.viewport_height,
  )
  let state_store = HostStateStore::new()
  let staging = TransportStaging::new()
  let reactive_diagnostics : Array[String] = []
  let pending_signal_traces : Array[@engine_core.CausalMutation] = []
  let epoch_ref : Ref[UInt32] = Ref(1U)
  let stale_drops_ref : Ref[Int32] = Ref(0)
  let flush_counter : Ref[Int32] = Ref(0)
  let command_counter : Ref[Int32] = Ref(0)
  let last_protocol_error : Ref[@ui_protocol.ProtocolError?] = Ref(None)
  let last_dispatch_error : Ref[String?] = Ref(None)

  errdefer {
    evt_buf.dispose()
    cmd_buf.dispose()
    isolate.dispose()
  }
  let context = configure_context(
    isolate,
    cmd_buf,
    evt_buf,
    app,
    state_store,
    staging,
    reactive_diagnostics,
    pending_signal_traces,
    config.trace_enabled,
    config.timeout_ms,
    epoch_ref,
    stale_drops_ref,
    flush_counter,
    command_counter,
    last_protocol_error,
  )
  let context_ref : Ref[@v8.Context] = Ref(context)
  let dispatch_cache = DispatchCache::new()

  // Route engine_core hit-test events across the V8 boundary via __UI_EVT_BUF__ + __kaguya_dispatch.
  app.set_event_dispatcher(fn(hid, evt) {
    let _ = dispatch_event_via_v8(
      context_ref.val,
      dispatch_cache,
      evt_buf,
      staging,
      config.timeout_ms,
      hid,
      evt,
    ) catch {
      e => {
        last_dispatch_error.val = Some("\{e}")
        app.set_error_overlay(Some(overlay_from_v8_error(e, "guest.js")))
        -1
      }
    }
  })

  {
    config,
    isolate,
    context_ref,
    dispatch_cache,
    cmd_buf,
    evt_buf,
    app,
    state_store,
    hmr_pipeline: HmrPipeline::new(),
    component_hashes: Map([]),
    last_good_esm_specifier: "",
    last_good_esm_source: Bytes::make(0, b'\x00'),
    last_good_bootstrap_js: "",
    reload_count: 0,
    reloads_since_recycle: 0,
    recycle_count: 0,
    render_frozen: false,
    epoch_ref,
    stale_drops_ref,
    flush_counter,
    command_counter,
    last_protocol_error,
    last_dispatch_error,
    reactive_diagnostics,
    pending_signal_traces,
    staging,
    disposed: false,
  }
}

///|
/// Return the active HMR epoch number used to fence stale async callbacks and prune orphan state slots.
pub fn DevHostRuntime::hmr_epoch(self : DevHostRuntime) -> UInt32 {
  self.epoch_ref.val
}

///|
/// Return the total number of stale-epoch command batches or callbacks dropped by the epoch fence.
pub fn DevHostRuntime::stale_epoch_drops(self : DevHostRuntime) -> Int32 {
  self.stale_drops_ref.val
}

///|
/// Check whether `epoch` matches the active HMR epoch; drops stale epochs and increments `stale_epoch_drops`.
pub fn DevHostRuntime::guard_epoch(
  self : DevHostRuntime,
  epoch : UInt32,
) -> Bool {
  if epoch == self.epoch_ref.val {
    true
  } else {
    self.stale_drops_ref.val = self.stale_drops_ref.val + 1
    false
  }
}

///|
/// Evaluate JavaScript guest source inside the managed V8 context and drain microtasks.
pub fn DevHostRuntime::eval_guest_js(
  self : DevHostRuntime,
  source : String,
  filename~ : String = "guest.js",
) -> String raise DevHostError {
  if self.disposed {
    raise DevHostError::Disposed
  }
  let ctx = self.context_ref.val
  let _ = ctx.eval_js(
    "globalThis.__kaguya_lock_hash_seed();",
    filename="hmr_lock_seed.js",
    timeout_ms=self.config.timeout_ms,
  ) catch {
    _ => ""
  }
  let output = ctx.eval_js(source, filename~, timeout_ms=self.config.timeout_ms) catch {
    e => {
      let _ = ctx.eval_js(
        "globalThis.__kaguya_unlock_hash_seed();",
        filename="hmr_unlock_seed.js",
        timeout_ms=self.config.timeout_ms,
      ) catch {
        _ => ""
      }
      raise DevHostError::V8Failure(message="\{e}")
    }
  }
  let _ = ctx.eval_js(
    "globalThis.__kaguya_unlock_hash_seed();",
    filename="hmr_unlock_seed.js",
    timeout_ms=self.config.timeout_ms,
  ) catch {
    _ => ""
  }
  ctx.perform_microtask_checkpoint(timeout_ms=self.config.timeout_ms) catch {
    e => raise DevHostError::V8Failure(message="\{e}")
  }
  self.dispatch_cache.clear_fn()
  output
}

///|
/// Load and execute a compiled JavaScript guest file from disk inside the V8 context.
pub fn DevHostRuntime::eval_guest_file(
  self : DevHostRuntime,
  path : String,
) -> String raise DevHostError {
  let source = read_utf8_file(path)
  self.eval_guest_js(source, filename=path)
}

///|
/// Register a bootstrap script run whenever a fresh V8 Context is created during silent recycling.
pub fn DevHostRuntime::set_recycle_bootstrap(
  self : DevHostRuntime,
  bootstrap_js : String,
) -> Unit {
  self.last_good_bootstrap_js = bootstrap_js
}

///|
/// Dispatch an encoded `EventFrame` across V8 to `globalThis.__kaguya_dispatch`.
pub fn DevHostRuntime::dispatch_event(
  self : DevHostRuntime,
  handler_id : @ui_protocol.HandlerId,
  event : @ui_protocol.EventFrame,
) -> Int32 raise DevHostError {
  if self.disposed {
    raise DevHostError::Disposed
  }
  dispatch_event_via_v8(
    self.context_ref.val,
    self.dispatch_cache,
    self.evt_buf,
    self.staging,
    self.config.timeout_ms,
    handler_id,
    event,
  ) catch {
    e => raise DevHostError::V8Failure(message="\{e}")
  }
}

///|
/// Report a build/compiler error without modifying the live retained UI tree, displaying an Error Overlay.
pub fn DevHostRuntime::report_compile_error(
  self : DevHostRuntime,
  message : String,
  location~ : String = "",
  details~ : String = "",
) -> Unit {
  self.app.set_error_overlay(
    Some({ title: "Compile Error", message, location, details, }),
  )
}

///|
/// Clear any active Error Overlay on the host engine.
pub fn DevHostRuntime::clear_error_overlay(self : DevHostRuntime) -> Unit {
  self.app.set_error_overlay(None)
}

///|
/// Run Dev-only 1:1 line-preserving HMR injection on a `.mbt` source string and classify
/// added / body-changed / signature-changed components for incremental reload.
pub fn DevHostRuntime::prepare_mbt_hmr(
  self : DevHostRuntime,
  module_path : String,
  mbt_source : String,
) -> HmrSourceDiff {
  self.hmr_pipeline.transform_source(module_path, mbt_source)
}

///|
/// Read a `.mbt` source file, write the 1:1 line-preserving injected shadow `.mbt` file,
/// and return the classified `(BodyHash, SignatureHash)` diff.
pub fn DevHostRuntime::prepare_mbt_file_hmr(
  self : DevHostRuntime,
  module_path : String,
  input_path : String,
  output_path : String,
) -> HmrSourceDiff raise DevHostError {
  self.hmr_pipeline.transform_file(module_path, input_path, output_path)
}

///|
/// Extract exported `manifest` (`[{ id, bodyHash }, ...]`) from an evaluated ESM namespace.
fn read_esm_manifest(
  ctx : @v8.Context,
  ns : @v8.V8Value,
  timeout_ms : Int32,
) -> Array[ComponentManifestEntry] raise @v8.V8Error {
  let entries : Array[ComponentManifestEntry] = []
  let manifest_val = ns.get_property(ctx, "manifest", timeout_ms~)
  if manifest_val.kind() == @v8.V8ValueKind::Array {
    let len = manifest_val.array_length(ctx)
    for i in 0..<len {
      let item = manifest_val.get_index(ctx, i, timeout_ms~)
      let id_val = item.get_property(ctx, "id", timeout_ms~)
      let hash_val = item.get_property(ctx, "bodyHash", timeout_ms~)
      let id = id_val.to_string(ctx)
      let body_hash = hash_val.to_string(ctx)
      id_val.dispose()
      hash_val.dispose()
      item.dispose()
      entries.push({ id, body_hash, })
    }
  }
  manifest_val.dispose()
  entries
}

///|
/// Load or hot-reload an ES module with `persist_modules=false`, diffing `(ComponentId, BodyHash)`.
/// - On first load, calls the module's exported `mount()` function.
/// - On subsequent reloads, computes changed `ComponentId`s and calls `swap(changedIds)` so
///   unchanged sibling components keep their `NodeId`s, focus, and scroll offsets untouched.
/// - On any syntax, module, runtime, or timeout error, atomically rolls back `NodeArena` and
///   displays a non-crashing `ErrorOverlay`.
/// - Automatically triggers silent Context recycling when reload count or heap thresholds are reached.
pub fn DevHostRuntime::apply_hmr_esm(
  self : DevHostRuntime,
  specifier : String,
  source_bytes : Bytes,
  resolver~ : (String, String) -> (String, Bytes) raise @v8.V8Error = (
    spec,
    _ref,
  ) => {
    raise @v8.V8Error::ModuleError(
      message="unresolved import: \{spec}",
      stack="",
      line=0,
      column=0,
    )
  },
) -> HmrOutcome raise DevHostError {
  if self.disposed {
    raise DevHostError::Disposed
  }
  let ctx = self.context_ref.val
  let timeout_ms = self.config.timeout_ms
  let arena_snapshot = self.app.arena().clone_snapshot()
  let is_initial = self.component_hashes.length() == 0

  let (eval_res, ns) = ctx.load_esm(
    specifier,
    source_bytes,
    resolver,
    timeout_ms~,
    persist_modules=false,
  ) catch {
    err => {
      self.app.arena().restore_from(arena_snapshot)
      let overlay = overlay_from_v8_error(err, specifier)
      self.app.set_error_overlay(Some(overlay))
      return HmrOutcome::RolledBack(overlay~)
    }
  }
  ctx.perform_microtask_checkpoint(timeout_ms~) catch {
    err => {
      eval_res.dispose()
      ns.dispose()
      self.app.arena().restore_from(arena_snapshot)
      let overlay = overlay_from_v8_error(err, specifier)
      self.app.set_error_overlay(Some(overlay))
      return HmrOutcome::RolledBack(overlay~)
    }
  }
  eval_res.dispose()

  let manifest = read_esm_manifest(ctx, ns, timeout_ms) catch {
    err => {
      ns.dispose()
      self.app.arena().restore_from(arena_snapshot)
      let overlay = overlay_from_v8_error(err, specifier)
      self.app.set_error_overlay(Some(overlay))
      return HmrOutcome::RolledBack(overlay~)
    }
  }

  let changed : Array[String] = []
  for entry in manifest {
    match self.component_hashes.get(entry.id) {
      Some(prev_hash) =>
        if prev_hash != entry.body_hash {
          changed.push(entry.id)
        }
      None => changed.push(entry.id)
    }
  }

  if !is_initial && changed.length() == 0 {
    ns.dispose()
    self.app.set_error_overlay(None)
    return HmrOutcome::NoChanges
  }

  let invoke_res : Result[Unit, @v8.V8Error] = try {
    if is_initial {
      let mount_fn = ns.get_property(ctx, "mount", timeout_ms~)
      if mount_fn.kind() == @v8.V8ValueKind::Function {
        let r = mount_fn.call(ctx, ns, [], timeout_ms~)
        r.dispose()
      }
      mount_fn.dispose()
    } else {
      let swap_fn = ns.get_property(ctx, "swap", timeout_ms~)
      if swap_fn.kind() == @v8.V8ValueKind::Function {
        let arr = ctx.new_array(length=changed.length())
        for i in 0..<changed.length() {
          let s = ctx.new_string(changed[i])
          arr.set_index(ctx, i, s, timeout_ms~)
          s.dispose()
        }
        let r = swap_fn.call(ctx, ns, [arr], timeout_ms~)
        r.dispose()
        arr.dispose()
      }
      swap_fn.dispose()
    }
    ctx.perform_microtask_checkpoint(timeout_ms~)
    Ok(())
  } catch {
    err => Err(err)
  }
  ns.dispose()

  match invoke_res {
    Err(err) => {
      self.app.arena().restore_from(arena_snapshot)
      let overlay = overlay_from_v8_error(err, specifier)
      self.app.set_error_overlay(Some(overlay))
      HmrOutcome::RolledBack(overlay~)
    }
    Ok(_) => {
      // Commit new manifest hashes and latest known-good module source.
      self.component_hashes.clear()
      for entry in manifest {
        self.component_hashes[entry.id] = entry.body_hash
      }
      self.last_good_esm_specifier = specifier
      self.last_good_esm_source = source_bytes
      self.dispatch_cache.clear_fn()
      self.app.set_error_overlay(None)
      self.app.advance()
      if !is_initial {
        self.reload_count = self.reload_count + 1
        self.reloads_since_recycle = self.reloads_since_recycle + 1
        let next_epoch = self.state_store.bump_epoch()
        self.epoch_ref.val = next_epoch
      }
      let recycled = self.maybe_recycle_context(resolver~)
      HmrOutcome::Applied(changed_components=changed, recycled~)
    }
  }
}

///|
/// Check reload/heap/detached-context thresholds and perform silent Context recycling when needed.
fn DevHostRuntime::maybe_recycle_context(
  self : DevHostRuntime,
  resolver~ : (String, String) -> (String, Bytes) raise @v8.V8Error,
) -> Bool raise DevHostError {
  let stats = self.isolate.heap_statistics() catch {
    e => raise DevHostError::V8Failure(message="\{e}")
  }
  let hit_reloads = self.reloads_since_recycle >=
    self.config.recycle_after_reloads
  let hit_heap = stats.used_heap_size >=
    self.config.recycle_heap_threshold_bytes
  let hit_detached = stats.number_of_detached_contexts >=
    self.config.recycle_detached_contexts
  if !hit_reloads && !hit_heap && !hit_detached {
    return false
  }
  self.recycle_context_now(resolver~)
  true
}

///|
/// Silently recycle the V8 Context while preserving HostStateStore, scroll offsets, and focus.
pub fn DevHostRuntime::recycle_context_now(
  self : DevHostRuntime,
  resolver~ : (String, String) -> (String, Bytes) raise @v8.V8Error = (
    spec,
    _ref,
  ) => {
    raise @v8.V8Error::ModuleError(
      message="unresolved import: \{spec}",
      stack="",
      line=0,
      column=0,
    )
  },
) -> Unit raise DevHostError {
  if self.disposed {
    raise DevHostError::Disposed
  }
  self.render_frozen = true
  // Capture full TransientSnapshot (focus, scroll offsets, TextInput caret/selection, IME) before remounting.
  let arena = self.app.arena()
  let transient = arena.capture_transient_snapshot()

  // V8Buffer belongs to Isolate (never call detach_array_buffer); re-attach zero-copy onto new_ctx.
  self.staging.clear()
  let new_ctx = configure_context(
    self.isolate,
    self.cmd_buf,
    self.evt_buf,
    self.app,
    self.state_store,
    self.staging,
    self.reactive_diagnostics,
    self.pending_signal_traces,
    self.config.trace_enabled,
    self.config.timeout_ms,
    self.epoch_ref,
    self.stale_drops_ref,
    self.flush_counter,
    self.command_counter,
    self.last_protocol_error,
  )
  let old_ctx = self.context_ref.val
  self.dispatch_cache.clear()
  self.context_ref.val = new_ctx
  arena.clear()

  if self.last_good_bootstrap_js.length() > 0 {
    let _ = new_ctx.eval_js(
      self.last_good_bootstrap_js,
      filename="bootstrap.js",
      timeout_ms=self.config.timeout_ms,
    ) catch {
      e => {
        self.render_frozen = false
        raise DevHostError::V8Failure(message="\{e}")
      }
    }
  }
  if self.last_good_esm_source.length() > 0 {
    let (eval_res, ns) = new_ctx.load_esm(
      "\{self.last_good_esm_specifier}#recycle=\{self.recycle_count + 1}",
      self.last_good_esm_source,
      resolver,
      timeout_ms=self.config.timeout_ms,
      persist_modules=false,
    ) catch {
      e => {
        self.render_frozen = false
        raise DevHostError::V8Failure(message="\{e}")
      }
    }
    new_ctx.perform_microtask_checkpoint(timeout_ms=self.config.timeout_ms) catch {
      e => {
        eval_res.dispose()
        ns.dispose()
        self.render_frozen = false
        raise DevHostError::V8Failure(message="\{e}")
      }
    }
    eval_res.dispose()
    let mount_fn = ns.get_property(
      new_ctx,
      "mount",
      timeout_ms=self.config.timeout_ms,
    ) catch {
      e => {
        ns.dispose()
        self.render_frozen = false
        raise DevHostError::V8Failure(message="\{e}")
      }
    }
    if mount_fn.kind() == @v8.V8ValueKind::Function {
      let r = mount_fn.call(new_ctx, ns, [], timeout_ms=self.config.timeout_ms) catch {
        e => {
          mount_fn.dispose()
          ns.dispose()
          self.render_frozen = false
          raise DevHostError::V8Failure(message="\{e}")
        }
      }
      r.dispose()
    }
    mount_fn.dispose()
    ns.dispose()
    new_ctx.perform_microtask_checkpoint(timeout_ms=self.config.timeout_ms) catch {
      e => {
        self.render_frozen = false
        raise DevHostError::V8Failure(message="\{e}")
      }
    }
  }

  // Restore full TransientSnapshot (focus, scroll offsets, TextInput caret/selection, IME).
  arena.restore_transient_snapshot(transient)
  self.app.advance()

  // All live components just remounted and refreshed their active state slots -> safe to GC orphans.
  let _ = self.state_store.prune_stale_slots()

  old_ctx.dispose()
  self.isolate.low_memory_notification()
  self.reloads_since_recycle = 0
  self.recycle_count = self.recycle_count + 1
  self.render_frozen = false
}

///|
/// Apply a compiled MoonBit JS guest bundle as a fine-grained V8 ES Module HMR patch
/// inside the live V8 Context (preserving untouched sibling `NodeId`s, focus, scroll offsets,
/// and `HostStateStore`).
/// Returns `(swapped_component_count, outcome)` — when `swapped_component_count > 0`, only the
/// changed `@component` subtrees were replaced atomically in place.
pub fn DevHostRuntime::apply_compiled_mbt_hmr(
  self : DevHostRuntime,
  js_code : String,
  gen~ : Int32 = 1,
  specifier_prefix~ : String = "hmr://kaguya/patch",
) -> (Int32, HmrOutcome) raise DevHostError {
  if self.disposed {
    raise DevHostError::Disposed
  }
  let ctx = self.context_ref.val
  let timeout_ms = self.config.timeout_ms
  let specifier = "\{specifier_prefix}_\{gen}.mjs"
  let arena_snapshot = self.app.arena().clone_snapshot()

  // Wrap the freshly compiled MoonBit JS bundle in an isolated ES Module scope so its
  // top-level declarations never collide with v1, while sharing globalThis.__kaguya_dsl_runtime,
  // globalThis.__kaguya_bridge_state, and per-component Typed Indirection Slots.
  let esm_src = "globalThis.__kaguya_hmr_is_patch = true;\n" +
    "globalThis.__kaguya_lock_hash_seed();\n" +
    js_code +
    "\nglobalThis.__kaguya_unlock_hash_seed();\n" +
    "globalThis.__kaguya_hmr_is_patch = false;\n" +
    "export const __kaguya_swapped = (typeof globalThis.__kaguya_hmr_apply === 'function') ? (globalThis.__kaguya_hmr_apply() | 0) : 0;\n"

  let resolver = fn(
    spec : String,
    _ref : String,
  ) -> (String, Bytes) raise @v8.V8Error {
    raise @v8.V8Error::ModuleError(
      message="unresolved import: \{spec}",
      stack="",
      line=0,
      column=0,
    )
  }

  let loaded : Result[(@v8.V8Value, @v8.V8Value), @v8.V8Error] = try {
    let pair = ctx.load_esm(
      specifier,
      @utf8.encode(esm_src),
      resolver,
      timeout_ms~,
      persist_modules=false,
    )
    Ok(pair)
  } catch {
    err => Err(err)
  }

  let (eval_res, ns) = match loaded {
    Err(err) => {
      let _ = ctx.eval_js(
        "globalThis.__kaguya_unlock_hash_seed(); globalThis.__kaguya_hmr_is_patch = false;",
        filename="hmr_reset_flag.js",
        timeout_ms~,
      ) catch {
        _ => ""
      }
      self.app.arena().restore_from(arena_snapshot)
      let overlay = overlay_from_v8_error(err, specifier)
      self.app.set_error_overlay(Some(overlay))
      return (0, HmrOutcome::RolledBack(overlay~))
    }
    Ok(pair) => pair
  }
  eval_res.dispose()

  let swapped_res : Result[Int32, @v8.V8Error] = try {
    ctx.perform_microtask_checkpoint(timeout_ms~)
    let prop = ns.get_property(ctx, "__kaguya_swapped", timeout_ms~)
    let count = if prop.kind() == @v8.V8ValueKind::Number {
      prop.to_double(ctx).to_int()
    } else {
      0
    }
    prop.dispose()
    Ok(count)
  } catch {
    err => Err(err)
  }
  ns.dispose()

  match swapped_res {
    Err(err) => {
      self.app.arena().restore_from(arena_snapshot)
      let overlay = overlay_from_v8_error(err, specifier)
      self.app.set_error_overlay(Some(overlay))
      (0, HmrOutcome::RolledBack(overlay~))
    }
    Ok(swapped) => {
      self.dispatch_cache.clear_fn()
      self.app.set_error_overlay(None)
      self.app.advance()
      self.reload_count = self.reload_count + 1
      self.reloads_since_recycle = self.reloads_since_recycle + 1
      let next_epoch = self.state_store.bump_epoch()
      self.epoch_ref.val = next_epoch
      (swapped, HmrOutcome::Applied(changed_components=[], recycled=false))
    }
  }
}

///|
/// Advance the host headless engine frame clock, flush dirty subtrees, and commit any
/// pending causal `--trace` signal mutations into `app.causal_traces()`.
pub fn DevHostRuntime::advance_frame(
  self : DevHostRuntime,
  ms~ : Double = 16.666,
  frame_ms~ : Double = 0.0,
) -> Unit {
  self.app.advance(ms~)
  let _ = self.flush_causal_trace(frame_ms~)
}

///|
/// Drain pending guest signal mutations and commit a `CausalFrameTrace` entry onto `self.app`.
/// Returns `Some(formatted_line)` when tracing is enabled and either signal mutations or layout/paint work occurred.
pub fn DevHostRuntime::flush_causal_trace(
  self : DevHostRuntime,
  frame_ms~ : Double = 0.0,
) -> String? {
  let muts = self.pending_signal_traces.copy()
  self.pending_signal_traces.clear()
  if !self.config.trace_enabled && muts.length() == 0 {
    return None
  }
  let st = self.app.stats()
  if muts.length() == 0 &&
    st.nodes_laid_out == 0 &&
    st.paint_nodes == 0 &&
    st.glyphs_rasterized == 0 {
    return None
  }
  let entry = self.app.record_causal_trace(muts, frame_ms~)
  Some(@engine_core.format_causal_frame_trace(entry))
}

///|
/// Click the node identified by `test_id`, routing the event into V8 and advancing a frame.
pub fn DevHostRuntime::click_by_id(
  self : DevHostRuntime,
  test_id : String,
) -> Unit raise @engine_core.HeadlessError {
  self.app.click_by_id(test_id)
  self.app.advance()
}

///|
/// Inject text input into the currently focused node across V8 and advance a frame.
pub fn DevHostRuntime::type_text(self : DevHostRuntime, text : String) -> Bool {
  let ok = self.app.type_text(text)
  self.app.advance()
  ok
}

///|
/// Access the native host state store.
pub fn DevHostRuntime::state_store(self : DevHostRuntime) -> HostStateStore {
  self.state_store
}

///|
/// Return the retained headless engine instance.
pub fn DevHostRuntime::app(self : DevHostRuntime) -> @engine_core.HeadlessApp {
  self.app
}

///|
/// Total number of successful `__host_flush` calls applied to `engine_core`.
pub fn DevHostRuntime::flush_count(self : DevHostRuntime) -> Int32 {
  self.flush_counter.val
}

///|
/// Total number of decoded protocol commands applied across all flushes.
pub fn DevHostRuntime::applied_command_count(self : DevHostRuntime) -> Int32 {
  self.command_counter.val
}

///|
/// Total number of completed HMR reloads.
pub fn DevHostRuntime::reload_count(self : DevHostRuntime) -> Int32 {
  self.reload_count
}

///|
/// Total number of silent V8 Context recycles performed.
pub fn DevHostRuntime::recycle_count(self : DevHostRuntime) -> Int32 {
  self.recycle_count
}

///|
/// Drain and return reactive guardrail warnings reported by the JS guest runtime.
pub fn DevHostRuntime::take_reactive_diagnostics(
  self : DevHostRuntime,
) -> Array[String] {
  let out = self.reactive_diagnostics.copy()
  self.reactive_diagnostics.clear()
  out
}

///|
/// Most recent protocol decoding error reported during `__host_flush`, if any.
pub fn DevHostRuntime::last_protocol_error(
  self : DevHostRuntime,
) -> @ui_protocol.ProtocolError? {
  self.last_protocol_error.val
}

///|
/// Dump the current retained node hierarchy as a deterministic snapshot string.
pub fn DevHostRuntime::dump_tree(self : DevHostRuntime) -> String {
  self.app.dump_tree()
}

///|
/// Render the current host UI (including any Error Overlay) as deterministic PNG bytes.
pub fn DevHostRuntime::render_png_bytes(self : DevHostRuntime) -> Bytes {
  self.app.render_png_bytes()
}

///|
/// Query current V8 heap statistics for leak monitoring and recycling diagnostics.
pub fn DevHostRuntime::heap_statistics(
  self : DevHostRuntime,
) -> @v8.HeapStatistics raise DevHostError {
  if self.disposed {
    raise DevHostError::Disposed
  }
  self.isolate.heap_statistics() catch {
    e => raise DevHostError::V8Failure(message="\{e}")
  }
}

///|
/// Query current V8 used heap size in bytes for leak monitoring and recycling thresholds.
pub fn DevHostRuntime::used_heap_bytes(
  self : DevHostRuntime,
) -> UInt64 raise DevHostError {
  self.heap_statistics().used_heap_size
}

///|
/// Deterministically release V8 buffers, context, and isolate in reverse ownership order.
pub fn DevHostRuntime::dispose(self : DevHostRuntime) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  // Break the RC self-cycle between `app`'s event dispatcher closure and `app`/`context_ref`.
  self.app.set_event_dispatcher(fn(_, _) {  })
  self.dispatch_cache.clear()
  self.evt_buf.dispose()
  self.cmd_buf.dispose()
  self.context_ref.val.dispose()
  self.isolate.dispose()
}
