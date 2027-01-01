///|
/// Per-frame timing sample collected during the measurement window (all values in milliseconds).
pub(all) struct FrameSample {
  frame_ms : Double
  reactive_ms : Double
  advance_ms : Double
  render_ms : Double
  nodes_laid_out : Int32
  skipped_subtrees : Int32
}

///|
/// Aggregated frame-rate and frame-time statistics for one benchmark run.
pub(all) struct BenchResult {
  scene : String
  requested_renderer : String
  active_backend : String
  gpu_adapter : String
  is_gpu : Bool
  vsync : Bool
  logical_width : Int32
  logical_height : Int32
  scale_factor : Double
  phys_width : Int32
  phys_height : Int32
  duration_s : Double
  frame_count : Int32
  live_nodes : Int32
  active_animations : Int32
  last_quad_count : Int32
  atlas_glyph_count : Int32
  rss_mb : Double
  avg_fps : Double
  median_fps : Double
  fps_1pct_low : Double
  fps_01pct_low : Double
  min_fps : Double
  max_fps : Double
  avg_frame_ms : Double
  p50_ms : Double
  p95_ms : Double
  p99_ms : Double
  slow_1pct_ms : Double
  slow_01pct_ms : Double
  min_frame_ms : Double
  max_frame_ms : Double
  stddev_ms : Double
  avg_reactive_ms : Double
  avg_advance_ms : Double
  avg_render_ms : Double
  avg_nodes_laid_out : Double
  avg_skipped_subtrees : Double
  shaping_misses_delta : Int32
  linebreak_misses_delta : Int32
  pct_within_60fps : Double
  pct_within_120fps : Double
}

///|
fn safe_fps(ms : Double) -> Double {
  if ms <= 0.0001 {
    0.0
  } else {
    1000.0 / ms
  }
}

///|
fn percentile_sorted(sorted : Array[Double], q : Double) -> Double {
  let n = sorted.length()
  if n == 0 {
    return 0.0
  }
  if n == 1 {
    return sorted[0]
  }
  let clamped = if q < 0.0 { 0.0 } else if q > 1.0 { 1.0 } else { q }
  let pos = clamped * (n - 1).to_double()
  let lo = pos.to_int()
  let hi = if lo + 1 < n { lo + 1 } else { n - 1 }
  let frac = pos - lo.to_double()
  sorted[lo] * (1.0 - frac) + sorted[hi] * frac
}

///|
/// Average of the slowest `fraction` tail (e.g. `0.01` for 1% low, `0.001` for 0.1% low)
/// matching PresentMon / CapFrameX industry methodology.
fn slow_tail_mean_ms(sorted : Array[Double], fraction : Double) -> Double {
  let n = sorted.length()
  if n == 0 {
    return 0.0
  }
  let raw_k = (n.to_double() * fraction).ceil().to_int()
  let k = if raw_k < 1 { 1 } else if raw_k > n { n } else { raw_k }
  let start = n - k
  let mut sum = 0.0
  for i in start..<n {
    sum = sum + sorted[i]
  }
  sum / k.to_double()
}

