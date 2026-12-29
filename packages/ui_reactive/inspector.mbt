///|
/// Category of a node in the reactive dependency graph snapshot.
#derive(Eq, Debug)
pub(all) enum ReactiveNodeKind {
  Signal
  Memo
  Effect
}

///|
/// Immutable snapshot of a single reactive graph node (`Signal`, `Memo`, or `Effect`).
#derive(Eq, Debug)
pub(all) struct ReactiveNodeSnapshot {
  id : UInt32
  kind : ReactiveNodeKind
  label : String
  instance_path : String
  version : UInt64
  subscriber_count : Int32
  dep_count : Int32
  disposed : Bool
}

///|
/// Directed dependency edge (`from_id` upstream source -> `to_id` downstream subscriber).
#derive(Eq, Debug)
pub(all) struct ReactiveEdgeSnapshot {
  from_id : UInt32
  to_id : UInt32
}

///|
/// Point-in-time snapshot of the live reactive dependency graph for Kaguya Dev Inspector.
#derive(Eq, Debug)
pub(all) struct ReactiveGraphSnapshot {
  nodes : Array[ReactiveNodeSnapshot]
  edges : Array[ReactiveEdgeSnapshot]
  total_effect_runs : Int32
}

///|
priv struct TrackedSignalEntry {
  source : SourceNode
  label : String
  instance_path : String
}

///|
priv struct TrackedSubEntry {
  sub : SubscriberNode
  label : String
  instance_path : String
}

///|
/// Enable or disable live reactive dependency graph tracking (off by default for zero Release cost).
pub fn set_graph_tracking_enabled(enabled : Bool) -> Unit {
  runtime.graph_tracking_enabled = enabled
}

///|
/// Return whether reactive dependency graph tracking is currently enabled.
pub fn is_graph_tracking_enabled() -> Bool {
  runtime.graph_tracking_enabled
}

///|
/// Clear all tracked reactive graph entries (useful between isolated Dev/Test sessions).
pub fn clear_reactive_graph() -> Unit {
  runtime.tracked_signals.clear()
  runtime.tracked_subs.clear()
}

///|
fn register_tracked_signal(source : SourceNode, key : String?) -> Unit {
  if !runtime.graph_tracking_enabled {
    return
  }
  let label = match key {
    Some(k) => k
    None => "signal#\{source.id}"
  }
  let path = current_instance_path()
  let sid = source.id
  runtime.tracked_signals[sid] = { source, label, instance_path: path, }
  if runtime.scope_stack.length() > 0 {
    on_cleanup(fn() { runtime.tracked_signals.remove(sid) })
  }
}

///|
fn register_tracked_sub(sub : SubscriberNode, kind_prefix : String) -> Unit {
  if !runtime.graph_tracking_enabled {
    return
  }
  let label = "\{kind_prefix}#\{sub.id}"
  let path = current_instance_path()
  runtime.tracked_subs[sub.id] = { sub, label, instance_path: path, }
}

///|
fn unregister_tracked_sub(sub_id : UInt32) -> Unit {
  if runtime.tracked_subs.contains(sub_id) {
    runtime.tracked_subs.remove(sub_id)
  }
}

///|
/// Capture a deterministic snapshot of all currently tracked `Signal`, `Memo`, and `Effect` nodes
/// and their live dependency edges.
pub fn snapshot_reactive_graph() -> ReactiveGraphSnapshot {
  let nodes : Array[ReactiveNodeSnapshot] = []
  let edges : Array[ReactiveEdgeSnapshot] = []
  let source_to_node_id : Map[UInt32, UInt32] = Map([])
  runtime.tracked_signals.each(fn(sid, entry) {
    source_to_node_id[sid] = sid
    nodes.push({
      id: sid,
      kind: ReactiveNodeKind::Signal,
      label: entry.label,
      instance_path: entry.instance_path,
      version: entry.source.version,
      subscriber_count: entry.source.subscribers.length(),
      dep_count: 0,
      disposed: false,
    })
  })
  runtime.tracked_subs.each(fn(_, entry) {
    let sub = entry.sub
    let kind = if sub.is_effect {
      ReactiveNodeKind::Effect
    } else {
      ReactiveNodeKind::Memo
    }
    let (ver, sub_cnt) = match sub.as_source {
      Some(src) => {
        source_to_node_id[src.id] = sub.id
        (src.version, src.subscribers.length())
      }
      None => (0UL, 0)
    }
    nodes.push({
      id: sub.id,
      kind,
      label: entry.label,
      instance_path: entry.instance_path,
      version: ver,
      subscriber_count: sub_cnt,
      dep_count: sub.deps.length(),
      disposed: sub.disposed,
    })
  })
  nodes.sort_by(fn(a, b) {
    if a.id < b.id {
      -1
    } else if a.id > b.id {
      1
    } else {
      0
    }
  })
  runtime.tracked_subs.each(fn(_, entry) {
    let sub = entry.sub
    if sub.disposed {
      return
    }
    for dep in sub.deps {
      let (src, _) = dep
      let from_id = match source_to_node_id.get(src.id) {
        Some(nid) => nid
        None => src.id
      }
      edges.push({ from_id, to_id: sub.id, })
    }
  })
  edges.sort_by(fn(a, b) {
    if a.from_id != b.from_id {
      if a.from_id < b.from_id {
        -1
      } else {
        1
      }
    } else if a.to_id < b.to_id {
      -1
    } else if a.to_id > b.to_id {
      1
    } else {
      0
    }
  })
  { nodes, edges, total_effect_runs: runtime.effect_runs_total, }
}

///|
/// Return a compact one-line summary string suitable for the Dev Inspector HUD.
pub fn ReactiveGraphSnapshot::summary(self : ReactiveGraphSnapshot) -> String {
  let mut sigs = 0
  let mut memos = 0
  let mut effs = 0
  for n in self.nodes {
    match n.kind {
      Signal => sigs = sigs + 1
      Memo => memos = memos + 1
      Effect => effs = effs + 1
    }
  }
  "Reactive: \{sigs}S / \{memos}M / \{effs}E | \{self.edges.length()} edges | \{self.total_effect_runs} runs"
}

///|
/// Export the reactive dependency graph in Graphviz DOT format for visual inspection.
pub fn ReactiveGraphSnapshot::to_dot(self : ReactiveGraphSnapshot) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_string("digraph KaguyaReactive {\n")
  for n in self.nodes {
    let shape = match n.kind {
      Signal => "ellipse"
      Memo => "diamond"
      Effect => "box"
    }
    sb.write_string(
      "  n\{n.id} [shape=\{shape}, label=\"\{n.label} (v\{n.version})\"];\n",
    )
  }
  for e in self.edges {
    sb.write_string("  n\{e.from_id} -> n\{e.to_id};\n")
  }
  sb.write_string("}\n")
  sb.to_string()
}

///|
/// Format a human-readable multi-line dump of nodes and dependency edges.
pub fn ReactiveGraphSnapshot::dump(self : ReactiveGraphSnapshot) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_string(self.summary())
  sb.write_string("\n")
  for n in self.nodes {
    let k = match n.kind {
      Signal => "Signal"
      Memo => "Memo"
      Effect => "Effect"
    }
    sb.write_string(
      "  [\{k}] #\{n.id} \{n.label} @\{n.instance_path} v=\{n.version} deps=\{n.dep_count} subs=\{n.subscriber_count}\n",
    )
  }
  for e in self.edges {
    sb.write_string("  edge #\{e.from_id} -> #\{e.to_id}\n")
  }
  sb.to_string()
}
