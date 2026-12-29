///|
/// Summary statistics emitted by `KeyedStore::reconcile` / `reconcile_array`.
#derive(Eq, Debug)
pub(all) struct ReconcileStats {
  added : Int32
  updated : Int32
  unchanged : Int32
  removed : Int32
  reordered : Bool
}

///|
/// Keyed reactive collection store supporting O(delta) in-place reconciliation of full array
/// snapshots (e.g. from backend JSON or MCP updates) without triggering unaffected item signals.
pub struct KeyedStore[K, T] {
  key_fn : (T) -> K
  order : Signal[Array[K]]
  entries : Map[K, Signal[T]]
}

///|
/// Construct a `KeyedStore[K, T]` keyed by business primary key `key`.
pub fn[K : Eq + Hash, T] KeyedStore::new(
  key~ : (T) -> K,
  initial~ : Array[T] = [],
) -> KeyedStore[K, T] {
  let keys : Array[K] = Array(capacity=initial.length())
  let entries : Map[K, Signal[T]] = Map([])
  for item in initial {
    let k = key(item)
    if !entries.contains(k) {
      keys.push(k)
      entries[k] = use_signal(item)
    } else if entries.get(k) is Some(sig) {
      sig.set_unchecked(item)
    }
  }
  { key_fn: key, order: use_signal(keys), entries, }
}

///|
/// Reconcile `next` in-place against the store inside a single `batch(...)` wave:
/// - Existing keys whose item compares equal (`Eq`) perform 0 downstream notifications.
/// - Existing keys whose item changed update ONLY that key's `Signal[T]`.
/// - Added/removed/reordered keys update the `order` signal once.
pub fn[K : Eq + Hash, T : Eq] KeyedStore::reconcile(
  self : KeyedStore[K, T],
  next : Array[T],
) -> ReconcileStats {
  let next_keys : Array[K] = Array(capacity=next.length())
  let seen : Map[K, Bool] = Map([])
  let mut added = 0
  let mut updated = 0
  let mut unchanged = 0
  let mut removed = 0
  let mut reordered = false
  batch(fn() {
    for item in next {
      let k = (self.key_fn)(item)
      if seen.contains(k) {
        // Duplicate key in incoming snapshot: update the existing signal in place.
        if self.entries.get(k) is Some(sig) {
          if sig.peek() != item {
            sig.set(item)
            updated = updated + 1
          }
        }
        continue
      }
      seen[k] = true
      next_keys.push(k)
      match self.entries.get(k) {
        Some(sig) =>
          if sig.peek() == item {
            unchanged = unchanged + 1
          } else {
            sig.set(item)
            updated = updated + 1
          }
        None => {
          self.entries[k] = use_signal(item)
          added = added + 1
        }
      }
    }
    let old_keys = self.order.peek()
    for old_k in old_keys {
      if !seen.contains(old_k) {
        self.entries.remove(old_k)
        removed = removed + 1
      }
    }
    if old_keys != next_keys {
      reordered = added == 0 && removed == 0
      self.order.set(next_keys)
    }
  })
  { added, updated, unchanged, removed, reordered, }
}

///|
/// Convenience free-function alias for `store.reconcile(next)`.
pub fn[K : Eq + Hash, T : Eq] reconcile_array(
  store : KeyedStore[K, T],
  next : Array[T],
) -> ReconcileStats {
  store.reconcile(next)
}

///|
/// Return the ordered array of keys (reactively subscribes to membership/order changes only).
pub fn[K, T] KeyedStore::keys(self : KeyedStore[K, T]) -> Array[K] {
  self.order.get()
}

///|
/// Return the ordered array of keys without subscribing.
pub fn[K, T] KeyedStore::keys_peek(self : KeyedStore[K, T]) -> Array[K] {
  self.order.peek()
}

///|
/// Look up the per-item reactive `Signal[T]` for business key `k`.
pub fn[K : Eq + Hash, T] KeyedStore::get_signal(
  self : KeyedStore[K, T],
  k : K,
) -> Signal[T]? {
  self.entries.get(k)
}

///|
/// Return ordered `(key, Signal[T])` pairs (tracks order/membership signal only).
pub fn[K : Eq + Hash, T] KeyedStore::items(
  self : KeyedStore[K, T],
) -> Array[(K, Signal[T])] {
  let ks = self.order.get()
  let out : Array[(K, Signal[T])] = Array(capacity=ks.length())
  for k in ks {
    if self.entries.get(k) is Some(sig) {
      out.push((k, sig))
    }
  }
  out
}

///|
/// Return the current number of entries without creating a tracking dependency.
pub fn[K, T] KeyedStore::len(self : KeyedStore[K, T]) -> Int32 {
  self.entries.length()
}