///|
/// Compute full FPS / frame-time / percentile / low-frame statistics from recorded samples.
pub fn compute_bench_result(
  scene~ : String,
  requested_renderer~ : String,
  active_backend~ : String,
  gpu_adapter~ : String,
  is_gpu~ : Bool,
  vsync~ : Bool,
  logical_width~ : Int32,
  logical_height~ : Int32,
  scale_factor~ : Double,
  duration_s~ : Double,
  live_nodes~ : Int32,
  active_animations~ : Int32,
  last_quad_count~ : Int32,
  atlas_glyph_count~ : Int32,
  rss_bytes~ : UInt64,
  shaping_misses_delta~ : Int32 = 0,
  linebreak_misses_delta~ : Int32 = 0,
  samples~ : Array[FrameSample],
) -> BenchResult {
  let n = samples.length()
  let phys_width = (logical_width.to_double() * scale_factor + 0.5).to_int()
  let phys_height = (logical_height.to_double() * scale_factor + 0.5).to_int()
  let rss_mb = rss_bytes.to_double() / (1024.0 * 1024.0)
  if n == 0 {
    return {
      scene,
      requested_renderer,
      active_backend,
      gpu_adapter,
      is_gpu,
      vsync,
      logical_width,
      logical_height,
      scale_factor,
      phys_width,
      phys_height,
      duration_s,
      frame_count: 0,
      live_nodes,
      active_animations,
      last_quad_count,
      atlas_glyph_count,
      rss_mb,
      avg_fps: 0.0,
      median_fps: 0.0,
      fps_1pct_low: 0.0,
      fps_01pct_low: 0.0,
      min_fps: 0.0,
      max_fps: 0.0,
      avg_frame_ms: 0.0,
      p50_ms: 0.0,
      p95_ms: 0.0,
      p99_ms: 0.0,
      slow_1pct_ms: 0.0,
      slow_01pct_ms: 0.0,
      min_frame_ms: 0.0,
      max_frame_ms: 0.0,
      stddev_ms: 0.0,
      avg_reactive_ms: 0.0,
      avg_advance_ms: 0.0,
      avg_render_ms: 0.0,
      avg_nodes_laid_out: 0.0,
      avg_skipped_subtrees: 0.0,
      shaping_misses_delta,
      linebreak_misses_delta,
      pct_within_60fps: 0.0,
      pct_within_120fps: 0.0,
    }
  }
  let frame_times : Array[Double] = Array(capacity=n)
  let mut sum_frame = 0.0
  let mut sum_react = 0.0
  let mut sum_adv = 0.0
  let mut sum_ren = 0.0
  let mut sum_laid_out = 0.0
  let mut sum_skipped = 0.0
  let mut within_60 = 0
  let mut within_120 = 0
  for s in samples {
    frame_times.push(s.frame_ms)
    sum_frame = sum_frame + s.frame_ms
    sum_react = sum_react + s.reactive_ms
    sum_adv = sum_adv + s.advance_ms
    sum_ren = sum_ren + s.render_ms
    sum_laid_out = sum_laid_out + s.nodes_laid_out.to_double()
    sum_skipped = sum_skipped + s.skipped_subtrees.to_double()
    if s.frame_ms <= 16.6667 {
      within_60 = within_60 + 1
    }
    if s.frame_ms <= 8.3334 {
      within_120 = within_120 + 1
    }
  }
  let n_d = n.to_double()
  let avg_frame_ms = sum_frame / n_d
  let avg_reactive_ms = sum_react / n_d
  let avg_advance_ms = sum_adv / n_d
  let avg_render_ms = sum_ren / n_d
  let avg_nodes_laid_out = sum_laid_out / n_d
  let avg_skipped_subtrees = sum_skipped / n_d
  let mut sum_sq = 0.0
  for t in frame_times {
    let diff = t - avg_frame_ms
    sum_sq = sum_sq + diff * diff
  }
  let stddev_ms = @math.pow(sum_sq / n_d, 0.5)

  frame_times.sort()
  let min_frame_ms = frame_times[0]
  let max_frame_ms = frame_times[n - 1]
  let p50_ms = percentile_sorted(frame_times, 0.50)
  let p95_ms = percentile_sorted(frame_times, 0.95)
  let p99_ms = percentile_sorted(frame_times, 0.99)
  let slow_1pct_ms = slow_tail_mean_ms(frame_times, 0.01)
  let slow_01pct_ms = slow_tail_mean_ms(frame_times, 0.001)

  {
    scene,
    requested_renderer,
    active_backend,
    gpu_adapter,
    is_gpu,
    vsync,
    logical_width,
    logical_height,
    scale_factor,
    phys_width,
    phys_height,
    duration_s,
    frame_count: n,
    live_nodes,
    active_animations,
    last_quad_count,
    atlas_glyph_count,
    rss_mb,
    avg_fps: safe_fps(avg_frame_ms),
    median_fps: safe_fps(p50_ms),
    fps_1pct_low: safe_fps(slow_1pct_ms),
    fps_01pct_low: safe_fps(slow_01pct_ms),
    min_fps: safe_fps(max_frame_ms),
    max_fps: safe_fps(min_frame_ms),
    avg_frame_ms,
    p50_ms,
    p95_ms,
    p99_ms,
    slow_1pct_ms,
    slow_01pct_ms,
    min_frame_ms,
    max_frame_ms,
    stddev_ms,
    avg_reactive_ms,
    avg_advance_ms,
    avg_render_ms,
    avg_nodes_laid_out,
    avg_skipped_subtrees,
    shaping_misses_delta,
    linebreak_misses_delta,
    pct_within_60fps: within_60.to_double() * 100.0 / n_d,
    pct_within_120fps: within_120.to_double() * 100.0 / n_d,
  }
}

