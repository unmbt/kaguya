///|
/// Single causal signal mutation recorded during a frame commit (`--trace`).
#derive(Eq, Debug)
pub(all) struct CausalMutation {
  label : String
  instance_path : String
  source_loc : String
  effects_ran : Int32
}

///|
/// Per-frame causal commit summary correlating signal mutations, effect runs,
/// layout recalculations, and glyph rasterizations.
#derive(Eq, Debug)
pub(all) struct CausalFrameTrace {
  frame_index : Int32
  frame_ms : Double
  mutations : Array[CausalMutation]
  effects_ran : Int32
  nodes_laid_out : Int32
  glyphs_rasterized : Int32
  paint_nodes : Int32
}

///|
fn format_ms_2dp(ms : Double) -> String {
  let clamped = if ms < 0.0 { 0.0 } else { ms }
  let scaled = (clamped * 100.0 + 0.5).to_int64()
  let whole = scaled / 100L
  let frac = (scaled % 100L).to_int()
  if frac < 10 {
    "\{whole}.0\{frac}"
  } else {
    "\{whole}.\{frac}"
  }
}

///|
/// Format a `CausalFrameTrace` into the canonical single-line Dev `--trace` summary:
/// `[Frame #142] 1.18ms | signal 'todos#1' mutated at app.mbt:48 -> 3 effects ran, 4 nodes laid out, 0 glyphs rasterized`
pub fn format_causal_frame_trace(trace : CausalFrameTrace) -> String {
  let ms_str = format_ms_2dp(trace.frame_ms)
  let cause = if trace.mutations.length() == 0 {
    "engine commit"
  } else if trace.mutations.length() == 1 {
    let m = trace.mutations[0]
    let loc_part = if m.source_loc.length() > 0 {
      " at \{m.source_loc}"
    } else if m.instance_path.length() > 0 && m.instance_path != "root" {
      " in \{m.instance_path}"
    } else {
      ""
    }
    "signal '\{m.label}' mutated\{loc_part}"
  } else {
    let first = trace.mutations[0]
    let loc_part = if first.source_loc.length() > 0 {
      " at \{first.source_loc}"
    } else {
      ""
    }
    "\{trace.mutations.length()} signals mutated (first '\{first.label}'\{loc_part})"
  }
  "[Frame #\{trace.frame_index}] \{ms_str}ms | \{cause} -> \{trace.effects_ran} effects ran, \{trace.nodes_laid_out} nodes laid out, \{trace.glyphs_rasterized} glyphs rasterized"
}

///|
/// Serialize a `CausalFrameTrace` to a structured JSON object (for Dev IPC / `kaguya_ctl trace`).
pub fn CausalFrameTrace::to_json(self : CausalFrameTrace) -> Json {
  let muts : Array[Json] = []
  for m in self.mutations {
    let mo : Map[String, Json] = Map([])
    mo["label"] = Json::string(m.label)
    mo["instance_path"] = Json::string(m.instance_path)
    mo["source_loc"] = Json::string(m.source_loc)
    mo["effects_ran"] = Json::number(m.effects_ran.to_double())
    muts.push(Json::object(mo))
  }
  let o : Map[String, Json] = Map([])
  o["frame_index"] = Json::number(self.frame_index.to_double())
  o["frame_ms"] = Json::number(self.frame_ms)
  o["mutations"] = Json::array(muts)
  o["effects_ran"] = Json::number(self.effects_ran.to_double())
  o["nodes_laid_out"] = Json::number(self.nodes_laid_out.to_double())
  o["glyphs_rasterized"] = Json::number(self.glyphs_rasterized.to_double())
  o["paint_nodes"] = Json::number(self.paint_nodes.to_double())
  o["summary"] = Json::string(format_causal_frame_trace(self))
  Json::object(o)
}