///|
fn fmt_fixed(v : Double, decimals : Int32) -> String {
  let neg = v < 0.0
  let abs_v = if neg { -v } else { v }
  let scale = if decimals <= 0 {
    1.0
  } else if decimals == 1 {
    10.0
  } else if decimals == 2 {
    100.0
  } else {
    1000.0
  }
  let rounded = (abs_v * scale + 0.5).to_int64()
  let scale_i = scale.to_int64()
  let int_part = rounded / scale_i
  let frac_part = rounded % scale_i
  let sign = if neg { "-" } else { "" }
  if decimals <= 0 {
    "\{sign}\{int_part}"
  } else if decimals == 1 {
    "\{sign}\{int_part}.\{frac_part}"
  } else if decimals == 2 {
    let frac_s = if frac_part < 10L { "0\{frac_part}" } else { "\{frac_part}" }
    "\{sign}\{int_part}.\{frac_s}"
  } else {
    let frac_s = if frac_part < 10L {
      "00\{frac_part}"
    } else if frac_part < 100L {
      "0\{frac_part}"
    } else {
      "\{frac_part}"
    }
    "\{sign}\{int_part}.\{frac_s}"
  }
}

///|
fn pad_right(s : String, width : Int32) -> String {
  let len = s.length()
  if len >= width {
    return s
  }
  let sb = StringBuilder(capacity=width)
  sb.write_string(s)
  for _ in len..<width {
    sb.write_char(' ')
  }
  sb.to_string()
}

///|
fn pad_left(s : String, width : Int32) -> String {
  let len = s.length()
  if len >= width {
    return s
  }
  let sb = StringBuilder(capacity=width)
  for _ in len..<width {
    sb.write_char(' ')
  }
  sb.write_string(s)
  sb.to_string()
}

///|
/// Format a detailed single-run report block.
pub fn format_single_report(r : BenchResult) -> String {
  let vsync_s = if r.vsync { "ON" } else { "OFF" }
  let sb = StringBuilder(capacity=768)
  sb.write_string(
    "--------------------------------------------------------------------------------\n",
  )
  sb.write_string(
    "Scenario: \{r.scene} | Backend: \{r.active_backend} (\{r.gpu_adapter}) | VSync: \{vsync_s}\n",
  )
  sb.write_string(
    "Viewport: \{r.logical_width}x\{r.logical_height} @ \{fmt_fixed(r.scale_factor, 2)}x -> \{r.phys_width}x\{r.phys_height} px\n",
  )
  sb.write_string(
    "Scene   : nodes=\{r.live_nodes}, active_anims=\{r.active_animations}, quads=\{r.last_quad_count}, glyphs=\{r.atlas_glyph_count}, rss=\{fmt_fixed(r.rss_mb, 1)} MB\n",
  )
  sb.write_string(
    "Run     : \{r.frame_count} frames in \{fmt_fixed(r.duration_s, 2)} s\n",
  )
  sb.write_string(
    "FPS     : Avg=\{fmt_fixed(r.avg_fps, 1)} | P50=\{fmt_fixed(r.median_fps, 1)} | 1% Low=\{fmt_fixed(r.fps_1pct_low, 1)} | 0.1% Low=\{fmt_fixed(r.fps_01pct_low, 1)} | Min=\{fmt_fixed(r.min_fps, 1)} | Max=\{fmt_fixed(r.max_fps, 1)}\n",
  )
  sb.write_string(
    "Frame ms: Avg=\{fmt_fixed(r.avg_frame_ms, 2)} | P50=\{fmt_fixed(r.p50_ms, 2)} | P95=\{fmt_fixed(r.p95_ms, 2)} | P99=\{fmt_fixed(r.p99_ms, 2)} | 1%Slow=\{fmt_fixed(r.slow_1pct_ms, 2)} | 0.1%Slow=\{fmt_fixed(r.slow_01pct_ms, 2)} | Max=\{fmt_fixed(r.max_frame_ms, 2)} | StdDev=\{fmt_fixed(r.stddev_ms, 2)}\n",
  )
  sb.write_string(
    "Stages  : reactive=\{fmt_fixed(r.avg_reactive_ms, 3)} ms | advance=\{fmt_fixed(r.avg_advance_ms, 2)} ms | render+present=\{fmt_fixed(r.avg_render_ms, 2)} ms | <=16.67ms(60fps): \{fmt_fixed(r.pct_within_60fps, 1)}% | <=8.33ms(120fps): \{fmt_fixed(r.pct_within_120fps, 1)}%\n",
  )
  sb.write_string(
    "Engine  : laid_out=\{fmt_fixed(r.avg_nodes_laid_out, 1)}/f | skipped_subtrees=\{fmt_fixed(r.avg_skipped_subtrees, 1)}/f | shape_misses=\{r.shaping_misses_delta} | wrap_misses=\{r.linebreak_misses_delta}\n",
  )
  sb.to_string()
}

///|
/// Format a side-by-side comparison table across all benchmark runs.
pub fn format_summary_table(results : Array[BenchResult]) -> String {
  let sb = StringBuilder(capacity=1024)
  sb.write_string(
    "\n=================================================================================================================\n",
  )
  sb.write_string("  Kaguya GPU vs CPU Benchmark Summary\n")
  sb.write_string(
    "=================================================================================================================\n",
  )
  sb.write_string(
    pad_right("Scene", 10) +
    pad_right("Backend", 19) +
    pad_right("VSync", 7) +
    pad_left("Avg FPS", 9) +
    pad_left("P50 FPS", 9) +
    pad_left("1% Low", 9) +
    pad_left("0.1% Low", 10) +
    pad_left("Avg ms", 9) +
    pad_left("P99 ms", 9) +
    pad_left("Adv ms", 8) +
    pad_left("Ren ms", 8) +
    pad_left("Nodes", 7) +
    "\n",
  )
  sb.write_string(
    "-----------------------------------------------------------------------------------------------------------------\n",
  )
  for r in results {
    let vsync_s = if r.vsync { "ON" } else { "OFF" }
    sb.write_string(
      pad_right(r.scene, 10) +
      pad_right(r.active_backend, 19) +
      pad_right(vsync_s, 7) +
      pad_left(fmt_fixed(r.avg_fps, 1), 9) +
      pad_left(fmt_fixed(r.median_fps, 1), 9) +
      pad_left(fmt_fixed(r.fps_1pct_low, 1), 9) +
      pad_left(fmt_fixed(r.fps_01pct_low, 1), 10) +
      pad_left(fmt_fixed(r.avg_frame_ms, 2), 9) +
      pad_left(fmt_fixed(r.p99_ms, 2), 9) +
      pad_left(fmt_fixed(r.avg_advance_ms, 2), 8) +
      pad_left(fmt_fixed(r.avg_render_ms, 2), 8) +
      pad_left("\{r.live_nodes}", 7) +
      "\n",
    )
  }
  sb.write_string(
    "=================================================================================================================\n",
  )
  sb.to_string()
}

///|
fn escape_json_str(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 4)
  for ch in s {
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
/// Serialize benchmark results as structured JSON for downstream analysis or archival.
pub fn results_to_json(results : Array[BenchResult]) -> String {
  let sb = StringBuilder(capacity=results.length() * 480)
  sb.write_string("[\n")
  for i in 0..<results.length() {
    let r = results[i]
    if i > 0 {
      sb.write_string(",\n")
    }
    sb.write_string("  {\n")
    sb.write_string("    \"scene\": \"\{escape_json_str(r.scene)}\",\n")
    sb.write_string(
      "    \"requested_renderer\": \"\{escape_json_str(r.requested_renderer)}\",\n",
    )
    sb.write_string(
      "    \"active_backend\": \"\{escape_json_str(r.active_backend)}\",\n",
    )
    sb.write_string(
      "    \"gpu_adapter\": \"\{escape_json_str(r.gpu_adapter)}\",\n",
    )
    sb.write_string("    \"is_gpu\": \{r.is_gpu},\n")
    sb.write_string("    \"vsync\": \{r.vsync},\n")
    sb.write_string("    \"logical_width\": \{r.logical_width},\n")
    sb.write_string("    \"logical_height\": \{r.logical_height},\n")
    sb.write_string("    \"scale_factor\": \{fmt_fixed(r.scale_factor, 2)},\n")
    sb.write_string("    \"phys_width\": \{r.phys_width},\n")
    sb.write_string("    \"phys_height\": \{r.phys_height},\n")
    sb.write_string("    \"duration_s\": \{fmt_fixed(r.duration_s, 2)},\n")
    sb.write_string("    \"frame_count\": \{r.frame_count},\n")
    sb.write_string("    \"live_nodes\": \{r.live_nodes},\n")
    sb.write_string("    \"active_animations\": \{r.active_animations},\n")
    sb.write_string("    \"last_quad_count\": \{r.last_quad_count},\n")
    sb.write_string("    \"atlas_glyph_count\": \{r.atlas_glyph_count},\n")
    sb.write_string("    \"rss_mb\": \{fmt_fixed(r.rss_mb, 2)},\n")
    sb.write_string("    \"avg_fps\": \{fmt_fixed(r.avg_fps, 2)},\n")
    sb.write_string("    \"median_fps\": \{fmt_fixed(r.median_fps, 2)},\n")
    sb.write_string("    \"fps_1pct_low\": \{fmt_fixed(r.fps_1pct_low, 2)},\n")
    sb.write_string(
      "    \"fps_01pct_low\": \{fmt_fixed(r.fps_01pct_low, 2)},\n",
    )
    sb.write_string("    \"min_fps\": \{fmt_fixed(r.min_fps, 2)},\n")
    sb.write_string("    \"max_fps\": \{fmt_fixed(r.max_fps, 2)},\n")
    sb.write_string("    \"avg_frame_ms\": \{fmt_fixed(r.avg_frame_ms, 3)},\n")
    sb.write_string("    \"p50_ms\": \{fmt_fixed(r.p50_ms, 3)},\n")
    sb.write_string("    \"p95_ms\": \{fmt_fixed(r.p95_ms, 3)},\n")
    sb.write_string("    \"p99_ms\": \{fmt_fixed(r.p99_ms, 3)},\n")
    sb.write_string("    \"slow_1pct_ms\": \{fmt_fixed(r.slow_1pct_ms, 3)},\n")
    sb.write_string(
      "    \"slow_01pct_ms\": \{fmt_fixed(r.slow_01pct_ms, 3)},\n",
    )
    sb.write_string("    \"min_frame_ms\": \{fmt_fixed(r.min_frame_ms, 3)},\n")
    sb.write_string("    \"max_frame_ms\": \{fmt_fixed(r.max_frame_ms, 3)},\n")
    sb.write_string("    \"stddev_ms\": \{fmt_fixed(r.stddev_ms, 3)},\n")
    sb.write_string(
      "    \"avg_reactive_ms\": \{fmt_fixed(r.avg_reactive_ms, 3)},\n",
    )
    sb.write_string(
      "    \"avg_advance_ms\": \{fmt_fixed(r.avg_advance_ms, 3)},\n",
    )
    sb.write_string(
      "    \"avg_render_ms\": \{fmt_fixed(r.avg_render_ms, 3)},\n",
    )
    sb.write_string(
      "    \"avg_nodes_laid_out\": \{fmt_fixed(r.avg_nodes_laid_out, 2)},\n",
    )
    sb.write_string(
      "    \"avg_skipped_subtrees\": \{fmt_fixed(r.avg_skipped_subtrees, 2)},\n",
    )
    sb.write_string(
      "    \"shaping_misses_delta\": \{r.shaping_misses_delta},\n",
    )
    sb.write_string(
      "    \"linebreak_misses_delta\": \{r.linebreak_misses_delta},\n",
    )
    sb.write_string(
      "    \"pct_within_60fps\": \{fmt_fixed(r.pct_within_60fps, 2)},\n",
    )
    sb.write_string(
      "    \"pct_within_120fps\": \{fmt_fixed(r.pct_within_120fps, 2)}\n",
    )
    sb.write_string("  }")
  }
  sb.write_string("\n]\n")
  sb.to_string()
}
